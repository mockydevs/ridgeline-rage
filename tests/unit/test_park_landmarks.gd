extends TestCase
## The things by which the park is known: the city's skyline, the railway bridge and the gate.


static func _flat(_x: float, _z: float) -> float:
	return 600.0


## Ground with a rise and a dip, as under the real line.
static func _rolling(x: float, z: float) -> float:
	return 600.0 + 14.0 * sin(x * 0.004) + 9.0 * sin(z * 0.011)


func test_skyline_stands_where_the_city_is() -> void:
	var skyline := ParkSkyline.new()
	skyline.build(_flat)
	check(skyline.boxes.size() >= 100, "only %d towers" % skyline.boxes.size())
	var north: int = 0
	for box: Dictionary in skyline.boxes:
		var away: float = Vector2(box["x"], box["z"]).length()
		check_between(away, 4000.0, 14000.0, "metres from the park's middle")
		check_between(box["height"], 25.0, 320.0, "height of a tower")
		north += int(float(box["z"]) < -4000.0)
	check(north == skyline.boxes.size(), "the city lies north of the park")
	for child: Node in skyline.get_children():
		var shown := child as MultiMeshInstance3D
		check(shown.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadows from the horizon")
	for foot: Vector3 in skyline.feet:
		check_near(foot.y, 597.0, 0.01, "a tower starts 3 m under the ground")
	check(skyline.feet.size() == skyline.boxes.size(), "a tower is missing")
	skyline.free()


func test_line_crosses_the_map_and_runs_on() -> void:
	var rail: Array = ParkSkyline.data()["rail"]
	var on_map: float = 0.0
	var beyond: Array[float] = [0.0, 0.0]
	var seen: bool = false
	for n: int in range(1, rail.size()):
		var a := Vector2(rail[n - 1][0], rail[n - 1][1])
		var b := Vector2(rail[n][0], rail[n][1])
		for part: int in 200:
			var at: Vector2 = a.lerp(b, (part + 0.5) / 200.0)
			var step: float = a.distance_to(b) / 200.0
			if absf(at.x) <= 2048.0 and absf(at.y) <= 2048.0:
				on_map += step
				seen = true
			else:
				beyond[int(seen)] += step
	check(on_map > 500.0, "%.0f m of line on the map" % on_map)
	check_between(beyond[0], 2900.0, 3100.0, "metres before the map")
	check(beyond[1] > 2900.0, "%.0f m beyond the map" % beyond[1])


func test_bridge_pillars_reach_the_ground_and_spare_the_roads() -> void:
	var line: PackedVector3Array = ParkViaduct.profile(ParkSkyline.data()["rail"], _rolling)
	# Two roads under the line, placed where pillars would stand without them.
	var roads: Array = []
	for n: int in [40, 41, 120]:
		var at: Vector3 = line[n]
		roads.append({"points": [[at.x - 60.0, at.z - 60.0], [at.x + 60.0, at.z + 60.0]]})
	for n: int in range(1, line.size()):
		check(line[n].y - _rolling(line[n].x, line[n].z) >= 11.9, "deck too low")
		var flat: float = Vector2(line[n].x - line[n - 1].x, line[n].z - line[n - 1].z).length()
		check(absf(line[n].y - line[n - 1].y) <= 0.02 * flat + 0.01, "deck too steep")
	var bridge := ParkViaduct.new()
	bridge.build(line, _rolling, roads)
	var shapes: Array[Node] = bridge.get_node("Solid").get_children()
	check(shapes.size() > 150, "only %d pillars" % shapes.size())
	for node: Node in shapes:
		var shape := node as CollisionShape3D
		var lowest: float = INF
		var highest: float = -INF
		for point: Vector3 in (shape.shape as ConvexPolygonShape3D).points:
			var there: Vector3 = shape.transform * point
			lowest = minf(lowest, there.y - _rolling(there.x, there.z))
			highest = maxf(highest, there.y - _rolling(there.x, there.z))
			# Every corner of the pillar, not only its middle, is off the road.
			check(_from_roads(there, roads) >= 6.0, "a pillar %.1f m from a road" % _from_roads(there, roads))
			if point.y == 0.0:
				check(there.y < _rolling(there.x, there.z), "a corner of a pillar hangs in the air")
		check(highest > 5.0, "a pillar that holds nothing up")
	bridge.free()


static func _from_roads(at: Vector3, roads: Array) -> float:
	var nearest: float = INF
	for road: Dictionary in roads:
		var a := Vector2(road["points"][0][0], road["points"][0][1])
		var b := Vector2(road["points"][1][0], road["points"][1][1])
		nearest = minf(nearest, Vector2(at.x, at.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(at.x, at.z), a, b)))
	return nearest


