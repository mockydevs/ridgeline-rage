extends TestCase
## Traffic in the streets of a town: one-way streets, roundabouts, and Kisumu itself.


static func _street(kind: String, points: Array, width: float = 7.0, one: bool = false) -> Dictionary:
	return {"kind": kind, "points": points, "width": width, "one": one}


## Every lane that can be reached from one, by its next lanes.
static func _reached(net: RoadNet, from: int) -> Dictionary:
	var seen: Dictionary = {from: true}
	var waiting: Array[int] = [from]
	while not waiting.is_empty():
		for id: int in net.lanes[waiting.pop_back()].next:
			if not seen.has(id):
				seen[id] = true
				waiting.append(id)
	return seen


func test_streets_meet_where_they_share_a_point() -> void:
	var net := RoadNet.new()
	# A crossroads in the middle of both, and an alley too narrow to drive.
	net.build([_street("secondary", [[-100, 0], [0, 0], [100, 0]], 10.0), _street("residential", [[0, -80], [0, 0], [0, 80]]),
			_street("living_street", [[50, 0], [50, 60]], 3.0)], TrafficRig.flat)
	check(net.pieces.size() == 4, "%d pieces, not 4" % net.pieces.size())
	var middle: int = net.node_degrees.find(4)
	check(middle >= 0 and net.node_positions[middle].length() < 0.1, "a crossing with four arms in the middle")
	var links: Array = net.lanes.filter(func(lane: RoadNet.Lane) -> bool: return lane.node == middle)
	check(links.size() == 12, "%d ways over the crossing, not 12" % links.size())
	for lane: RoadNet.Lane in net.lanes:
		if lane.node < 0:
			check(is_equal_approx(lane.offset, 2.5 if lane.kind == &"high_street" else 1.75), "%s lane %.2f m out" % [lane.kind, lane.offset])
			check(minf(lane.points[0].length(), lane.points[-1].length()) < 9.0, "the junction is no bigger than the streets need")


func test_one_way_streets_are_driven_one_way() -> void:
	var net := RoadNet.new()
	# Two halves of a wide road run off the map side by side; a one-way spur leads nowhere.
	net.build([_street("secondary", [[0, 0], [200, 0]], 6.6, true), _street("secondary", [[200, 14], [0, 14]], 6.6, true),
			_street("residential", [[0, 0], [0, 14]]), _street("residential", [[0, 14], [-90, 14]], 5.0, true)], TrafficRig.flat)
	var open: Array = net.lanes.filter(func(lane: RoadNet.Lane) -> bool: return lane.node < 0 and not lane.closed)
	var shut: Array = net.lanes.filter(func(lane: RoadNet.Lane) -> bool: return lane.node < 0 and lane.closed)
	check(open.size() == 3, "%d open lanes, not 3" % open.size())
	# The spur, and the way to it from which there is no other way on.
	check(shut.size() == 2 and shut.all(func(lane: RoadNet.Lane) -> bool: return lane.points[-1].z > 5.0), "the spur and the way to it are closed")
	for lane: RoadNet.Lane in open:
		if lane.kind == &"high_street":
			check(lane.twin < 0 and lane.offset == 0.0, "one way, in the middle")
			check(signf(lane.heading(50.0).x) == (1.0 if lane.points[0].z < 7.0 else -1.0), "the way of its points")
	check(_reached(net, open[0].id).size() >= 6, "round from one side of the wide road to the other")


func test_nothing_in_kisumu_leads_nowhere() -> void:
	var city := CityMap.new(&"kisumu")
	tree.root.add_child(city)
	var started: int = Time.get_ticks_msec()
	var traffic: Traffic = Traffic._for_city(city, 1.0, 3)
	print("     %d lanes in %d ms" % [traffic.net.lanes.size(), Time.get_ticks_msec() - started])
	var open: int = 0
	var closed: int = 0
	var length: float = 0.0
	var first: int = -1
	for lane: RoadNet.Lane in traffic.net.lanes:
		if lane.closed:
			closed += 1
			continue
		check(not lane.next.is_empty(), "lane %d at %s leads nowhere" % [lane.id, lane.points[-1].round()])
		if lane.node < 0:
			open += 1
			length += lane.length
			if first < 0 and lane.kind == &"high_street":
				first = lane.id
	print("     %d open lanes, %.1f km; %d closed" % [open, length / 1000.0, closed])
	check(open > 150 and length > 15000.0, "a city's worth of lanes")
	check(_reached(traffic.net, first).size() > traffic.net.lanes.size() * 0.75, "most of the city is one network")
	traffic.free()
	city.free()


