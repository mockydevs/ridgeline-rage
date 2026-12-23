class_name PlantStreamer
extends Node3D
## Plants a map around whoever is there to see or hit it: tiles from MapPlanting are made on worker
## threads ahead of the camera and the bikes, turned into MultiMeshes a little each frame, and
## dropped once left behind. Trunks and boulders get bodies near bikes through a PlantField.
## Stand it at the map's origin.

## Metres around the camera within which big and small tiles are kept, and the slack before a tile
## is dropped again.
const BIG_REACH: float = 450.0
const SMALL_REACH: float = 110.0
const KEEP: float = 48.0
## The same around a bike, camera or none: what it can hit must be there.
const BIKE_REACH: float = 110.0
const MUST_REACH: float = 45.0 ## tiles this close to a bike are waited for
## Seconds of travel made ahead of a moving camera.
const LEAD: float = 2.0
const MAX_TASKS: int = 5
## Microseconds of node building a frame.
const FRAME_BUDGET: int = 1000
## Cell meshes are made this far before they can be seen, and dropped this far after.
const CELL_AHEAD: float = 28.0
## The far end of each class's far level is ragged by this much, so that it draws no ring.
const RAGGED: Array[float] = [0.0, 100.0, 40.0, 30.0, 60.0, 20.0, 10.0]

var planting: MapPlanting
var solids: PlantField
var _tiles: Dictionary = {} # Vector3i(x, z, 1 big / 0 small) -> _Record
var _waiting: Array[Vector3i] = [] ## wanted and not yet started, nearest last
var _running: int = 0
var _jobs: Array[Callable] = []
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
	var nodes: Array[Node] = []
	var cells: Dictionary = {} # Vector3i(cell x, cell z, class) -> Array[Node]


func setup(p_planting: MapPlanting) -> void:
	planting = p_planting
	solids = PlantField.new()
	solids.name = "Solids"
	add_child(solids)


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)
	for node: Node in get_tree().root.find_children("*", "RigidBody3D", true, false):
		_on_node_added(node)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)
	for record: _Record in _tiles.values():
		_wait(record)


func _on_node_added(node: Node) -> void:
	if (node is Bike or node.is_in_group(&"bikes")) and not _bikes.has(node):
		_bikes.append(node as Node3D)


## Counts a node as a bike that is not a Bike, such as another player's.
func track(bike: Node3D) -> void:
	if not _bikes.has(bike):
		_bikes.append(bike)


func tile_count() -> int:
	return _tiles.size()


func has_tile(tile: Vector2i, big: bool) -> bool:
	var record: _Record = _tiles.get(Vector3i(tile.x, tile.y, int(big)))
	return record != null and record.live


## Makes everything wanted around a spot and waits for it: for loading screens and cameras that jump.
func prime(world_position: Vector3, reach: float = BIG_REACH) -> void:
	_big_reach = reach
	_eye = to_local(world_position)
	_has_eye = true
	_last_eye = _eye
	_velocity = Vector3.ZERO
	_plan()
	while not _waiting.is_empty() or _running > 0:
		_start_tasks(64)
		for record: _Record in _tiles.values():
			if record.task >= 0:
				_wait(record)
				_take(record)
	_plan_cells()
	_run_jobs(1 << 60)
	_big_reach = BIG_REACH
	_planned_at = Vector3.INF


func _physics_process(_delta: float) -> void:
	var here: PackedVector3Array = _bike_positions()
	for point: Vector3 in here:
		for big: int in 2:
			for tile: Vector2i in _around(point, MUST_REACH, big == 1):
				_need(Vector3i(tile.x, tile.y, big), big == 1)
	solids.set_bikes(_bikes)


## A bike is here: the trunks and boulders of this tile must exist now. Small tiles have none.
func _need(key: Vector3i, big: bool) -> void:
	if not big:
		return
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
	var camera: Camera3D = get_viewport().get_camera_3d()
	_has_eye = camera != null
	if camera != null:
		_eye = to_local(camera.global_position)
		if _last_eye != Vector3.INF and delta > 0.0:
			var moved: Vector3 = (_eye - _last_eye) / delta
			# A camera that cuts somewhere else is not travelling.
			_velocity = Vector3.ZERO if moved.length() > 90.0 else _velocity.lerp(moved, minf(delta * 4.0, 1.0))
		_last_eye = _eye
	_since_plan += delta
	if _since_plan > 0.25 or _planned_at.distance_to(_eye) > 12.0:
		_plan()
	for record: _Record in _tiles.values():
		if record.task >= 0 and WorkerThreadPool.is_task_completed(record.task):
			_wait(record)
			_take(record)
			break
	_start_tasks(MAX_TASKS)
	if _cells_at.distance_to(_eye) > 4.0:
		_plan_cells()
	_run_jobs(FRAME_BUDGET)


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


