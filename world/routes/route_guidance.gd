class_name RouteGuidance
extends RefCounted
## Active navigation state sitting on top of RouteFinder: destination, stops (always kept in best
## order), mode, fast per-frame progress tracking, arrival detection, and rate-limited rerouting
## when leaving the route.

signal route_changed

const PICK_SNAP_REACH: float = 100.0 ## m: forgiving click radius on the map screen
const START_SNAP_REACH: float = 120.0 ## m: when the player starts off-road
const OFF_ROUTE_M: float = 22.0 ## m sideways from the route line before counting as off-route
const LOST_M: float = 150.0 ## m from the line up to which somebody in the open is led back to it rather than another way
const OFF_ROUTE_REROUTE_S: float = 0.6 ## s off route before triggering a new search (< 2 s total)
const WRONG_WAY_REROUTE_S: float = 0.9 ## s going the wrong way before triggering a new search
const MIN_REROUTE_INTERVAL_S: float = 1.0 ## never more than one automatic search a second
const ARRIVE_RADIUS_M: float = 18.0 ## m
const SIGHT_VISIT_M: float = 60.0 ## m: a sight has been seen from there
const SIGHT_DETOUR := Vector2(1.9, 3600.0) ## the scenic way may be so many times as long as without a sight, and m more
const STOP_VISIT_RADIUS_M: float = 18.0 ## m: marks an intermediate stop visited automatically
const LOCAL_WINDOW: int = 28 ## vertices searched before falling back to a full scan
const FULL_SCAN_INTERVAL_S: float = 0.35 ## periodic sanity check on overlapping routes

var finder: RouteFinder = null
var mode: Route.Mode = Route.Mode.FASTEST
var has_destination: bool = false
var destination: Vector3 = Vector3.ZERO
var stops: Array[Vector3] = [] ## unordered picks; route.stop_order gives optimal order
var sights: Array[Place] = [] ## places worth going past; the scenic way does where it is not too far
var route: Route = null
var progress: Route.Progress = null
var status: StringName = &"" ## &"", &"off_road", &"no_route", &"no_tarmac", &"rerouting", &"arrived"
var reroute_count: int = 0
var arrived_at_s: float = -100.0
var last_update_usec: int = 0

var _past: Array[Place] = [] ## the sights that this route goes past
var _off_route_since: float = -1.0
var _wrong_way_since: float = -1.0
var _last_search_s: float = -10.0
var _cursor_vertex: int = 0
var _last_full_scan_s: float = -10.0
var _last_start_pos: Vector3 = Vector3.ZERO
var _last_start_heading: Vector3 = Vector3.FORWARD


func _init(p_net: RoadNet = null) -> void:
	if p_net != null:
		setup(p_net)


func setup(p_net: RoadNet) -> void:
	finder = RouteFinder.new(p_net)
	# Town and country junctions often benefit from allowing U-turns only where sensible;
	# defaults match RouteFinder.
	clear()


func has_route() -> bool:
	return route != null and route.valid


## First pick sets the destination; subsequent picks add an intermediate stop in the best order.
func pick_at(world_pos: Vector3, start_pos: Vector3, start_heading: Vector3, now_s: float = -1.0) -> bool:
	if not has_destination:
		return set_destination_at(world_pos, start_pos, start_heading, now_s)
	return add_stop_at(world_pos, start_pos, start_heading, now_s)


func set_destination_at(world_pos: Vector3, start_pos: Vector3, start_heading: Vector3, now_s: float = -1.0) -> bool:
	if finder == null:
		status = &"no_route"
		route_changed.emit()
		return false
	var snapped: Dictionary = finder.snap(world_pos, Vector3.ZERO, mode, PICK_SNAP_REACH)
	if snapped.is_empty():
		status = &"off_road"
		route_changed.emit()
		return false
	has_destination = true
	destination = snapped["point"]
	_last_start_pos = start_pos
	_last_start_heading = start_heading
	return _compute(start_pos, start_heading, now_s)


func add_stop_at(world_pos: Vector3, start_pos: Vector3, start_heading: Vector3, now_s: float = -1.0) -> bool:
	if finder == null:
		status = &"no_route"
		route_changed.emit()
		return false
	var snapped: Dictionary = finder.snap(world_pos, Vector3.ZERO, mode, PICK_SNAP_REACH)
	if snapped.is_empty():
		status = &"off_road"
		route_changed.emit()
		return false
	if not has_destination:
		has_destination = true
		destination = snapped["point"]
	else:
		stops.append(snapped["point"])
	_last_start_pos = start_pos
	_last_start_heading = start_heading
	var ok: bool = _compute(start_pos, start_heading, now_s)
	if not ok and not stops.is_empty():
		# Keep the previous valid route instead of leaving an unreachable stop stuck in the list.
		stops.pop_back()
		var prev_status: StringName = status
		_compute(start_pos, start_heading, now_s)
		status = prev_status
		route_changed.emit()
	return ok


