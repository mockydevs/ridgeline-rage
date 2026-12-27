class_name RouteFinder
extends RefCounted
## Route planner built on top of RoadNet: A* shortest/scenic/tarmac-only paths between any points
## and headings on the road network, with optional stops, one-way and U-turn rules, turn lists,
## progress tracking and rerouting. Does not modify RoadNet.

const DEFAULT_SNAP_REACH: float = 40.0 ## m: default radius when snapping a point to a road
const REROUTE_SNAP_REACH: float = 250.0 ## m: wider snap radius when leaving a road
const MIN_HEADING_DOT: float = 0.25 ## alignment threshold when snapping with a heading
const CELL_SIZE: float = 24.0 ## m: 2D spatial index cell size for height-independent snapping
const MAX_EXACT_STOPS: int = 6 ## Held-Karp DP exact ordering limit; above uses cheapest insertion
const HEURISTIC_SAFETY_GAP_M: float = 6.0 ## covers lane-to-twin offset on junction U-turns

## Default cruise speeds per road kind, m/s (aligned with VehicleKinds.PACE on a typical car).
var kind_speed_mps: Dictionary = {
	&"trunk": 22.0,
	&"tertiary": 15.0,
	&"unclassified": 7.5, ## earth, past houses and goats: the highway is worth a long way round
	&"high_street": 11.5,
	&"street": 8.0,
	&"residential": 8.0,
	&"service": 7.0,
	&"track": 6.5,
	&"trail": 5.0,
	&"alley": 4.8,
}
var default_speed_mps: float = 12.0
var min_speed_mps: float = 2.5
var lateral_accel_mps2: float = 3.2 ## m/s^2 used to slow routes through tight bends
var climb_penalty: float = 2.5 ## extra time factor per unit grade above 3% uphill
var descent_penalty: float = 1.5 ## caution factor per unit grade above 4% downhill

## Which road kinds count as tarmac for Route.Mode.TARMAC_ONLY.
var tarmac_kinds: Dictionary = {
	&"trunk": true,
	&"tertiary": true,
	&"unclassified": false,
	&"high_street": true,
	&"street": true,
	&"alley": false,
}

## Scenic mode reduces effective cost by up to scenic_bonus on high-scenic stretches (0..0.8).
var scenic_bonus: float = 0.55

## Off-road mode: how much longer a second on tarmac counts, so that dirt is worth a long way round.
var off_road_tarmac: float = 6.0

## U-turn and one-way rules.
var allow_dead_end_turnbacks: bool = true ## RoadNet turnback bulbs at dead ends
var allow_junction_u_turns: bool = false ## U-turn from a road lane end onto its twin at degree >= 2
var allow_junction_u_turn_kinds: Dictionary = {
	&"trunk": false,
	&"tertiary": true,
	&"unclassified": true,
	&"high_street": false,
	&"street": true,
	&"alley": true,
	&"residential": true,
	&"service": true,
	&"track": true,
	&"trail": true,
}
var allow_mid_road_u_turn: Dictionary = {
	&"trunk": false,
	&"tertiary": false,
	&"unclassified": true,
	&"high_street": false,
	&"street": true,
	&"alley": true,
	&"residential": true,
	&"service": true,
	&"track": true,
	&"trail": true,
}
var mid_road_u_turn_penalty_s: float = 12.0 ## s added for turning around mid-road
var junction_u_turn_penalty_s: float = 8.0 ## s added for a U-turn at a junction
var turnback_penalty_s: float = 0.0 ## extra s on a RoadNet dead-end turnback bulb

## Per-lane rule overrides.
var blocked_lanes: Dictionary = {} ## lane_id -> true (wrong-way one-way or closed road)
var oneway_lanes: Dictionary = {} ## lane_id -> true (explicitly marked one-way allowed direction)
var scenic_overrides: Dictionary = {} ## lane_id -> float in [0, 1]
var road_names: Dictionary = {} ## lane_id -> String (optional label for turn text)

var net: RoadNet = null

var _lane_count: int = 0
var _cum_dist: Array[PackedFloat64Array] = []
var _cum_time: Array[PackedFloat64Array] = []
var _cum_cost_fastest: Array[PackedFloat64Array] = []
var _cum_cost_scenic: Array[PackedFloat64Array] = []
var _cum_cost_off_road: Array[PackedFloat64Array] = []
var _lane_dist: PackedFloat64Array = PackedFloat64Array()
var _lane_time: PackedFloat64Array = PackedFloat64Array()
var _lane_cost_fastest: PackedFloat64Array = PackedFloat64Array()
var _lane_cost_scenic: PackedFloat64Array = PackedFloat64Array()
var _lane_cost_off_road: PackedFloat64Array = PackedFloat64Array()
var _lane_tarmac: PackedByteArray = PackedByteArray()
var _lane_scenic: PackedFloat32Array = PackedFloat32Array()
var _lane_end_x: PackedFloat64Array = PackedFloat64Array()
var _lane_end_z: PackedFloat64Array = PackedFloat64Array()
var _lane_is_turnback: PackedByteArray = PackedByteArray()
var _lane_is_road: PackedByteArray = PackedByteArray()
var _lane_twin: PackedInt32Array = PackedInt32Array()
var _min_cost_per_m_fastest: float = 0.0
var _min_cost_per_m_scenic: float = 0.0
var _min_elev: float = 0.0
var _max_elev: float = 1.0
var _cells: Dictionary = {} ## Vector2i -> PackedInt32Array of lane_id << 16 | point_index

## Reusable scratch arrays for zero-allocation A* searches.
var _search_stamp: int = 0
var _stamp: PackedInt32Array = PackedInt32Array()
var _closed: PackedInt32Array = PackedInt32Array()
var _g: PackedFloat64Array = PackedFloat64Array()
var _parent: PackedInt32Array = PackedInt32Array()
var _parent_kind: PackedByteArray = PackedByteArray() ## 0=normal, 1=junction U-turn
var _heap_ids: PackedInt32Array = PackedInt32Array()
var _heap_f: PackedFloat64Array = PackedFloat64Array()
var _heap_size: int = 0


class _Snap extends RefCounted:
	var lane_id: int = -1
	var s: float = 0.0
	var point: Vector3 = Vector3.ZERO
	var distance: float = INF
	var heading_dot: float = 1.0


class _LegResult extends RefCounted:
	var valid: bool = false
	var cost: float = INF
	var start_snap: _Snap = null
	var goal_snap: _Snap = null
	var steps: Array[Dictionary] = [] ## {lane_id, s0, s1, is_mid_u_turn, is_junction_u_turn, cost, time_s, dist}
	var failure_reason: String = ""


func _init(p_net: RoadNet = null) -> void:
	if p_net != null:
		setup(p_net)


func setup(p_net: RoadNet) -> void:
	net = p_net
	blocked_lanes.clear()
	oneway_lanes.clear()
	scenic_overrides.clear()
	road_names.clear()
	rebuild_costs()


