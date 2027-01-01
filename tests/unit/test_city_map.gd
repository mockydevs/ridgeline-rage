extends TestCase
## Every city in world/cities passes the same checks. One map of each is shared by all tests.

const BYTES: int = 12_000_000
const LOAD_MS: int = 15000

static var shared: Dictionary = {}


func _cities() -> Array[StringName]:
	var result: Array[StringName] = []
	for folder: String in DirAccess.get_directories_at(CityMap.CITIES):
		result.append(StringName(folder))
	check(result.size() >= 1, "there are cities")
	return result


## Every city lies round the origin, so only the one asked for is in the world.
func _map(id: StringName) -> CityMap:
	for other: StringName in shared:
		if other != id and is_instance_valid(shared[other]) and shared[other].is_inside_tree():
			tree.root.remove_child(shared[other])
	if is_instance_valid(shared.get(id)) and not shared[id].is_inside_tree():
		tree.root.add_child(shared[id])
		await physics_steps(2)
	if not is_instance_valid(shared.get(id)):
		var map := CityMap.new(id)
		var start: int = Time.get_ticks_msec()
		tree.root.add_child(map)
		share(map)
		shared[id] = map
		var took: int = Time.get_ticks_msec() - start
		print("     %s load: %d ms" % [id, took])
		check(took < LOAD_MS, "%s loads in time" % id)
		await physics_steps(2)
	return shared[id]


func _ray(map: CityMap, x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 1000.0, z), Vector3(x, -500.0, z), 1)
	var hit: Dictionary = map.get_world_3d().direct_space_state.intersect_ray(query)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


func test_catalog_keeps_unfinished_cities_out_of_the_menu() -> void:
	for id: StringName in _cities():
		var entry: MapCatalog.Info = MapCatalog.info(id)
		check(entry != null, "%s is in the catalog" % id)
		check(entry != null and entry.listed == (id in [&"nairobi", &"mombasa_city"]), "%s: only the finished cities are on the start screen" % id)


func test_ground_is_where_it_says() -> void:
	for id: StringName in _cities():
		var map: CityMap = await _map(id)
		var half: float = map.extent().x * 0.5 - 1.0
		var random := RandomNumberGenerator.new()
		random.seed = 5
		var wrong: int = 0
		var raised: int = 0
		var count: int = 3000
		for n: int in count:
			var x: float = random.randf_range(-half, half)
			var z: float = random.randf_range(-half, half)
			var at := Vector3(x, 0.0, z)
			raised += int(map.on_pavement(at))
			var hit: float = _ray(map, x, z)
			if not map.outer_house_at(Vector2(x, z), 0.3) and (is_nan(hit) or absf(hit - map.height_at(at)) > 0.03):
				wrong += 1
		# Points within a hand of a kerb may fall on the other side of it.
		check(wrong < count * 0.01, "%s: %d of %d points off the ground" % [id, wrong, count])
		check(raised > 10, "%s: %d points on pavements" % [id, raised])


func test_pavements_line_the_streets_and_leave_the_road_free() -> void:
	for id: StringName in _cities():
		var map: CityMap = await _map(id)
		var inside: float = map.extent().x * 0.5 - 20.0
		var on_road: int = 0
		var middles: int = 0
		var beside: int = 0
		var paved: int = 0
		for street: Dictionary in map.streets():
			var line: Array = street["line"]
			for i: int in range(1, line.size()):
				var a := Vector2(line[i - 1][0], line[i - 1][1])
				var b := Vector2(line[i][0], line[i][1])
				var middle: Vector2 = (a + b) * 0.5
				if maxf(absf(middle.x), absf(middle.y)) > inside or a.distance_to(b) < 25.0:
					continue
				var at := Vector3(middle.x, 0.0, middle.y)
				middles += 1
				on_road += int(map.surface_at(at).id == &"tarmac" and not map.on_pavement(at))
				if float(street["walk"]) < 1.5 or street["one"]:
					continue
				var side: Vector2 = (b - a).normalized().orthogonal() * (float(street["width"]) * 0.5 + 0.75)
				for way: float in [-1.0, 1.0]:
					var edge: Vector2 = middle + side * way
					beside += 1
					paved += int(map.on_pavement(Vector3(edge.x, 0.0, edge.y)))
		check(middles > 20 and on_road == middles, "%s: %d of %d street middles are open road" % [id, on_road, middles])
		check(paved > beside * 0.8, "%s: %d of %d street sides have a pavement" % [id, paved, beside])


