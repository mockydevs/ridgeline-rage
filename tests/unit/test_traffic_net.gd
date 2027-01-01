extends TestCase
## The road network and how traffic keeps to it.

## A highway with a side road off it to the north, hairpin and all, and a gravel road to the south.
static func _roads() -> Array:
	# The side road climbs to a hairpin of 14 m and comes back east.
	var side: Array = [[0.0, 0.0], [0.0, -140.0]]
	for i: int in range(1, 24):
		var a: float = PI * i / 24.0
		side.append([14.0 - cos(a) * 14.0, -140.0 - sin(a) * 14.0])
	side.append_array([[28.0, -140.0], [28.0, -60.0], [120.0, -40.0], [260.0, -40.0]])
	return [TrafficRig.road("trunk", [[-300.0, 0.0], [120.0, 0.0], [240.0, 30.0], [320.0, 30.0]]),
			TrafficRig.road("tertiary", side),
			TrafficRig.road("unclassified", [[-120.0, 0.0], [-120.0, 80.0], [-60.0, 180.0], [-60.0, 260.0]]),
			TrafficRig.road("residential", [[0.0, 100.0], [100.0, 100.0]])]


## Signed distance right of the nearest road of a kind, looking the way of travel.
static func _from_centre(roads: Array, at: Vector3, forward: Vector3) -> Array:
	var best: Array = [INF, 0.0, &""]
	var here := Vector2(at.x, at.z)
	for road: Dictionary in roads:
		var points: Array = road["points"]
		for i: int in points.size() - 1:
			var a := Vector2(points[i][0], points[i][1])
			var b := Vector2(points[i + 1][0], points[i + 1][1])
			var on: Vector2 = Geometry2D.get_closest_point_to_segment(here, a, b)
			var d: float = on.distance_to(here)
			if d < best[0]:
				var along: Vector2 = (b - a).normalized()
				if along.dot(Vector2(forward.x, forward.z)) < 0.0:
					along = -along
				# Travelling north (0, -1), right is east (1, 0).
				best = [d, (here - on).dot(Vector2(-along.y, along.x)), StringName(road["kind"])]
	return best


func test_lanes_only_for_roads_that_are_driven_and_junctions_join_them() -> void:
	var net := RoadNet.new()
	net.build(_roads(), TrafficRig.flat)
	var kinds: Dictionary = {}
	for lane: RoadNet.Lane in net.lanes:
		kinds[lane.kind] = true
		check(not lane.next.is_empty(), "lane %d leads nowhere" % lane.id)
	check(kinds.size() == 3 and not kinds.has(&"residential"), "kinds with lanes: %s" % [kinds.keys()])
	# From the highway heading east one can turn north into the side road, or carry on.
	var from: Dictionary = {}
	for found: Dictionary in net.near(Vector3(-60.0, 0.0, -2.2), 1.0):
		if net.lanes[found["lane"]].heading(found["s"]).x > 0.9:
			from = found
	check(not from.is_empty(), "no eastbound lane north of the highway's middle, which is its left")
	if from.is_empty():
		return
	var ends: Array[Vector3] = []
	for link: int in net.lanes[from["lane"]].next:
		ends.append(net.lanes[net.lanes[link].next[0]].point(20.0))
	check(ends.any(func(p: Vector3) -> bool: return p.z < -15.0), "no turn north: %s" % [ends])
	check(ends.any(func(p: Vector3) -> bool: return p.x > 15.0), "no way straight on: %s" % [ends])
	for link: int in net.lanes[from["lane"]].next:
		var line: PackedVector3Array = net.lanes[link].points
		check(line[0].distance_to(net.lanes[from["lane"]].points[-1]) < 0.05, "connector does not start at the lane's end")
		check(line[-1].distance_to(net.lanes[net.lanes[link].next[0]].points[0]) < 0.05, "nor end at the next's start")


func test_keeps_left_and_in_its_lane_on_every_kind_of_road() -> void:
	var roads: Array = _roads()
	var rig := TrafficRig.new(self, roads.duplicate(true))
	var net: RoadNet = rig.traffic.net
	for lane: RoadNet.Lane in net.lanes:
		if lane.node >= 0:
			continue
		var s: float = 15.0
		while s < lane.length - 15.0:
			var kind: StringName = [&"saloon", &"lorry", &"matatu"][rig.traffic.vehicles.size() % 3]
			var v: TrafficVehicle = rig.traffic.spawn(kind, lane.id, s, 6.0)
			v.stop_at = -1.0
			s += 90.0
	var seen: Dictionary = {}
	var worst: Dictionary = {}
	var wrong_side: int = 0
	var junctions: PackedVector2Array = [Vector2(0, 0), Vector2(-120, 0)]
	var ends: PackedVector2Array = [Vector2(-300, 0), Vector2(320, 30), Vector2(260, -40), Vector2(-60, 260)]
	for step: int in 1200:
		rig.traffic.step(0.1)
		for v: TrafficVehicle in rig.traffic.vehicles:
			var lane: RoadNet.Lane = net.lanes[v.route[0]]
			var here := Vector2(v.position.x, v.position.z)
			if lane.node >= 0 or v.lateral != 0.0 or v.s < 6.0 or lane.length - v.s < 6.0 \
					or Array(junctions + ends).any(func(j: Vector2) -> bool: return j.distance_to(here) < 22.0):
				continue
			var found: Array = _from_centre(roads, v.position, v.forward())
			var offset: float = 2.2 if found[2] == &"trunk" else 1.4
			seen[found[2]] = true
			if found[1] > -0.5:
				wrong_side += 1
			# A lane may sit up to 0.7 further out in a tight bend.
			var out: float = -found[1] - offset
			var past: float = maxf(-out - 0.4, out - 1.1)
			worst[found[2]] = maxf(worst.get(found[2], -1.0), past)
	check(seen.size() == 3, "kinds of road driven: %s" % [seen.keys()])
	check(wrong_side == 0, "%d sightings right of the centre line" % wrong_side)
	for kind: StringName in worst:
		check(worst[kind] <= 0.0, "%s: %.2f m outside the lane" % [kind, worst[kind]])
	rig.close()