## Removes a stop by its index in the raw `stops` array (use `ordered_stop_indices()` for UI order).
func remove_stop(raw_index: int, start_pos: Vector3, start_heading: Vector3, now_s: float = -1.0) -> void:
	if raw_index < 0 or raw_index >= stops.size():
		return
	stops.remove_at(raw_index)
	if has_destination:
		_compute(start_pos, start_heading, now_s)
	else:
		route_changed.emit()


## Removes a stop by its position in the optimised route order (as listed in the side panel).
func remove_ordered_stop(order_position: int, start_pos: Vector3, start_heading: Vector3, now_s: float = -1.0) -> void:
	var ordered: PackedInt32Array = ordered_stop_indices()
	if order_position < 0 or order_position >= ordered.size():
		return
	remove_stop(ordered[order_position], start_pos, start_heading, now_s)


func ordered_stop_indices() -> PackedInt32Array:
	if route != null and route.valid and route.stop_order.size() == stops.size() + _past.size():
		var own := PackedInt32Array()
		for index: int in route.stop_order:
			if index < stops.size(): # the others are sights on the way
				own.append(index)
		return own
	var seq := PackedInt32Array()
	for i: int in stops.size():
		seq.append(i)
	return seq


func set_mode(new_mode: Route.Mode, start_pos: Vector3, start_heading: Vector3, now_s: float = -1.0) -> void:
	if mode == new_mode:
		return
	mode = new_mode
	if has_destination:
		_compute(start_pos, start_heading, now_s)
	else:
		route_changed.emit()


func clear() -> void:
	has_destination = false
	destination = Vector3.ZERO
	stops.clear()
	_past.clear()
	route = null
	progress = null
	status = &""
	_off_route_since = -1.0
	_wrong_way_since = -1.0
	_cursor_vertex = 0
	route_changed.emit()


func recompute(start_pos: Vector3, start_heading: Vector3, now_s: float = -1.0) -> bool:
	if not has_destination:
		clear()
		return false
	return _compute(start_pos, start_heading, now_s)


## Lightweight per-frame guidance update. Uses a local polyline window so typical frames cost
## well under 0.05 ms even on city-scale networks like Kisumu. Automatic reroutes happen within
## ~0.6-1.0 s of leaving the route and never more than once per MIN_REROUTE_INTERVAL_S (1.0 s).
func update(pos: Vector3, heading: Vector3, now_s: float) -> void:
	var t0: int = Time.get_ticks_usec()
	_last_start_pos = pos
	_last_start_heading = heading
	if not has_destination or finder == null:
		last_update_usec = Time.get_ticks_usec() - t0
		return

	if not has_route():
		# Retry failed route only if at least MIN_REROUTE_INTERVAL_S passed and caller requested via mode/pick.
		last_update_usec = Time.get_ticks_usec() - t0
		return

	# Check arrival at destination.
	var dx_goal: float = pos.x - destination.x
	var dz_goal: float = pos.z - destination.z
	if stops.is_empty() and dx_goal * dx_goal + dz_goal * dz_goal <= ARRIVE_RADIUS_M * ARRIVE_RADIUS_M:
		arrived_at_s = now_s
		clear()
		status = &"arrived"
		route_changed.emit()
		last_update_usec = Time.get_ticks_usec() - t0
		return

	# Check if we just passed an intermediate stop so reroutes don't send us back to it.
	for i: int in range(stops.size() - 1, -1, -1):
		var sp: Vector3 = stops[i]
		var sdx: float = pos.x - sp.x
		var sdz: float = pos.z - sp.z
		if sdx * sdx + sdz * sdz <= STOP_VISIT_RADIUS_M * STOP_VISIT_RADIUS_M:
			stops.remove_at(i)
			route_changed.emit()
			# Recompute only if we still have stops or a non-empty remainder; progress will keep tracking.

	for i: int in range(_past.size() - 1, -1, -1):
		if Vector2(pos.x - _past[i].position.x, pos.z - _past[i].position.z).length() < SIGHT_VISIT_M:
			_past.remove_at(i)

	var prog: Route.Progress = _fast_progress(pos, heading, now_s)
	progress = prog

	if prog.reached_end and stops.is_empty():
		arrived_at_s = now_s
		clear()
		status = &"arrived"
		route_changed.emit()
		last_update_usec = Time.get_ticks_usec() - t0
		return

	var off: bool = prog.off_route
	var wrong: bool = prog.wrong_way
	if off:
		if _off_route_since < 0.0:
			_off_route_since = now_s
	else:
		_off_route_since = -1.0

	if wrong:
		if _wrong_way_since < 0.0:
			_wrong_way_since = now_s
	else:
		_wrong_way_since = -1.0

	if now_s < _last_search_s:
		_last_search_s = now_s - MIN_REROUTE_INTERVAL_S
	var off_long: bool = _off_route_since >= 0.0 and (now_s - _off_route_since) >= OFF_ROUTE_REROUTE_S
	var wrong_long: bool = _wrong_way_since >= 0.0 and (now_s - _wrong_way_since) >= WRONG_WAY_REROUTE_S
	var cooldown_ok: bool = (now_s - _last_search_s) >= MIN_REROUTE_INTERVAL_S

	# On trails and tracks, beside every road, after a fall for one: the line stays where it is, to be found again.
	var rough: bool = mode == Route.Mode.OFF_ROAD or prog.segment_index >= 0 and prog.segment_index < route.segments.size() \
			and NavNet.SMALL.has(route.segments[prog.segment_index].kind)
	if rough and off_long and cooldown_ok and prog.off_route_distance < LOST_M \
			and finder.snap(pos, Vector3.ZERO, mode, OFF_ROUTE_M).is_empty():
		off_long = false
		wrong_long = false
	if (off_long or wrong_long) and cooldown_ok:
		status = &"rerouting"
		reroute_count += 1
		_last_search_s = now_s
		var new_route: Route = finder.reroute(pos, heading, destination, Vector3.ZERO, mode, _with_stops(_past), false,
				RouteFinder.REROUTE_SNAP_REACH)
		if new_route != null and new_route.valid:
			route = new_route
			_cursor_vertex = 0
			_last_full_scan_s = now_s
			_off_route_since = -1.0
			_wrong_way_since = -1.0
			status = &""
			progress = _fast_progress(pos, heading, now_s)
		else:
			status = &"no_tarmac" if mode == Route.Mode.TARMAC_ONLY else &"no_route"
		route_changed.emit()
	elif off or wrong:
		if status == &"" and wrong:
			status = &"wrong_way"
		elif status == &"" and off_long:
			status = &"rerouting"
	else:
		if status == &"wrong_way" or status == &"rerouting":
			status = &""

	last_update_usec = Time.get_ticks_usec() - t0


