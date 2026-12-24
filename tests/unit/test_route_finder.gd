extends TestCase
## Synthetic-network tests for RouteFinder: modes, one-way/U-turn rules, turns, optimal stops,
## rerouting, height-independent snapping and an independent plain Dijkstra judge.


## Grid with a fast straight highway, a scenic winding side road, an unpaved shortcut and a loop.
static func _network() -> Array:
	var scenic: Array = [[0.0, 0.0], [0.0, -80.0]]
	for i: int in range(1, 20):
		var t: float = float(i) / 20.0
		scenic.append([t * 240.0, -80.0 - sin(t * PI * 3.0) * 35.0])
	scenic.append_array([[240.0, -80.0], [240.0, 0.0]])
	return [
		TrafficRig.road("trunk", [[-160.0, 0.0], [0.0, 0.0], [240.0, 0.0], [400.0, 0.0]]),
		TrafficRig.road("tertiary", scenic),
		TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, 90.0], [240.0, 90.0], [240.0, 0.0]]),
		# Dead-end spur reachable only via unpaved road.
		TrafficRig.road("unclassified", [[120.0, 90.0], [120.0, 180.0]]),
	]


## Independent plain Dijkstra judge on the same lane graph rules (zero heuristic, Dictionary queue).
static func _dijkstra_cost(finder: RouteFinder, start_lane: int, start_s: float,
		goal_lane: int, goal_s: float, mode: Route.Mode) -> float:
	if not finder.is_lane_allowed(start_lane, mode) or not finder.is_lane_allowed(goal_lane, mode):
		return INF
	var net: RoadNet = finder.net
	var best: float = INF
	var s_len: float = net.lanes[start_lane].length
	if start_lane == goal_lane and goal_s >= start_s:
		best = minf(best, finder._seg_cost(start_lane, start_s, goal_s, mode))

	var dist: Dictionary = {} # lane_id -> cost at lane start
	var done: Dictionary = {}
	var tail: float = finder._seg_cost(start_lane, start_s, s_len, mode)
	for v: int in net.lanes[start_lane].next:
		if finder.is_lane_allowed(v, mode):
			dist[v] = minf(float(dist.get(v, INF)), tail)
	if finder._can_junction_u_turn(start_lane, mode):
		var ut: int = net.lanes[start_lane].twin
		dist[ut] = minf(float(dist.get(ut, INF)), tail + finder.junction_u_turn_penalty_s)

	if finder._can_mid_u_turn(start_lane, mode):
		var st: int = net.lanes[start_lane].twin
		var st_s: float = finder._opposite_s(start_lane, start_s)
		if st == goal_lane and goal_s >= st_s:
			best = minf(best, finder.mid_road_u_turn_penalty_s + finder._seg_cost(st, st_s, goal_s, mode))
		if start_lane == goal_lane and goal_s < start_s:
			var g_opp: float = finder._opposite_s(start_lane, goal_s)
			if g_opp >= st_s:
				best = minf(best, 2.0 * finder.mid_road_u_turn_penalty_s + finder._seg_cost(st, st_s, g_opp, mode))
		var st_tail: float = finder.mid_road_u_turn_penalty_s + finder._seg_cost(st, st_s, net.lanes[st].length, mode)
		for v2: int in net.lanes[st].next:
			if finder.is_lane_allowed(v2, mode):
				dist[v2] = minf(float(dist.get(v2, INF)), st_tail)

	while true:
		var u: int = -1
		var u_d: float = INF
		for k: int in dist:
			if not done.has(k) and float(dist[k]) < u_d:
				u_d = float(dist[k])
				u = k
		if u < 0 or u_d >= best:
			break
		done[u] = true
		if u == goal_lane:
			best = minf(best, u_d + finder._seg_cost(u, 0.0, goal_s, mode))
		if finder._can_mid_u_turn(u, mode) and net.lanes[u].twin == goal_lane:
			var stop_s: float = finder._opposite_s(goal_lane, goal_s)
			best = minf(best, u_d + finder._seg_cost(u, 0.0, stop_s, mode) + finder.mid_road_u_turn_penalty_s)
		var out_d: float = u_d + finder._lane_cost(u, mode)
		if net.lanes[u].turnback:
			out_d += finder.turnback_penalty_s
		for nxt: int in net.lanes[u].next:
			if finder.is_lane_allowed(nxt, mode) and out_d < float(dist.get(nxt, INF)):
				dist[nxt] = out_d
		if finder._can_junction_u_turn(u, mode):
			var ut_nxt: int = net.lanes[u].twin
			var ut_d: float = out_d + finder.junction_u_turn_penalty_s
			if ut_d < float(dist.get(ut_nxt, INF)):
				dist[ut_nxt] = ut_d
	return best


