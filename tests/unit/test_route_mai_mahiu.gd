extends TestCase
## Verifies RouteFinder on the real Mai Mahiu road network: 2,000 random pairs against an
## independent plain Dijkstra judge, worst-case search timing, optimal stop insertion and 200
## off-route reroutes.

static var _net: RoadNet
static var _finder: RouteFinder
static var _road_lanes: PackedInt32Array
static var _main_component_lanes: PackedInt32Array
static var _main_component_set: Dictionary
static var _component_count: int = 0


func _ensure_net() -> void:
	if _net != null:
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	_net = RoadNet.new()
	_net.build(data["roads"], TrafficRig.flat)
	_finder = RouteFinder.new(_net)
	_road_lanes = PackedInt32Array()
	for lane: RoadNet.Lane in _net.lanes:
		if lane.node < 0:
			_road_lanes.append(lane.id)
	# Find undirected connected components so tests can exercise the largest driven sub-network.
	var adj: Array[Array] = []
	adj.resize(_net.lanes.size())
	for i: int in _net.lanes.size():
		adj[i] = []
	for lane: RoadNet.Lane in _net.lanes:
		for nxt: int in lane.next:
			adj[lane.id].append(nxt)
			adj[nxt].append(lane.id)
		if lane.twin >= 0:
			adj[lane.id].append(lane.twin)
			adj[lane.twin].append(lane.id)
	var seen: Dictionary = {}
	var best_comp: PackedInt32Array = PackedInt32Array()
	_component_count = 0
	for lid: int in _road_lanes:
		if seen.has(lid):
			continue
		_component_count += 1
		var comp := PackedInt32Array()
		var queue: Array[int] = [lid]
		seen[lid] = true
		while not queue.is_empty():
			var u: int = queue.pop_back()
			if _net.lanes[u].node < 0:
				comp.append(u)
			for v: int in adj[u]:
				if not seen.has(v):
					seen[v] = true
					queue.append(v)
		if comp.size() > best_comp.size():
			best_comp = comp
	_main_component_lanes = best_comp
	_main_component_set = {}
	for lid: int in _main_component_lanes:
		_main_component_set[lid] = true


## Independent plain Dijkstra judge on the same lane graph and rule settings.
static func _dijkstra_cost(finder: RouteFinder, start_lane: int, start_s: float,
		goal_lane: int, goal_s: float, mode: Route.Mode) -> float:
	if not finder.is_lane_allowed(start_lane, mode) or not finder.is_lane_allowed(goal_lane, mode):
		return INF
	var net: RoadNet = finder.net
	var best: float = INF
	if start_lane == goal_lane and goal_s >= start_s:
		best = minf(best, finder._seg_cost(start_lane, start_s, goal_s, mode))

	var dist: Dictionary = {}
	var done: Dictionary = {}
	var tail: float = finder._seg_cost(start_lane, start_s, net.lanes[start_lane].length, mode)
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


