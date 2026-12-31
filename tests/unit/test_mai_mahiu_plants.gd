extends TestCase
## The planted Mai Mahiu map: what grows where, and that it is there to be hit. One map is shared.

## Half widths of the roads and railway, in metres.
const ROAD_HALF: Dictionary = {"trunk": 4.6, "trunk_link": 3.0, "tertiary": 3.4, "unclassified": 2.6,
		"residential": 2.3, "service": 1.8, "track": 1.6, "rail": 3.2}

static var shared: MaiMahiu
static var made: Dictionary = {} # Vector3i(x, z, big) -> tile


func after_file() -> void:
	super()
	made.clear()


func _map() -> MaiMahiu:
	if not is_instance_valid(shared):
		shared = MaiMahiu.new()
		tree.root.add_child(shared)
		share(shared)
		shared.finish_collision()
		await physics_steps(2)
	return shared


## Makes many tiles at once, keeping them for the other tests.
func _make(map: MaiMahiu, keys: Array) -> void:
	var fresh: Array = keys.filter(func(k: Vector3i) -> bool: return not made.has(k))
	var results: Array = []
	results.resize(fresh.size())
	var planting: MapPlanting = map.plants().planting
	var job: Callable = func(i: int) -> void:
		var key: Vector3i = fresh[i]
		results[i] = planting.big_tile(Vector2i(key.x, key.y)) if key.z == 1 else planting.small_tile(Vector2i(key.x, key.y))
	var group: int = WorkerThreadPool.add_group_task(job, fresh.size())
	WorkerThreadPool.wait_for_group_task_completion(group)
	for i: int in fresh.size():
		made[fresh[i]] = results[i]


## Every instance of a tile as [kind, class, Transform3D].
func _plants(map: MaiMahiu, tile: Dictionary) -> Array:
	var list: Array = []
	for cell: Vector2i in tile["cells"]:
		for key: int in tile["cells"][cell]:
			var kind: StringName = map.plants().planting.kind_name(key >> 4)
			for at: Transform3D in MapPlanting.transforms(tile["cells"][cell][key]):
				list.append([kind, key & 15, at])
	return list


func _lines(map: MaiMahiu) -> Array:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/mai_mahiu/map_data/map.json"))
	var lines: Array = [[map.trail().get_baked_points(), info["trail"]]]
	var shortcuts: Array[Curve3D] = map.shortcuts()
	for i: int in shortcuts.size():
		lines.append([shortcuts[i].get_baked_points(), info["shortcuts"][i]["points"]])
	return lines


## Segments of every trail, shortcut, road and railway by 16 m cell: [a, b, half width, is a trail].
func _segments(map: MaiMahiu) -> Dictionary:
	var found: Dictionary = {}
	var add: Callable = func(a: Vector2, b: Vector2, half: float, is_trail: bool) -> void:
		var low: Vector2 = a.min(b) - Vector2(12, 12)
		var high: Vector2 = a.max(b) + Vector2(12, 12)
		for x: int in range(floori(low.x / 16.0), floori(high.x / 16.0) + 1):
			for y: int in range(floori(low.y / 16.0), floori(high.y / 16.0) + 1):
				if not found.has(Vector2i(x, y)):
					found[Vector2i(x, y)] = []
				(found[Vector2i(x, y)] as Array).append([a, b, half, is_trail])
	for line: Array in _lines(map):
		var points: PackedVector3Array = line[0]
		var widths: Array = line[1]
		for i: int in points.size() - 1:
			var half: float = widths[roundi(float(i) / (points.size() - 1) * (widths.size() - 1))][3]
			add.call(Vector2(points[i].x, points[i].z), Vector2(points[i + 1].x, points[i + 1].z), half, true)
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/mai_mahiu/map_data/map.json"))
	for road: Dictionary in info["roads"]:
		var points: Array = road["points"]
		for i: int in points.size() - 1:
			add.call(Vector2(points[i][0], points[i][1]), Vector2(points[i + 1][0], points[i + 1][1]),
					float(ROAD_HALF.get(road["kind"], 0.5)), false)
	return found