func test_marks_where_a_trail_crosses() -> void:
	var net := RoadNet.new()
	net.build([TrafficRig.road("tertiary", [[-100.0, 0.0], [100.0, 0.0]])], TrafficRig.flat)
	net.add_crossings(PackedVector3Array([Vector3(5, 0, -40), Vector3(10, 0, 40)]))
	var count: int = 0
	for lane: RoadNet.Lane in net.lanes:
		for crossing: RoadNet.Crossing in lane.crossings:
			count += 1
			check_near(crossing.at.x, 7.5, 0.5, "where it crosses")
			check_near(lane.point(crossing.s).x, 7.5, 0.5, "distance along the lane")
	check(count == 2, "both lanes are crossed, got %d" % count)


## A lorry had the first turn, a car on another road the second, and then a boda came past the lorry at
## the line: the lorry waited for the boda, the boda for the car and the car for the lorry, for ever.
func test_nobody_waits_in_a_circle_at_a_junction() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[-200.0, 0.0], [0.0, 0.0]]),
			TrafficRig.road("trunk", [[0.0, 0.0], [200.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [0.0, 200.0]])])
	var net: RoadNet = rig.traffic.net
	var ways: Array = [] # [approach, connector] of two that cut across each other
	for from: RoadNet.Lane in net.lanes:
		for way: int in from.next:
			if from.node >= 0 or net.lanes[way].node < 0 or ways.size() == 2:
				continue
			if ways.is_empty() and not net.lanes[way].conflicts.is_empty():
				ways.append([from.id, way])
			elif not ways.is_empty() and from.id != ways[0][0] and net.lanes[way].conflicts.has(ways[0][1]):
				ways.append([from.id, way])
	check(ways.size() == 2, "two ways across each other")
	var all: Array[TrafficVehicle] = []
	for row: Array in [[&"box_truck", 0, 8.0], [&"saloon_new", 1, 6.0], [&"boda", 0, 4.0]]:
		var way: Array = ways[row[1]]
		var v: TrafficVehicle = rig.traffic.spawn(row[0], way[0], net.lanes[way[0]].length - row[2], 0.0)
		v.route = PackedInt32Array([way[0], way[1], net.lanes[way[1]].next[0]])
		v.holds.clear()
		all.append(v)
	rig.traffic._holds.clear()
	rig.traffic._queues.clear()
	for lane: RoadNet.Lane in net.lanes:
		if lane.node >= 0:
			rig.traffic._holds[lane.node] = []
	rig.traffic._queues[net.lanes[ways[0][1]].node] = [[all[0], ways[0][1], ways[0][1], 1], [all[1], ways[1][1], ways[1][1], 2]]
	check(not rig.traffic._request(all[0], 1), "the lorry stays behind the boda")
	check(rig.traffic._request(all[1], 1), "the car's turn has come")
	check(not rig.traffic._request(all[2], 1), "the boda lets the car go first")
	rig.close()