func _compute(start_pos: Vector3, start_heading: Vector3, now_s: float) -> bool:
	if finder == null or not has_destination:
		return false
	if now_s >= 0.0:
		_last_search_s = now_s
	_off_route_since = -1.0
	_wrong_way_since = -1.0
	_cursor_vertex = 0
	var found: Route = finder.find_route_with_stops(start_pos, start_heading, stops, destination,
			Vector3.ZERO, mode, false, START_SNAP_REACH)
	if not found.valid:
		# Try once without start heading constraint (e.g. parked sideways or reversing at spawn).
		found = finder.find_route_with_stops(start_pos, Vector3.ZERO, stops, destination,
				Vector3.ZERO, mode, false, START_SNAP_REACH)
	_past.clear()
	if found.valid and mode == Route.Mode.SCENIC:
		found = _past_sights(found, start_pos, start_heading)
	route = found
	if found.valid:
		status = &""
		progress = _fast_progress(start_pos, start_heading, now_s if now_s >= 0.0 else 0.0)
	else:
		progress = null
		status = &"no_tarmac" if mode == Route.Mode.TARMAC_ONLY else &"no_route"
	route_changed.emit()
	return found.valid


## The same journey past as many of the sights as it can take in without going too far round.
func _past_sights(plain: Route, start_pos: Vector3, start_heading: Vector3) -> Route:
	var best: Route = plain
	var most: float = minf(plain.length * SIGHT_DETOUR.x, plain.length + SIGHT_DETOUR.y)
	for sight: Place in sights:
		var at := Vector2(sight.position.x, sight.position.z)
		if at.distance_to(Vector2(start_pos.x, start_pos.z)) < SIGHT_VISIT_M * 2.0 or at.distance_to(Vector2(destination.x, destination.z)) < SIGHT_VISIT_M:
			continue
		var with: Array[Place] = _past.duplicate()
		with.append(sight)
		var found: Route = finder.find_route_with_stops(start_pos, start_heading, _with_stops(with), destination,
				Vector3.ZERO, mode, false, START_SNAP_REACH)
		if found.valid and found.length <= most:
			best = found
			_past = with
	return best


func _with_stops(places: Array[Place]) -> Array:
	var all: Array = []
	all.append_array(stops)
	all.append_array(places)
	return all


