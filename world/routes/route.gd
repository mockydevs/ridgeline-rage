class_name Route
extends RefCounted
## A computed route along RoadNet lanes, with polyline geometry, turn instructions, stop order and
## vehicle progress lookup.

enum Mode { FASTEST, SCENIC, TARMAC_ONLY, OFF_ROAD } ## OFF_ROAD: dirt wherever it leads there

enum TurnKind {
	DEPART,
	STRAIGHT,
	SLIGHT_LEFT,
	LEFT,
	SHARP_LEFT,
	SLIGHT_RIGHT,
	RIGHT,
	SHARP_RIGHT,
	U_TURN,
	ARRIVE,
}


class Segment extends RefCounted:
	var lane_id: int = -1
	var s_start: float = 0.0
	var s_end: float = 0.0
	var kind: StringName = &""
	var is_connector: bool = false
	var is_turnback: bool = false
	var is_mid_u_turn: bool = false
	var distance: float = 0.0 ## m along this segment
	var time_s: float = 0.0 ## estimated driving time, s
	var cost: float = 0.0 ## search objective cost
	var route_start_dist: float = 0.0
	var route_start_time: float = 0.0
	var polyline_start: int = 0
	var polyline_end: int = 0

	func contains_distance(d: float) -> bool:
		return d >= route_start_dist and d <= route_start_dist + distance


class Turn extends RefCounted:
	var kind: TurnKind = TurnKind.STRAIGHT
	var distance: float = 0.0 ## m from start of route to this turn
	var at: Vector3 = Vector3.ZERO
	var angle_rad: float = 0.0 ## positive = right, negative = left
	var road_kind: StringName = &""
	var segment_index: int = -1
	var stop_index: int = -1 ## index into Route.stops when stopping here, else -1
	var text: String = ""


class Progress extends RefCounted:
	var on_route: bool = false
	var off_route: bool = true
	var off_route_distance: float = INF ## horizontal distance to route polyline, m
	var route_distance: float = 0.0 ## m travelled from route start
	var remaining_distance: float = 0.0 ## m left to destination
	var remaining_time_s: float = 0.0 ## s of driving left
	var segment_index: int = -1
	var lane_id: int = -1
	var lane_s: float = 0.0
	var closest_point: Vector3 = Vector3.ZERO
	var route_heading: Vector3 = Vector3.ZERO
	var wrong_way: bool = false
	var next_turn: Turn = null
	var distance_to_next_turn: float = 0.0
	var reached_end: bool = false


var valid: bool = false
var mode: Mode = Mode.FASTEST
var length: float = 0.0 ## total distance, m
var time_s: float = 0.0 ## total driving time, s
var cost: float = 0.0 ## total search objective cost
var stop_minutes: float = 0.0 ## planned minutes spent at Place stops
var segments: Array[Segment] = []
var points: PackedVector3Array = PackedVector3Array()
var point_distances: PackedFloat32Array = PackedFloat32Array()
var point_times: PackedFloat32Array = PackedFloat32Array()
var point_segments: PackedInt32Array = PackedInt32Array()
var turns: Array[Turn] = []
var stops: Array[Vector3] = [] ## ordered stop positions visited between start and goal
var stop_order: PackedInt32Array = PackedInt32Array() ## indices into the caller's stop array
var stop_distances: PackedFloat32Array = PackedFloat32Array() ## route distance at each ordered stop
var start_lane: int = -1
var start_s: float = 0.0
var end_lane: int = -1
var end_s: float = 0.0
var failure_reason: String = ""
var search_usec: int = 0


func total_time_with_stops_s() -> float:
	return time_s + stop_minutes * 60.0


func point_at(distance: float) -> Vector3:
	if points.is_empty():
		return Vector3.ZERO
	if points.size() == 1 or distance <= 0.0:
		return points[0]
	if distance >= length:
		return points[-1]
	var idx: int = _find_vertex(distance)
	var d0: float = point_distances[idx]
	var d1: float = point_distances[idx + 1]
	var span: float = maxf(d1 - d0, 0.0001)
	var t: float = clampf((distance - d0) / span, 0.0, 1.0)
	return points[idx].lerp(points[idx + 1], t)


