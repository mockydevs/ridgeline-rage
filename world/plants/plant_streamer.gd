class_name PlantStreamer
extends Node3D
## Plants a map around whoever is there to see or hit it: tiles from MapPlanting are made on worker
## threads ahead of the camera and the bikes, turned into MultiMeshes a little each frame, and
## dropped once left behind. Trunks and boulders get bodies near bikes through a PlantField.
## Stand it at the map's origin. What it draws it draws straight on the rendering server.

## Metres around the camera within which big and small tiles are kept, and the slack before a tile
## is dropped again.
const SHADE_LEAVES: float = 6.0 ## m: as far a tree's own leaves cast its shade
const SHADE_CROWN: float = 34.0 ## m: and as far the small lumps in its outline
const BIG_REACH: float = 450.0
const SMALL_REACH: float = 110.0
## Beyond the big tiles there are only trees, each a card, up to here.
const WOOD_REACH: float = 1500.0
const WOOD_RAGGED: float = 450.0 ## m by which their far end is uneven
const WOOD_LATER: float = 400.0 ## how much later they are made than what is as near
const KEEP: float = 48.0
## The same around a bike, camera or none: what it can hit must be there.
const BIKE_REACH: float = 110.0
const MUST_REACH: float = 45.0 ## tiles this close to a bike are waited for
## Seconds of travel made ahead of a moving camera.
const LEAD: float = 2.0
const MAX_TASKS: int = 3
## Microseconds a frame for planning and building together.
const FRAME_BUDGET: int = 1400
const SCAN_BUDGET: int = 600 ## of it, for finding the cells that have come into range
## Cell meshes are made this far before they can be seen, and dropped this far after.
const CELL_AHEAD: float = 28.0
## The far end of each class's far level is ragged by this much, so that it draws no ring.
const RAGGED: Array[float] = [0.0, 100.0, 40.0, 30.0, 60.0, 20.0, 10.0]

var planting: MapPlanting
var solids: PlantField
var _tiles: Dictionary = {} # Vector3i(x, z, 2 wood / 1 big / 0 small) -> _Record
var _waiting: Array[Vector3i] = [] ## wanted and not yet started, nearest last
var _running: Array[_Record] = []
var _crew: int = -1 ## the group of workers making tiles for a loading screen, -1 when there is none
var _crew_makes: Array[_Record] = []
var _jobs: Array[Callable] = []
var _dead: Array[RID] = [] ## instances waiting to be freed
var _multimeshes: Dictionary = {} # instance RID -> its MultiMesh
var _cells_due: bool = false
var _scan: Array = [] ## records still to look through for cells
var _fresh: Array = [] ## [distance, record, cell key] found so far
var _bikes: Array[Node3D] = []
var _eye: Vector3 = Vector3.ZERO
var _has_eye: bool = false
var _velocity: Vector3 = Vector3.ZERO
var _last_eye: Vector3 = Vector3.INF
var _planned_at: Vector3 = Vector3.INF
var _cells_at: Vector3 = Vector3.INF
var _since_plan: float = 0.0
var _big_reach: float = BIG_REACH


class _Record:
	var key: Vector3i
	var rect: Rect2
	var task: int = -1
	var data: Dictionary = {} ## set by the worker
	var live: bool = false ## data taken over by the main thread
	var drawn: Array[RID] = [] ## instances of the whole tile
	var cells: Dictionary = {} # Vector3i(cell x, cell z, class) -> Array of instance RID
	var groups: Dictionary = {} # cell -> Array of classes


func setup(p_planting: MapPlanting) -> void:
	planting = p_planting
	PlantLibrary.bleach(planting.bleached(), planting.olive())
	solids = PlantField.new()
	solids.name = "Solids"
	add_child(solids)


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)
	for node: Node in get_tree().root.find_children("*", "RigidBody3D", true, false):
		_on_node_added(node)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	_finish_crew()
	for record: _Record in _tiles.values():
		_wait(record)
		_drop(record)
	_jobs.clear()
	_free_dead(1 << 60)