## Recomputes edge times, scenic scores, heuristic bounds and spatial index after changing rules
## or speeds.
func rebuild_costs() -> void:
	if net == null:
		_lane_count = 0
		return
	_lane_count = net.lanes.size()
	_cum_dist.clear()
	_cum_time.clear()
	_cum_cost_fastest.clear()
	_cum_cost_scenic.clear()
	_cum_cost_off_road.clear()
	_lane_dist.resize(_lane_count)
	_lane_time.resize(_lane_count)
	_lane_cost_fastest.resize(_lane_count)
	_lane_cost_scenic.resize(_lane_count)
	_lane_cost_off_road.resize(_lane_count)
	_lane_tarmac.resize(_lane_count)
	_lane_scenic.resize(_lane_count)
	_lane_end_x.resize(_lane_count)
	_lane_end_z.resize(_lane_count)
	_lane_is_turnback.resize(_lane_count)
	_lane_is_road.resize(_lane_count)
	_lane_twin.resize(_lane_count)
	_cells.clear()

	_min_elev = INF
	_max_elev = -INF
	for lane: RoadNet.Lane in net.lanes:
		for p: Vector3 in lane.points:
			_min_elev = minf(_min_elev, p.y)
			_max_elev = maxf(_max_elev, p.y)
	if _min_elev > _max_elev:
		_min_elev = 0.0
		_max_elev = 1.0

	var max_eff_speed_fastest: float = 0.1
	var max_eff_speed_scenic: float = 0.1
	var elev_span: float = maxf(_max_elev - _min_elev, 1.0)
	var bonus_clamped: float = clampf(scenic_bonus, 0.0, 0.8)

	for i: int in _lane_count:
		var lane: RoadNet.Lane = net.lanes[i]
		var pts: PackedVector3Array = lane.points
		var n: int = pts.size()
		var c_dist := PackedFloat64Array()
		var c_time := PackedFloat64Array()
		var c_fast := PackedFloat64Array()
		var c_scen := PackedFloat64Array()
		c_dist.resize(n)
		c_time.resize(n)
		c_fast.resize(n)
		c_scen.resize(n)

		var d_acc: float = 0.0
		var t_acc: float = 0.0
		var s_acc: float = 0.0
		var scen_sum: float = 0.0
		var base_speed: float = float(kind_speed_mps.get(lane.kind, default_speed_mps))
		var has_override: bool = scenic_overrides.has(i)
		var override_val: float = clampf(float(scenic_overrides.get(i, 0.0)), 0.0, 1.0)
		var kind_bonus: float = 0.10
		if lane.kind == &"tertiary":
			kind_bonus = 0.45
		elif lane.kind == &"unclassified" or lane.kind == &"street":
			kind_bonus = 0.65

		for k: int in range(n - 1):
			var p0: Vector3 = pts[k]
			var p1: Vector3 = pts[k + 1]
			var seg_len: float = p0.distance_to(p1)
			var r: float = maxf(minf(lane.radius[k], lane.radius[k + 1]), 1.0)
			var grade_val: float = 0.5 * (lane.grade[k] + lane.grade[k + 1])
			var curve_limit: float = sqrt(maxf(lateral_accel_mps2, 0.1) * r)
			var slope_factor: float = 1.0
			if grade_val > 0.03:
				slope_factor = 1.0 / (1.0 + (grade_val - 0.03) * climb_penalty)
			elif grade_val < -0.04:
				slope_factor = 1.0 - minf((-grade_val - 0.04) * descent_penalty, 0.35)
			var speed: float = maxf(minf(base_speed, curve_limit) * slope_factor, min_speed_mps)
			var dt: float = seg_len / speed

			var scen: float = override_val
			if not has_override:
				var curv: float = clampf((120.0 - minf(r, 120.0)) / 100.0, 0.0, 1.0)
				var steep: float = clampf(absf(grade_val) / 0.10, 0.0, 1.0)
				var elev: float = clampf((0.5 * (p0.y + p1.y) - _min_elev) / elev_span, 0.0, 1.0) * 0.25
				scen = clampf(kind_bonus + 0.30 * curv + 0.25 * steep + elev, 0.0, 1.0)

			var ds_cost: float = dt * (1.0 - bonus_clamped * scen)
			d_acc += seg_len
			t_acc += dt
			s_acc += ds_cost
			scen_sum += scen * seg_len

			c_dist[k + 1] = d_acc
			c_time[k + 1] = t_acc
			c_fast[k + 1] = t_acc
			c_scen[k + 1] = s_acc

			if seg_len > 0.0001:
				if dt > 0.0:
					max_eff_speed_fastest = maxf(max_eff_speed_fastest, seg_len / dt)
				if ds_cost > 0.0:
					max_eff_speed_scenic = maxf(max_eff_speed_scenic, seg_len / ds_cost)

		_cum_dist.append(c_dist)
		_cum_time.append(c_time)
		_cum_cost_fastest.append(c_fast)
		_cum_cost_scenic.append(c_scen)
		var weight: float = off_road_tarmac if bool(tarmac_kinds.get(lane.kind, false)) else 1.0
		var c_off: PackedFloat64Array = c_time.duplicate()
		for k: int in n:
			c_off[k] *= weight
		_cum_cost_off_road.append(c_off)
		_lane_dist[i] = d_acc
		_lane_time[i] = t_acc
		_lane_cost_fastest[i] = t_acc
		_lane_cost_scenic[i] = s_acc
		_lane_cost_off_road[i] = t_acc * weight
		_lane_tarmac[i] = 1 if bool(tarmac_kinds.get(lane.kind, false)) else 0
		_lane_scenic[i] = (scen_sum / d_acc) if d_acc > 0.001 else (override_val if has_override else kind_bonus)
		_lane_is_turnback[i] = 1 if lane.turnback else 0
		_lane_is_road[i] = 1 if lane.node < 0 else 0
		_lane_twin[i] = lane.twin
		if n > 0:
			_lane_end_x[i] = pts[n - 1].x
			_lane_end_z[i] = pts[n - 1].z
			for k: int in n:
				var p: Vector3 = pts[k]
				var cell := Vector2i(floori(p.x / CELL_SIZE), floori(p.z / CELL_SIZE))
				var list: PackedInt32Array = _cells.get(cell, PackedInt32Array())
				list.append((i << 16) | k)
				_cells[cell] = list

	# Small multiplier ensures the XZ Euclidean heuristic never overestimates due to float rounding.
	_min_cost_per_m_fastest = 1.0 / (max_eff_speed_fastest * 1.0001)
	_min_cost_per_m_scenic = 1.0 / (max_eff_speed_scenic * 1.0001)

	_stamp.resize(_lane_count)
	_stamp.fill(0)
	_closed.resize(_lane_count)
	_closed.fill(0)
	_g.resize(_lane_count)
	_parent.resize(_lane_count)
	_parent_kind.resize(_lane_count)
	_search_stamp = 0


## Marks a lane as one-way in its own travel direction by blocking its twin.
func set_oneway_lane(allowed_lane_id: int, enabled: bool = true) -> void:
	if net == null or allowed_lane_id < 0 or allowed_lane_id >= net.lanes.size():
		return
	var lane: RoadNet.Lane = net.lanes[allowed_lane_id]
	if enabled:
		oneway_lanes[allowed_lane_id] = true
		blocked_lanes.erase(allowed_lane_id)
		if lane.twin >= 0:
			blocked_lanes[lane.twin] = true
			oneway_lanes.erase(lane.twin)
	else:
		oneway_lanes.erase(allowed_lane_id)
		if lane.twin >= 0:
			blocked_lanes.erase(lane.twin)


## Marks the road nearest to `at` as one-way in `direction` (blocking the opposite lane).
## Returns the allowed lane id, or -1 if no road lane was found within `reach`.
func set_oneway_at(at: Vector3, direction: Vector3, reach: float = 20.0) -> int:
	var snap: _Snap = _snap_single(at, direction, Route.Mode.FASTEST, reach, false)
	if snap == null:
		return -1
	set_oneway_lane(snap.lane_id, true)
	return snap.lane_id


func set_lane_blocked(lane_id: int, blocked: bool = true) -> void:
	if blocked:
		blocked_lanes[lane_id] = true
	else:
		blocked_lanes.erase(lane_id)


func set_scenic_override(lane_id: int, score: float) -> void:
	scenic_overrides[lane_id] = clampf(score, 0.0, 1.0)
	rebuild_costs()


## Returns true if the lane may be driven under the current rules and mode.
func is_lane_allowed(lane_id: int, mode: Route.Mode = Route.Mode.FASTEST) -> bool:
	if lane_id < 0 or lane_id >= _lane_count:
		return false
	if blocked_lanes.has(lane_id):
		return false
	if mode == Route.Mode.TARMAC_ONLY and _lane_tarmac[lane_id] == 0:
		return false
	if not allow_dead_end_turnbacks and _lane_is_turnback[lane_id] == 1:
		return false
	return true


## Snaps a world point (and optional level heading) to the nearest allowed road lane.
## Returns {} if nothing is within `reach`. Uses XZ lookup so callers need not pass exact ground Y.
func snap(at: Vector3, heading: Vector3 = Vector3.ZERO, mode: Route.Mode = Route.Mode.FASTEST,
		reach: float = DEFAULT_SNAP_REACH) -> Dictionary:
	var found: _Snap = _snap_single(at, heading, mode, reach, true)
	if found == null:
		return {}
	return {
		"lane": found.lane_id,
		"s": found.s,
		"point": found.point,
		"distance": found.distance,
		"heading_dot": found.heading_dot,
	}


## Finds a route from `(start_pos, start_heading)` to `(goal_pos, goal_heading)`.
## If `goal_heading` is zero, either legal side of the destination road may be used.
func find_route(start_pos: Vector3, start_heading: Vector3, goal_pos: Vector3,
		goal_heading: Vector3 = Vector3.ZERO, mode: Route.Mode = Route.Mode.FASTEST,
		snap_reach: float = DEFAULT_SNAP_REACH, goal_name: String = "") -> Route:
	var t0: int = Time.get_ticks_usec()
	var route := Route.new()
	route.mode = mode
	if net == null or _lane_count == 0:
		route.failure_reason = "no_road_network"
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	var start_snap: _Snap = _snap_single(start_pos, start_heading, mode, snap_reach, true)
	if start_snap == null:
		route.failure_reason = "start_off_road"
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	var goal_snaps: Array[_Snap] = _snap_goal_candidates(goal_pos, goal_heading, mode, snap_reach)
	if goal_snaps.is_empty():
		route.failure_reason = "goal_off_road"
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	var leg: _LegResult = _search_leg(start_snap, goal_snaps, mode, true)
	if not leg.valid:
		route.failure_reason = leg.failure_reason
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	_assemble_route(route, [leg], [], PackedInt32Array(), 0.0, [], goal_name)
	route.search_usec = Time.get_ticks_usec() - t0
	return route