func heading_at(distance: float) -> Vector3:
	if points.size() < 2:
		return Vector3.FORWARD
	var idx: int = _find_vertex(clampf(distance, 0.0, length))
	var d: Vector3 = points[idx + 1] - points[idx]
	d.y = 0.0
	if d.length_squared() < 0.000001:
		# Fall back to neighbouring vertices across a zero-length join.
		for k: int in range(idx + 1, points.size() - 1):
			var fwd: Vector3 = points[k + 1] - points[k]
			fwd.y = 0.0
			if fwd.length_squared() > 0.000001:
				return fwd.normalized()
		for k: int in range(idx - 1, -1, -1):
			var back: Vector3 = points[k + 1] - points[k]
			back.y = 0.0
			if back.length_squared() > 0.000001:
				return back.normalized()
		return Vector3.FORWARD
	return d.normalized()


func time_at(distance: float) -> float:
	if point_times.is_empty():
		return 0.0
	if point_times.size() == 1 or distance <= 0.0:
		return point_times[0]
	if distance >= length:
		return point_times[-1]
	var idx: int = _find_vertex(distance)
	var d0: float = point_distances[idx]
	var d1: float = point_distances[idx + 1]
	var span: float = maxf(d1 - d0, 0.0001)
	var t: float = clampf((distance - d0) / span, 0.0, 1.0)
	return lerpf(point_times[idx], point_times[idx + 1], t)


func next_turn_after(distance: float) -> Turn:
	for turn: Turn in turns:
		if turn.kind == TurnKind.DEPART:
			continue
		if turn.distance >= distance - 0.5:
			return turn
	return turns[-1] if not turns.is_empty() else null


## Skips tiny immediate connector turns (e.g. a 9 m roundabout entry) when a clearer turn follows
## within min_connector_m metres, keeping stops and arrival untouched.
func next_clear_turn_after(distance: float, min_connector_m: float = 22.0) -> Turn:
	var first: Turn = null
	for turn: Turn in turns:
		if turn.kind == TurnKind.DEPART:
			continue
		if turn.distance < distance - 0.5:
			continue
		if first == null:
			first = turn
			if turn.kind == TurnKind.ARRIVE or turn.stop_index >= 0:
				return turn
			var seg_is_conn: bool = turn.segment_index >= 0 and turn.segment_index < segments.size() and segments[turn.segment_index].is_connector
			if not seg_is_conn or (turn.distance - distance) > min_connector_m:
				return turn
			continue
		if (turn.distance - first.distance) <= min_connector_m:
			return turn
		return first
	return first if first != null else (turns[-1] if not turns.is_empty() else null)


func upcoming_turns(distance: float, count: int = 3) -> Array[Turn]:
	var result: Array[Turn] = []
	for turn: Turn in turns:
		if turn.kind == TurnKind.DEPART:
			continue
		if turn.distance >= distance - 0.5:
			result.append(turn)
			if result.size() >= count:
				break
	return result