func _on_node_added(node: Node) -> void:
	if (node is Bike or node.is_in_group(&"bikes")) and not _bikes.has(node):
		_bikes.append(node as Node3D)


## Takes away everything growing in some circles (x, z, radius) and keeps it away. Tiles already
## planted there are made again as they are next wanted.
func clear_ground(circles: PackedVector3Array) -> void:
	_change_ground(planting.clearings, circles)


## Makes the grass short and thin towards the middle of some circles (x, z, radius), as where animals lie.
func wear_ground(circles: PackedVector3Array) -> void:
	_change_ground(planting.worn, circles)


func _change_ground(list: PackedVector3Array, circles: PackedVector3Array) -> void:
	_finish_crew()
	for record: _Record in _tiles.values():
		_wait(record)
		_take(record)
	list.append_array(circles)
	for record: _Record in _tiles.values():
		for spot: Vector3 in circles:
			if record.rect.grow(spot.z).has_point(Vector2(spot.x, spot.y)):
				_drop(record)
				break
	_planned_at = Vector3.INF


## Counts a node as a bike that is not a Bike, such as another player's.
func track(bike: Node3D) -> void:
	if not _bikes.has(bike):
		_bikes.append(bike)


func tile_count() -> int:
	return _tiles.size()


func has_tile(tile: Vector2i, big: bool) -> bool:
	var record: _Record = _tiles.get(Vector3i(tile.x, tile.y, int(big)))
	return record != null and record.live


## MultiMeshes drawn at the moment.
func drawn_count() -> int:
	return _multimeshes.size()


## Has a crew of workers begin on everything wanted around a spot, for a loading screen that has other
## things to do meanwhile. Call prime() for the same spot before the first frame.
func prepare(world_position: Vector3, reach: float = BIG_REACH) -> void:
	_finish_crew()
	_big_reach = reach
	_eye = to_local(world_position)
	_has_eye = true
	_last_eye = _eye
	_velocity = Vector3.ZERO
	_plan()
	_big_reach = BIG_REACH
	_planned_at = Vector3.INF
	for key: Vector3i in _waiting:
		_crew_makes.append(_tiles[key])
	_waiting.clear()
	if _crew_makes.is_empty():
		return
	var records: Array[_Record] = _crew_makes
	var maker: MapPlanting = planting
	# They all read the same few arrays: with a worker on every thread they get into each other's way,
	# and it takes three times as long as with half of them.
	_crew = WorkerThreadPool.add_group_task(func(n: int) -> void: records[n].data = maker.tile(records[n].key),
			records.size(), maxi(OS.get_processor_count() / 2, 2), true)


## Makes everything wanted around a spot and waits for it: for loading screens and cameras that jump.
func prime(world_position: Vector3, reach: float = BIG_REACH) -> void:
	prepare(world_position, reach)
	_finish_crew()
	# Single tiles that were already being made.
	for record: _Record in _tiles.values():
		if record.task >= 0:
			_wait(record)
			_take(record)
	_begin_cells()
	_plan_cells(1 << 60)
	_run_jobs(1 << 60)


func _finish_crew() -> void:
	if _crew < 0:
		return
	while not WorkerThreadPool.is_group_task_completed(_crew):
		RenderingServer.force_sync() # as in Workers.finish
		OS.delay_msec(1)
	WorkerThreadPool.wait_for_group_task_completion(_crew)
	_crew = -1
	for record: _Record in _crew_makes:
		_take(record)
	_crew_makes = []


func _physics_process(_delta: float) -> void:
	_finish_crew()
	var here: PackedVector3Array = _bike_positions()
	for point: Vector3 in here:
		# Only big tiles contain collision objects. Small vegetation streams visually.
		for tile: Vector2i in _around(point, MUST_REACH, 1):
			_need(Vector3i(tile.x, tile.y, 1))
	solids.set_bikes(_bikes)