## Tiles under every line: the big ones all along, the small ones every `every`th.
func _line_tiles(map: MaiMahiu, every: int) -> Array:
	var keys: Dictionary = {}
	var small: Dictionary = {}
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/mai_mahiu/map_data/map.json"))
	for line: Array in _lines(map):
		for point: Vector3 in line[0]:
			keys[Vector3i(floori(point.x / 96.0), floori(point.z / 96.0), 1)] = true
			small[Vector3i(floori(point.x / 48.0), floori(point.z / 48.0), 0)] = true
	for road: Dictionary in info["roads"]:
		if road["kind"] == "trunk":
			for i: int in range(0, road["points"].size(), 12):
				var point: Array = road["points"][i]
				keys[Vector3i(floori(point[0] / 96.0), floori(point[1] / 96.0), 1)] = true
	var list: Array = keys.keys()
	for i: int in range(0, small.size(), every):
		list.append(small.keys()[i])
	return list


func test_same_tile_same_plants_and_no_seam() -> void:
	var map: MaiMahiu = await _map()
	var planting: MapPlanting = map.plants().planting
	var home: Vector3 = map.trail().sample_baked(900.0)
	var tile := Vector2i(floori(home.x / 96.0), floori(home.z / 96.0))
	var first: Dictionary = planting.big_tile(tile)
	var small_first: Dictionary = planting.small_tile(tile * 2)
	planting.big_tile(tile + Vector2i.ONE)
	planting.small_tile(tile)
	var again: Dictionary = planting.big_tile(tile)
	check(_plants(map, first).size() > 300, "the tile is planted: %d" % _plants(map, first).size())
	check(first["cells"] == again["cells"] and first["cards"] == again["cards"], "a tile comes out the same again")
	check(first["solids"] == again["solids"], "and so do its trunks and boulders")
	check(small_first["cells"] == planting.small_tile(tile * 2)["cells"], "and its grass")

	# Each plant belongs to one tile, and the border of two tiles is planted as thickly as the middle.
	var keys: Array = []
	for x: int in 5:
		for z: int in 5:
			keys.append(Vector3i(tile.x - 2 + x, tile.y - 2 + z, 1))
	_make(map, keys)
	var border: int = 0
	var middle: int = 0
	var strayed: int = 0
	for key: Vector3i in keys:
		for plant: Array in _plants(map, made[key]):
			var at: Vector3 = (plant[2] as Transform3D).origin
			if floori(at.x / 96.0) != key.x or floori(at.z / 96.0) != key.y:
				strayed += 1
			var fx: float = fposmod(at.x, 96.0)
			if plant[1] == MapPlanting.BUSH:
				if fx < 6.0 or fx > 90.0:
					border += 1
				elif fx > 42.0 and fx < 54.0:
					middle += 1
	check(strayed == 0, "%d plants outside their own tile" % strayed)
	check_between(float(border) / maxi(middle, 1), 0.8, 1.25, "bush at the tile edges against mid-tile")