func test_2000_random_pairs_match_dijkstra_and_finish_under_50ms() -> void:
	_ensure_net()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var modes: Array[Route.Mode] = [Route.Mode.FASTEST, Route.Mode.SCENIC, Route.Mode.TARMAC_ONLY]
	var timings_usec: PackedInt64Array = PackedInt64Array()
	timings_usec.resize(2000)
	var reachable_count: int = 0
	var unreachable_count: int = 0
	var mismatches: int = 0

	for i: int in 2000:
		var m: Route.Mode = modes[i % 3]
		var pool: PackedInt32Array = _main_component_lanes if i < 1800 else _road_lanes
		var sl: int = pool[rng.randi_range(0, pool.size() - 1)]
		var gl: int = pool[rng.randi_range(0, pool.size() - 1)]
		var ss: float = rng.randf_range(0.0, _net.lanes[sl].length)
		var gs: float = rng.randf_range(0.0, _net.lanes[gl].length)

		var t0: int = Time.get_ticks_usec()
		var got: Route = _finder.find_route_lanes(sl, ss, gl, gs, m, false)
		var elapsed: int = Time.get_ticks_usec() - t0
		timings_usec[i] = elapsed

		var judge: float = _dijkstra_cost(_finder, sl, ss, gl, gs, m)
		if is_inf(judge):
			unreachable_count += 1
			if got.valid:
				mismatches += 1
				check(false, "pair %d unexpectedly reachable (mode %d, %d -> %d)" % [i, m, sl, gl])
		else:
			reachable_count += 1
			if not got.valid:
				mismatches += 1
				check(false, "pair %d unexpectedly unreachable (mode %d, %d -> %d)" % [i, m, sl, gl])
			else:
				if absf(got.cost - judge) > 0.002:
					mismatches += 1
					check_near(got.cost, judge, 0.002, "pair %d cost mismatch mode %d (%d -> %d)" % [i, m, sl, gl])
				var prev_d: float = -0.01
				for turn: Route.Turn in got.turns:
					if turn.distance < prev_d:
						check(false, "pair %d turn distance went backwards" % i)
						break
					prev_d = turn.distance
				check(got.turns[0].kind == Route.TurnKind.DEPART and got.turns[-1].kind == Route.TurnKind.ARRIVE,
						"pair %d missing DEPART/ARRIVE" % i)

	var sorted: Array[int] = []
	sorted.resize(2000)
	for i: int in 2000:
		sorted[i] = timings_usec[i]
	sorted.sort()
	var median_ms: float = sorted[1000] / 1000.0
	var p95_ms: float = sorted[1900] / 1000.0
	var p99_ms: float = sorted[1980] / 1000.0
	var max_ms: float = sorted[1999] / 1000.0
	print("MAI_MAHIU_ROUTE_STATS lanes=%d road_lanes=%d components=%d main_comp_lanes=%d reachable=%d unreachable=%d mismatches=%d median=%.3fms p95=%.3fms p99=%.3fms max=%.3fms" % [
		_net.lanes.size(), _road_lanes.size(), _component_count, _main_component_lanes.size(),
		reachable_count, unreachable_count, mismatches, median_ms, p95_ms, p99_ms, max_ms])
	check(reachable_count > 1000, "expected plenty of reachable pairs, got %d" % reachable_count)
	check(unreachable_count > 100, "expected unreachable pairs from tarmac-only/disconnected roads, got %d" % unreachable_count)
	check(mismatches == 0, "expected 0 Dijkstra mismatches, got %d" % mismatches)
	check(max_ms < 50.0, "longest search exceeded 50 ms: %.3f ms" % max_ms)


func test_200_random_off_route_reroutes_succeed() -> void:
	_ensure_net()
	var rng := RandomNumberGenerator.new()
	rng.seed = 98765
	var max_reroute_ms: float = 0.0
	var tested: int = 0
	var attempts: int = 0

	while tested < 200 and attempts < 2000:
		attempts += 1
		var sl: int = _main_component_lanes[rng.randi_range(0, _main_component_lanes.size() - 1)]
		var gl: int = _main_component_lanes[rng.randi_range(0, _main_component_lanes.size() - 1)]
		var ss: float = rng.randf_range(0.0, _net.lanes[sl].length)
		var gs: float = rng.randf_range(0.0, _net.lanes[gl].length)
		var base: Route = _finder.find_route_lanes(sl, ss, gl, gs, Route.Mode.FASTEST, true)
		if not base.valid or base.length < 150.0:
			continue

		var d: float = rng.randf_range(0.1 * base.length, 0.85 * base.length)
		var on_pt: Vector3 = base.point_at(d)
		var h: Vector3 = base.heading_at(d)
		var right := Vector3(-h.z, 0.0, h.x)
		var side_sign: float = 1.0 if rng.randf() > 0.5 else -1.0
		var offset_m: float = rng.randf_range(25.0, 90.0)
		var off_pos: Vector3 = on_pt + right * (side_sign * offset_m)
		var off_heading: Vector3 = (right * side_sign).rotated(Vector3.UP, rng.randf_range(-1.2, 1.2))
		var goal_pos: Vector3 = base.points[-1]

		var prog: Route.Progress = _finder.progress_on(base, off_pos, off_heading, 20.0)
		if prog.off_route_distance <= 20.0:
			# Route bends back near off_pos; pick another spot that is genuinely > 20 m off route.
			continue
		var snap_pt: Dictionary = _finder.snap(off_pos, off_heading, Route.Mode.FASTEST, RouteFinder.REROUTE_SNAP_REACH)
		if snap_pt.is_empty() or not _main_component_set.has(int(snap_pt["lane"])):
			# Shifted across the map into a different disconnected RoadNet component.
			continue
		check(prog.off_route, "sample %d should detect off_route" % tested)

		var t0: int = Time.get_ticks_usec()
		var new_r: Route = _finder.reroute(off_pos, off_heading, goal_pos, Vector3.ZERO, Route.Mode.FASTEST)
		var elapsed_ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		max_reroute_ms = maxf(max_reroute_ms, elapsed_ms)

		check(new_r.valid, "reroute %d failed (%s)" % [tested, new_r.failure_reason])
		if new_r.valid:
			check(new_r.points[-1].distance_to(goal_pos) < 35.0, "reroute %d did not reach goal" % tested)
		tested += 1

	print("MAI_MAHIU_REROUTE_STATS tested=%d max=%.3fms" % [tested, max_reroute_ms])
	check(tested == 200, "expected 200 off-route reroutes, got %d" % tested)
	check(max_reroute_ms < 50.0, "longest reroute exceeded 50 ms: %.3f ms" % max_reroute_ms)


