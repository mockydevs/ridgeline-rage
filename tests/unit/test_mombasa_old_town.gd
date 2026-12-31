extends TestCase
## Mombasa's old fort and the Old Town beside it: one can walk in at the gate and nowhere else, and every house is drawn once.

static var _map: CityMap


func _city() -> CityMap:
	if not is_instance_valid(_map):
		_map = CityMap.new(&"mombasa_city")
		tree.root.add_child(_map)
		share(_map)
		_map.show_blocks()
		await physics_steps(2)
	return _map


func _blocked(map: CityMap, from: Vector2, to: Vector2, up: float) -> bool:
	var a := Vector3(from.x, map.ground_at(from) + up, from.y)
	var b := Vector3(to.x, a.y, to.y)
	return not map.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b)).is_empty()


func test_the_fort_is_entered_at_its_gate() -> void:
	var map: CityMap = await _city()
	var plan: Dictionary = map._place["fort"]
	var ring: PackedVector2Array = SeaFort._ring(plan["ring"])
	var gate := Vector2(plan["gate"][0], plan["gate"][1])
	var least: float = INF
	var gated: int = 0
	for i: int in ring.size():
		var far: float = gate.distance_to(Geometry2D.get_closest_point_to_segment(gate, ring[i], ring[(i + 1) % ring.size()]))
		if far < least:
			least = far
			gated = i
	var shut: int = 0
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var out: Vector2 = (b - a).normalized().orthogonal()
		if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out, ring):
			out = -out
		if i == gated:
			var at: Vector2 = Geometry2D.get_closest_point_to_segment(gate, a, b)
			for aside: float in [-1.0, 0.0, 1.0]:
				var way: Vector2 = (b - a).normalized() * aside
				var from := Vector3(at.x + way.x + out.x * 4.0, 0.0, at.y + way.y + out.y * 4.0)
				var to := Vector3(at.x + way.x - out.x * 9.0, 0.0, at.y + way.y - out.y * 9.0)
				from.y = map.ground_at(Vector2(from.x, from.z)) + 1.0
				to.y = map.ground_at(Vector2(to.x, to.z)) + 1.0
				var hit: Dictionary = map.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
				check(hit.is_empty(), "the gate stands open, %.0f m from its middle: from %s to %s, %s" % [aside, from, to, hit.get("position")])
			check(absf(map.ground_at(at + out * 3.0) - map.ground_at(at - out * 6.0)) < 1.0, "no step in the gate")
		elif _blocked(map, (a + b) * 0.5 + out * 5.0, (a + b) * 0.5 - out * 3.0, 1.5):
			shut += 1
	check(shut == ring.size() - 1, "all other walls are shut: %d of %d" % [shut, ring.size() - 1])


func test_nothing_else_stands_in_the_fort() -> void:
	var map: CityMap = await _city()
	for building: Dictionary in map.buildings():
		for corner: Array in building["shape"]:
			if map.in_fort(Vector2(corner[0], corner[1]), 0.0):
				check(false, "a house stands in the fort at %s" % [corner])
				return
	for street: Dictionary in map.streets():
		for at: Array in street["line"]:
			check(not map.in_fort(Vector2(at[0], at[1]), float(street["width"]) * 0.5), "a street runs into the fort at %s" % [at])


func test_the_old_town_is_full_and_drawn_once() -> void:
	var map: CityMap = await _city()
	var many: int = 0
	var modelled: Dictionary = map.landmark_buildings()
	for index: int in map.buildings().size():
		if map.is_old(index) and not modelled.has(index):
			many += 1
	check(many > 700, "houses in the Old Town: %d" % many)
	check(map.find_child("OldTown", true, false).get_child_count() > 20, "they are drawn in parts")
	var mosque := map.find_child("ConeMinaret", true, false) as MeshInstance3D
	check(mosque != null and absf(mosque.mesh.get_aabb().end.y - 15.9) < 0.5, "the white mosque has its minaret")


func test_the_old_streets_are_free() -> void:
	var map: CityMap = await _city()
	var stopped: Array[String] = []
	for street: Dictionary in map.streets():
		var line: Array = street["line"]
		for i: int in range(1, line.size()):
			var a := Vector2(line[i - 1][0], line[i - 1][1])
			var b := Vector2(line[i][0], line[i][1])
			if a.distance_to(Vector2(850, -120)) > 330.0 or a.distance_to(b) < 2.0:
				continue
			var steps: int = ceili(a.distance_to(b) / 8.0)
			for n: int in steps:
				if _blocked(map, a.lerp(b, float(n) / steps), a.lerp(b, float(n + 1) / steps), 1.6):
					stopped.append(str(a.lerp(b, float(n) / steps)))
	check(stopped.is_empty(), "nothing stands in the streets: %s" % [stopped.slice(0, 5)])
