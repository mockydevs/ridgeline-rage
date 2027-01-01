extends TestCase
## The bridge over Kilifi Creek: one drives high above the water, and whoever is under it is on the ground there.

const PLACE: StringName = &"kilifi"


func test_over_it_and_under_it() -> void:
	var map: RegionMap = RegionMap.new(PLACE)
	tree.root.add_child(map)
	await tree.physics_frame
	await tree.physics_frame
	var decks: Array = []
	for road: Dictionary in map.roads():
		decks.append_array(road.get("decks", []))
	check(decks.size() == 1, "one long bridge: %d" % decks.size())
	var deck: Array = decks[0]
	var middle: Array = deck[deck.size() / 2]
	var on := Vector3(middle[0], middle[1], middle[2])
	var long: float = Vector2(deck[0][0], deck[0][2]).distance_to(Vector2(deck[-1][0], deck[-1][2]))
	check_between(long, 400.0, 460.0, "m long, as the real one")
	var bed: float = map.bare_ground().call(on)
	check(on.y - bed > 14.0, "high over the bed: %.1f m" % (on.y - bed))
	check_near(map.ground().call(on), on.y, 0.3, "the roads lie on it")
	var above: Vector3 = map.to_global(on + Vector3.UP)
	check_near(map.height_at(above), map.to_global(on).y, 0.3, "who is on it stands on it")
	check_near(map.height_at(map.to_global(Vector3(on.x, bed + 1.0, on.z))), map.to_global(Vector3(0.0, bed, 0.0)).y, 0.3, "who is under it stands below")
	check_near(map.height_at(map.to_global(Vector3(on.x + 40.0, bed + 1.0, on.z))), map.to_global(Vector3(0.0, map.bare_ground().call(on + Vector3(40.0, 0.0, 0.0)), 0.0)).y, 0.01, "beside it there is none")
	# It carries: from end to end, and over the joints with the banks.
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var worst: float = 0.0
	for n: int in deck.size():
		var at: Vector3 = map.to_global(Vector3(deck[n][0], deck[n][1], deck[n][2]))
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 3.0))
		worst = maxf(worst, INF if hit.is_empty() else absf(float(hit["position"].y) - at.y))
	check(worst < 0.15, "solid all the way: off by %.2f m" % worst)
	var net := RoadNet.new()
	net.build(map.roads(), map.ground())
	var over: int = 0
	for lane: RoadNet.Lane in net.lanes:
		for p: Vector3 in lane.points:
			if Vector2(p.x, p.z).distance_to(Vector2(on.x, on.z)) < 60.0:
				over += 1
				check(absf(p.y - on.y) < 1.5, "traffic keeps to the bridge: %.1f" % (p.y - on.y))
	check(over > 4, "and there is some: %d" % over)
	map.free()