## The same measures as on the highway: nobody in anybody, nobody stuck, on the ground, on the street.
func test_five_minutes_in_kisumu() -> void:
	var city := CityMap.new(&"kisumu")
	tree.root.add_child(city)
	var traffic: Traffic = Traffic._for_city(city, 1.0, 3)
	traffic.drawing = false
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	var walker := Node3D.new()
	tree.root.add_child(walker)
	walker.global_position = city.spawn_transform().origin + Vector3(20.0, 1.0, 12.0)
	traffic.track(walker)
	var ids: Dictionary = {}
	var kinds: Dictionary = {}
	var alive: int = 0
	var longest: float = 0.0
	var collisions: PackedStringArray = []
	var buried: PackedStringArray = []
	var wet: PackedStringArray = []
	var usec: int = 0
	for step: int in 3000:
		traffic.step(0.1)
		usec += traffic.step_usec
		alive += traffic.vehicles.size()
		for i: int in traffic.vehicles.size():
			var v: TrafficVehicle = traffic.vehicles[i]
			ids[v.id] = true
			kinds[v.kind.id] = int(kinds.get(v.kind.id, 0)) + 1
			if v.stopping <= 0.0:
				longest = maxf(longest, v.standing)
			if step % 3 != 0:
				continue
			for j: int in i:
				if TrafficRig.collide(v, traffic.vehicles[j]) and collisions.size() < 8:
					collisions.append("%.1f s: %s and %s at %s, lanes %d %d" % [step * 0.1, v.kind.id,
							traffic.vehicles[j].kind.id, v.position.round(), v.route[0], traffic.vehicles[j].route[0]])
			if absf(v.position.y - city.height_at(v.position)) > 0.4 and buried.size() < 8:
				buried.append("%s %.2f m off the ground at %s" % [v.kind.id, v.position.y - city.height_at(v.position), v.position.round()])
			if city.water_depth(v.position) > 0.0 and wet.size() < 4:
				wet.append("%s at %s" % [v.kind.id, v.position.round()])
	print("     %.1f vehicles on average, %d in all, longest stand %.0f s, %.0f usec a step, %s" % [alive / 3000.0, ids.size(),
			longest, usec / 3000.0, kinds])
	check(alive / 3000.0 > 12.0 and ids.size() > 30, "too quiet: %.1f alive, %d in all" % [alive / 3000.0, ids.size()])
	check(collisions.is_empty(), "vehicles in one another: %s" % [collisions])
	check(longest < 42.0, "somebody stood %.0f s" % longest)
	check(buried.is_empty(), "off the ground: %s" % [buried])
	check(wet.is_empty(), "in the lake: %s" % [wet])
	walker.free()
	traffic.free()
	city.free()


func test_stages_stand_in_the_town_and_are_found_in_slices() -> void:
	var map := RideMap.new(&"kisumu")
	tree.root.add_child(map.node)
	var traffic: Traffic = Traffic.for_map(map)
	var whole: Array[Dictionary] = BodaStages.places(traffic)
	check(whole.size() == BodaStages.MOST, "%d stages" % whole.size())
	for stage: Dictionary in whole:
		var at: Vector3 = (stage["frame"] as Transform3D).origin
		check(maxf(absf(at.x), absf(at.z)) < (map.node as CityMap).extent().x * 0.5, "on the map: %s" % at)
	var search := BodaStages.Search.new(traffic)
	var slices: int = 0
	var slowest: int = 0
	var done: bool = false
	while not done and slices < 20000:
		var started: int = Time.get_ticks_usec()
		done = search.go(traffic, 1000)
		slowest = maxi(slowest, Time.get_ticks_usec() - started)
		slices += 1
	check(done and slices > 3, "%d slices" % slices)
	check(var_to_str(search.found) == var_to_str(whole), "cutting up the work changes nothing")
	check(slowest < 100000, "no slice holds up the game: %d us" % slowest)
	traffic.free()
	map.node.free()