func _fast_progress(at: Vector3, heading: Vector3, now_s: float) -> Route.Progress:
	if route == null or not route.valid or route.points.size() < 2:
		return Route.Progress.new()

	var pts: PackedVector3Array = route.points
	var seg_count: int = pts.size() - 1
	var do_full: bool = (now_s - _last_full_scan_s) >= FULL_SCAN_INTERVAL_S or _cursor_vertex >= seg_count
	var lo: int = 0 if do_full else maxi(_cursor_vertex - 6, 0)
	var hi: int = seg_count if do_full else mini(_cursor_vertex + LOCAL_WINDOW, seg_count)

	var best: Dictionary = _scan_range(pts, at, heading, lo, hi)
	if float(best["dist"]) > OFF_ROUTE_M and not do_full:
		best = _scan_range(pts, at, heading, 0, seg_count)
		_last_full_scan_s = now_s
	elif do_full:
		_last_full_scan_s = now_s

	var idx: int = int(best["idx"])
	var dist: float = float(best["dist"])
	var route_d: float = clampf(float(best["route_d"]), 0.0, route.length)
	_cursor_vertex = idx

	var out := Route.Progress.new()
	out.off_route_distance = dist
	out.route_distance = route_d
	out.remaining_distance = maxf(route.length - route_d, 0.0)
	out.remaining_time_s = maxf(route.time_s - route.time_at(route_d), 0.0)
	var seg_idx: int = route.point_segments[idx + 1]
	out.segment_index = seg_idx
	out.closest_point = best["point"]
	var best_dir: Vector2 = best["dir"]
	out.route_heading = Vector3(best_dir.x, 0.0, best_dir.y) if best_dir.length_squared() > 0.01 else route.heading_at(route_d)
	out.wrong_way = bool(best["has_heading"]) and dist <= OFF_ROUTE_M and float(best["dot"]) < -0.5
	out.on_route = dist <= OFF_ROUTE_M
	out.off_route = not out.on_route
	var seg: Route.Segment = route.segments[seg_idx]
	out.lane_id = seg.lane_id
	var seg_frac: float = clampf((route_d - seg.route_start_dist) / maxf(seg.distance, 0.0001), 0.0, 1.0)
	out.lane_s = lerpf(seg.s_start, seg.s_end, seg_frac)
	out.reached_end = out.remaining_distance <= ARRIVE_RADIUS_M and dist <= maxf(OFF_ROUTE_M, ARRIVE_RADIUS_M)
	out.next_turn = route.next_clear_turn_after(route_d)
	if out.next_turn != null:
		out.distance_to_next_turn = maxf(out.next_turn.distance - route_d, 0.0)
	return out


func _scan_range(pts: PackedVector3Array, at: Vector3, heading: Vector3, lo: int, hi: int) -> Dictionary:
	var dists: PackedFloat32Array = route.point_distances
	var flat_heading := Vector2(heading.x, heading.z)
	var has_heading: bool = flat_heading.length_squared() > 0.01
	if has_heading:
		flat_heading = flat_heading.normalized()
	var hx: float = at.x
	var hz: float = at.z
	var best_score: float = INF
	var best_dist: float = INF
	var best_route_d: float = 0.0
	var best_idx: int = lo
	var best_point: Vector3 = pts[lo]
	var best_dir := Vector2.ZERO
	var best_dot: float = 1.0

	for i: int in range(lo, hi):
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var abx: float = b.x - a.x
		var abz: float = b.z - a.z
		var ab_len_sq: float = abx * abx + abz * abz
		var t: float = 0.0
		if ab_len_sq > 0.000001:
			t = clampf(((hx - a.x) * abx + (hz - a.z) * abz) / ab_len_sq, 0.0, 1.0)
		var px: float = a.x + abx * t
		var pz: float = a.z + abz * t
		var dx: float = hx - px
		var dz: float = hz - pz
		var d: float = sqrt(dx * dx + dz * dz)
		var score: float = d
		var dir_vec := Vector2.ZERO
		var dot_val: float = 1.0
		if has_heading and ab_len_sq > 0.000001:
			var inv_len: float = 1.0 / sqrt(ab_len_sq)
			dir_vec = Vector2(abx * inv_len, abz * inv_len)
			dot_val = dir_vec.dot(flat_heading)
			if d <= OFF_ROUTE_M:
				score += (1.0 - dot_val) * 6.0
		if score < best_score:
			best_score = score
			best_dist = d
			best_route_d = lerpf(dists[i], dists[i + 1], t)
			best_idx = i
			best_point = Vector3(px, lerpf(a.y, b.y, t), pz)
			best_dir = dir_vec
			best_dot = dot_val

	return {
		"idx": best_idx,
		"dist": best_dist,
		"route_d": best_route_d,
		"point": best_point,
		"dir": best_dir,
		"dot": best_dot,
		"has_heading": has_heading,
	}