func _has_kind(route: Route, kind: StringName) -> bool:
	for seg: Route.Segment in route.segments:
		if not seg.is_connector and seg.kind == kind:
			return true
	return false


func test_modes_fastest_scenic_and_tarmac_only() -> void:
	var net := RoadNet.new()
	net.build(_network(), TrafficRig.flat)
	var finder := RouteFinder.new(net)
	var start := Vector3(-120.0, 0.0, -2.2)
	var start_h := Vector3(1.0, 0.0, 0.0)
	var goal := Vector3(360.0, 0.0, -2.2)

	var fast: Route = finder.find_route(start, start_h, goal, Vector3.ZERO, Route.Mode.FASTEST)
	check(fast.valid, "fastest valid")
	check(_has_kind(fast, &"trunk") and not _has_kind(fast, &"tertiary") and not _has_kind(fast, &"unclassified"),
			"fastest should take straight highway")

	# Boost scenic score on the winding tertiary loop so SCENIC picks it even though it is longer.
	for lane: RoadNet.Lane in net.lanes:
		if lane.kind == &"tertiary" and lane.node < 0:
			finder.scenic_overrides[lane.id] = 1.0
	finder.scenic_bonus = 0.78
	finder.rebuild_costs()
	var scenic: Route = finder.find_route(start, start_h, goal, Vector3.ZERO, Route.Mode.SCENIC)
	check(scenic.valid, "scenic valid")
	check(_has_kind(scenic, &"tertiary"), "scenic mode should prefer winding scenic road")
	check(scenic.length > fast.length, "scenic route should be longer than straight trunk")

	# Unpaved spur is reachable in FASTEST, unreachable in TARMAC_ONLY.
	var spur := Vector3(120.0, 0.0, 150.0)
	var to_spur_fast: Route = finder.find_route(start, start_h, spur, Vector3.ZERO, Route.Mode.FASTEST)
	var to_spur_tarmac: Route = finder.find_route(start, start_h, spur, Vector3.ZERO, Route.Mode.TARMAC_ONLY)
	check(to_spur_fast.valid and _has_kind(to_spur_fast, &"unclassified"), "fastest reaches unpaved spur")
	check(not to_spur_tarmac.valid, "tarmac-only must reject unpaved-only destination")

	# TARMAC_ONLY never touches unclassified lanes even if trunk is blocked between 0 and 240.
	var middle_trunk_east: int = -1
	for lane: RoadNet.Lane in net.lanes:
		if lane.kind == &"trunk" and lane.node < 0 and lane.heading(lane.length * 0.5).x > 0.8:
			var mid: Vector3 = lane.point(lane.length * 0.5)
			if mid.x > 40.0 and mid.x < 200.0:
				middle_trunk_east = lane.id
	check(middle_trunk_east >= 0, "found middle trunk lane")
	finder.set_lane_blocked(middle_trunk_east, true)
	var detour_tarmac: Route = finder.find_route(start, start_h, goal, Vector3(1.0, 0.0, 0.0), Route.Mode.TARMAC_ONLY)
	check(detour_tarmac.valid, "tarmac detour should go via tertiary loop")
	check(not _has_kind(detour_tarmac, &"unclassified"), "tarmac-only must avoid unclassified lanes")
	check(_has_kind(detour_tarmac, &"tertiary"), "tarmac detour should use tertiary loop")