func test_buildings_stand_clear_of_the_road() -> void:
	for id: StringName in _cities():
		var map: CityMap = await _map(id)
		var kinds: Array[String] = ["shops", "office", "flats", "house", "godown", "market", "public", "kiosk"]
		var bad: int = 0
		var in_road: int = 0
		for building: Dictionary in map.buildings():
			var ring: PackedVector2Array = []
			for corner: Array in building["shape"]:
				ring.append(Vector2(corner[0], corner[1]))
				var at := Vector3(corner[0], 0.0, corner[1])
				in_road += int(map.surface_at(at).id == &"tarmac" and not map.on_pavement(at))
			if ring.size() < 3 or Geometry2D.triangulate_polygon(ring).is_empty() or int(building["floors"]) < 1 \
					or building["kind"] not in kinds:
				bad += 1
		check(map.buildings().size() > 100, "%s has buildings" % id)
		check(bad == 0, "%s: %d buildings cannot be built" % [id, bad])
		check(in_road <= map.buildings().size() * 0.02, "%s: %d corners of buildings are in the road" % [id, in_road])


func test_start_and_landmarks() -> void:
	for id: StringName in _cities():
		var map: CityMap = await _map(id)
		var start: Transform3D = map.spawn_transform()
		check(map.surface_at(start.origin).id == &"tarmac" and not map.on_pavement(start.origin), "%s: start is on the road" % id)
		check(absf(start.origin.y - map.height_at(start.origin)) < 0.01, "%s: start is on the ground" % id)
		check(map.zones().size() == map.landmarks().size() + 1, "%s: every landmark is a zone" % id)
	var kisumu: CityMap = await _map(&"kisumu")
	var clock: Vector3 = kisumu.zone_center(&"clock_tower")
	check(kisumu.on_pavement(clock), "the clock tower stands on an island")
	for way: int in 8:
		var round_it: Vector3 = clock + Vector3(12.5, 0.0, 0.0).rotated(Vector3.UP, way * TAU / 8.0)
		check(kisumu.surface_at(round_it).id == &"tarmac" and not kisumu.on_pavement(round_it), "road all round it, %d" % way)


## Traffic itself has yet to learn city streets; this is what it will need.
func test_kisumu_lies_on_the_lake() -> void:
	var map: CityMap = await _map(&"kisumu")
	check(map.water_depth(Vector3(-1000, 0, -900)) > 2.0, "deep water in the north-west")
	check(map.water_depth(map.spawn_transform().origin) == 0.0, "the main street is dry")
	var wet: int = 0
	for street: Dictionary in map.streets():
		if not street["bridge"]:
			for point: Array in street["line"]:
				wet += int(maxf(absf(point[0]), absf(point[1])) < 1024.0 and map.water_depth(Vector3(point[0], 0, point[1])) > 0.0)
	check(wet == 0, "%d points of streets are under water" % wet)
	var under: int = 0
	for building: Dictionary in map.buildings():
		under += int(map.water_depth(Vector3(building["shape"][0][0], 0, building["shape"][0][1])) > 0.0)
	check(under < 5, "%d buildings stand in the lake" % under)