func test_nothing_solid_on_a_trail_or_road() -> void:
	var map: MaiMahiu = await _map()
	var keys: Array = _line_tiles(map, 4)
	_make(map, keys)
	var segments: Dictionary = _segments(map)
	var solids: int = 0
	var bad_solid: Array = []
	var bad_plant: Array = []
	var verge: int = 0
	for key: Vector3i in keys:
		var list: Array = _plants(map, made[key])
		for plant: Array in list:
			var transform: Transform3D = plant[2]
			var at := Vector2(transform.origin.x, transform.origin.z)
			var collision: Dictionary = PlantLibrary.scene_info(plant[0])["collision"]
			var reach: float = 0.0
			if collision["shape"] != null:
				solids += 1
				reach = float(PlantLibrary.scene_info(plant[0])["radius"])
				if collision["type"] == &"cylinder":
					reach = (collision["shape"] as CylinderShape3D).radius
				reach *= transform.basis.get_scale().x
			var trail_edge: float = 100.0
			for segment: Array in segments.get(Vector2i(floori(at.x / 16.0), floori(at.y / 16.0)), []):
				var away: float = at.distance_to(Geometry2D.get_closest_point_to_segment(at, segment[0], segment[1])) - float(segment[2])
				if segment[3]:
					trail_edge = minf(trail_edge, away)
					if reach > 0.0 and away - reach < 1.2:
						bad_solid.append([plant[0], at, away - reach])
				elif reach > 0.0 and away - reach < 0.0:
					bad_solid.append([plant[0], at, away - reach])
				# Road centre lines are what OpenStreetMap drew; allow the grass their ragged edge.
				if away < (0.0 if segment[3] else -0.4):
					bad_plant.append([plant[0], at, away])
			if plant[1] == MapPlanting.GRASS and trail_edge < 1.0:
				verge += 1
	check(solids > 500, "there are trunks and boulders along the lines: %d" % solids)
	check(bad_solid.is_empty(), "%d solid things too near, such as %s" % [bad_solid.size(), bad_solid.slice(0, 3)])
	check(bad_plant.is_empty(), "%d plants on a trail or road, such as %s" % [bad_plant.size(), bad_plant.slice(0, 3)])
	var length: float = 0.0
	var points: PackedVector3Array = map.trail().get_baked_points()
	for i: int in points.size() - 1:
		if made.has(Vector3i(floori(points[i].x / 48.0), floori(points[i].z / 48.0), 0)):
			length += points[i].distance_to(points[i + 1])
	print("     verge: %d tufts, %.0f m of trail" % [verge, length])
	check(length > 800.0 and verge > length * 2.5, "tall grass comes right to the edge: %d tufts along %.0f m" % [verge, length])


func test_plants_stand_on_the_ground() -> void:
	var map: MaiMahiu = await _map()
	var keys: Array = []
	for s: float in [300.0, 520.0, 1500.0, 3900.0]:
		var at: Vector3 = map.trail().sample_baked(s)
		keys.append(Vector3i(floori(at.x / 96.0), floori(at.z / 96.0), 1))
		keys.append(Vector3i(floori(at.x / 48.0), floori(at.z / 48.0), 0))
	_make(map, keys)
	var floating: int = 0
	var buried: int = 0
	var steep: int = 0
	var total: int = 0
	for key: Vector3i in keys:
		for plant: Array in _plants(map, made[key]):
			var at: Vector3 = (plant[2] as Transform3D).origin
			var above: float = at.y - map.height_at(at)
			total += 1
			if map.normal_at(at).y < 0.82:
				steep += 1
			if above > 0.05:
				floating += 1
			# Bushes and boulders are let into a slope so that their downhill side does not hang in the air.
			var sunk: float = 0.6 if plant[1] in [MapPlanting.BUSH, MapPlanting.SHRUB, MapPlanting.ROCK_BIG,
					MapPlanting.ROCK_SMALL] else 0.05
			if above < -sunk:
				buried += 1
	check(total > 3000 and steep > 100, "a fair sample with slopes in it: %d, %d steep" % [total, steep])
	check(floating == 0, "%d plants float" % floating)
	check(buried == 0, "%d plants are buried" % buried)


func test_dense_where_the_map_has_bush_and_sparse_where_not() -> void:
	var map: MaiMahiu = await _map()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var thick: Array[Vector2] = []
	var bare: Array[Vector2] = []
	var keys: Dictionary = {}
	while thick.size() < 60 or bare.size() < 60:
		var at := Vector2(rng.randf_range(-1500.0, 1500.0), rng.randf_range(-1500.0, 1500.0))
		var around: float = 0.0
		var least: float = 1.0
		var most: float = 0.0
		for offset: Vector2 in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
			var cover: float = map.bush_cover(Vector3(at.x + offset.x, 0.0, at.y + offset.y))
			around += cover
			least = minf(least, cover)
			most = maxf(most, cover)
		# Away from tile edges, so that one tile holds everything counted.
		if fposmod(at.x, 96.0) < 6.0 or fposmod(at.x, 96.0) > 90.0 or fposmod(at.y, 96.0) < 6.0 or fposmod(at.y, 96.0) > 90.0:
			continue
		if least > 0.75 and thick.size() < 60:
			thick.append(at)
		elif most < 0.1 and bare.size() < 60:
			bare.append(at)
		else:
			continue
		keys[Vector3i(floori(at.x / 96.0), floori(at.y / 96.0), 1)] = true
	_make(map, keys.keys())
	var counts: Array[int] = [0, 0]
	var samples: Array = [thick, bare]
	for n: int in 2:
		for at: Vector2 in samples[n]:
			for plant: Array in _plants(map, made[Vector3i(floori(at.x / 96.0), floori(at.y / 96.0), 1)]):
				var origin: Vector3 = (plant[2] as Transform3D).origin
				if plant[1] in [MapPlanting.BUSH, MapPlanting.SHRUB] and at.distance_to(Vector2(origin.x, origin.z)) < 6.0:
					counts[n] += 1
	var per_thick: float = counts[0] / 60.0
	var per_bare: float = counts[1] / 60.0
	check(per_thick > 11.0, "%.1f bushes within 6 m where the cover is high" % per_thick)
	check(per_bare < per_thick * 0.15, "%.1f where it is low, against %.1f" % [per_bare, per_thick])