## Finds a route through intermediate stops (each a Vector3 or Place).
## When `keep_order` is false, chooses the minimum-cost ordering (exact Held-Karp DP for <= 6 stops).
func find_route_with_stops(start_pos: Vector3, start_heading: Vector3, stops: Array,
		goal_pos: Vector3, goal_heading: Vector3 = Vector3.ZERO,
		mode: Route.Mode = Route.Mode.FASTEST, keep_order: bool = false,
		snap_reach: float = DEFAULT_SNAP_REACH, goal_name: String = "") -> Route:
	if stops.is_empty():
		return find_route(start_pos, start_heading, goal_pos, goal_heading, mode, snap_reach, goal_name)
	var t0: int = Time.get_ticks_usec()
	var route := Route.new()
	route.mode = mode
	if net == null or _lane_count == 0:
		route.failure_reason = "no_road_network"
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	var start_snap: _Snap = _snap_single(start_pos, start_heading, mode, snap_reach, true)
	if start_snap == null:
		route.failure_reason = "start_off_road"
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	var goal_snaps: Array[_Snap] = _snap_goal_candidates(goal_pos, goal_heading, mode, snap_reach)
	if goal_snaps.is_empty():
		route.failure_reason = "goal_off_road"
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	var stop_count: int = stops.size()
	var stop_positions: Array[Vector3] = []
	var stop_names: Array[String] = []
	var stop_candidates: Array[Array] = []
	var total_minutes: float = 0.0
	for i: int in stop_count:
		var item: Variant = stops[i]
		var pos: Vector3 = Vector3.ZERO
		var sname: String = "stop"
		if item is Place:
			var p: Place = item
			pos = p.position
			sname = p.name if not p.name.is_empty() else "stop"
			total_minutes += p.minutes
		elif item is Vector3:
			pos = item
		else:
			route.failure_reason = "invalid_stop"
			route.search_usec = Time.get_ticks_usec() - t0
			return route
		stop_positions.append(pos)
		stop_names.append(sname)
		var cands: Array[_Snap] = _snap_goal_candidates(pos, Vector3.ZERO, mode, snap_reach)
		if cands.is_empty():
			route.failure_reason = "stop_off_road"
			route.search_usec = Time.get_ticks_usec() - t0
			return route
		stop_candidates.append(cands)

	var legs: Array[_LegResult] = []
	var order := PackedInt32Array()
	if keep_order:
		var cur_snap: _Snap = start_snap
		for i: int in stop_count:
			var leg: _LegResult = _search_leg(cur_snap, _cast_snaps(stop_candidates[i]), mode, true)
			if not leg.valid:
				route.failure_reason = "stop_unreachable"
				route.search_usec = Time.get_ticks_usec() - t0
				return route
			legs.append(leg)
			order.append(i)
			cur_snap = leg.goal_snap
		var final_leg: _LegResult = _search_leg(cur_snap, goal_snaps, mode, true)
		if not final_leg.valid:
			route.failure_reason = "no_path"
			route.search_usec = Time.get_ticks_usec() - t0
			return route
		legs.append(final_leg)
	else:
		var solved: Dictionary = _solve_best_stop_order(start_snap, stop_candidates, goal_snaps, mode)
		if not bool(solved["valid"]):
			route.failure_reason = String(solved["reason"])
			route.search_usec = Time.get_ticks_usec() - t0
			return route
		legs = solved["legs"]
		order = solved["order"]

	var ordered_positions: Array[Vector3] = []
	var ordered_names: Array[String] = []
	for idx: int in order:
		ordered_positions.append(stop_positions[idx])
		ordered_names.append(stop_names[idx])

	_assemble_route(route, legs, ordered_positions, order, total_minutes, ordered_names, goal_name)
	route.search_usec = Time.get_ticks_usec() - t0
	return route


## Adds `new_stop` to `existing_stops` and computes the minimum-cost route visiting all of them.
func insert_stop_optimal(start_pos: Vector3, start_heading: Vector3, existing_stops: Array,
		new_stop: Variant, goal_pos: Vector3, goal_heading: Vector3 = Vector3.ZERO,
		mode: Route.Mode = Route.Mode.FASTEST, snap_reach: float = DEFAULT_SNAP_REACH,
		goal_name: String = "") -> Route:
	var all_stops: Array = existing_stops.duplicate()
	all_stops.append(new_stop)
	return find_route_with_stops(start_pos, start_heading, all_stops, goal_pos, goal_heading,
			mode, false, snap_reach, goal_name)


## Checks a vehicle's position and heading against a route.
func progress_on(route: Route, pos: Vector3, heading: Vector3 = Vector3.ZERO,
		off_route_m: float = 20.0, hint_distance: float = -1.0,
		arrive_radius_m: float = 12.0) -> Route.Progress:
	if route == null:
		return Route.Progress.new()
	return route.progress(pos, heading, off_route_m, hint_distance, arrive_radius_m)


## Computes a fresh route from `(pos, heading)` to the goal (and any remaining stops).
func reroute(pos: Vector3, heading: Vector3, goal_pos: Vector3,
		goal_heading: Vector3 = Vector3.ZERO, mode: Route.Mode = Route.Mode.FASTEST,
		remaining_stops: Array = [], keep_order: bool = false,
		snap_reach: float = REROUTE_SNAP_REACH, goal_name: String = "") -> Route:
	if remaining_stops.is_empty():
		return find_route(pos, heading, goal_pos, goal_heading, mode, snap_reach, goal_name)
	return find_route_with_stops(pos, heading, remaining_stops, goal_pos, goal_heading,
			mode, keep_order, snap_reach, goal_name)


## Returns `current` if the vehicle is still on route and not going the wrong way; otherwise
## computes and returns a new route from `(pos, heading)`.
func reroute_if_needed(current: Route, pos: Vector3, heading: Vector3, goal_pos: Vector3,
		goal_heading: Vector3 = Vector3.ZERO, remaining_stops: Array = [],
		off_route_m: float = 20.0, keep_order: bool = false,
		hint_distance: float = -1.0) -> Route:
	if current != null and current.valid:
		var prog: Route.Progress = current.progress(pos, heading, off_route_m, hint_distance)
		if prog.on_route and not prog.wrong_way:
			return current
	var mode: Route.Mode = current.mode if current != null else Route.Mode.FASTEST
	return reroute(pos, heading, goal_pos, goal_heading, mode, remaining_stops, keep_order)


## Evaluates how much detour time adding a Place stop costs relative to `base_route`.
func evaluate_detour(base_route: Route, place: Place, start_pos: Vector3, start_heading: Vector3,
		goal_pos: Vector3, goal_heading: Vector3 = Vector3.ZERO,
		existing_stops: Array = []) -> Dictionary:
	if base_route == null or not base_route.valid or place == null:
		return {"reachable": false, "extra_drive_s": INF, "stop_minutes": 0.0,
				"total_extra_minutes": INF, "route": null}
	var with_place: Route = insert_stop_optimal(start_pos, start_heading, existing_stops, place,
			goal_pos, goal_heading, base_route.mode)
	if not with_place.valid:
		return {"reachable": false, "extra_drive_s": INF, "stop_minutes": place.minutes,
				"total_extra_minutes": INF, "route": with_place}
	var extra_drive_s: float = maxf(with_place.time_s - base_route.time_s, 0.0)
	return {
		"reachable": true,
		"extra_drive_s": extra_drive_s,
		"stop_minutes": place.minutes,
		"total_extra_minutes": extra_drive_s / 60.0 + place.minutes,
		"route": with_place,
	}


## Low-level route search between explicit (lane, s) endpoints. Primarily for verification tests.
func find_route_lanes(start_lane: int, start_s: float, goal_lane: int, goal_s: float,
		mode: Route.Mode = Route.Mode.FASTEST, allow_goal_twin: bool = false) -> Route:
	var t0: int = Time.get_ticks_usec()
	var route := Route.new()
	route.mode = mode
	if not is_lane_allowed(start_lane, mode):
		route.failure_reason = "start_blocked"
		route.search_usec = Time.get_ticks_usec() - t0
		return route
	var s_lane: RoadNet.Lane = net.lanes[start_lane]
	var s_snap := _Snap.new()
	s_snap.lane_id = start_lane
	s_snap.s = clampf(start_s, 0.0, s_lane.length)
	s_snap.point = s_lane.point(s_snap.s)
	s_snap.distance = 0.0

	var g_snaps: Array[_Snap] = []
	if is_lane_allowed(goal_lane, mode):
		var g_lane: RoadNet.Lane = net.lanes[goal_lane]
		var g_snap := _Snap.new()
		g_snap.lane_id = goal_lane
		g_snap.s = clampf(goal_s, 0.0, g_lane.length)
		g_snap.point = g_lane.point(g_snap.s)
		g_snap.distance = 0.0
		g_snaps.append(g_snap)
	if allow_goal_twin:
		var twin_id: int = net.lanes[goal_lane].twin
		if twin_id >= 0 and is_lane_allowed(twin_id, mode):
			var t_lane: RoadNet.Lane = net.lanes[twin_id]
			var proj: Dictionary = net.project(twin_id, net.lanes[goal_lane].point(clampf(goal_s, 0.0, net.lanes[goal_lane].length)))
			var t_snap := _Snap.new()
			t_snap.lane_id = twin_id
			t_snap.s = float(proj["s"])
			t_snap.point = t_lane.point(t_snap.s)
			t_snap.distance = float(proj["distance"])
			g_snaps.append(t_snap)

	if g_snaps.is_empty():
		route.failure_reason = "goal_blocked"
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	var leg: _LegResult = _search_leg(s_snap, g_snaps, mode, true)
	if not leg.valid:
		route.failure_reason = leg.failure_reason
		route.search_usec = Time.get_ticks_usec() - t0
		return route

	_assemble_route(route, [leg], [], PackedInt32Array(), 0.0, [], "")
	route.search_usec = Time.get_ticks_usec() - t0
	return route