## A bike is here: the trunks and boulders of this tile must exist now. Small tiles have none.
func _need(key: Vector3i) -> void:
	var record: _Record = _tiles.get(key)
	if record == null:
		record = _record(key)
	if record.live:
		return
	if record.task >= 0:
		_wait(record)
	else:
		_waiting.erase(key)
		record.data = planting.big_tile(Vector2i(key.x, key.y))
	_take(record)
	solids.refresh_collision(_global(_bike_positions()))


func _process(delta: float) -> void:
	_finish_crew()
	var started: int = Time.get_ticks_usec()
	var camera: Camera3D = get_viewport().get_camera_3d()
	_has_eye = camera != null
	if camera != null:
		_eye = to_local(camera.global_position)
		if _last_eye != Vector3.INF and delta > 0.0:
			var moved: Vector3 = (_eye - _last_eye) / delta
			# A camera that cuts somewhere else is not travelling.
			_velocity = Vector3.ZERO if moved.length() > 90.0 else _velocity.lerp(moved, minf(delta * 4.0, 1.0))
		_last_eye = _eye
	# Poll at most MAX_TASKS workers without copying the entire tile dictionary.
	for record: _Record in _running:
		if WorkerThreadPool.is_task_completed(record.task):
			_wait(record)
			_take(record)
			break
	# One kind of planning a frame.
	_since_plan += delta
	if _since_plan > 0.25 or _planned_at.distance_to(_eye) > 12.0:
		_plan()
	else:
		if _scan.is_empty() and (_cells_due or _cells_at.distance_to(_eye) > 4.0):
			_begin_cells()
		_plan_cells(SCAN_BUDGET)
	_start_tasks(MAX_TASKS)
	var left: int = FRAME_BUDGET - (Time.get_ticks_usec() - started)
	_run_jobs(maxi(left, 300))
	_free_dead(40)


## Where the bikes and the player's car are, in the map's own space.
func bikes_at() -> PackedVector3Array:
	return _bike_positions()


func _bike_positions() -> PackedVector3Array:
	var list: PackedVector3Array = []
	for i: int in range(_bikes.size() - 1, -1, -1):
		if not is_instance_valid(_bikes[i]):
			_bikes.remove_at(i)
	for bike: Node3D in _bikes:
		if bike.is_inside_tree():
			list.append(to_local(bike.global_position))
	return list


func _global(points: PackedVector3Array) -> PackedVector3Array:
	var result: PackedVector3Array = []
	for point: Vector3 in points:
		result.append(to_global(point))
	return result


static func _distance(rect: Rect2, at: Vector2) -> float:
	return at.distance_to(at.clamp(rect.position, rect.end))


func _around(point: Vector3, reach: float, sort: int) -> Array[Vector2i]:
	var size: int = MapPlanting.TILES[sort]
	var at: Vector2 = Vector2(point.x, point.z)
	var found: Array[Vector2i] = []
	for x: int in range(floori((at.x - reach) / size), floori((at.x + reach) / size) + 1):
		for z: int in range(floori((at.y - reach) / size), floori((at.y + reach) / size) + 1):
			var rect: Rect2 = Rect2(x * size, z * size, size, size)
			if _distance(rect, at) <= reach and (planting.covers(rect.get_center()) or sort == 2 and _reaches_in(rect)):
				found.append(Vector2i(x, z))
	return found


## Whether any corner of a tile lies on the map: a wide one may, with its middle beyond the edge.
func _reaches_in(rect: Rect2) -> bool:
	return planting.covers(rect.position) or planting.covers(rect.end) or planting.covers(Vector2(rect.position.x, rect.end.y)) \
			or planting.covers(Vector2(rect.end.x, rect.position.y))


func _record(key: Vector3i) -> _Record:
	var record: _Record = _Record.new()
	record.key = key
	var size: int = MapPlanting.TILES[key.z]
	record.rect = Rect2(key.x * size, key.y * size, size, size)
	_tiles[key] = record
	return record