## Far off there are only trees, and they are the ones that stand there when somebody comes near.
func test_far_trees_are_the_same_trees() -> void:
	var map: MaiMahiu = await _map()
	var planting: MapPlanting = map.plants().planting
	var home: Vector3 = map.trail().sample_baked(900.0)
	var middle := Vector2i(floori(home.x / MapPlanting.WOOD_TILE), floori(home.z / MapPlanting.WOOD_TILE))
	var trees: int = 0
	for tile: Vector2i in [middle, middle + Vector2i.RIGHT, middle + Vector2i.DOWN]:
		var wood: Dictionary = planting.wood_tile(tile)
		check(wood["cells"].is_empty() and wood["solids"].is_empty() and wood["far"].is_empty(), "only cards")
		var far: Dictionary = _instances(wood["cards"].get(MapPlanting.TREE, PackedFloat32Array()))
		var near: Dictionary = {}
		var keys: Array = [Vector3i(tile.x * 2, tile.y * 2, 1), Vector3i(tile.x * 2 + 1, tile.y * 2, 1),
				Vector3i(tile.x * 2, tile.y * 2 + 1, 1), Vector3i(tile.x * 2 + 1, tile.y * 2 + 1, 1)]
		_make(map, keys)
		for key: Vector3i in keys:
			near.merge(_instances(made[key]["cards"].get(MapPlanting.TREE, PackedFloat32Array())))
		check(far.size() == near.size() and far.has_all(near.keys()), "%d far trees, %d near" % [far.size(), near.size()])
		trees += far.size()
		for at: PackedFloat32Array in far:
			check((wood["bounds"] as AABB).has_point(Vector3(at[3], at[7], at[11])), "inside the box it is drawn by")
	check(trees > 20, "%d trees" % trees)


## The numbers of each plant in a buffer, as the keys of a dictionary.
func _instances(buffer: PackedFloat32Array) -> Dictionary:
	var list: Dictionary = {}
	for n: int in range(0, buffer.size(), MapPlanting.STRIDE):
		list[buffer.slice(n, n + MapPlanting.STRIDE)] = true
	return list