func test_streets_join_up() -> void:
	for id: StringName in _cities():
		var map: CityMap = await _map(id)
		var uses: Dictionary = {}
		for street: Dictionary in map.streets():
			for point: Array in street["line"]:
				var key := Vector2i(roundi(float(point[0]) * 100.0), roundi(float(point[1]) * 100.0))
				uses[key] = int(uses.get(key, 0)) + 1
		var inside: float = map.extent().x * 0.5 - 10.0
		var ends: int = 0
		var joined: int = 0
		for street: Dictionary in map.streets():
			for point: Array in [street["line"][0], street["line"][-1]]:
				if street["round"] or street["kind"] == "service" or maxf(absf(point[0]), absf(point[1])) > inside:
					continue
				ends += 1
				joined += int(uses[Vector2i(roundi(float(point[0]) * 100.0), roundi(float(point[1]) * 100.0))] > 1)
		check(ends > 50 and joined > ends * 0.8, "%s: %d of %d street ends meet another street" % [id, joined, ends])


func _car(map: CityMap, at: Transform3D) -> Car:
	var car := Car.new()
	car.setup(CarSpec.of(&"saloon"))
	car.input = CarInput.new()
	car.ground = map
	tree.root.add_child(car)
	at.origin.y += 0.1
	car.place(at)
	await physics_steps(90)
	return car


func test_a_car_drives_down_the_main_street() -> void:
	for id: StringName in _cities():
		var map: CityMap = await _map(id)
		var start: Transform3D = map.spawn_transform()
		var car: Car = await _car(map, start)
		check(car.wheels_on_ground() == 4, "%s: stands on its wheels" % id)
		car.input.throttle = 1.0
		var lowest: float = INF
		var on_road: bool = true
		for n: int in 10:
			await physics_steps(60)
			lowest = minf(lowest, car.global_position.y - map.height_at(car.global_position))
			on_road = on_road and not map.on_pavement(car.global_position)
		var gone: float = car.global_position.distance_to(start.origin)
		check(gone > 30.0 and on_road, "%s: %.0f m down the road" % [id, gone])
		check(lowest > -0.1 and car.global_basis.y.y > 0.97, "%s: over the ground and upright" % id)
		car.free()
		await physics_steps(2)


func test_a_car_climbs_the_kerb() -> void:
	for id: StringName in _cities():
		var map: CityMap = await _map(id)
		var start: Transform3D = map.spawn_transform()
		var car: Car = await _car(map, start.rotated_local(Vector3.UP, 0.5))
		car.input.throttle = 0.8
		var been_up: bool = false
		for n: int in 90:
			await physics_steps(8)
			been_up = been_up or map.on_pavement(car.global_position)
			if been_up and car.wheels_on_ground() == 4:
				break
		check(been_up, "%s: got onto the pavement" % id)
		check(car.global_basis.y.y > 0.9 and car.global_position.y > map.height_at(car.global_position) - 0.15, "%s: upright on it" % id)
		car.free()
		await physics_steps(2)


func test_data_is_small_and_holds_no_names() -> void:
	for id: StringName in _cities():
		var folder: String = CityMap.CITIES.path_join(id).path_join("map_data")
		var total: int = 0
		for file: String in DirAccess.get_files_at(folder):
			total += FileAccess.get_file_as_bytes(folder.path_join(file)).size()
		check(total < BYTES, "%s: %.1f MB" % [id, total / 1e6])
		var words := RegEx.create_from_string("\"([^\"]*)\"")
		var seen: Dictionary = {}
		for found: RegExMatch in words.search_all(FileAccess.get_file_as_string(folder.path_join("city_map.json"))):
			if not (found.get_string(1).length() == 6 and found.get_string(1).is_valid_hex_number()): # a colour of paint
				seen[found.get_string(1)] = true
		check(seen.size() < 70, "%s: %d different words" % [id, seen.size()])
		for word: String in seen:
			check(word == word.to_lower() and not word.contains(" "), "%s: '%s' is a plain word" % [id, word])