## Decides which tiles there should be, and drops the rest.
func _plan() -> void:
	_planned_at = _eye
	_since_plan = 0.0
	var wanted: Dictionary = {} # key -> how soon, smaller first
	var kept: Dictionary = {}
	var points: Array[Vector3] = []
	var reaches: Array[Vector3] = [] # small, big, wood
	if _has_eye:
		var lead: Vector3 = (_velocity * LEAD).limit_length(80.0)
		points.append(_eye)
		reaches.append(Vector3(SMALL_REACH, _big_reach, WOOD_REACH))
		points.append(_eye + lead)
		reaches.append(Vector3(SMALL_REACH, _big_reach, -1.0)) # the far trees have time
	for bike: Vector3 in _bike_positions():
		points.append(bike)
		reaches.append(Vector3(-1.0 if not _has_eye else SMALL_REACH * 0.5, BIKE_REACH, -1.0))
	for n: int in points.size():
		var at: Vector2 = Vector2(points[n].x, points[n].z)
		for sort: int in 3:
			var reach: float = reaches[n][sort]
			if reach < 0.0:
				continue
			for tile: Vector2i in _around(points[n], reach + KEEP, sort):
				var key: Vector3i = Vector3i(tile.x, tile.y, sort)
				var size: int = MapPlanting.TILES[sort]
				var distance: float = _distance(Rect2(tile * size, Vector2(size, size)), at)
				kept[key] = true
				if distance <= reach:
					# Near low growth matters before far bush.
					var urgency: float = [distance, distance * 0.6, distance + WOOD_LATER][sort]
					wanted[key] = minf(wanted.get(key, INF), urgency)
	_waiting.clear()
	for key: Vector3i in wanted:
		var record: _Record = _tiles.get(key)
		if record == null or (not record.live and record.task < 0):
			if record == null:
				_record(key)
			_waiting.append(key)
	_waiting.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return wanted[a] > wanted[b])
	for key: Vector3i in _tiles.keys():
		if not kept.has(key) and _tiles[key].task < 0:
			_drop(_tiles[key])


func _start_tasks(most: int) -> void:
	while _running.size() < most and not _waiting.is_empty():
		var key: Vector3i = _waiting.pop_back()
		var record: _Record = _tiles.get(key)
		if record == null or record.live or record.task >= 0:
			continue
		var maker: MapPlanting = planting
		record.task = WorkerThreadPool.add_task(func() -> void:
			record.data = maker.tile(key))
		_running.append(record)


func _wait(record: _Record) -> void:
	if record.task >= 0:
		Workers.finish(record.task)
		record.task = -1
		_running.erase(record)


func _take(record: _Record) -> void:
	if record.live or record.data.is_empty():
		return
	record.live = true
	for cell: Vector2i in record.data["cells"]:
		var groups: Dictionary = {}
		for key: int in record.data["cells"][cell]:
			groups[key & 15] = true
		record.groups[cell] = groups.keys()
	if not (record.data["solids"] as Array).is_empty():
		solids.add_solids(record.key, record.data["solids"])
	var bounds: AABB = record.data["bounds"]
	for group: int in record.data["cards"]:
		_jobs.append(_add_cards.bind(record, group, record.data["cards"][group], bounds))
	for key: int in record.data["far"]:
		_jobs.append(_add_far.bind(record, key, record.data["far"][key], bounds))
	_cells_due = true


func _drop(record: _Record) -> void:
	_tiles.erase(record.key)
	solids.remove_solids(record.key)
	record.live = false
	_hide(record.drawn)
	for cell: Vector3i in record.cells:
		_hide(record.cells[cell])
	record.drawn.clear()
	record.cells.clear()


## Gone from sight at once, freed a few at a time.
func _hide(instances: Array) -> void:
	for instance: RID in instances:
		RenderingServer.instance_set_visible(instance, false)
		_dead.append(instance)