## Projects a vehicle position (and optional level heading) onto the route polyline.
## When hint_distance >= 0, matches near the expected progress break ties on overlapping routes.
func progress(at: Vector3, heading: Vector3 = Vector3.ZERO, off_route_m: float = 20.0,
		hint_distance: float = -1.0, arrive_radius_m: float = 12.0) -> Progress:
	var out := Progress.new()
	if not valid or points.is_empty():
		return out
	if points.size() == 1:
		var dx: float = at.x - points[0].x
		var dz: float = at.z - points[0].z
		var dist: float = sqrt(dx * dx + dz * dz)
		out.off_route_distance = dist
		out.closest_point = points[0]
		out.on_route = dist <= off_route_m
		out.off_route = not out.on_route
		out.reached_end = dist <= arrive_radius_m
		out.segment_index = 0 if not segments.is_empty() else -1
		if not segments.is_empty():
			out.lane_id = segments[0].lane_id
			out.lane_s = segments[0].s_start
		out.next_turn = next_turn_after(0.0)
		return out

	var flat_heading := Vector2(heading.x, heading.z)
	var has_heading: bool = flat_heading.length_squared() > 0.01
	if has_heading:
		flat_heading = flat_heading.normalized()

	var best_score: float = INF
	var best_dist: float = INF
	var best_route_d: float = 0.0
	var best_seg: int = 0
	var best_point: Vector3 = points[0]
	var best_dir := Vector2.ZERO
	var best_dot: float = 1.0

	var hx: float = at.x
	var hz: float = at.z
	var seg_count: int = points.size() - 1
	var lo: int = 0
	var hi: int = seg_count
	var used_window: bool = false
	if hint_distance >= 0.0 and seg_count > 160:
		var center: int = _find_vertex(clampf(hint_distance, 0.0, length))
		lo = maxi(center - 80, 0)
		hi = mini(center + 80, seg_count)
		used_window = true
	for pass_idx: int in 2:
		if pass_idx == 1:
			if not used_window or best_dist <= off_route_m:
				break
			lo = 0
			hi = seg_count
		for i: int in range(lo, hi):
			var a: Vector3 = points[i]
			var b: Vector3 = points[i + 1]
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
			var dist_sq: float = dx * dx + dz * dz
			var dist: float = sqrt(dist_sq)
			var route_d: float = lerpf(point_distances[i], point_distances[i + 1], t)

			var score: float = dist
			var dir_vec := Vector2.ZERO
			var dot_val: float = 1.0
			if has_heading and ab_len_sq > 0.000001:
				var inv_len: float = 1.0 / sqrt(ab_len_sq)
				dir_vec = Vector2(abx * inv_len, abz * inv_len)
				dot_val = dir_vec.dot(flat_heading)
				# Favour the side of a two-way road travelling in the same direction.
				if dist <= off_route_m:
					score += (1.0 - dot_val) * 6.0
			if hint_distance >= 0.0 and dist <= off_route_m:
				var delta_d: float = route_d - hint_distance
				if delta_d < -5.0:
					score += minf(-delta_d * 0.05, 8.0)
				elif delta_d > 0.0:
					score += minf(delta_d * 0.01, 4.0)

			if score < best_score:
				best_score = score
				best_dist = dist
				best_route_d = route_d
				best_seg = point_segments[i + 1]
				best_point = a.lerp(b, t)
				best_dir = dir_vec
				best_dot = dot_val

	out.off_route_distance = best_dist
	out.route_distance = clampf(best_route_d, 0.0, length)
	out.remaining_distance = maxf(length - out.route_distance, 0.0)
	out.remaining_time_s = maxf(time_s - time_at(out.route_distance), 0.0)
	out.segment_index = best_seg
	out.closest_point = best_point
	if best_dir.length_squared() > 0.01:
		out.route_heading = Vector3(best_dir.x, 0.0, best_dir.y)
	else:
		out.route_heading = heading_at(out.route_distance)
	out.wrong_way = has_heading and best_dist <= off_route_m and best_dot < -0.5
	out.on_route = best_dist <= off_route_m
	out.off_route = not out.on_route
	var seg: Segment = segments[best_seg]
	out.lane_id = seg.lane_id
	var seg_frac: float = clampf((out.route_distance - seg.route_start_dist) / maxf(seg.distance, 0.0001), 0.0, 1.0)
	out.lane_s = lerpf(seg.s_start, seg.s_end, seg_frac)
	out.reached_end = out.remaining_distance <= arrive_radius_m and best_dist <= maxf(off_route_m, arrive_radius_m)
	out.next_turn = next_turn_after(out.route_distance)
	if out.next_turn != null:
		out.distance_to_next_turn = maxf(out.next_turn.distance - out.route_distance, 0.0)
	return out


func _find_vertex(distance: float) -> int:
	var lo: int = 0
	var hi: int = point_distances.size() - 2
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if point_distances[mid + 1] < distance:
			lo = mid + 1
		else:
			hi = mid
	return lo