func _around(point: Vector3, reach: float, big: bool) -> Array[Vector2i]:
	var size: int = MapPlanting.BIG_TILE if big else MapPlanting.SMALL_TILE
	var at: Vector2 = Vector2(point.x, point.z)
	var found: Array[Vector2i] = []
	for x: int in range(floori((at.x - reach) / size), floori((at.x + reach) / size) + 1):
		for z: int in range(floori((at.y - reach) / size), floori((at.y + reach) / size) + 1):
			var rect: Rect2 = Rect2(x * size, z * size, size, size)
			if _distance(rect, at) <= reach and absf(rect.get_center().x) < 2048.0 and absf(rect.get_center().y) < 2048.0:
				found.append(Vector2i(x, z))
	return found


func _record(key: Vector3i) -> _Record:
	var record: _Record = _Record.new()
	record.key = key
	var size: int = MapPlanting.BIG_TILE if key.z == 1 else MapPlanting.SMALL_TILE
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
	var reaches: Array[Vector2] = [] # big, small
	if _has_eye:
		var lead: Vector3 = (_velocity * LEAD).limit_length(80.0)
		points.append(_eye)
		reaches.append(Vector2(_big_reach, SMALL_REACH))
		points.append(_eye + lead)
		reaches.append(Vector2(_big_reach, SMALL_REACH))
	for bike: Vector3 in _bike_positions():
		points.append(bike)
		reaches.append(Vector2(BIKE_REACH, -1.0 if not _has_eye else SMALL_REACH * 0.5))
	for n: int in points.size():
		var at: Vector2 = Vector2(points[n].x, points[n].z)
		for big: int in 2:
			var reach: float = reaches[n].x if big == 1 else reaches[n].y
			if reach < 0.0:
				continue
			for tile: Vector2i in _around(points[n], reach + KEEP, big == 1):
				var key: Vector3i = Vector3i(tile.x, tile.y, big)
				var size: int = MapPlanting.BIG_TILE if big == 1 else MapPlanting.SMALL_TILE
				var distance: float = _distance(Rect2(tile * size, Vector2(size, size)), at)
				kept[key] = true
				if distance <= reach:
					# Near low growth matters before far bush.
					var urgency: float = distance if big == 0 else distance * 0.6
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
	while _running < most and not _waiting.is_empty():
		var key: Vector3i = _waiting.pop_back()
		var record: _Record = _tiles.get(key)
		if record == null or record.live or record.task >= 0:
			continue
		var maker: MapPlanting = planting
		record.task = WorkerThreadPool.add_task(func() -> void:
			record.data = maker.big_tile(Vector2i(key.x, key.y)) if key.z == 1 \
					else maker.small_tile(Vector2i(key.x, key.y)))
		_running += 1


func _wait(record: _Record) -> void:
	if record.task >= 0:
		WorkerThreadPool.wait_for_task_completion(record.task)
		record.task = -1
		_running -= 1


func _take(record: _Record) -> void:
	if record.live or record.data.is_empty():
		return
	record.live = true
	if not (record.data["solids"] as Array).is_empty():
		solids.add_solids(record.key, record.data["solids"])
	var bounds: AABB = record.data["bounds"]
	for group: int in record.data["cards"]:
		_jobs.append(_add_cards.bind(record, group, record.data["cards"][group], bounds))
	for key: int in record.data["far"]:
		_jobs.append(_add_far.bind(record, key, record.data["far"][key], bounds))
	_cells_at = Vector3.INF


func _drop(record: _Record) -> void:
	_tiles.erase(record.key)
	solids.remove_solids(record.key)
	record.live = false
	for node: Node in record.nodes:
		node.queue_free()
	for cell: Vector3i in record.cells:
		for node: Node in record.cells[cell]:
			node.queue_free()
	record.nodes.clear()
	record.cells.clear()


