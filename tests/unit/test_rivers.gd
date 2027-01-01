extends TestCase
## The rivers that have water all year: it falls all the way, lies between banks, and no road or plant is in it.


func test_the_water_falls_and_has_banks() -> void:
	for id: StringName in [&"karura", &"kericho", &"salgaa", &"garissa"]:
		var map := RegionMap.new(id)
		tree.root.add_child(map)
		var rivers: Rivers = map.get_node("Rivers")
		check(not rivers.runs.is_empty(), "%s has a river" % id)
		var rises: int = 0
		var dry: int = 0
		var loose: int = 0
		var count: int = 0
		for run: Array in rivers.runs:
			for n: int in run.size():
				var place: Array = run[n]
				count += 1
				rises += int(n > 0 and float(place[2]) > float(run[n - 1][2]) + 0.05)
				dry += int(map.height_far(place[0].x, place[0].y) > float(place[2]))
				for side: int in 2:
					var bank: Vector2 = place[0] + place[1] * (float(place[3 + side]) + 2.0) * (side * 2 - 1)
					loose += int(map.height_far(bank.x, bank.y) < float(place[2]) - 0.3)
		check(rises <= count / 100, "%s: the water rises at %d of %d points" % [id, rises, count])
		check(dry < count / 8, "%s: %d of %d points are under a road or dry" % [id, dry, count])
		check(loose < count / 25, "%s: no bank at %d of %d points" % [id, loose, count])
		var wet: int = 0
		for road: Dictionary in map.roads():
			if road["kind"] == "track":
				continue
			for point: Array in road["points"]:
				wet += int(rivers.depth(Vector2(point[0], point[1]), map.height_far(point[0], point[1])) > 0.05)
		check(wet == 0, "%s: %d points of its roads are under water" % [id, wet])
		map.free()


func test_a_road_with_tarmac_has_a_bridge() -> void:
	var map := RegionMap.new(&"athi_river")
	tree.root.add_child(map)
	await tree.physics_frame
	var rivers: Rivers = map.get_node("Rivers")
	check(not rivers.bridges.is_empty(), "there is one")
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	for bridge: Dictionary in rivers.bridges:
		var on := Vector3(bridge["at"][0], 0.0, bridge["at"][2])
		on.y = map.height_far(on.x, on.z)
		check(on.y > float(bridge["water"]), "the road is above the water")
		for side: float in bridge["sides"]:
			var out := Vector3(-float(bridge["way"][1]), 0.0, bridge["way"][0]) * side
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(on + Vector3.UP * 0.6, on + Vector3.UP * 0.6 + out * 12.0, 1))
			check(not hit.is_empty() and on.distance_to(hit["position"]) > float(bridge["half"]) + 1.0, "a wall beside the road at %s" % on)
	map.queue_free()