func test_gate_lets_vehicles_through_and_stops_them_beside_the_road() -> void:
	var gate := ParkGate.new()
	var heading := Vector3(0.6, 0.0, -0.8)
	var at := Vector3(100.0, 600.0, -50.0)
	gate.build(at, heading, 3.0)
	tree.root.add_child(gate)
	await physics_steps(2)
	var along := Basis.looking_at(heading)
	# A car and a tall safari van, in either lane and driven right through.
	for size: Vector3 in [Vector3(2.0, 1.9, 5.0), Vector3(2.0, 3.4, 5.0)]:
		for lane: float in [-1.9, 0.0, 1.9]:
			for step: int in range(-12, 13):
				var middle: Vector3 = at + along * Vector3(lane, size.y * 0.5 + 0.1, step)
				check(not _hits(gate, size, Transform3D(along, middle)), "a %.1f m high car is stopped %d m along, lane %.1f" % [size.y, step, lane])
	# A load as high as the beams allow still passes; one metre higher does not.
	check(not _hits(gate, Vector3(5.9, 4.4, 3.0), Transform3D(along, at + along * Vector3(0.0, 2.3, 0.0))), "clear height under 4.5 m")
	check(_hits(gate, Vector3(5.9, 5.4, 6.0), Transform3D(along, at + along * Vector3(0.0, 2.8, 0.0))), "no beams over the road")
	for x: float in [-200.0, -20.0, 20.0, 200.0]:
		check(_hits(gate, Vector3(1.0, 1.0, 1.0), Transform3D(along, at + along * Vector3(x, 0.8, ParkGate.PILLARS_AT))), "open at %.0f m beside the road" % x)
		check(not _hits(gate, Vector3(1.0, 1.0, 1.0), Transform3D(along, at + along * Vector3(x, 0.8, ParkGate.PILLARS_AT + 2.0))), "something unseen at %.0f m" % x)
	gate.free()


func _hits(gate: ParkGate, size: Vector3, where: Transform3D) -> bool:
	var box := BoxShape3D.new()
	box.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = where
	return not gate.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## The quick way of asking whether a road is near must agree with measuring to every road.
func test_sorted_lines_answer_as_the_plain_measure() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var lines: Array = []
	for n: int in 12:
		var points: Array = [[random.randf_range(-400.0, 400.0), random.randf_range(-400.0, 400.0)]]
		for k: int in 9:
			points.append([points[k][0] + random.randf_range(-70.0, 70.0), points[k][1] + random.randf_range(-70.0, 70.0)])
		lines.append({"points": points} if n % 2 == 0 else points)
	var sorted: Dictionary = ParkMesh.sort_lines(lines, 8.0)
	var close: int = 0
	for n: int in 3000:
		var at := Vector2(random.randf_range(-450.0, 450.0), random.randf_range(-450.0, 450.0))
		var near: bool = ParkMesh.to_lines(at, lines) < 8.0
		close += int(near)
		if ParkMesh.is_near(at, sorted, 8.0) != near:
			check(false, "at %s the two ways differ" % at)
			return
	check_between(close, 100.0, 2900.0, "places near a road among 3000")
