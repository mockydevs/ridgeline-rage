extends TestCase
## The bridge over the Nithi: a wall on both sides that stops a car, and a clear road between them.


func test_the_walls_of_nithi_bridge() -> void:
	var map := RegionMap.new(&"meru_nithi")
	tree.root.add_child(map)
	map.finish_collision()
	await physics_steps(2)
	var made: RoadParapets = map.get_node_or_null("Parapets")
	check(made != null and made.walls > 20, "walls stand")
	var bridge: Dictionary = map.bridges()[0]
	var line := RoadParapets._road_at(map, Vector2(bridge["at"][0], bridge["at"][1]))
	var curve := Curve2D.new()
	for point: Vector2 in line:
		curve.add_point(point)
	var middle: float = curve.get_closest_offset(Vector2(bridge["at"][0], bridge["at"][1]))
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	for s: float in [-25.0, -10.0, 0.0, 10.0, 25.0]:
		var on: Vector2 = curve.sample_baked(middle + s)
		var ahead: Vector2 = (curve.sample_baked(middle + s + 1.0) - curve.sample_baked(middle + s - 1.0)).normalized()
		var from := Vector3(on.x, map.height_far(on.x, on.y) + 0.7, on.y)
		for side: float in [-1.0, 1.0]:
			var out := Vector3(ahead.y, 0.0, -ahead.x) * side
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + out * 9.0, 1))
			check(not hit.is_empty() and made.is_ancestor_of(hit["collider"]), "a wall at %.0f m, side %.0f" % [s, side])
			if not hit.is_empty():
				check(from.distance_to(hit["position"]) > 4.6, "%.1f m of clear road at %.0f m" % [from.distance_to(hit["position"]), s])
	map.queue_free()