func test_nobody_turns_off_into_a_short_dead_end() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[-600.0, 0.0], [600.0, 0.0]]),
			TrafficRig.road("unclassified", [[-200.0, 0.0], [-200.0, 70.0]]),
			TrafficRig.road("unclassified", [[200.0, 0.0], [200.0, 500.0]])])
	var net: RoadNet = rig.traffic.net
	var turned: int = 0
	var far: int = 0
	for n: int in 60:
		var there: Dictionary = rig.lane_at(-500.0, -2.2, Vector3.RIGHT)
		if there.is_empty():
			there = rig.lane_at(-500.0, 2.2, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(&"saloon", there["lane"], there["s"], 10.0)
		while net.lanes[v.route[-1]].next.size() > 0 and v.route.size() < 6:
			v.s += 200.0
			rig.traffic._extend(v)
		for id: int in v.route:
			if net.lanes[id].node < 0 and net.lanes[id].kind == &"unclassified":
				turned += int(net.lanes[id].length < 100.0)
				far += int(net.lanes[id].length > 300.0)
		rig.traffic.remove(v) if rig.traffic.has_method("remove") else rig.traffic.vehicles.erase(v)
	check(turned == 0, "%d of 60 turned into a lane that goes nowhere" % turned)
	check(far > 10, "only %d of 60 took the long side road" % far)
	rig.close()


func test_a_dead_end_is_known_from_the_turning_before_it() -> void:
	# A side road that forks into two short ends, and one that forks into a short end and a long road.
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[-600.0, 0.0], [600.0, 0.0]]),
			TrafficRig.road("tertiary", [[-200.0, 0.0], [-200.0, 60.0]]),
			TrafficRig.road("tertiary", [[-200.0, 60.0], [-250.0, 110.0]]), TrafficRig.road("tertiary", [[-200.0, 60.0], [-150.0, 110.0]]),
			TrafficRig.road("tertiary", [[200.0, 0.0], [200.0, 60.0]]),
			TrafficRig.road("tertiary", [[200.0, 60.0], [150.0, 110.0]]), TrafficRig.road("tertiary", [[200.0, 60.0], [250.0, 600.0]])])
	var net: RoadNet = rig.traffic.net
	var seen: int = 0
	for link: RoadNet.Lane in net.lanes:
		if link.node < 0 or link.turnback or absf(link.points[0].z) > 20.0 or net.lanes[link.next[0]].kind == &"trunk":
			continue
		seen += 1
		check(net.leads_nowhere(link.id) == (link.points[0].x < 0.0), "the turning at %s" % link.points[0].round())
	check(seen == 4, "%d turnings off the highway, not 4" % seen)
	rig.close()


## The small roundabout of Nyahururu: some of its links end a few metres from where the circle is cut for another one.
func test_every_road_joins_a_small_roundabout() -> void:
	var roads: Array = []
	for road: Array in [["trunk", true, [[-11.9, 2.8], [-11.9, -0.3], [-11.1, -3.2], [-9.6, -5.8], [-7.5, -7.9], [-4.9, -9.5], [-1.9, -10.1], [1.1, -9.9], [4.0, -9.0], [6.5, -7.4], [8.6, -5.1], [9.8, -2.3], [10.2, 0.6], [9.9, 3.6], [8.8, 6.4], [6.9, 8.8], [4.5, 10.6], [1.7, 11.7], [-1.3, 12.0], [-4.3, 11.5], [-7.0, 10.1], [-9.2, 8.1], [-10.9, 5.6], [-11.9, 2.8]]],
			["trunk", true, [[6.4, 9.4], [5.9, 12.2], [5.3, 15.0], [4.8, 17.7], [4.2, 20.5], [3.7, 23.2], [3.1, 26.0]]],
			["tertiary", false, [[24.0, -2.3], [21.5, -0.9], [19.1, 0.5], [16.6, 1.8], [14.1, 3.2], [11.7, 4.6], [9.2, 6.0]]],
			["trunk", true, [[-5.6, -25.4], [-3.9, -22.9], [-2.2, -20.4], [-0.5, -17.8], [1.2, -15.3], [2.9, -12.7], [4.6, -10.2], [6.3, -7.7]]],
			["trunk", true, [[-8.2, 9.3], [-11.1, 9.0], [-14, 8.6], [-16.9, 8.2], [-19.8, 7.9], [-22.6, 7.5], [-25.5, 7.2], [-28.4, 6.8]]],
			["trunk", true, [[3.1, 26.0], [1.8, 23.6], [0.5, 21.2], [-0.8, 18.7], [-2.1, 16.3], [-3.4, 13.8], [-4.7, 11.4]]],
			["tertiary", false, [[8.5, -5.3], [11.6, -4.7], [14.7, -4.1], [17.8, -3.5], [20.9, -2.9], [24.0, -2.3]]],
			["trunk", true, [[-8.3, -7.4], [-7.8, -10.4], [-7.4, -13.4], [-7.0, -16.4], [-6.5, -19.4], [-6.1, -22.4], [-5.6, -25.4]]],
			["trunk", true, [[-28.4, 6.8], [-25.8, 5.2], [-23.3, 3.5], [-20.8, 1.9], [-18.2, 0.3], [-15.7, -1.4], [-13.1, -3], [-10.6, -4.6]]]]:
		roads.append(TrafficRig.road(road[0], road[2]))
		if road[1]:
			roads[-1]["one"] = true
	# The streets that the links come from: each goes on away from the circle.
	for from: Vector2 in [Vector2(3.1, 26.0), Vector2(24.0, -2.3), Vector2(-5.6, -25.4), Vector2(-28.4, 6.8)]:
		var far: Vector2 = from + from.normalized() * 200.0
		roads.append(TrafficRig.road("trunk", [[from.x, from.y], [far.x, far.y]]))
	var net := RoadNet.new()
	net.build(roads, func(_at: Vector3) -> float: return 0.0)
	var left: PackedVector3Array = []
	for lane: RoadNet.Lane in net.lanes:
		if lane.next.is_empty():
			left.append(lane.points[-1].round())
	check(net.lanes.size() > 20 and left.is_empty(), "of %d lanes some end at the roundabout: %s" % [net.lanes.size(), left])