func test_mbita_bridge_carries_a_car() -> void:
	var map: CityMap = await _map(&"mbita")
	var middle := Vector3(-68.0, 0.0, -451.6)
	check(map.water_depth(middle) > 2.0, "the lake runs under the bridge: %.1f m" % map.water_depth(middle))
	check_between(map.height_at(middle), 3.6, 4.0, "the road is over the lake, m")
	check(map.surface_at(middle).id == &"tarmac", "it is tarred")
	check(absf(_ray(map, middle.x, middle.z) - map.height_at(middle)) < 0.03, "and solid")
	var car: Car = await _car(map, map.spawn_transform())
	car.input.throttle = 1.0
	var lowest: float = INF
	var crossed: bool = false
	# The left lane, bend by bend.
	var lane: Array[Vector3] = [Vector3(-16.8, 0.0, -383.2), Vector3(-118.5, 0.0, -510.0), Vector3(-224.0, 0.0, -634.0)]
	for n: int in 240:
		await physics_steps(15)
		lowest = minf(lowest, car.global_position.y - map.height_at(car.global_position))
		if lane.size() > 1 and car.global_position.z < lane[0].z + 12.0:
			lane.remove_at(0)
		var ahead: Vector3 = car.to_local(Vector3(lane[0].x, car.global_position.y, lane[0].z))
		car.input.steer = clampf(ahead.x / maxf(-ahead.z, 1.0) * 2.0, -0.4, 0.4)
		if car.global_position.z < -530.0:
			crossed = true
			break
	check(crossed, "reaches the island, now at %s" % car.global_position)
	check(lowest > -0.1 and car.global_basis.y.y > 0.95, "on the road all the way: %.2f" % lowest)
	car.free()
	await physics_steps(2)


func test_mbita_boat_passes_under_the_bridge() -> void:
	var map: CityMap = await _map(&"mbita")
	var boat := Boat.new()
	boat.water = func(at: Vector3) -> float: return 0.0 if map.water_depth(at) > 0.0 else -INF
	tree.root.add_child(boat)
	# Across the middle of the bridge, between two pillars.
	var bridge: Vector3 = Vector3(-101.67, 0.0, -126.84).normalized()
	var way: Vector3 = Vector3(-bridge.z, 0.0, bridge.x)
	var from := Vector3(-68.0, 0.0, -451.6) + bridge * 1.0 - way * 35.0
	check(map.water_depth(from) > 1.0, "starts afloat")
	boat.place(Transform3D(Basis.looking_at(way), from))
	boat.throttle = 1.0
	var through: bool = false
	for n: int in 40:
		await physics_steps(60)
		if (boat.global_position - from).dot(way) > 60.0:
			through = true
			break
	check(through, "comes out on the other side, at %s" % boat.global_position)
	check(boat.global_basis.y.y > 0.95, "upright")
	boat.free()


func test_no_land_stands_through_a_pier() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	check(map._piers.size() == 3, "three piers")
	for ring: PackedVector2Array in map._piers:
		var room := Rect2(ring[0], Vector2.ZERO)
		for corner: Vector2 in ring:
			room = room.expand(corner)
		var most: float = -INF
		for n: int in 6000:
			var at: Vector2 = room.position + Vector2(fmod(n * 0.7548776662, 1.0), fmod(n * 0.5698402910, 1.0)) * room.size
			if Geometry2D.is_point_in_polygon(at, ring):
				most = maxf(most, map._land(at.x, at.y))
		check(most <= CityMap.DECK + 0.02, "land under the concrete, highest %.2f" % most)
	map.free()


## A kerb runs along the edge of the road or along the outer edge of its pavement, not to and fro between them.
func test_kerbs_follow_the_edges() -> void:
	for id: StringName in [&"nairobi", &"kisumu"]:
		var map := CityMap.new(id)
		tree.root.add_child(map)
		var astray: int = 0
		var corners: int = 0
		for piece: MeshInstance3D in map.find_children("Pavement_*", "MeshInstance3D", true, false):
			var arrays: Array = piece.mesh.surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for n: int in points.size():
				if normals[n].y > 0.5:
					continue
				corners += 1
				var off: float = minf(absf(map._field(points[n], CityMap.Field.ROAD)), absf(map._field(points[n], CityMap.Field.WALK)))
				astray += int(off > 0.1)
		check(corners > 10000, "%s: only %d corners of kerbs" % [id, corners])
		check(astray < corners * 0.01, "%s: %d of %d corners of kerbs lie off the edges" % [id, astray, corners])
		map.free()