func _free_dead(most: int) -> void:
	while most > 0 and not _dead.is_empty():
		var instance: RID = _dead.pop_back()
		RenderingServer.free_rid(instance)
		_multimeshes.erase(instance) # the MultiMesh goes with its last reference
		most -= 1


func _begin_cells() -> void:
	_cells_at = _eye
	_cells_due = false
	_fresh.clear()
	_scan = _tiles.values() if _has_eye else []


## Queues the cell meshes that have come into range and drops those left behind, a few tiles a frame.
func _plan_cells(budget: int) -> void:
	if _scan.is_empty():
		return
	var started: int = Time.get_ticks_usec()
	var eye: Vector2 = Vector2(_eye.x, _eye.z)
	while not _scan.is_empty() and Time.get_ticks_usec() - started < budget:
		var record: _Record = _scan.pop_back()
		if not record.live or _distance(record.rect, eye) > 190.0:
			if not record.cells.is_empty():
				for cell: Vector3i in record.cells:
					_hide(record.cells[cell])
				record.cells.clear()
			continue
		for cell: Vector2i in record.groups:
			var distance: float = _distance(Rect2(cell * MapPlanting.CELL, Vector2(MapPlanting.CELL, MapPlanting.CELL)), eye)
			for group: int in record.groups[cell]:
				var at: Vector3i = Vector3i(cell.x, cell.y, group)
				var limit: float = float(MapPlanting.RANGES[group][1]) + CELL_AHEAD
				if distance < limit:
					if not record.cells.has(at):
						_fresh.append([distance, record, at])
				elif distance > limit + 24.0 and record.cells.has(at):
					_hide(record.cells[at])
					record.cells.erase(at)
	if not _scan.is_empty():
		return
	_fresh.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# Cells go ahead of the far cards: they are what is nearest.
	var jobs: Array[Callable] = []
	for entry: Array in _fresh:
		jobs.append(_add_cell.bind(entry[1], entry[2]))
	_fresh.clear()
	for job: Callable in _jobs:
		if job.get_method() != &"_add_cell":
			jobs.append(job)
	_jobs = jobs


func _run_jobs(budget: int) -> void:
	var started: int = Time.get_ticks_usec()
	var done: int = 0
	while done < _jobs.size() and Time.get_ticks_usec() - started < budget:
		_jobs[done].call()
		done += 1
	if done > 0:
		_jobs = _jobs.slice(done)