func test_oneway_and_u_turn_rules() -> void:
	var net := RoadNet.new()
	net.build(_network(), TrafficRig.flat)
	var finder := RouteFinder.new(net)

	# Block westbound on the middle trunk segment (making it one-way eastbound).
	var blocked_id: int = finder.set_oneway_at(Vector3(120.0, 0.0, 0.0), Vector3(1.0, 0.0, 0.0), 20.0)
	check(blocked_id >= 0, "one-way marked")
	var oneway_route: Route = finder.find_route(Vector3(360.0, 0.0, 2.2), Vector3(-1.0, 0.0, 0.0),
			Vector3(-120.0, 0.0, 2.2), Vector3(-1.0, 0.0, 0.0), Route.Mode.TARMAC_ONLY)
	check(oneway_route.valid, "westbound route must detour around one-way trunk")
	check(_has_kind(oneway_route, &"tertiary"), "detour must take tertiary loop")
	var twin_blocked: int = net.lanes[blocked_id].twin
	for seg: Route.Segment in oneway_route.segments:
		check(seg.lane_id != twin_blocked, "route must never enter blocked wrong-way lane")

	# On trunk, mid-road U-turn is forbidden by default: heading east to a point behind must use loop or turnback.
	finder.set_oneway_lane(blocked_id, false)
	var trunk_back: Route = finder.find_route(Vector3(120.0, 0.0, -2.2), Vector3(1.0, 0.0, 0.0),
			Vector3(60.0, 0.0, 2.2), Vector3(-1.0, 0.0, 0.0), Route.Mode.FASTEST)
	check(trunk_back.valid, "trunk turn-around route valid")
	for seg: Route.Segment in trunk_back.segments:
		check(not seg.is_mid_u_turn, "trunk must not make mid-road U-turn by default")
	check(trunk_back.length > 200.0, "trunk must continue forward to turn around")

	# On unclassified spur, mid-road U-turn IS allowed by default.
	var spur_back: Route = finder.find_route(Vector3(121.4, 0.0, 140.0), Vector3(0.0, 0.0, 1.0),
			Vector3(118.6, 0.0, 120.0), Vector3(0.0, 0.0, -1.0), Route.Mode.FASTEST)
	check(spur_back.valid, "spur U-turn route valid")
	var saw_mid_ut: bool = spur_back.segments.any(func(s: Route.Segment) -> bool: return s.is_mid_u_turn)
	check(saw_mid_ut, "unclassified road should use allowed mid-road U-turn")
	check(spur_back.turns.any(func(t: Route.Turn) -> bool: return t.kind == Route.TurnKind.U_TURN),
			"turn list must include U_TURN")

	# Double mid-road U-turn when goal_heading demands arriving behind start facing same way.
	# Disable dead-end turnbacks momentarily so the test checks double mid-road U-turn directly
	# instead of taking the cheaper nearby free turnback bulb at the end of the spur.
	finder.allow_dead_end_turnbacks = false
	var spur_double: Route = finder.find_route(Vector3(121.4, 0.0, 150.0), Vector3(0.0, 0.0, 1.0),
			Vector3(121.4, 0.0, 125.0), Vector3(0.0, 0.0, 1.0), Route.Mode.FASTEST)
	finder.allow_dead_end_turnbacks = true
	check(spur_double.valid, "double mid-road U-turn valid")
	var ut_count: int = 0
	for s: Route.Segment in spur_double.segments:
		if s.is_mid_u_turn:
			ut_count += 1
	check(ut_count == 2, "expected 2 mid-road U-turns, got %d" % ut_count)

	# Turning off mid-road U-turns and dead-end turnbacks prevents reversing on the spur.
	finder.allow_mid_road_u_turn[&"unclassified"] = false
	finder.allow_dead_end_turnbacks = false
	var no_ut: Route = finder.find_route(Vector3(121.4, 0.0, 140.0), Vector3(0.0, 0.0, 1.0),
			Vector3(118.6, 0.0, 120.0), Vector3(0.0, 0.0, -1.0), Route.Mode.FASTEST)
	check(not no_ut.valid, "with mid-road U-turns and dead-end turnbacks off, spur end is a trap")

	# Enabling junction U-turns builds a valid polyline through the junction U-turn.
	finder.allow_junction_u_turns = true
	var j_start_snap: Dictionary = finder.snap(Vector3(60.0, 0.0, 90.0), Vector3(1.0, 0.0, 0.0))
	var j_goal_snap: Dictionary = finder.snap(Vector3(60.0, 0.0, 90.0), Vector3(-1.0, 0.0, 0.0))
	var j_route: Route = finder.find_route_lanes(int(j_start_snap["lane"]), float(j_start_snap["s"]),
			int(j_goal_snap["lane"]), float(j_goal_snap["s"]), Route.Mode.FASTEST)
	check(j_route.valid, "junction U-turn route valid")
	var judge_c: float = _dijkstra_cost(finder, int(j_start_snap["lane"]), float(j_start_snap["s"]),
			int(j_goal_snap["lane"]), float(j_goal_snap["s"]), Route.Mode.FASTEST)
	check_near(j_route.cost, judge_c, 0.001, "junction U-turn matches Dijkstra")
	check(j_route.points.size() > 5 and j_route.length > 50.0, "junction U-turn polyline must be complete")