func test_trunks_and_boulders_near_bikes_without_a_camera() -> void:
	var map: MaiMahiu = await _map()
	var plants: PlantStreamer = map.plants()
	check(plants.solids.body_count() == 0 and plants.tile_count() == 0, "nothing is made with nobody there")
	# Two solid things about 2 km apart, as a server with no camera would have to know them.
	var spots: Array[Transform3D] = []
	for s: float in [520.0, 3900.0]:
		var at: Vector3 = map.trail().sample_baked(s)
		var key := Vector3i(floori(at.x / 96.0), floori(at.z / 96.0), 1)
		_make(map, [key])
		var best: Transform3D
		var nearest: float = INF
		for solid: Array in made[key]["solids"]:
			var away: float = (solid[1] as Transform3D).origin.distance_to(at)
			if away < nearest:
				nearest = away
				best = solid[1]
		check(nearest < 60.0, "something solid near %.0f m: %.0f m off" % [s, nearest])
		spots.append(best)
	check(spots[0].origin.distance_to(spots[1].origin) > 1000.0, "the two are far apart")
	var bikes: Array[Node3D] = []
	for spot: Transform3D in spots:
		var bike := Node3D.new()
		bike.add_to_group(&"bikes")
		bike.position = spot.origin + Vector3(3.0, 1.0, 0.0)
		tree.root.add_child(bike)
		bikes.append(bike)
	await physics_steps(30)
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	for spot: Transform3D in spots:
		var bodies: int = 0
		for body: Node in plants.solids.get_children():
			if body is StaticBody3D and (body as StaticBody3D).position.distance_to(spot.origin) < 0.01:
				bodies += 1
				var query := PhysicsRayQueryParameters3D.create(spot.origin + Vector3(0.0, 30.0, 0.0),
						spot.origin + Vector3(0.0, 0.02, 0.0), 1)
				var hit: Dictionary = space.intersect_ray(query)
				check(not hit.is_empty() and (hit["position"] as Vector3).y > spot.origin.y + 0.05, "a ray hits it")
		check(bodies == 1, "one body exactly where the tile has it, got %d" % bodies)
	var near_bikes: int = plants.tile_count()
	check(near_bikes > 0 and near_bikes < 40, "only the tiles round the bikes: %d" % near_bikes)
	for bike: Node3D in bikes:
		bike.position = Vector3(1500.0, 900.0, -1500.0)
	await _frames(150)
	await physics_steps(60)
	for spot: Transform3D in spots:
		check(not plants.has_tile(Vector2i(floori(spot.origin.x / 96.0), floori(spot.origin.z / 96.0)), true), "the tile is freed")
	for body: Node in plants.solids.get_children():
		var away: Vector3 = (body as Node3D).position - bikes[0].position
		check(body.is_queued_for_deletion() or Vector2(away.x, away.z).length() < 60.0,
				"no body is left behind")
	for bike: Node3D in bikes:
		bike.free()
	await _frames(150)
	check(plants.tile_count() == 0 and plants.solids.body_count() == 0,
			"all freed with the bikes gone: %d tiles, %d bodies" % [plants.tile_count(), plants.solids.body_count()])


## Frames with real time in them: headless frames are so short that no worker would finish.
func _frames(count: int) -> void:
	for i: int in count:
		OS.delay_msec(5)
		await tree.process_frame


func test_view_stays_open_round_hairpins() -> void:
	var map: MaiMahiu = await _map()
	var trail: Curve3D = map.trail()
	_make(map, _line_tiles(map, 4))
	var length: float = trail.get_baked_length()
	var bends: int = 0
	var checked: int = 0
	var blocked: int = 0
	var s: float = 40.0
	while s < length - 60.0:
		var a: Vector3 = trail.sample_baked(s)
		var b: Vector3 = trail.sample_baked(s + 28.0)
		var in_way: Vector3 = trail.sample_baked(s + 14.0)
		var chord := Vector2(b.x - a.x, b.z - a.z)
		var sag: float = absf(chord.normalized().orthogonal().dot(Vector2(in_way.x - a.x, in_way.z - a.z)))
		s += 6.0
		if sag < 4.5:
			continue # not a tight bend: the sight line hardly leaves the trail
		bends += 1
		# Half way along the line of sight from the rider to the trail 2 s on.
		var mid: Vector3 = a.lerp(b, 0.5)
		for dx: int in range(-1, 1):
			for dz: int in range(-1, 1):
				var key := Vector3i(floori((mid.x + dx * 4.0 + 2.0) / 96.0), floori((mid.z + dz * 4.0 + 2.0) / 96.0), 1)
				if not made.has(key):
					continue
				for plant: Array in _plants(map, made[key]):
					var at: Transform3D = plant[2]
					if Vector2(at.origin.x - mid.x, at.origin.z - mid.z).length() < 1.0:
						var tall: float = float(PlantLibrary.scene_info(plant[0])["height"]) * at.basis.get_scale().y
						checked += 1
						if tall > 1.4 and plant[1] != MapPlanting.GRASS:
							blocked += 1
	check(bends > 3, "the trail has tight bends: %d" % bends)
	check(blocked == 0, "%d tall plants stand in the sight line across a bend (%d looked at)" % [blocked, checked])
