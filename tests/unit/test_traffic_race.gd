extends TestCase
## In a race the trail belongs to the racers, but for the places where it crosses a road.


func test_a_road_along_the_line_is_cut_and_a_crossing_road_is_not() -> void:
	var along: Dictionary = TrafficRig.road("unclassified", [[0.0, 0.0], [600.0, 0.0]])
	var across: Dictionary = TrafficRig.road("trunk", [[800.0, -200.0], [800.0, 200.0]])
	var line := PackedVector3Array([Vector3(200, 0, 2), Vector3(300, 0, 2), Vector3(300, 0, 50),
			Vector3(900, 0, 50)])
	var roads: Array = RoadNet.clear_of([along, across], line)
	check(roads.size() == 3, "%d roads" % roads.size())
	for road: Dictionary in roads:
		for point: Array in road["points"]:
			check(road["kind"] == "trunk" or point[0] < 185.0 or point[0] > 315.0, "still on the trail at %s" % [point])
	check(roads.any(func(r: Dictionary) -> bool: return r["kind"] == "trunk" and r["points"] == across["points"]),
			"the crossing road was touched")


func test_on_the_real_map_no_lane_follows_the_trail_and_racers_are_warned() -> void:
	var ride := RideMap.new(MapCatalog.MAI_MAHIU)
	tree.root.add_child(ride.node)
	var traffic: Traffic = Traffic.for_map(ride, 0.5, 3, true)
	tree.root.add_child(traffic)
	var lines: Array[Curve3D] = [ride.trail()]
	lines.append_array(ride.shortcuts())
	var longest: float = 0.0
	for line: Curve3D in lines:
		var run: float = 0.0
		var s: float = 0.0
		while s < line.get_baked_length() - 4.0:
			var at: Vector3 = line.sample_baked(s)
			var way: Vector3 = (line.sample_baked(s + 4.0) - at).normalized()
			var on: bool = traffic.net.near(at, 4.0).any(func(f: Dictionary) -> bool:
				var lane: RoadNet.Lane = traffic.net.lanes[f["lane"]]
				return absf(lane.heading(f["s"]).dot(way)) > 0.9)
			run = run + 4.0 if on else 0.0
			longest = maxf(longest, run)
			s += 4.0
	check(longest <= 24.0, "a lane follows the trail for %.0f m" % longest)
	var crossings: Array[RoadNet.Crossing] = []
	for lane: RoadNet.Lane in traffic.net.lanes:
		crossings.append_array(lane.crossings)
	check(crossings.size() >= 2, "no crossings left")
	# A racer riding up the trail to the first crossing is told of it, and not half a kilometre off.
	var trail: Curve3D = ride.trail()
	var where: float = trail.get_closest_offset(crossings[0].at)
	var bike := Node3D.new()
	tree.root.add_child(bike)
	for case_at: Array in [[80.0, true], [450.0, false]]:
		var at: Vector3 = trail.sample_baked(where - case_at[0])
		bike.global_position = at
		bike.look_at(trail.sample_baked(where - case_at[0] + 6.0), Vector3.UP)
		if where > case_at[0]:
			var nearest: float = INF
			for crossing: RoadNet.Crossing in crossings:
				nearest = minf(nearest, at.distance_to(crossing.at))
			if case_at[1] or nearest > Traffic.WARN:
				check(traffic.crossing_ahead(bike) == case_at[1], "%.0f m before: warned %s" % [case_at[0], not case_at[1]])
	bike.free()
	traffic.free()
	ride.node.free()