func test_optimal_stop_order_and_places_on_mai_mahiu() -> void:
	_ensure_net()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5511
	# Pick 5 distinct positions inside the main connected component of Mai Mahiu.
	var pts: Array[Vector3] = []
	var tries: int = 0
	while pts.size() < 5 and tries < 200:
		tries += 1
		var lid: int = _main_component_lanes[rng.randi_range(0, _main_component_lanes.size() - 1)]
		var lane: RoadNet.Lane = _net.lanes[lid]
		var p: Vector3 = lane.point(rng.randf_range(0.1 * lane.length, 0.9 * lane.length))
		var too_close: bool = false
		for existing: Vector3 in pts:
			if existing.distance_to(p) < 120.0:
				too_close = true
				break
		if not too_close:
			pts.append(p)
	check(pts.size() == 5, "found 5 spread points on Mai Mahiu")
	if pts.size() < 5:
		return

	var start: Vector3 = pts[0]
	var start_snap: Dictionary = _finder.snap(start, Vector3.ZERO)
	var start_h: Vector3 = _net.lanes[int(start_snap["lane"])].heading(float(start_snap["s"]))
	var goal: Vector3 = pts[4]
	var places: Array = [
		Place.make(&"p0", "Ridge View", Place.Kind.VIEW, pts[1], 10.0),
		Place.make(&"p1", "Roadside Chai", Place.Kind.FOOD, pts[2], 15.0),
		Place.make(&"p2", "Escarpment Fuel", Place.Kind.FUEL, pts[3], 5.0),
	]

	var opt: Route = _finder.find_route_with_stops(start, start_h, places, goal, Vector3.ZERO, Route.Mode.FASTEST, false)
	check(opt.valid, "multi-stop route valid: %s" % opt.failure_reason)
	if not opt.valid:
		return
	check_near(opt.stop_minutes, 30.0, 0.001, "total stop minutes")

	# Brute-force all 6 permutations of 3 stops.
	var perms: Array = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
	var best_perm_cost: float = INF
	for perm: Array in perms:
		var ordered: Array = [places[perm[0]], places[perm[1]], places[perm[2]]]
		var r: Route = _finder.find_route_with_stops(start, start_h, ordered, goal, Vector3.ZERO, Route.Mode.FASTEST, true)
		if r.valid and r.cost < best_perm_cost:
			best_perm_cost = r.cost
	check_near(opt.cost, best_perm_cost, 0.01, "Held-Karp matches brute-force minimum cost")

	var ins: Route = _finder.insert_stop_optimal(start, start_h, [places[0], places[2]], places[1], goal)
	check(ins.valid, "insert_stop_optimal valid")
	check_near(ins.cost, best_perm_cost, 0.01, "insert_stop_optimal matches brute-force minimum cost")