func _add_cell(record: _Record, at: Vector3i) -> void:
	if not record.live or record.cells.has(at):
		return
	var cell: Vector2i = Vector2i(at.x, at.y)
	var lists: Dictionary = record.data["cells"][cell]
	var group: int = at.z
	var near: float = MapPlanting.RANGES[group][0]
	var middle: float = MapPlanting.RANGES[group][1]
	var spread: Vector2 = record.data["heights"][cell]
	var bounds: AABB = AABB(Vector3(cell.x * MapPlanting.CELL - 4.0, spread.x - 2.0, cell.y * MapPlanting.CELL - 4.0),
			Vector3(MapPlanting.CELL + 8.0, spread.y - spread.x + 4.0, MapPlanting.CELL + 8.0))
	# Godot measures a node's range from the middle of its box: allow for its far corners.
	var slack: float = bounds.size.length() * 0.5
	var made: Array = []
	for key: int in lists:
		if key & 15 != group:
			continue
		var kind: StringName = planting.kind_name(key >> 4)
		var info: Dictionary = PlantLibrary.scene_info(kind)
		var meshes: Array[Mesh] = info["meshes"]
		var buffer: PackedFloat32Array = lists[key]
		var lumps: bool = group == MapPlanting.BUSH or group == MapPlanting.TREE
		var casts: bool = group == MapPlanting.ROCK_BIG or group == MapPlanting.SHRUB \
				or group == MapPlanting.ROCK_SMALL
		made.append(_draw(PlantLibrary.ranged_mesh(meshes[0], Vector3(0.0, near, 0.0)), buffer, bounds, casts,
				0.0, near + slack))
		made.append(_draw(PlantLibrary.ranged_mesh(meshes[1], Vector3(near, middle, 0.0)), buffer, bounds,
				group == MapPlanting.ROCK_BIG, maxf(near - slack, 0.0), middle + slack))
		if lumps:
			# Alpha-tested leaves are dear in every shadow cascade: of a tree they cast only close by, then
			# small lumps in the outline of its crown, then one; of a bush, and only close by, one always.
			var shades: Array[Array] = [[PlantLibrary.shadow_mesh(kind), 0.0, near + 8.0 + slack]]
			if group == MapPlanting.TREE:
				shades = [
					[PlantLibrary.ranged_mesh(meshes[1], Vector3(0.0, 9000.0, 0.0)), 0.0, SHADE_LEAVES + slack],
					[PlantLibrary.crown_shadow(kind), SHADE_LEAVES + slack, SHADE_CROWN + slack],
					[PlantLibrary.shadow_mesh(kind, 0.38), SHADE_CROWN + slack, middle + slack],
				]
			for shade: Array in shades:
				if shade[2] <= shade[1]:
					continue
				var lump: RID = _draw(shade[0], buffer, bounds, true, shade[1], shade[2])
				RenderingServer.instance_geometry_set_cast_shadows_setting(lump,
						RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
				made.append(lump)
	record.cells[at] = made


## One card mesh of a tile for every class: the far level of all its kinds in one draw.
func _add_cards(record: _Record, group: int, buffer: PackedFloat32Array, bounds: AABB) -> void:
	if not record.live:
		return
	var ranges: Array = MapPlanting.RANGES[group]
	var mesh: ArrayMesh = PlantLibrary.ranged_mesh(PlantLibrary.card_mesh(),
			Vector3(ranges[1], ranges[2], RAGGED[group])) if record.key.z != 2 else PlantLibrary.ranged_mesh(PlantLibrary.card_mesh(),
			Vector3(ranges[2], WOOD_REACH, WOOD_RAGGED), RAGGED[group])
	mesh.custom_aabb = AABB()
	record.drawn.append(_draw(mesh, buffer, bounds, false))


## Rocks and ground cover have a mesh for their far level.
func _add_far(record: _Record, key: int, buffer: PackedFloat32Array, bounds: AABB) -> void:
	if not record.live:
		return
	var group: int = key & 15
	var ranges: Array = MapPlanting.RANGES[group]
	var meshes: Array[Mesh] = PlantLibrary.scene_info(planting.kind_name(key >> 4))["meshes"]
	record.drawn.append(_draw(PlantLibrary.ranged_mesh(meshes[2], Vector3(ranges[1], ranges[2], RAGGED[group])),
			buffer, bounds, false))


## A MultiMesh straight on the rendering server: a node each would take ten times as long to make.
## near and far are the node's own coarse range; the shader cuts each instance exactly.
func _draw(mesh: Mesh, buffer: PackedFloat32Array, bounds: AABB, casts: bool, near: float = 0.0,
		far: float = 0.0) -> RID:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.custom_aabb = bounds
	@warning_ignore("integer_division")
	many.instance_count = buffer.size() / MapPlanting.STRIDE
	many.buffer = buffer
	var instance: RID = RenderingServer.instance_create()
	RenderingServer.instance_set_base(instance, many.get_rid())
	RenderingServer.instance_set_custom_aabb(instance, bounds)
	RenderingServer.instance_set_transform(instance, global_transform)
	RenderingServer.instance_set_scenario(instance, get_world_3d().scenario)
	RenderingServer.instance_geometry_set_visibility_range(instance, near, far, 0.0, 0.0,
			RenderingServer.VISIBILITY_RANGE_FADE_DISABLED)
	RenderingServer.instance_geometry_set_cast_shadows_setting(instance, RenderingServer.SHADOW_CASTING_SETTING_ON
			if casts else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	_multimeshes[instance] = many
	return instance