func test_turn_signs_and_height_independent_snapping() -> void:
	var net := RoadNet.new()
	net.build(_network(), TrafficRig.flat)
	var finder := RouteFinder.new(net)

	# Heading east at (-120, 0), turning north onto tertiary = LEFT (negative angle).
	var left_r: Route = finder.find_route(Vector3(-120.0, 500.0, -2.2), Vector3(1.0, 0.0, 0.0),
			Vector3(-1.4, -200.0, -60.0), Vector3(0.0, 0.0, -1.0))
	check(left_r.valid, "height-independent snap and left turn valid")
	var saw_left: bool = false
	for t: Route.Turn in left_r.turns:
		if t.kind in [Route.TurnKind.LEFT, Route.TurnKind.SLIGHT_LEFT, Route.TurnKind.SHARP_LEFT]:
			saw_left = true
			check(t.angle_rad < 0.0, "left turn angle must be negative")
	check(saw_left, "expected a left turn instruction")

	# Heading east at (-120, 0), turning south onto unclassified = RIGHT (positive angle).
	var right_r: Route = finder.find_route(Vector3(-120.0, 0.0, -2.2), Vector3(1.0, 0.0, 0.0),
			Vector3(1.4, 0.0, 60.0), Vector3(0.0, 0.0, 1.0))
	check(right_r.valid, "right turn valid")
	var saw_right: bool = false
	for t: Route.Turn in right_r.turns:
		if t.kind in [Route.TurnKind.RIGHT, Route.TurnKind.SLIGHT_RIGHT, Route.TurnKind.SHARP_RIGHT]:
			saw_right = true
			check(t.angle_rad > 0.0, "right turn angle must be positive")
	check(saw_right, "expected a right turn instruction")


func test_stop_ordering_chooses_minimum_cost_order() -> void:
	var net := RoadNet.new()
	net.build(_network(), TrafficRig.flat)
	var finder := RouteFinder.new(net)
	var start := Vector3(-120.0, 0.0, -2.2)
	var start_h := Vector3(1.0, 0.0, 0.0)
	var goal := Vector3(360.0, 0.0, -2.2)
	# Deliberately scrambled stop order: far east, far west, middle.
	var stops: Array = [
		Vector3(220.0, 0.0, -2.2),
		Vector3(-40.0, 0.0, -2.2),
		Vector3(100.0, 0.0, -2.2),
	]
	var opt: Route = finder.find_route_with_stops(start, start_h, stops, goal, Vector3.ZERO, Route.Mode.FASTEST, false)
	var fixed: Route = finder.find_route_with_stops(start, start_h, stops, goal, Vector3.ZERO, Route.Mode.FASTEST, true)
	check(opt.valid and fixed.valid, "stop routes valid")
	check(Array(opt.stop_order) == [1, 2, 0], "expected order [1, 2, 0], got %s" % [opt.stop_order])
	check(opt.cost + 1.0 < fixed.cost, "optimal order should beat scrambled fixed order")

	# Inserting a middle stop keeps optimal order.
	var inserted: Route = finder.insert_stop_optimal(start, start_h, [stops[0], stops[1]], stops[2], goal)
	check(inserted.valid and Array(inserted.stop_order) == [1, 2, 0], "insert_stop_optimal order mismatch")
	check_near(inserted.cost, opt.cost, 0.01, "insert_stop_optimal cost matches full solve")


func test_reroute_and_dijkstra_on_synthetic_graph() -> void:
	var net := RoadNet.new()
	net.build(_network(), TrafficRig.flat)
	var finder := RouteFinder.new(net)
	finder.allow_junction_u_turns = true
	finder.rebuild_costs()

	var route: Route = finder.find_route(Vector3(-120.0, 0.0, -2.2), Vector3(1.0, 0.0, 0.0), Vector3(360.0, 0.0, -2.2))
	check(finder.reroute_if_needed(route, route.point_at(30.0), route.heading_at(30.0), Vector3(360.0, 0.0, -2.2)) == route,
			"on-route vehicle keeps existing route")
	var rerouted: Route = finder.reroute_if_needed(route, Vector3(0.0, 0.0, -60.0), Vector3(0.0, 0.0, -1.0),
			Vector3(360.0, 0.0, -2.2))
	check(rerouted != route and rerouted.valid, "off-route vehicle gets a new valid route")

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var road_lanes: PackedInt32Array = PackedInt32Array()
	for lane: RoadNet.Lane in net.lanes:
		if lane.node < 0:
			road_lanes.append(lane.id)
	var modes: Array[Route.Mode] = [Route.Mode.FASTEST, Route.Mode.SCENIC, Route.Mode.TARMAC_ONLY]
	for i: int in 150:
		var m: Route.Mode = modes[i % 3]
		var sl: int = road_lanes[rng.randi_range(0, road_lanes.size() - 1)]
		var gl: int = road_lanes[rng.randi_range(0, road_lanes.size() - 1)]
		var ss: float = rng.randf_range(0.0, net.lanes[sl].length)
		var gs: float = rng.randf_range(0.0, net.lanes[gl].length)
		var got: Route = finder.find_route_lanes(sl, ss, gl, gs, m, false)
		var judge: float = _dijkstra_cost(finder, sl, ss, gl, gs, m)
		if is_inf(judge):
			check(not got.valid, "pair %d should be unreachable" % i)
		else:
			check(got.valid, "pair %d should be reachable" % i)
			if got.valid:
				check_near(got.cost, judge, 0.001, "pair %d cost mismatch mode %d" % [i, m])