func _can_junction_u_turn(lane_id: int, mode: Route.Mode) -> bool:
	if not allow_junction_u_turns or _lane_is_road[lane_id] == 0:
		return false
	var lane: RoadNet.Lane = net.lanes[lane_id]
	if lane.twin < 0:
		return false
	if not bool(allow_junction_u_turn_kinds.get(lane.kind, false)):
		return false
	if not is_lane_allowed(lane_id, mode) or not is_lane_allowed(lane.twin, mode):
		return false
	# Dead-end bulbs already handle degree 1 when allow_dead_end_turnbacks is on.
	if allow_dead_end_turnbacks and lane.next.size() == 1 and net.lanes[lane.next[0]].turnback:
		return false
	return true


func _can_mid_u_turn(lane_id: int, mode: Route.Mode) -> bool:
	if _lane_is_road[lane_id] == 0:
		return false
	var lane: RoadNet.Lane = net.lanes[lane_id]
	if lane.twin < 0:
		return false
	if not bool(allow_mid_road_u_turn.get(lane.kind, false)):
		return false
	return is_lane_allowed(lane_id, mode) and is_lane_allowed(lane.twin, mode)


func _opposite_s(lane_id: int, s: float) -> float:
	var lane: RoadNet.Lane = net.lanes[lane_id]
	if lane.twin < 0:
		return 0.0
	var twin: RoadNet.Lane = net.lanes[lane.twin]
	var approx_s: float = clampf(twin.length - s, 0.0, twin.length)
	if absf(lane.length - twin.length) < 0.05:
		return approx_s
	var at: Vector3 = lane.point(s)
	var n: int = twin.points.size()
	var center: int = clampi(roundi(approx_s / maxf(twin.step, 0.0001)), 0, n - 1)
	var lo: int = maxi(center - 25, 0)
	var hi: int = mini(center + 25, n - 1)
	var best_i: int = center
	var best_d_sq: float = INF
	for i: int in range(lo, hi + 1):
		var p: Vector3 = twin.points[i]
		var d_sq: float = (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
		if d_sq < best_d_sq:
			best_d_sq = d_sq
			best_i = i
	if best_d_sq > 1600.0:
		return float(net.project(lane.twin, at)["s"])
	return float(_project_near(lane.twin, best_i, at)["s"])


func _lane_cost(lane_id: int, mode: Route.Mode) -> float:
	match mode:
		Route.Mode.SCENIC:
			return _lane_cost_scenic[lane_id]
		Route.Mode.OFF_ROAD:
			return _lane_cost_off_road[lane_id]
	return _lane_cost_fastest[lane_id]


func _seg_val(arr: PackedFloat64Array, lane: RoadNet.Lane, s: float) -> float:
	var n: int = arr.size()
	if n <= 1:
		return 0.0
	var f: float = clampf(s / maxf(lane.step, 0.0001), 0.0, float(n - 1))
	var i: int = mini(int(f), n - 2)
	return lerpf(arr[i], arr[i + 1], f - float(i))


func _seg_cost(lane_id: int, s0: float, s1: float, mode: Route.Mode) -> float:
	if s1 <= s0:
		return 0.0
	var lane: RoadNet.Lane = net.lanes[lane_id]
	var arr: PackedFloat64Array = _cum_cost_fastest[lane_id]
	if mode == Route.Mode.SCENIC:
		arr = _cum_cost_scenic[lane_id]
	elif mode == Route.Mode.OFF_ROAD:
		arr = _cum_cost_off_road[lane_id]
	return maxf(_seg_val(arr, lane, s1) - _seg_val(arr, lane, s0), 0.0)


func _seg_time(lane_id: int, s0: float, s1: float) -> float:
	if s1 <= s0:
		return 0.0
	var lane: RoadNet.Lane = net.lanes[lane_id]
	var arr: PackedFloat64Array = _cum_time[lane_id]
	return maxf(_seg_val(arr, lane, s1) - _seg_val(arr, lane, s0), 0.0)


func _seg_dist(lane_id: int, s0: float, s1: float) -> float:
	if s1 <= s0:
		return 0.0
	var lane: RoadNet.Lane = net.lanes[lane_id]
	var arr: PackedFloat64Array = _cum_dist[lane_id]
	return maxf(_seg_val(arr, lane, s1) - _seg_val(arr, lane, s0), 0.0)


func _heuristic(lane_id: int, goal_snaps: Array[_Snap], mode: Route.Mode, goal_direct_lanes: Dictionary) -> float:
	if goal_direct_lanes.has(lane_id):
		return 0.0
	var ex: float = _lane_end_x[lane_id]
	var ez: float = _lane_end_z[lane_id]
	var min_d_sq: float = INF
	for gs: _Snap in goal_snaps:
		var dx: float = ex - gs.point.x
		var dz: float = ez - gs.point.z
		var d_sq: float = dx * dx + dz * dz
		if d_sq < min_d_sq:
			min_d_sq = d_sq
	var min_d: float = maxf(sqrt(min_d_sq) - HEURISTIC_SAFETY_GAP_M, 0.0)
	var cpm: float = _min_cost_per_m_scenic if mode == Route.Mode.SCENIC else _min_cost_per_m_fastest
	var lane_c: float = _lane_cost(lane_id, mode)
	if _lane_is_turnback[lane_id] == 1:
		lane_c += turnback_penalty_s
	return lane_c + min_d * cpm


func _search_leg(start_snap: _Snap, goal_snaps: Array[_Snap], mode: Route.Mode, use_heuristic: bool) -> _LegResult:
	var result := _LegResult.new()
	result.start_snap = start_snap
	if goal_snaps.is_empty():
		result.failure_reason = "no_goal"
		return result

	var start_id: int = start_snap.lane_id
	var start_s: float = start_snap.s
	var start_lane: RoadNet.Lane = net.lanes[start_id]

	# Map goal lanes (and their twins when mid-road U-turn is allowed) for O(1) finish checks.
	var goal_by_lane: Dictionary = {} # lane_id -> _Snap
	var goal_direct_lanes: Dictionary = {} # lane_id -> true (h=0 for admissibility)
	for gs: _Snap in goal_snaps:
		goal_by_lane[gs.lane_id] = gs
		goal_direct_lanes[gs.lane_id] = true
		if _can_mid_u_turn(gs.lane_id, mode):
			goal_direct_lanes[net.lanes[gs.lane_id].twin] = true

	var best_cost: float = INF
	var best_mode: int = -1
	# best_mode: 0 = direct same lane, 1 = direct start mid-U-turn onto twin,
	# 2 = direct start mid-U-turn + drive twin + end mid-U-turn back onto start lane,
	# 3 = graph path ending on goal lane, 4 = graph path ending via mid-U-turn on twin
	var best_goal_snap: _Snap = null
	var best_end_lane: int = -1
	var best_end_s_opp: float = 0.0
	var best_start_twin_s: float = 0.0

	# Direct route on the start lane (no connectors needed).
	if goal_by_lane.has(start_id):
		var gs: _Snap = goal_by_lane[start_id]
		if gs.s >= start_s:
			var c: float = _seg_cost(start_id, start_s, gs.s, mode)
			if c < best_cost:
				best_cost = c
				best_mode = 0
				best_goal_snap = gs

	# Direct route starting with a mid-road U-turn onto start's twin.
	var start_can_uturn: bool = _can_mid_u_turn(start_id, mode)
	var start_twin_id: int = start_lane.twin
	var start_twin_s: float = 0.0
	if start_can_uturn:
		start_twin_s = _opposite_s(start_id, start_s)
		if goal_by_lane.has(start_twin_id):
			var gs_twin: _Snap = goal_by_lane[start_twin_id]
			if gs_twin.s >= start_twin_s:
				var c_ut: float = mid_road_u_turn_penalty_s + _seg_cost(start_twin_id, start_twin_s, gs_twin.s, mode)
				if c_ut < best_cost:
					best_cost = c_ut
					best_mode = 1
					best_goal_snap = gs_twin
					best_start_twin_s = start_twin_s
		if goal_by_lane.has(start_id):
			var gs_back: _Snap = goal_by_lane[start_id]
			if gs_back.s < start_s:
				var s_opp_goal: float = _opposite_s(start_id, gs_back.s)
				if s_opp_goal >= start_twin_s:
					var c_2ut: float = 2.0 * mid_road_u_turn_penalty_s + _seg_cost(start_twin_id, start_twin_s, s_opp_goal, mode)
					if c_2ut < best_cost:
						best_cost = c_2ut
						best_mode = 2
						best_goal_snap = gs_back
						best_start_twin_s = start_twin_s
						best_end_s_opp = s_opp_goal

	# Reset stamped A* arrays in O(1).
	_search_stamp += 1
	if _search_stamp >= 0x3fffffff:
		_stamp.fill(0)
		_closed.fill(0)
		_search_stamp = 1
	_heap_size = 0

	# Push initial neighbours leaving start_lane.
	var tail_cost: float = _seg_cost(start_id, start_s, start_lane.length, mode)
	for nxt: int in start_lane.next:
		if not is_lane_allowed(nxt, mode):
			continue
		if _relax(nxt, tail_cost, -1, 0):
			var f: float = tail_cost + (_heuristic(nxt, goal_snaps, mode, goal_direct_lanes) if use_heuristic else 0.0)
			_heap_push(nxt, f)
	if _can_junction_u_turn(start_id, mode):
		var ut_id: int = start_lane.twin
		var ut_cost: float = tail_cost + junction_u_turn_penalty_s
		if _relax(ut_id, ut_cost, -1, 1):
			var f_ut: float = ut_cost + (_heuristic(ut_id, goal_snaps, mode, goal_direct_lanes) if use_heuristic else 0.0)
			_heap_push(ut_id, f_ut)

	# Push initial neighbours leaving start_twin after a mid-road U-turn at start.
	if start_can_uturn:
		var t_lane: RoadNet.Lane = net.lanes[start_twin_id]
		var t_tail_cost: float = mid_road_u_turn_penalty_s + _seg_cost(start_twin_id, start_twin_s, t_lane.length, mode)
		for nxt_t: int in t_lane.next:
			if not is_lane_allowed(nxt_t, mode):
				continue
			if _relax(nxt_t, t_tail_cost, -2, 0):
				var f_t: float = t_tail_cost + (_heuristic(nxt_t, goal_snaps, mode, goal_direct_lanes) if use_heuristic else 0.0)
				_heap_push(nxt_t, f_t)

	# Main A* loop over lane entries.
	while _heap_size > 0:
		var top_f: float = _heap_f[0]
		if top_f >= best_cost:
			break
		var u: int = _heap_pop()
		if _closed[u] == _search_stamp:
			continue
		_closed[u] = _search_stamp
		var g_u: float = _g[u]
		if use_heuristic:
			if g_u + _heuristic(u, goal_snaps, mode, goal_direct_lanes) >= best_cost:
				continue
		elif g_u >= best_cost:
			break

		# Check if goal lies on lane u.
		if goal_by_lane.has(u):
			var gs_u: _Snap = goal_by_lane[u]
			var cand_u: float = g_u + _seg_cost(u, 0.0, gs_u.s, mode)
			if cand_u < best_cost:
				best_cost = cand_u
				best_mode = 3
				best_goal_snap = gs_u
				best_end_lane = u

		# Check if goal lies on u's twin and can be reached by mid-road U-turn from u.
		if _can_mid_u_turn(u, mode):
			var twin_u: int = _lane_twin[u]
			if goal_by_lane.has(twin_u):
				var gs_tu: _Snap = goal_by_lane[twin_u]
				var s_stop: float = _opposite_s(twin_u, gs_tu.s)
				var cand_tu: float = g_u + _seg_cost(u, 0.0, s_stop, mode) + mid_road_u_turn_penalty_s
				if cand_tu < best_cost:
					best_cost = cand_tu
					best_mode = 4
					best_goal_snap = gs_tu
					best_end_lane = u
					best_end_s_opp = s_stop

		var u_cost: float = _lane_cost(u, mode)
		if _lane_is_turnback[u] == 1:
			u_cost += turnback_penalty_s
		var out_g: float = g_u + u_cost
		if out_g >= best_cost:
			continue

		var u_lane: RoadNet.Lane = net.lanes[u]
		for v: int in u_lane.next:
			if not is_lane_allowed(v, mode):
				continue
			if _relax(v, out_g, u, 0):
				var f_v: float = out_g + (_heuristic(v, goal_snaps, mode, goal_direct_lanes) if use_heuristic else 0.0)
				if f_v < best_cost:
					_heap_push(v, f_v)

		if _can_junction_u_turn(u, mode):
			var ut_v: int = u_lane.twin
			var ut_g: float = out_g + junction_u_turn_penalty_s
			if ut_g < best_cost and _relax(ut_v, ut_g, u, 1):
				var f_utv: float = ut_g + (_heuristic(ut_v, goal_snaps, mode, goal_direct_lanes) if use_heuristic else 0.0)
				if f_utv < best_cost:
					_heap_push(ut_v, f_utv)

	if best_mode < 0 or best_goal_snap == null:
		result.failure_reason = "no_path"
		return result

	result.valid = true
	result.cost = best_cost
	result.goal_snap = best_goal_snap

	if best_mode == 0:
		result.steps.append(_make_step(start_id, start_s, best_goal_snap.s, false, false, mode))
	elif best_mode == 1:
		result.steps.append(_make_mid_uturn_step(start_id, start_s, start_twin_id, start_twin_s))
		result.steps.append(_make_step(start_twin_id, start_twin_s, best_goal_snap.s, false, false, mode))
	elif best_mode == 2:
		result.steps.append(_make_mid_uturn_step(start_id, start_s, start_twin_id, start_twin_s))
		result.steps.append(_make_step(start_twin_id, start_twin_s, best_end_s_opp, false, false, mode))
		result.steps.append(_make_mid_uturn_step(start_twin_id, best_end_s_opp, start_id, best_goal_snap.s))
	else:
		# Reconstruct lane sequence from best_end_lane back to start_lane or start_twin.
		var chain: PackedInt32Array = PackedInt32Array()
		var chain_jturn: PackedByteArray = PackedByteArray()
		var cur: int = best_end_lane
		var root_marker: int = -1
		var guard: int = 0
		while cur >= 0 and guard <= _lane_count + 2:
			chain.append(cur)
			chain_jturn.append(_parent_kind[cur])
			var p: int = _parent[cur]
			if p < 0:
				root_marker = p
				break
			cur = p
			guard += 1
		chain.reverse()
		chain_jturn.reverse()

		if root_marker == -2:
			result.steps.append(_make_mid_uturn_step(start_id, start_s, start_twin_id, start_twin_s))
			var twin_len: float = net.lanes[start_twin_id].length
			result.steps.append(_make_step(start_twin_id, start_twin_s, twin_len, false, false, mode))
		else:
			result.steps.append(_make_step(start_id, start_s, start_lane.length, false, false, mode))

		for idx: int in chain.size():
			var lid: int = chain[idx]
			var is_jt: bool = chain_jturn[idx] == 1
			var is_last: bool = idx == chain.size() - 1
			var s_to: float = net.lanes[lid].length
			if is_last:
				s_to = best_goal_snap.s if best_mode == 3 else best_end_s_opp
			result.steps.append(_make_step(lid, 0.0, s_to, false, is_jt, mode))

		if best_mode == 4:
			result.steps.append(_make_mid_uturn_step(best_end_lane, best_end_s_opp,
					best_goal_snap.lane_id, best_goal_snap.s))

	return result


func _make_step(lane_id: int, s0: float, s1: float, is_mid_ut: bool, is_j_ut: bool, mode: Route.Mode) -> Dictionary:
	var lane: RoadNet.Lane = net.lanes[lane_id]
	var cost_v: float = _seg_cost(lane_id, s0, s1, mode)
	if is_j_ut:
		cost_v += junction_u_turn_penalty_s
	if lane.turnback and s0 <= 0.001 and s1 >= lane.length - 0.001:
		cost_v += turnback_penalty_s
	return {
		"lane_id": lane_id,
		"s0": s0,
		"s1": s1,
		"is_mid_u_turn": is_mid_ut,
		"is_junction_u_turn": is_j_ut,
		"cost": cost_v,
		"time_s": _seg_time(lane_id, s0, s1) + (junction_u_turn_penalty_s if is_j_ut else 0.0)
				+ (turnback_penalty_s if (lane.turnback and s0 <= 0.001 and s1 >= lane.length - 0.001) else 0.0),
		"dist": _seg_dist(lane_id, s0, s1),
	}


func _make_mid_uturn_step(from_lane: int, from_s: float, to_lane: int, to_s: float) -> Dictionary:
	var p0: Vector3 = net.lanes[from_lane].point(from_s)
	var p1: Vector3 = net.lanes[to_lane].point(to_s)
	return {
		"lane_id": to_lane,
		"s0": to_s,
		"s1": to_s,
		"from_lane": from_lane,
		"from_s": from_s,
		"from_point": p0,
		"to_point": p1,
		"is_mid_u_turn": true,
		"is_junction_u_turn": false,
		"cost": mid_road_u_turn_penalty_s,
		"time_s": mid_road_u_turn_penalty_s,
		"dist": p0.distance_to(p1),
	}


func _relax(node_id: int, new_g: float, parent_id: int, p_kind: int) -> bool:
	if _stamp[node_id] != _search_stamp or new_g < _g[node_id]:
		_stamp[node_id] = _search_stamp
		_g[node_id] = new_g
		_parent[node_id] = parent_id
		_parent_kind[node_id] = p_kind
		return true
	return false


func _heap_push(id: int, f: float) -> void:
	var idx: int = _heap_size
	if _heap_ids.size() <= idx:
		var new_cap: int = maxi(_heap_ids.size() * 2, 64)
		_heap_ids.resize(new_cap)
		_heap_f.resize(new_cap)
	_heap_ids[idx] = id
	_heap_f[idx] = f
	_heap_size += 1
	while idx > 0:
		var par: int = (idx - 1) >> 1
		if _heap_f[idx] >= _heap_f[par]:
			break
		var tid: int = _heap_ids[idx]
		var tf: float = _heap_f[idx]
		_heap_ids[idx] = _heap_ids[par]
		_heap_f[idx] = _heap_f[par]
		_heap_ids[par] = tid
		_heap_f[par] = tf
		idx = par


func _heap_pop() -> int:
	var top: int = _heap_ids[0]
	_heap_size -= 1
	if _heap_size > 0:
		_heap_ids[0] = _heap_ids[_heap_size]
		_heap_f[0] = _heap_f[_heap_size]
		var idx: int = 0
		while true:
			var left: int = (idx << 1) + 1
			var right: int = left + 1
			var smallest: int = idx
			if left < _heap_size and _heap_f[left] < _heap_f[smallest]:
				smallest = left
			if right < _heap_size and _heap_f[right] < _heap_f[smallest]:
				smallest = right
			if smallest == idx:
				break
			var tid: int = _heap_ids[idx]
			var tf: float = _heap_f[idx]
			_heap_ids[idx] = _heap_ids[smallest]
			_heap_f[idx] = _heap_f[smallest]
			_heap_ids[smallest] = tid
			_heap_f[smallest] = tf
			idx = smallest
	return top


func _cast_snaps(raw: Array) -> Array[_Snap]:
	var typed: Array[_Snap] = []
	for item: Variant in raw:
		typed.append(item as _Snap)
	return typed


func _solve_best_stop_order(start_snap: _Snap, stop_candidates: Array[Array],
		goal_snaps: Array[_Snap], mode: Route.Mode) -> Dictionary:
	var k: int = stop_candidates.size()
	if k <= MAX_EXACT_STOPS:
		return _solve_held_karp(start_snap, stop_candidates, goal_snaps, mode)
	return _solve_cheapest_insertion(start_snap, stop_candidates, goal_snaps, mode)


func _solve_held_karp(start_snap: _Snap, stop_candidates: Array[Array],
		goal_snaps: Array[_Snap], mode: Route.Mode) -> Dictionary:
	var k: int = stop_candidates.size()
	# Flatten stop side states: each stop has 1 or 2 candidate lane snaps.
	var state_stop: PackedInt32Array = PackedInt32Array()
	var state_snap: Array[_Snap] = []
	var stop_states: Array[PackedInt32Array] = []
	for i: int in k:
		var ids := PackedInt32Array()
		for item: Variant in stop_candidates[i]:
			var s_idx: int = state_snap.size()
			state_stop.append(i)
			state_snap.append(item as _Snap)
			ids.append(s_idx)
		stop_states.append(ids)

	var sc: int = state_snap.size()
	var start_legs: Array[_LegResult] = []
	var end_legs: Array[_LegResult] = []
	start_legs.resize(sc)
	end_legs.resize(sc)
	for a: int in sc:
		start_legs[a] = _search_leg(start_snap, [state_snap[a]], mode, true)
		end_legs[a] = _search_leg(state_snap[a], goal_snaps, mode, true)

	var pair_legs: Array[Array] = []
	for a: int in sc:
		var row: Array[_LegResult] = []
		row.resize(sc)
		for b: int in sc:
			if state_stop[a] == state_stop[b]:
				row[b] = null
			else:
				row[b] = _search_leg(state_snap[a], [state_snap[b]], mode, true)
		pair_legs.append(row)

	var mask_count: int = 1 << k
	var dp: PackedFloat64Array = PackedFloat64Array()
	dp.resize(mask_count * sc)
	dp.fill(INF)
	var prev_state: PackedInt32Array = PackedInt32Array()
	prev_state.resize(mask_count * sc)
	prev_state.fill(-1)

	for s_idx: int in sc:
		if start_legs[s_idx].valid:
			var m0: int = 1 << state_stop[s_idx]
			dp[m0 * sc + s_idx] = start_legs[s_idx].cost

	for mask: int in range(1, mask_count):
		for cur: int in sc:
			var base_cost: float = dp[mask * sc + cur]
			if base_cost >= INF:
				continue
			for nxt_stop: int in k:
				if (mask & (1 << nxt_stop)) != 0:
					continue
				var nxt_mask: int = mask | (1 << nxt_stop)
				var row: Array = pair_legs[cur]
				for nxt_state: int in stop_states[nxt_stop]:
					var leg: _LegResult = row[nxt_state]
					if leg == null or not leg.valid:
						continue
					var cand: float = base_cost + leg.cost
					var slot: int = nxt_mask * sc + nxt_state
					if cand < dp[slot]:
						dp[slot] = cand
						prev_state[slot] = cur

	var full_mask: int = mask_count - 1
	var best_total: float = INF
	var best_last: int = -1
	for s_idx: int in sc:
		if not end_legs[s_idx].valid:
			continue
		var total: float = dp[full_mask * sc + s_idx] + end_legs[s_idx].cost
		if total < best_total:
			best_total = total
			best_last = s_idx

	if best_last < 0:
		return {"valid": false, "reason": "stop_unreachable"}

	var state_seq: PackedInt32Array = PackedInt32Array()
	var mask_cur: int = full_mask
	var st_cur: int = best_last
	while st_cur >= 0:
		state_seq.append(st_cur)
		var prev: int = prev_state[mask_cur * sc + st_cur]
		mask_cur ^= (1 << state_stop[st_cur])
		st_cur = prev
	state_seq.reverse()

	var order := PackedInt32Array()
	var legs: Array[_LegResult] = []
	legs.append(start_legs[state_seq[0]])
	order.append(state_stop[state_seq[0]])
	for i: int in range(state_seq.size() - 1):
		var a: int = state_seq[i]
		var b: int = state_seq[i + 1]
		legs.append(pair_legs[a][b])
		order.append(state_stop[b])
	legs.append(end_legs[state_seq[-1]])
	return {"valid": true, "legs": legs, "order": order}


func _solve_cheapest_insertion(start_snap: _Snap, stop_candidates: Array[Array],
		goal_snaps: Array[_Snap], mode: Route.Mode) -> Dictionary:
	var k: int = stop_candidates.size()
	var order: Array[int] = []
	var used: PackedByteArray = PackedByteArray()
	used.resize(k)
	used.fill(0)

	var base_cost: float = 0.0
	var base_leg: _LegResult = _search_leg(start_snap, goal_snaps, mode, true)
	if not base_leg.valid:
		return {"valid": false, "reason": "no_path"}
	base_cost = base_leg.cost

	# Repeatedly insert whichever unvisited stop adds the least total route cost.
	for step_i: int in k:
		var best_delta: float = INF
		var best_stop: int = -1
		var best_pos: int = -1
		for s_i: int in k:
			if used[s_i] == 1:
				continue
			for pos: int in range(order.size() + 1):
				var trial: Array[int] = order.duplicate()
				trial.insert(pos, s_i)
				var ev: Dictionary = _eval_order(start_snap, stop_candidates, trial, goal_snaps, mode)
				if bool(ev["valid"]) and float(ev["cost"]) - base_cost < best_delta:
					best_delta = float(ev["cost"]) - base_cost
					best_stop = s_i
					best_pos = pos
		if best_stop < 0:
			return {"valid": false, "reason": "stop_unreachable"}
		order.insert(best_pos, best_stop)
		used[best_stop] = 1
		base_cost += best_delta

	var final_ev: Dictionary = _eval_order(start_snap, stop_candidates, order, goal_snaps, mode)
	if not bool(final_ev["valid"]):
		return {"valid": false, "reason": "stop_unreachable"}
	var typed_order := PackedInt32Array()
	for idx: int in order:
		typed_order.append(idx)
	return {"valid": true, "legs": final_ev["legs"], "order": typed_order}


func _eval_order(start_snap: _Snap, stop_candidates: Array[Array], order: Array[int],
		goal_snaps: Array[_Snap], mode: Route.Mode) -> Dictionary:
	var legs: Array[_LegResult] = []
	var cur: _Snap = start_snap
	var total: float = 0.0
	for stop_idx: int in order:
		var leg: _LegResult = _search_leg(cur, _cast_snaps(stop_candidates[stop_idx]), mode, true)
		if not leg.valid:
			return {"valid": false, "cost": INF}
		legs.append(leg)
		total += leg.cost
		cur = leg.goal_snap
	var end_leg: _LegResult = _search_leg(cur, goal_snaps, mode, true)
	if not end_leg.valid:
		return {"valid": false, "cost": INF}
	legs.append(end_leg)
	total += end_leg.cost
	return {"valid": true, "cost": total, "legs": legs}


func _assemble_route(route: Route, legs: Array[_LegResult], ordered_stops: Array[Vector3],
		stop_order: PackedInt32Array, stop_minutes: float, stop_names: Array[String],
		goal_name: String) -> void:
	route.valid = true
	route.stops = ordered_stops
	route.stop_order = stop_order
	route.stop_minutes = stop_minutes
	route.start_lane = legs[0].start_snap.lane_id
	route.start_s = legs[0].start_snap.s
	route.end_lane = legs[-1].goal_snap.lane_id
	route.end_s = legs[-1].goal_snap.s

	var cum_d: float = 0.0
	var cum_t: float = 0.0
	var cum_c: float = 0.0

	# Pre-allocate polyline buffers in local vars to avoid repeated PackedArray property reallocs.
	var est_pts: int = 4
	for leg_e: _LegResult in legs:
		for st_e: Dictionary in leg_e.steps:
			if bool(st_e["is_mid_u_turn"]):
				est_pts += 2
			else:
				var l_e: RoadNet.Lane = net.lanes[int(st_e["lane_id"])]
				var sl_e: float = maxf(l_e.step, 0.0001)
				est_pts += 4 + maxi(int((float(st_e["s1"]) - float(st_e["s0"])) / sl_e), 0)
	var out_pts := PackedVector3Array()
	var out_d := PackedFloat32Array()
	var out_t := PackedFloat32Array()
	var out_s := PackedInt32Array()
	out_pts.resize(est_pts)
	out_d.resize(est_pts)
	out_t.resize(est_pts)
	out_s.resize(est_pts)
	var w: int = 0

	for leg_i: int in legs.size():
		var leg: _LegResult = legs[leg_i]
		for st: Dictionary in leg.steps:
			var is_mid_ut: bool = bool(st["is_mid_u_turn"])
			var seg := Route.Segment.new()
			seg.lane_id = int(st["lane_id"])
			seg.s_start = float(st["s0"])
			seg.s_end = float(st["s1"])
			var lane: RoadNet.Lane = net.lanes[seg.lane_id]
			seg.kind = lane.kind
			seg.is_connector = lane.node >= 0
			seg.is_turnback = lane.turnback
			seg.is_mid_u_turn = is_mid_ut
			seg.distance = float(st["dist"])
			seg.time_s = float(st["time_s"])
			seg.cost = float(st["cost"])
			seg.route_start_dist = cum_d
			seg.route_start_time = cum_t
			seg.polyline_start = w

			var seg_idx: int = route.segments.size()
			if is_mid_ut:
				var p0: Vector3 = st["from_point"]
				var p1: Vector3 = st["to_point"]
				var mid_d: float = p0.distance_to(p1)
				if w + 2 > out_pts.size():
					var g1: int = w + 16
					out_pts.resize(g1); out_d.resize(g1); out_t.resize(g1); out_s.resize(g1)
				out_pts[w] = p0; out_d[w] = cum_d; out_t[w] = cum_t; out_s[w] = seg_idx; w += 1
				out_pts[w] = p1; out_d[w] = cum_d + mid_d; out_t[w] = cum_t + seg.time_s; out_s[w] = seg_idx; w += 1
				seg.polyline_end = w - 1
				route.segments.append(seg)
				cum_d += mid_d
				cum_t += seg.time_s
				cum_c += seg.cost
				continue
			var lane_base_t: float = cum_t
			if bool(st["is_junction_u_turn"]):
				var jp0: Vector3 = out_pts[w - 1] if w > 0 else lane.point(seg.s_start)
				var jp1: Vector3 = lane.point(seg.s_start)
				if w + 2 > out_pts.size():
					var g2: int = w + 16
					out_pts.resize(g2); out_d.resize(g2); out_t.resize(g2); out_s.resize(g2)
				out_pts[w] = jp0; out_d[w] = cum_d; out_t[w] = cum_t; out_s[w] = seg_idx; w += 1
				out_pts[w] = jp1; out_d[w] = cum_d; out_t[w] = cum_t + junction_u_turn_penalty_s; out_s[w] = seg_idx; w += 1
				lane_base_t = cum_t + junction_u_turn_penalty_s

			var l_pts: PackedVector3Array = lane.points
			var c_dist: PackedFloat64Array = _cum_dist[seg.lane_id]
			var c_time: PackedFloat64Array = _cum_time[seg.lane_id]
			var d0: float = _seg_val(c_dist, lane, seg.s_start)
			var t0: float = _seg_val(c_time, lane, seg.s_start)
			var step_len: float = maxf(lane.step, 0.0001)
			var i_start: int = maxi(floori(seg.s_start / step_len) + 1, 1)
			var i_end: int = mini(ceili(seg.s_end / step_len) - 1, l_pts.size() - 2)
			var need: int = maxi(i_end - i_start + 1, 0) + 2
			if w + need > out_pts.size():
				var new_cap: int = maxi(out_pts.size() * 2, w + need)
				out_pts.resize(new_cap); out_d.resize(new_cap); out_t.resize(new_cap); out_s.resize(new_cap)
			var p_start: Vector3 = lane.point(seg.s_start)
			if w == 0 or out_pts[w - 1].distance_squared_to(p_start) > 0.0001:
				out_pts[w] = p_start; out_d[w] = cum_d; out_t[w] = lane_base_t; out_s[w] = seg_idx; w += 1
			for i: int in range(i_start, i_end + 1):
				out_pts[w] = l_pts[i]
				out_d[w] = cum_d + (c_dist[i] - d0)
				out_t[w] = lane_base_t + (c_time[i] - t0)
				out_s[w] = seg_idx
				w += 1
			var p_end: Vector3 = lane.point(seg.s_end)
			var d_end: float = cum_d + (_seg_val(c_dist, lane, seg.s_end) - d0)
			var t_end: float = lane_base_t + (_seg_val(c_time, lane, seg.s_end) - t0)
			if w == 0 or out_pts[w - 1].distance_squared_to(p_end) > 0.0001:
				out_pts[w] = p_end; out_d[w] = d_end; out_t[w] = t_end; out_s[w] = seg_idx; w += 1
			else:
				out_d[w - 1] = d_end
				out_t[w - 1] = t_end

			seg.polyline_end = maxi(w - 1, seg.polyline_start)
			route.segments.append(seg)
			cum_d += seg.distance
			cum_t += seg.time_s
			cum_c += seg.cost

		if leg_i < ordered_stops.size():
			route.stop_distances.append(cum_d)

	out_pts.resize(w)
	out_d.resize(w)
	out_t.resize(w)
	out_s.resize(w)
	route.points = out_pts
	route.point_distances = out_d
	route.point_times = out_t
	route.point_segments = out_s
	route.length = cum_d
	route.time_s = cum_t
	route.cost = cum_c
	_build_turns(route, stop_names, goal_name)


func _build_turns(route: Route, stop_names: Array[String], goal_name: String) -> void:
	if route.segments.is_empty():
		return
	var first_seg: Route.Segment = route.segments[0]
	var depart := Route.Turn.new()
	depart.kind = Route.TurnKind.DEPART
	depart.distance = 0.0
	depart.at = route.points[0] if not route.points.is_empty() else Vector3.ZERO
	depart.road_kind = first_seg.kind
	depart.segment_index = 0
	depart.text = "Head along %s" % _road_label(first_seg.lane_id, first_seg.kind)
	route.turns.append(depart)

	var stop_ptr: int = 0
	for i: int in route.segments.size():
		var seg: Route.Segment = route.segments[i]
		# Insert intermediate stop arrival when route distance crosses it.
		while stop_ptr < route.stop_distances.size() and route.stop_distances[stop_ptr] <= seg.route_start_dist + 0.05:
			var st_turn := Route.Turn.new()
			st_turn.kind = Route.TurnKind.ARRIVE
			st_turn.distance = route.stop_distances[stop_ptr]
			st_turn.at = route.point_at(st_turn.distance)
			st_turn.road_kind = seg.kind
			st_turn.segment_index = i
			st_turn.stop_index = stop_ptr
			var label: String = stop_names[stop_ptr] if stop_ptr < stop_names.size() else "stop"
			st_turn.text = "Arrive at %s" % label
			route.turns.append(st_turn)
			stop_ptr += 1

		if seg.is_mid_u_turn:
			var u_turn := Route.Turn.new()
			u_turn.kind = Route.TurnKind.U_TURN
			u_turn.distance = seg.route_start_dist
			u_turn.at = route.point_at(u_turn.distance)
			u_turn.angle_rad = PI
			u_turn.road_kind = seg.kind
			u_turn.segment_index = i
			u_turn.text = "Make a U-turn"
			route.turns.append(u_turn)
			continue

		if seg.is_turnback:
			var tb := Route.Turn.new()
			tb.kind = Route.TurnKind.U_TURN
			tb.distance = seg.route_start_dist
			tb.at = route.point_at(tb.distance)
			tb.angle_rad = PI
			tb.road_kind = seg.kind
			tb.segment_index = i
			tb.text = "Make a U-turn at the end of the road"
			route.turns.append(tb)
			continue

		if seg.is_connector and i > 0 and i + 1 < route.segments.size():
			var prev_seg: Route.Segment = route.segments[i - 1]
			var next_seg: Route.Segment = route.segments[i + 1]
			if prev_seg.is_connector or next_seg.is_connector:
				continue
			var in_dir: Vector3 = net.lanes[prev_seg.lane_id].heading(prev_seg.s_end)
			var out_dir: Vector3 = net.lanes[next_seg.lane_id].heading(next_seg.s_start)
			var angle: float = _signed_turn_angle(in_dir, out_dir)
			var kind: Route.TurnKind = _classify_turn(angle)
			if kind == Route.TurnKind.STRAIGHT and prev_seg.kind == next_seg.kind:
				continue
			var t_turn := Route.Turn.new()
			t_turn.kind = kind
			t_turn.distance = seg.route_start_dist
			t_turn.at = route.point_at(t_turn.distance)
			t_turn.angle_rad = angle
			t_turn.road_kind = next_seg.kind
			t_turn.segment_index = i + 1
			t_turn.text = _turn_text(kind, _road_label(next_seg.lane_id, next_seg.kind))
			route.turns.append(t_turn)
		elif not seg.is_connector and i > 0:
			var prev_seg: Route.Segment = route.segments[i - 1]
			if not prev_seg.is_connector and not prev_seg.is_mid_u_turn \
					and prev_seg.lane_id == net.lanes[seg.lane_id].twin:
				var jut := Route.Turn.new()
				jut.kind = Route.TurnKind.U_TURN
				jut.distance = seg.route_start_dist
				jut.at = route.point_at(jut.distance)
				jut.angle_rad = PI
				jut.road_kind = seg.kind
				jut.segment_index = i
				jut.text = "Make a U-turn at the junction"
				route.turns.append(jut)

	while stop_ptr < route.stop_distances.size():
		var st_end := Route.Turn.new()
		st_end.kind = Route.TurnKind.ARRIVE
		st_end.distance = route.stop_distances[stop_ptr]
		st_end.at = route.point_at(st_end.distance)
		st_end.road_kind = route.segments[-1].kind
		st_end.segment_index = route.segments.size() - 1
		st_end.stop_index = stop_ptr
		var label_end: String = stop_names[stop_ptr] if stop_ptr < stop_names.size() else "stop"
		st_end.text = "Arrive at %s" % label_end
		route.turns.append(st_end)
		stop_ptr += 1

	var arrive := Route.Turn.new()
	arrive.kind = Route.TurnKind.ARRIVE
	arrive.distance = route.length
	arrive.at = route.points[-1] if not route.points.is_empty() else Vector3.ZERO
	arrive.road_kind = route.segments[-1].kind
	arrive.segment_index = route.segments.size() - 1
	arrive.stop_index = -1
	arrive.text = "Arrive at %s" % (goal_name if not goal_name.is_empty() else "destination")
	route.turns.append(arrive)


## Signed turn angle around +Y where positive means right and negative means left.
static func _signed_turn_angle(in_dir: Vector3, out_dir: Vector3) -> float:
	var a := Vector3(in_dir.x, 0.0, in_dir.z)
	var b := Vector3(out_dir.x, 0.0, out_dir.z)
	if a.length_squared() < 0.0001 or b.length_squared() < 0.0001:
		return 0.0
	a = a.normalized()
	b = b.normalized()
	return atan2(-a.cross(b).y, clampf(a.dot(b), -1.0, 1.0))


static func _classify_turn(angle_rad: float) -> Route.TurnKind:
	var abs_a: float = absf(angle_rad)
	if abs_a < 0.30:
		return Route.TurnKind.STRAIGHT
	if abs_a < 0.85:
		return Route.TurnKind.SLIGHT_RIGHT if angle_rad > 0.0 else Route.TurnKind.SLIGHT_LEFT
	if abs_a < 2.10:
		return Route.TurnKind.RIGHT if angle_rad > 0.0 else Route.TurnKind.LEFT
	if abs_a < 2.75:
		return Route.TurnKind.SHARP_RIGHT if angle_rad > 0.0 else Route.TurnKind.SHARP_LEFT
	return Route.TurnKind.U_TURN


func _road_label(lane_id: int, kind: StringName) -> String:
	if road_names.has(lane_id):
		return String(road_names[lane_id])
	match kind:
		&"trunk":
			return "highway"
		&"tertiary":
			return "paved road"
		&"unclassified":
			return "murram road"
		&"high_street":
			return "main street"
		&"street":
			return "street"
		&"alley":
			return "lane"
		_:
			return "road"


static func _turn_text(kind: Route.TurnKind, road_label: String) -> String:
	match kind:
		Route.TurnKind.STRAIGHT:
			return "Continue onto %s" % road_label
		Route.TurnKind.SLIGHT_LEFT:
			return "Keep left onto %s" % road_label
		Route.TurnKind.LEFT:
			return "Turn left onto %s" % road_label
		Route.TurnKind.SHARP_LEFT:
			return "Turn sharp left onto %s" % road_label
		Route.TurnKind.SLIGHT_RIGHT:
			return "Keep right onto %s" % road_label
		Route.TurnKind.RIGHT:
			return "Turn right onto %s" % road_label
		Route.TurnKind.SHARP_RIGHT:
			return "Turn sharp right onto %s" % road_label
		Route.TurnKind.U_TURN:
			return "Make a U-turn"
		_:
			return "Continue onto %s" % road_label


func _snap_single(at: Vector3, heading: Vector3, mode: Route.Mode, reach: float,
		prefer_road_lanes: bool) -> _Snap:
	var cands: Dictionary = _collect_near_candidates(at, mode, reach)
	if cands.is_empty():
		return null
	var flat_h := Vector2(heading.x, heading.z)
	var has_h: bool = flat_h.length_squared() > 0.01
	if has_h:
		flat_h = flat_h.normalized()

	var best_aligned: _Snap = null
	var best_aligned_score: float = INF
	var best_any: _Snap = null
	var best_any_score: float = INF

	for lane_id: int in cands:
		var lane: RoadNet.Lane = net.lanes[lane_id]
		var idx: int = int(cands[lane_id])
		var proj: Dictionary = _project_near(lane_id, idx, at)
		var dist: float = float(proj["distance"])
		if dist > reach:
			continue
		var s: float = float(proj["s"])
		var h3: Vector3 = lane.heading(s)
		var dot_val: float = flat_h.dot(Vector2(h3.x, h3.z)) if has_h else 1.0
		var road_penalty: float = 15.0 if (prefer_road_lanes and lane.node >= 0) else 0.0
		var score_any: float = dist + road_penalty
		if score_any < best_any_score:
			best_any_score = score_any
			best_any = _make_snap(lane_id, s, lane.point(s), dist, dot_val)
		if has_h and dot_val >= MIN_HEADING_DOT:
			var score_al: float = dist + road_penalty + (1.0 - dot_val) * 3.0
			if score_al < best_aligned_score:
				best_aligned_score = score_al
				best_aligned = _make_snap(lane_id, s, lane.point(s), dist, dot_val)

	return best_aligned if best_aligned != null else best_any


func _snap_goal_candidates(at: Vector3, heading: Vector3, mode: Route.Mode, reach: float) -> Array[_Snap]:
	var result: Array[_Snap] = []
	var has_h: bool = (heading.x * heading.x + heading.z * heading.z) > 0.01
	if has_h:
		var one: _Snap = _snap_single(at, heading, mode, reach, true)
		if one != null:
			result.append(one)
		return result
	var primary: _Snap = _snap_single(at, Vector3.ZERO, mode, reach, true)
	if primary == null:
		return result
	result.append(primary)
	var twin_id: int = net.lanes[primary.lane_id].twin
	if twin_id >= 0 and is_lane_allowed(twin_id, mode):
		var proj: Dictionary = net.project(twin_id, at)
		var d: float = float(proj["distance"])
		if d <= reach + 8.0:
			var s_t: float = float(proj["s"])
			result.append(_make_snap(twin_id, s_t, net.lanes[twin_id].point(s_t), d, 1.0))
	return result


func _make_snap(lane_id: int, s: float, point: Vector3, distance: float, dot_val: float) -> _Snap:
	var sn := _Snap.new()
	sn.lane_id = lane_id
	sn.s = s
	sn.point = point
	sn.distance = distance
	sn.heading_dot = dot_val
	return sn


func _collect_near_candidates(at: Vector3, mode: Route.Mode, reach: float) -> Dictionary:
	var best: Dictionary = {} # lane_id -> point_index
	var best_d: Dictionary = {} # lane_id -> dist_sq
	var span: int = ceili(reach / CELL_SIZE)
	var home := Vector2i(floori(at.x / CELL_SIZE), floori(at.z / CELL_SIZE))
	for cx: int in range(home.x - span, home.x + span + 1):
		for cz: int in range(home.y - span, home.y + span + 1):
			for code: int in _cells.get(Vector2i(cx, cz), PackedInt32Array()):
				var lid: int = code >> 16
				if not is_lane_allowed(lid, mode):
					continue
				var idx: int = code & 0xffff
				var p: Vector3 = net.lanes[lid].points[idx]
				var d_sq: float = (p.x - at.x) * (p.x - at.x) + (p.z - at.z) * (p.z - at.z)
				if not best_d.has(lid) or d_sq < float(best_d[lid]):
					best_d[lid] = d_sq
					best[lid] = idx
	return best


func _project_near(lane_id: int, index: int, at: Vector3) -> Dictionary:
	var lane: RoadNet.Lane = net.lanes[lane_id]
	var h: Vector3 = lane.heading(index * lane.step)
	var s: float = clampf(index * lane.step + (at - lane.points[index]).dot(h), 0.0, lane.length)
	var on: Vector3 = lane.point(s)
	var dx: float = at.x - on.x
	var dz: float = at.z - on.z
	return {"s": s, "distance": sqrt(dx * dx + dz * dz)}