## Queues the cell meshes that have come into range and drops those left behind.
func _plan_cells() -> void:
	_cells_at = _eye
	if not _has_eye:
		return
	var eye: Vector2 = Vector2(_eye.x, _eye.z)
	var fresh: Array = [] # [distance, record, cell key]
	for record: _Record in _tiles.values():
		if not record.live or _distance(record.rect, eye) > 190.0:
			if not record.cells.is_empty():
				for cell: Vector3i in record.cells:
					for node: Node in record.cells[cell]:
						node.queue_free()
				record.cells.clear()
			continue
		var cells: Dictionary = record.data["cells"]
		for cell: Vector2i in cells:
			var distance: float = _distance(Rect2(cell * MapPlanting.CELL, Vector2(MapPlanting.CELL, MapPlanting.CELL)), eye)
			var groups: Dictionary = {}
			for key: int in cells[cell]:
				groups[key & 15] = true
			for group: int in groups:
				var at: Vector3i = Vector3i(cell.x, cell.y, group)
				var limit: float = float(MapPlanting.RANGES[group][1]) + CELL_AHEAD
				if distance < limit:
					if not record.cells.has(at):
						fresh.append([distance, record, at])
				elif distance > limit + 24.0 and record.cells.has(at):
					for node: Node in record.cells[at]:
						node.queue_free()
					record.cells.erase(at)
	fresh.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# Cells go ahead of the far cards: they are what is nearest.
	var jobs: Array[Callable] = []
	for entry: Array in fresh:
		jobs.append(_add_cell.bind(entry[1], entry[2]))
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
	var nodes: Array = []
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
		var level0: MultiMeshInstance3D = _node(PlantLibrary.ranged_mesh(meshes[0], Vector3(0.0, near, 0.0)),
				buffer, bounds, casts)
		level0.visibility_range_end = near + slack
		var level1: MultiMeshInstance3D = _node(PlantLibrary.ranged_mesh(meshes[1], Vector3(near, middle, 0.0)),
				buffer, bounds, group == MapPlanting.ROCK_BIG)
		level1.visibility_range_end = middle + slack
		level1.visibility_range_begin = maxf(near - slack, 0.0)
		nodes.append(level0)
		nodes.append(level1)
		if lumps:
			# Alpha-tested leaves are dear in every shadow cascade: a small solid lump casts instead,
			# for bush only close by.
			var lump: MultiMeshInstance3D = _node(PlantLibrary.shadow_mesh(kind, 0.0 if group == MapPlanting.BUSH else 0.38),
					buffer, bounds, true)
			lump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			lump.visibility_range_end = (near + 8.0 if group == MapPlanting.BUSH else middle) + slack
			nodes.append(lump)
	record.cells[at] = nodes


## One card mesh of a tile for every class: the far level of all its kinds in one draw.
func _add_cards(record: _Record, group: int, buffer: PackedFloat32Array, bounds: AABB) -> void:
	if not record.live:
		return
	var ranges: Array = MapPlanting.RANGES[group]
	var mesh: ArrayMesh = PlantLibrary.ranged_mesh(PlantLibrary.card_mesh(),
			Vector3(ranges[1], ranges[2], RAGGED[group]))
	mesh.custom_aabb = AABB()
	record.nodes.append(_node(mesh, buffer, bounds, false))


## Rocks and ground cover have a mesh for their far level.
func _add_far(record: _Record, key: int, buffer: PackedFloat32Array, bounds: AABB) -> void:
	if not record.live:
		return
	var group: int = key & 15
	var ranges: Array = MapPlanting.RANGES[group]
	var meshes: Array[Mesh] = PlantLibrary.scene_info(planting.kind_name(key >> 4))["meshes"]
	record.nodes.append(_node(PlantLibrary.ranged_mesh(meshes[2], Vector3(ranges[1], ranges[2], RAGGED[group])),
			buffer, bounds, false))


func _node(mesh: Mesh, buffer: PackedFloat32Array, bounds: AABB, casts: bool) -> MultiMeshInstance3D:
	var many: MultiMesh = MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.custom_aabb = bounds
	@warning_ignore("integer_division")
	many.instance_count = buffer.size() / MapPlanting.STRIDE
	many.buffer = buffer
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.multimesh = many
	node.custom_aabb = bounds
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
