extends TestCase
## The railway of the Mombasa road: where it runs, and the trains on it.


func _places() -> Array[StringName]:
	var found: Array[StringName] = []
	for id: String in DirAccess.get_directories_at(RegionMap.PLACES):
		if _info(id).has("rail") and not _info(id)["rail"][0].get("old", false):
			found.append(StringName(id))
	return found


func _info(id: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(RegionMap.PLACES.path_join(id).path_join("map_data/map.json")))


## The metre gauge line of Eldoret lies on the ground, flush with every road that crosses it, and nothing runs on it.
func test_the_old_line_crosses_roads_on_the_level() -> void:
	for id: StringName in [&"eldoret", &"nakuru"]:
		await _old_line(id)


func _old_line(id: StringName) -> void:
	var map := RegionMap.new(id)
	tree.root.add_child(map)
	check(map.rail().size() > 10, "the line and the tracks of its yard")
	var squares: Dictionary = {}
	for road: Dictionary in map.roads():
		for p: Array in road["points"]:
			squares[Vector2i(floori(p[0] / 4.0), floori(p[1] / 4.0))] = true
	var long: float = 0.0
	var crossings: int = 0
	for about: Dictionary in map.rail():
		var points: Array = about["points"]
		for n: int in points.size():
			var at := Vector3(points[n][0], points[n][1], points[n][2])
			var over: float = at.y - map.height_at(at)
			check_between(over, -0.25, 1.6, "%s: rails over the ground at %.0f, %.0f" % [id, at.x, at.z])
			if squares.has(Vector2i(floori(at.x / 4.0), floori(at.z / 4.0))):
				crossings += 1
				check_between(over, -0.25, 0.3, "%s: flush with the road at %.0f, %.0f" % [id, at.x, at.z])
			if n > 0:
				long += at.distance_to(Vector3(points[n - 1][0], points[n - 1][1], points[n - 1][2]))
	print("     %s: %.1f km of track, %d crossings" % [id, long / 1000.0, crossings])
	check(long > 8000.0 and crossings >= 2, "%s: it is there, and is crossed" % id)
	for made: Node in map.get_children():
		if made is Railway:
			check(made.trains == null, "no trains")
	map.free()
	await tree.process_frame


func test_a_lorry_fits_under_every_bridge_and_no_road_runs_into_a_bank() -> void:
	check(_places().size() >= 2, "places with a railway")
	for id: StringName in _places():
		var map := RegionMap.new(id)
		tree.root.add_child(map)
		var about: Dictionary = map.rail()[0]
		var points: Array = about["points"]
		var bridged: PackedByteArray = []
		bridged.resize(points.size())
		for bridge: Array in about["bridges"]:
			for n: int in range(int(bridge[0]), int(bridge[1]) + 1):
				bridged[n] = 1
		var squares: Dictionary = {}
		for n: int in points.size():
			(squares.get_or_add(Vector2i(floori(points[n][0] / 16.0), floori(points[n][2] / 16.0)), []) as Array).append(n)
		var crossed: int = 0
		var ways: Array = map.roads().map(func(road: Dictionary) -> Array: return road["points"])
		ways.append(Array(map.trail_points()).map(func(at: Vector3) -> Array: return [at.x, at.z]))
		for way: Array in ways:
			for p: Array in way:
				for x: int in range(-1, 2):
					for z: int in range(-1, 2):
						for n: int in squares.get(Vector2i(floori(p[0] / 16.0) + x, floori(p[1] / 16.0) + z), []):
							if Vector2(points[n][0] - p[0], points[n][2] - p[1]).length() > 4.5:
								continue
							crossed += 1
							var free: float = points[n][1] - ParkViaduct.UNDER - map.height_at(Vector3(p[0], 0.0, p[1]))
							check(bridged[n] == 1 and free > 4.6, "%s: at %.0f, %.0f: bridge %d, %.1f m free" % [id, p[0], p[1], bridged[n], free])
		check(crossed > 0, "%s: the railway crosses a road" % id)
		for n: int in range(1, points.size()):
			var flat: float = Vector2(points[n][0] - points[n - 1][0], points[n][2] - points[n - 1][2]).length()
			check(absf(points[n][1] - points[n - 1][1]) < 0.07 * flat, "%s: steep at %d" % [id, n])
			var at := Vector3(points[n][0], 0.0, points[n][2])
			if bridged[n] == 0 and absf(at.x) < map.extent().x * 0.5 - 10.0 and absf(at.z) < map.extent().y * 0.5 - 10.0:
				check_near(points[n][1] - map.height_at(at), 0.55, 0.25, "%s: the bed under the rails at %d" % [id, n])
		map.queue_free()
		await tree.process_frame


func _line() -> PackedVector3Array:
	var line: PackedVector3Array = []
	for n: int in 900:
		line.append(Vector3(sin(n * 0.004) * 500.0, 20.0, n * 8.0))
	return line


func test_a_train_comes_goes_by_and_is_taken_away() -> void:
	var trains := Trains.new()
	tree.root.add_child(trains)
	trains.set_process(false)
	trains.setup(_line())
	var here := Vector3(250.0, 20.0, 3600.0)
	var watcher: Array[Vector3] = [here]
	trains.eye = func() -> Vector3: return watcher[0]
	var seen: Dictionary = {}
	var ways: Dictionary = {}
	var solid: bool = false
	var before: StringName = &""
	for n: int in 12000:
		trains.step(0.1)
		if trains.kind != &"" and before == &"":
			check(trains.cars[0].position.distance_to(here) > 400.0, "it comes on %.0f m off" % trains.cars[0].position.distance_to(here))
		if trains.kind != &"" and trains.cars[0].position.distance_to(here) < 260.0:
			seen[trains.kind] = true
			ways[trains.way] = true
		solid = solid or not trains._bodies.is_empty()
		before = trains.kind
	check(seen.has(&"passengers") and seen.has(&"goods"), "both kinds came by: %s" % [seen])
	check(ways.size() == 2, "from both sides")
	trains.start(&"goods", 1, 4000.0)
	for n: int in range(1, trains.cars.size()):
		var gap: float = trains.cars[n].position.distance_to(trains.cars[n - 1].position) - (trains._long[n] + trains._long[n - 1]) * 0.5
		check_between(gap, 0.2, 1.0, "between car %d and the one before" % n)
		check(trains.cars[n].basis.z.dot(trains.cars[n - 1].basis.z) > 0.98, "they stand in line")
	watcher[0] = trains.cars[3].position + Vector3(8.0, 0.0, 0.0)
	trains.step(0.3)
	check(not trains._bodies.is_empty(), "it is solid close by")
	trains.queue_free()
