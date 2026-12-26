class_name RoadsidePlaces
extends Node3D
## Places the RoadsideDetail props along the roads and tracks of country maps:
## mileposts beside tarmac, culvert guards at dips, brown roadbook signs before
## viewpoints/gates/track junctions, benches looking at views, and a few props
## tucked beside roadside buildings (never in a doorway). All deterministic.

const SEED: int = 202607
const CELL: float = 32.0
const EDGE_MARGIN: float = 28.0
const VIEW_DISTANCE: float = 360.0
const BATCH_CELL: float = 200.0 ## keeps MultiMesh AABBs local so visibility_range_end never hides nearby props
const FOOT_SINK: float = 0.015 ## seats feet without exceeding the 5 cm ground check

## Half-widths in metres (max of Mai Mahiu and RegionMap bake tables).
const ROAD_HALF: Dictionary = {
	&"trunk": 4.6,
	&"trunk_link": 3.0,
	&"primary": 4.0,
	&"secondary": 3.4,
	&"tertiary": 3.4,
	&"unclassified": 2.8,
	&"residential": 2.6,
	&"service": 2.0,
	&"track": 1.8,
	&"rail": 3.2,
}
const PAVED_KINDS: Array[StringName] = [&"trunk", &"trunk_link", &"primary", &"secondary", &"tertiary"]
const COUNTRY_KINDS: Array[StringName] = [&"trunk", &"trunk_link", &"primary", &"secondary", &"tertiary", &"unclassified", &"track"]
const BUILDING_ROAD_KINDS: Array[StringName] = [&"trunk", &"trunk_link", &"primary", &"secondary", &"tertiary", &"unclassified", &"track", &"residential", &"service"]

const FOOTPRINT_RADIUS: Dictionary = {
	&"bench": 1.05,
	&"plastic_chair": 0.45,
	&"milepost": 0.35,
	&"culvert": 0.70,
	&"tyre_stack": 0.58,
	&"water_tank": 1.25,
	&"handcart": 1.35,
	&"roadbook_sign": 0.42,
	&"chai_tin": 0.20,
}
const BASE_HALF: Dictionary = {
	&"bench": Vector2(0.83, 0.22),
	&"plastic_chair": Vector2(0.25, 0.24),
	&"milepost": Vector2(0.19, 0.12),
	&"culvert": Vector2(0.58, 0.21),
	&"tyre_stack": Vector2(0.35, 0.35),
	&"water_tank": Vector2(1.00, 1.00),
	&"handcart": Vector2(0.58, 0.85),
	&"roadbook_sign": Vector2(0.18, 0.18),
	&"chai_tin": Vector2(0.09, 0.09),
}
const TILT_FACTOR: Dictionary = {
	&"bench": 1.0,
	&"plastic_chair": 1.0,
	&"milepost": 0.0,
	&"culvert": 0.85,
	&"tyre_stack": 1.0,
	&"water_tank": 0.75,
	&"handcart": 1.0,
	&"roadbook_sign": 0.0,
	&"chai_tin": 1.0,
}
const MAX_SLOPE_DEG: Dictionary = {
	&"bench": 18.0,
	&"plastic_chair": 18.0,
	&"milepost": 26.0,
	&"culvert": 28.0,
	&"tyre_stack": 18.0,
	&"water_tank": 12.0,
	&"handcart": 16.0,
	&"roadbook_sign": 26.0,
	&"chai_tin": 20.0,
}

const MILEPOST_STEP: float = 1000.0
const MILEPOST_OFFSET: float = 1.2 ## m outside tarmac edge
const CULVERT_OFFSET: float = 0.95 ## m outside road edge
const CULVERT_GAP: float = 140.0
const CULVERT_MAX_PAIRS: int = 8
const SIGN_BEFORE: float = 60.0 ## m before viewpoint, gate or junction
const SIGN_OFFSET: float = 1.15 ## m outside road edge
const SIGN_GAP: float = 180.0
const SIGN_MAX: int = 10
const VIEW_GAP: float = 200.0
const VIEW_MAX: int = 4
const BUILDING_CLEAR: float = 5.4 ## m from any building centre
const BUILDING_GROUP_GAP: float = 160.0
const BUILDING_MAX_GROUPS: int = 8
const GATE_CLEAR: float = 26.0 ## leaves room for ParkGate's own yard
const CORNER_TOLERANCE: float = 0.11 ## m max vertical mismatch at base corners
const VIEW_ZONE_WORDS: Array[String] = ["rim", "view", "overlook", "shelf", "scarp", "dam", "pools"]

var placed: Array[Dictionary] = [] ## entries: {kind, transform, role, ...}
var build_ms: float = 0.0
var place_ms: float = 0.0
var detail_ms: float = 0.0

var _map: Node3D
var _height_fn: Callable
var _half_extent: Vector2 = Vector2(2048.0, 2048.0)
var _roads: Array[Dictionary] = [] ## {id, kind, half, paved, pts, cum, length}
var _seg_a: PackedVector2Array = PackedVector2Array()
var _seg_b: PackedVector2Array = PackedVector2Array()
var _seg_half: PackedFloat32Array = PackedFloat32Array()
var _seg_rid: PackedInt32Array = PackedInt32Array()
var _seg_s0: PackedFloat32Array = PackedFloat32Array()
var _seg_s1: PackedFloat32Array = PackedFloat32Array()
var _seg_grid: Dictionary = {} ## Vector2i -> Array of segment indices
var _buildings: PackedVector2Array = PackedVector2Array()
var _building_grid: Dictionary = {} ## Vector2i -> PackedVector2Array
var _ponds: Array[Dictionary] = [] ## {ring: PackedVector2Array, bounds: Rect2, centre: Vector2}
var _gate_pos: Vector2 = Vector2.INF
var _gate_dir: Vector2 = Vector2.ZERO
var _prop_grid: Dictionary = {} ## Vector2i -> Array[Dictionary] of {pos: Vector2, r: float}
var _sign_spots: PackedVector2Array = PackedVector2Array()
var _view_spots: PackedVector2Array = PackedVector2Array()
var _rng := RandomNumberGenerator.new()


## One-line entry point called by country maps after ground and plants are ready.
static func put_on(map: Node3D) -> RoadsidePlaces:
	if map == null:
		return null
	var existing: Node = map.get_node_or_null(^"RoadsidePlaces")
	if existing is RoadsidePlaces:
		return existing as RoadsidePlaces
	var node := RoadsidePlaces.new()
	node.name = "RoadsidePlaces"
	map.add_child(node)
	node._populate(map)
	return node


func items_of(kind: StringName) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in placed:
		if entry[&"kind"] == kind:
			result.append(entry)
	return result


func summary() -> Dictionary:
	var counts: Dictionary = {}
	for entry: Dictionary in placed:
		var k: StringName = entry[&"kind"]
		counts[k] = int(counts.get(k, 0)) + 1
	return counts


func _populate(map: Node3D) -> void:
	var start_us: int = Time.get_ticks_usec()
	_map = map
	_rng.seed = SEED
	if map.has_method(&"ground"):
		_height_fn = map.call(&"ground")
	if map.has_method(&"extent"):
		var ext: Vector2 = map.call(&"extent")
		_half_extent = ext * 0.5
	_load_roads()
	_load_trails()
	_load_buildings()
	_load_ponds()
	_load_gate()

	_place_mileposts()
	_place_culverts()
	_place_gate_sign()
	_place_viewpoints()
	_place_junction_signs()
	_place_building_props()

	place_ms = float(Time.get_ticks_usec() - start_us) / 1000.0
	if not placed.is_empty():
		var detail_start: int = Time.get_ticks_usec()
		_build_cell_batches()
		detail_ms = float(Time.get_ticks_usec() - detail_start) / 1000.0
		_clear_plants()

	build_ms = float(Time.get_ticks_usec() - start_us) / 1000.0


## Groups props into local cells so each MultiMeshInstance3D stays centred near its instances.
func _build_cell_batches() -> void:
	var cells: Dictionary = {}
	for entry: Dictionary in placed:
		var xf: Transform3D = entry[&"transform"]
		var key := Vector2i(floori(xf.origin.x / BATCH_CELL), floori(xf.origin.z / BATCH_CELL))
		var list: Variant = cells.get(key)
		if list == null:
			cells[key] = [entry]
		else:
			(list as Array).append(entry)
	for key: Vector2i in cells:
		var group: Array = cells[key]
		var centre := Vector3.ZERO
		for entry: Dictionary in group:
			centre += (entry[&"transform"] as Transform3D).origin
		centre /= float(group.size())
		var local_items: Array[Dictionary] = []
		for entry: Dictionary in group:
			var xf: Transform3D = entry[&"transform"]
			local_items.append({
				&"kind": entry[&"kind"],
				&"transform": Transform3D(xf.basis, xf.origin - centre),
			})
		var detail := RoadsideDetail.new()
		detail.name = "Detail_%d_%d" % [key.x, key.y]
		detail.position = centre
		add_child(detail)
		detail.build_props(local_items, true, VIEW_DISTANCE)


# ---- Data Loading & Spatial Grids ----

func _load_roads() -> void:
	if not _map.has_method(&"roads"):
		return
	var raw_roads: Array = _map.call(&"roads")
	var rid: int = 0
	for raw: Variant in raw_roads:
		if not (raw is Dictionary):
			continue
		var rdict: Dictionary = raw
		var kind := StringName(String(rdict.get("kind", "")))
		var half: float = float(ROAD_HALF.get(kind, 0.0))
		if half <= 0.0:
			continue
		var raw_pts: Variant = rdict.get("points", [])
		if not (raw_pts is Array) or (raw_pts as Array).size() < 2:
			continue
		var pts := PackedVector2Array()
		for p: Variant in raw_pts as Array:
			var arr: Array = p
			var v := Vector2(float(arr[0]), float(arr[1]))
			if pts.is_empty() or pts[-1].distance_to(v) > 0.05:
				pts.append(v)
		if pts.size() < 2:
			continue
		var cum: PackedFloat32Array = _cum_lengths(pts)
		var road := {
			&"id": rid,
			&"kind": kind,
			&"half": half,
			&"paved": PAVED_KINDS.has(kind),
			&"pts": pts,
			&"cum": cum,
			&"length": cum[-1],
		}
		_roads.append(road)
		_index_polyline(pts, cum, half, rid)
		rid += 1


func _load_trails() -> void:
	var curves: Array[Curve3D] = []
	if _map.has_method(&"trail"):
		var main_trail: Variant = _map.call(&"trail")
		if main_trail is Curve3D:
			curves.append(main_trail as Curve3D)
	if _map.has_method(&"shortcuts"):
		var sc: Variant = _map.call(&"shortcuts")
		if sc is Array:
			for c: Variant in sc as Array:
				if c is Curve3D:
					curves.append(c as Curve3D)
	for n: int in curves.size():
		var curve: Curve3D = curves[n]
		var baked: PackedVector3Array = curve.get_baked_points()
		if baked.size() < 2:
			continue
		var pts := PackedVector2Array()
		for i: int in range(0, baked.size(), 4):
			pts.append(Vector2(baked[i].x, baked[i].z))
		var last := Vector2(baked[-1].x, baked[-1].z)
		if pts[-1].distance_to(last) > 0.2:
			pts.append(last)
		var half: float = 2.6 if n == 0 else 1.8
		var empty_cum := PackedFloat32Array()
		_index_polyline(pts, empty_cum, half, -100 - n)


func _load_buildings() -> void:
	var raw: Variant = []
	if _map.has_method(&"buildings"):
		raw = _map.call(&"buildings")
	else:
		var info: Variant = _map.get(&"_info")
		if info is Dictionary:
			raw = (info as Dictionary).get("buildings", [])
	if not (raw is Array):
		return
	for item: Variant in raw as Array:
		if item is Array and (item as Array).size() >= 2:
			var arr: Array = item
			var v := Vector2(float(arr[0]), float(arr[1]))
			_buildings.append(v)
			var key := _cell(v)
			var list: PackedVector2Array = _building_grid.get(key, PackedVector2Array())
			list.append(v)
			_building_grid[key] = list


func _load_ponds() -> void:
	if not _map.has_method(&"ponds"):
		return
	var raw: Variant = _map.call(&"ponds")
	if not (raw is Array):
		return
	for p: Variant in raw as Array:
		if not (p is Dictionary):
			continue
		var pd: Dictionary = p
		var ring: PackedVector2Array = pd.get("ring", PackedVector2Array())
		if ring.size() < 3:
			continue
		var lo: Vector2 = ring[0]
		var hi: Vector2 = ring[0]
		var sum := Vector2.ZERO
		for pt: Vector2 in ring:
			lo = lo.min(pt)
			hi = hi.max(pt)
			sum += pt
		_ponds.append({
			&"ring": ring,
			&"bounds": Rect2(lo, hi - lo).grow(4.0),
			&"centre": sum / float(ring.size()),
		})


func _load_gate() -> void:
	if not _map.has_method(&"park"):
		return
	var rules: Variant = _map.call(&"park")
	if not (rules is Dictionary):
		return
	var rd: Dictionary = rules
	if not rd.has("gate"):
		return
	var g: Array = rd["gate"]
	if g.size() >= 4:
		_gate_pos = Vector2(float(g[0]), float(g[1]))
		var d := Vector2(float(g[2]), float(g[3]))
		_gate_dir = d.normalized() if d.length_squared() > 0.0001 else Vector2.LEFT


func _index_polyline(pts: PackedVector2Array, cum: PackedFloat32Array, half: float, rid: int) -> void:
	var pad: float = half + 4.0
	var has_cum: bool = cum.size() == pts.size()
	# Merge nearly collinear 3 m segments so straight stretches take far fewer grid entries.
	var kept := PackedInt32Array()
	kept.append(0)
	var last_i: int = 0
	for i: int in range(1, pts.size() - 1):
		var a: Vector2 = pts[last_i]
		var b: Vector2 = pts[i + 1]
		var p: Vector2 = pts[i]
		var ab: Vector2 = b - a
		var len2: float = ab.length_squared()
		if len2 > 900.0: # split at most every 30 m for tight grid bounds
			kept.append(i)
			last_i = i
			continue
		var t: float = clampf((p - a).dot(ab) / maxf(len2, 0.0001), 0.0, 1.0)
		if p.distance_squared_to(a + ab * t) > 0.04: # > 0.20 m deviation
			kept.append(i)
			last_i = i
	kept.append(pts.size() - 1)
	var base_idx: int = _seg_a.size()
	var seg_count: int = kept.size() - 1
	_seg_a.resize(base_idx + seg_count)
	_seg_b.resize(base_idx + seg_count)
	_seg_half.resize(base_idx + seg_count)
	_seg_rid.resize(base_idx + seg_count)
	_seg_s0.resize(base_idx + seg_count)
	_seg_s1.resize(base_idx + seg_count)
	for i: int in seg_count:
		var idx: int = base_idx + i
		var ia: int = kept[i]
		var ib: int = kept[i + 1]
		var a: Vector2 = pts[ia]
		var b: Vector2 = pts[ib]
		_seg_a[idx] = a
		_seg_b[idx] = b
		_seg_half[idx] = half
		_seg_rid[idx] = rid
		_seg_s0[idx] = cum[ia] if has_cum else 0.0
		_seg_s1[idx] = cum[ib] if has_cum else 0.0
		var lo_x: int = floori((minf(a.x, b.x) - pad) / CELL)
		var hi_x: int = floori((maxf(a.x, b.x) + pad) / CELL)
		var lo_z: int = floori((minf(a.y, b.y) - pad) / CELL)
		var hi_z: int = floori((maxf(a.y, b.y) + pad) / CELL)
		for cx: int in range(lo_x, hi_x + 1):
			for cz: int in range(lo_z, hi_z + 1):
				var key := Vector2i(cx, cz)
				var list: Variant = _seg_grid.get(key)
				if list == null:
					_seg_grid[key] = [idx]
				else:
					(list as Array).append(idx)


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


static func _cum_lengths(pts: PackedVector2Array) -> PackedFloat32Array:
	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	cum[0] = 0.0
	for i: int in range(1, pts.size()):
		cum[i] = cum[i - 1] + pts[i - 1].distance_to(pts[i])
	return cum


## Returns {pos: Vector2, dir: Vector2} at arc length s along pts.
static func _sample_polyline(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Dictionary:
	var total: float = cum[-1]
	var cs: float = clampf(s, 0.0, total)
	var lo: int = 0
	var hi: int = cum.size() - 2
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if cum[mid + 1] < cs:
			lo = mid + 1
		else:
			hi = mid
	var seg_len: float = maxf(cum[lo + 1] - cum[lo], 0.0001)
	var t: float = clampf((cs - cum[lo]) / seg_len, 0.0, 1.0)
	var a: Vector2 = pts[lo]
	var b: Vector2 = pts[lo + 1]
	var dir: Vector2 = (b - a).normalized()
	return {&"pos": a.lerp(b, t), &"dir": dir}


static func _left_of(dir: Vector2) -> Vector2:
	# In (x, z) coordinates with +Y up, UP x forward = (dir.y, -dir.x).
	return Vector2(dir.y, -dir.x).normalized()


# ---- Clearance & Grounding ----

func _inside_bounds(p: Vector2) -> bool:
	return absf(p.x) < _half_extent.x - EDGE_MARGIN and absf(p.y) < _half_extent.y - EDGE_MARGIN


func _in_water(p: Vector2, margin: float = 0.0) -> bool:
	for pond: Dictionary in _ponds:
		var bounds: Rect2 = pond[&"bounds"]
		if not bounds.grow(margin).has_point(p):
			continue
		var ring: PackedVector2Array = pond[&"ring"]
		if Geometry2D.is_point_in_polygon(p, ring):
			return true
		if margin > 0.0:
			for i: int in ring.size():
				var a: Vector2 = ring[i]
				var b: Vector2 = ring[(i + 1) % ring.size()]
				if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b)) < margin * margin:
					return true
	return false


func _near_building(p: Vector2, min_dist: float) -> bool:
	if _buildings.is_empty():
		return false
	var r2: float = min_dist * min_dist
	var c: Vector2i = _cell(p)
	var span: int = ceili(min_dist / CELL)
	for cx: int in range(c.x - span, c.x + span + 1):
		for cz: int in range(c.y - span, c.y + span + 1):
			var list: Variant = _building_grid.get(Vector2i(cx, cz))
			if list == null:
				continue
			for b: Vector2 in list as PackedVector2Array:
				if p.distance_squared_to(b) < r2:
					return true
	return false


func _near_any_road(p: Vector2, extra_margin: float) -> bool:
	var c: Vector2i = _cell(p)
	for cx: int in range(c.x - 1, c.x + 2):
		for cz: int in range(c.y - 1, c.y + 2):
			var segs: Variant = _seg_grid.get(Vector2i(cx, cz))
			if segs == null:
				continue
			for idx: int in segs as Array:
				var a: Vector2 = _seg_a[idx]
				var b: Vector2 = _seg_b[idx]
				var limit: float = _seg_half[idx] + extra_margin
				var closest: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
				if p.distance_squared_to(closest) < limit * limit:
					return true
	return false


func _nearest_road_dist(p: Vector2, allow_kinds: Array[StringName]) -> Dictionary:
	var best_d: float = INF
	var best_pos: Vector2 = Vector2.ZERO
	var best_dir: Vector2 = Vector2.RIGHT
	var best_half: float = 0.0
	var best_rid: int = -1
	var c: Vector2i = _cell(p)
	for cx: int in range(c.x - 1, c.x + 2):
		for cz: int in range(c.y - 1, c.y + 2):
			var segs: Variant = _seg_grid.get(Vector2i(cx, cz))
			if segs == null:
				continue
			for idx: int in segs as Array:
				var rid: int = _seg_rid[idx]
				if rid < 0:
					continue
				var road: Dictionary = _roads[rid]
				if not allow_kinds.has(road[&"kind"]):
					continue
				var a: Vector2 = _seg_a[idx]
				var b: Vector2 = _seg_b[idx]
				var closest: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
				var d: float = p.distance_to(closest)
				if d < best_d:
					best_d = d
					best_pos = closest
					best_dir = (b - a).normalized()
					best_half = _seg_half[idx]
					best_rid = rid
	return {&"dist": best_d, &"pos": best_pos, &"dir": best_dir, &"half": best_half, &"rid": best_rid}


func _near_gate(p: Vector2, radius: float = GATE_CLEAR) -> bool:
	return _gate_pos != Vector2.INF and p.distance_squared_to(_gate_pos) < radius * radius


func _overlaps_prop(p: Vector2, radius: float) -> bool:
	var c: Vector2i = _cell(p)
	for cx: int in range(c.x - 1, c.x + 2):
		for cz: int in range(c.y - 1, c.y + 2):
			var list: Variant = _prop_grid.get(Vector2i(cx, cz))
			if list == null:
				continue
			for rec: Dictionary in list as Array:
				var other: Vector2 = rec[&"pos"]
				var min_d: float = radius + float(rec[&"r"]) + 0.25
				if p.distance_squared_to(other) < min_d * min_d:
					return true
	return false


func _height(p: Vector2) -> float:
	if _height_fn.is_valid():
		return float(_height_fn.call(Vector3(p.x, 0.0, p.y)))
	return float(_map.call(&"height_at", Vector3(p.x, 0.0, p.y)))


func _normal(p: Vector2) -> Vector3:
	return _map.call(&"normal_at", Vector3(p.x, 0.0, p.y))


func _make_basis(front_xz: Vector2, ground_normal: Vector3, tilt_factor: float) -> Basis:
	var up: Vector3 = Vector3.UP.slerp(ground_normal.normalized(), clampf(tilt_factor, 0.0, 1.0)).normalized()
	var front := Vector3(front_xz.x, 0.0, front_xz.y)
	var f: Vector3 = front - up * front.dot(up)
	if f.length_squared() < 0.0001:
		f = Vector3.BACK - up * Vector3.BACK.dot(up)
	f = f.normalized()
	var x: Vector3 = up.cross(f).normalized()
	var z: Vector3 = x.cross(up).normalized()
	return Basis(x, up, z)


func _try_place(kind: StringName, pos: Vector2, front_xz: Vector2, role: StringName,
		road_margin: float = 0.25, allow_near_gate: bool = false, extra: Dictionary = {}) -> bool:
	if not _inside_bounds(pos):
		return false
	if not allow_near_gate and _near_gate(pos):
		return false
	var rad: float = float(FOOTPRINT_RADIUS[kind])
	if _in_water(pos, rad + 0.6):
		return false
	if _near_building(pos, BUILDING_CLEAR):
		return false
	if _overlaps_prop(pos, rad):
		return false
	var base: Vector2 = BASE_HALF[kind]
	# Check centre clears every road, track and trail edge.
	if _near_any_road(pos, road_margin):
		return false
	var n: Vector3 = _normal(pos)
	var slope_deg: float = rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
	if slope_deg > float(MAX_SLOPE_DEG[kind]):
		return false
	var basis: Basis = _make_basis(front_xz, n, float(TILT_FACTOR[kind]))
	var y: float = _height(pos)
	# Ensure none of the four base corners overlaps a road or floats across a sharp cut bank.
	var corner_tol: float = CORNER_TOLERANCE if kind != &"water_tank" else 0.20
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var local_corner := Vector3(sx * base.x, 0.0, sz * base.y)
			var world_corner: Vector3 = basis * local_corner + Vector3(pos.x, y, pos.y)
			var c2 := Vector2(world_corner.x, world_corner.z)
			if _near_any_road(c2, 0.12):
				return false
			if absf(_height(c2) - world_corner.y) > corner_tol:
				return false
	var origin := Vector3(pos.x, y - FOOT_SINK, pos.y)
	var xf := Transform3D(basis, origin)
	var entry: Dictionary = {
		&"kind": kind,
		&"transform": xf,
		&"role": role,
		&"ground_slope_deg": slope_deg,
	}
	for k: Variant in extra:
		entry[k] = extra[k]
	placed.append(entry)
	var key := _cell(pos)
	if not _prop_grid.has(key):
		_prop_grid[key] = []
	(_prop_grid[key] as Array).append({&"pos": pos, &"r": rad})
	return true


# ---- 1. Mileposts (every 1 km, 1.2 m outside tarmac, same side, facing road) ----

func _place_mileposts() -> void:
	var joined: Array[Dictionary] = _join_paved_roads()
	for chain_idx: int in joined.size():
		var chain: Dictionary = joined[chain_idx]
		var pts: PackedVector2Array = chain[&"pts"]
		var cum: PackedFloat32Array = chain[&"cum"]
		var total: float = chain[&"length"]
		var half: float = float(chain[&"half"])
		if total < 400.0:
			continue
		var s: float = 500.0 if total >= 1000.0 else total * 0.5
		while s <= total - 40.0:
			var sample: Dictionary = _sample_polyline(pts, cum, s)
			var on_road: Vector2 = sample[&"pos"]
			var dir: Vector2 = sample[&"dir"]
			var left: Vector2 = _left_of(dir)
			var pos: Vector2 = on_road + left * (half + MILEPOST_OFFSET)
			var front: Vector2 = -left # faces the road centreline
			_try_place(&"milepost", pos, front, &"milepost", 0.55, false, {
				&"road_chain": chain_idx,
				&"road_s": s,
				&"side": -1,
				&"road_point": on_road,
			})
			s += MILEPOST_STEP


func _join_paved_roads() -> Array[Dictionary]:
	var unused: Array[Dictionary] = []
	for road: Dictionary in _roads:
		if bool(road[&"paved"]):
			unused.append(road)
	var chains: Array[Dictionary] = []
	while not unused.is_empty():
		var seed_road: Dictionary = unused.pop_front()
		var kind: StringName = seed_road[&"kind"]
		var half: float = float(seed_road[&"half"])
		var pts: PackedVector2Array = (seed_road[&"pts"] as PackedVector2Array).duplicate()
		var changed: bool = true
		while changed:
			changed = false
			for i: int in unused.size():
				var cand: Dictionary = unused[i]
				if cand[&"kind"] != kind:
					continue
				var cpts: PackedVector2Array = cand[&"pts"]
				if pts[-1].distance_to(cpts[0]) < 3.0:
					pts.append_array(cpts.slice(1))
				elif pts[-1].distance_to(cpts[-1]) < 3.0:
					var rev: PackedVector2Array = cpts.duplicate()
					rev.reverse()
					pts.append_array(rev.slice(1))
				elif pts[0].distance_to(cpts[-1]) < 3.0:
					var pre: PackedVector2Array = cpts.duplicate()
					pre.append_array(pts.slice(1))
					pts = pre
				elif pts[0].distance_to(cpts[0]) < 3.0:
					var pre2: PackedVector2Array = cpts.duplicate()
					pre2.reverse()
					pre2.append_array(pts.slice(1))
					pts = pre2
				else:
					continue
				unused.remove_at(i)
				changed = true
				break
		# Canonical orientation so "left" means the same compass side across roads.
		var span: Vector2 = pts[-1] - pts[0]
		if (absf(span.y) >= absf(span.x) and span.y < 0.0) or (absf(span.x) > absf(span.y) and span.x < 0.0):
			pts.reverse()
		var cum: PackedFloat32Array = _cum_lengths(pts)
		chains.append({&"kind": kind, &"half": half, &"pts": pts, &"cum": cum, &"length": cum[-1]})
	return chains


# ---- 2. Culvert Guards (both sides where a road crosses a dip) ----

func _place_culverts() -> void:
	var candidates: Array[Dictionary] = []
	for road: Dictionary in _roads:
		if not COUNTRY_KINDS.has(road[&"kind"]):
			continue
		var total: float = float(road[&"length"])
		if total < 80.0:
			continue
		var pts: PackedVector2Array = road[&"pts"]
		var cum: PackedFloat32Array = road[&"cum"]
		var half: float = float(road[&"half"])
		var side_off: float = half + 4.5
		var s: float = 28.0
		var seg_i: int = 0
		var seg_b: int = 0
		var seg_a: int = 0
		var n_seg: int = pts.size() - 1
		while s <= total - 28.0:
			while seg_i < n_seg - 1 and cum[seg_i + 1] < s:
				seg_i += 1
			var t0: float = clampf((s - cum[seg_i]) / maxf(cum[seg_i + 1] - cum[seg_i], 0.0001), 0.0, 1.0)
			var pos: Vector2 = pts[seg_i].lerp(pts[seg_i + 1], t0)
			if _inside_bounds(pos) and not _near_gate(pos, GATE_CLEAR + 8.0):
				var sb: float = s - 24.0
				while seg_b < n_seg - 1 and cum[seg_b + 1] < sb:
					seg_b += 1
				var sa: float = s + 24.0
				while seg_a < n_seg - 1 and cum[seg_a + 1] < sa:
					seg_a += 1
				var tb: float = clampf((sb - cum[seg_b]) / maxf(cum[seg_b + 1] - cum[seg_b], 0.0001), 0.0, 1.0)
				var ta: float = clampf((sa - cum[seg_a]) / maxf(cum[seg_a + 1] - cum[seg_a], 0.0001), 0.0, 1.0)
				var before_pos: Vector2 = pts[seg_b].lerp(pts[seg_b + 1], tb)
				var after_pos: Vector2 = pts[seg_a].lerp(pts[seg_a + 1], ta)
				var h0: float = _height(pos)
				var sag: float = 0.5 * (_height(before_pos) + _height(after_pos)) - h0
				var dir: Vector2 = (pts[seg_i + 1] - pts[seg_i]).normalized()
				var left: Vector2 = Vector2(dir.y, -dir.x)
				var drop_l: float = h0 - _height(pos + left * side_off)
				var drop_r: float = h0 - _height(pos - left * side_off)
				var is_sag_dip: bool = sag >= 0.35 and maxf(drop_l, drop_r) >= 0.12
				var is_fill_dip: bool = drop_l >= 0.45 and drop_r >= 0.45
				if is_sag_dip or is_fill_dip:
					var score: float = maxf(sag, 0.0) * 1.5 + maxf(minf(drop_l, drop_r), 0.0) + maxf(maxf(drop_l, drop_r), 0.0) * 0.4
					candidates.append({
						&"pos": pos,
						&"dir": dir,
						&"left": left,
						&"half": half,
						&"score": score,
						&"sag": sag,
						&"drop_l": drop_l,
						&"drop_r": drop_r,
						&"rid": road[&"id"],
					})
			s += 24.0
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a[&"score"]) > float(b[&"score"]))
	var chosen: PackedVector2Array = PackedVector2Array()
	var pairs_placed: int = 0
	for cand: Dictionary in candidates:
		if pairs_placed >= CULVERT_MAX_PAIRS:
			break
		var pos: Vector2 = cand[&"pos"]
		var too_close: bool = false
		for prev: Vector2 in chosen:
			if pos.distance_to(prev) < CULVERT_GAP:
				too_close = true
				break
		if too_close:
			continue
		var left: Vector2 = cand[&"left"]
		var half: float = float(cand[&"half"])
		var p_left: Vector2 = pos + left * (half + CULVERT_OFFSET)
		var p_right: Vector2 = pos - left * (half + CULVERT_OFFSET)
		# Validate both sides before committing either, so guards always come in matched pairs.
		if not _can_place_culvert(p_left, -left) or not _can_place_culvert(p_right, left):
			continue
		var ok_l: bool = _try_place(&"culvert", p_left, -left, &"culvert", 0.45, false, {
			&"pair_id": pairs_placed,
			&"road_point": pos,
			&"sag": cand[&"sag"],
			&"side": -1,
		})
		var ok_r: bool = _try_place(&"culvert", p_right, left, &"culvert", 0.45, false, {
			&"pair_id": pairs_placed,
			&"road_point": pos,
			&"sag": cand[&"sag"],
			&"side": 1,
		})
		if ok_l and ok_r:
			chosen.append(pos)
			pairs_placed += 1


func _can_place_culvert(pos: Vector2, front_xz: Vector2) -> bool:
	if not _inside_bounds(pos) or _near_gate(pos):
		return false
	var rad: float = float(FOOTPRINT_RADIUS[&"culvert"])
	if _in_water(pos, rad + 0.6) or _near_building(pos, BUILDING_CLEAR) or _overlaps_prop(pos, rad):
		return false
	if _near_any_road(pos, 0.45):
		return false
	var n: Vector3 = _normal(pos)
	if rad_to_deg(acos(clampf(n.y, -1.0, 1.0))) > float(MAX_SLOPE_DEG[&"culvert"]):
		return false
	var basis: Basis = _make_basis(front_xz, n, float(TILT_FACTOR[&"culvert"]))
	var y: float = _height(pos)
	var base: Vector2 = BASE_HALF[&"culvert"]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var wc: Vector3 = basis * Vector3(sx * base.x, 0.0, sz * base.y) + Vector3(pos.x, y, pos.y)
			var c2 := Vector2(wc.x, wc.z)
			if _near_any_road(c2, 0.12) or absf(_height(c2) - wc.y) > CORNER_TOLERANCE:
				return false
	return true


# ---- 3. Gate Sign (60 m before a park gate) ----

func _place_gate_sign() -> void:
	if _gate_pos == Vector2.INF:
		return
	var target: Vector2 = _gate_pos - _gate_dir * SIGN_BEFORE
	var info: Dictionary = _nearest_road_dist(target, COUNTRY_KINDS)
	var on_road: Vector2
	var approach_dir: Vector2
	var half: float
	if int(info[&"rid"]) >= 0 and float(info[&"dist"]) < 25.0:
		on_road = info[&"pos"]
		approach_dir = info[&"dir"]
		if approach_dir.dot(_gate_dir) < 0.0:
			approach_dir = -approach_dir
		half = float(info[&"half"])
	else:
		on_road = target
		approach_dir = _gate_dir
		half = 2.8
	_place_sign_at(on_road, approach_dir, half, &"sign_gate", true)


func _place_sign_at(on_road: Vector2, travel_dir: Vector2, half: float, role: StringName,
		allow_near_gate: bool = false, extra: Dictionary = {}) -> bool:
	if _sign_spots.size() >= SIGN_MAX:
		return false
	var left: Vector2 = _left_of(travel_dir)
	var pos: Vector2 = on_road + left * (half + SIGN_OFFSET)
	for prev: Vector2 in _sign_spots:
		if pos.distance_to(prev) < SIGN_GAP:
			return false
	# Front (+Z) faces the oncoming driver; right (+X) points toward the road from the left verge.
	var front: Vector2 = -travel_dir
	var meta: Dictionary = {&"road_point": on_road, &"travel_dir": travel_dir}
	for k: Variant in extra:
		meta[k] = extra[k]
	var ok: bool = _try_place(&"roadbook_sign", pos, front, role, 0.55, allow_near_gate, meta)
	if not ok:
		# Try the opposite verge if the left verge is blocked.
		pos = on_road - left * (half + SIGN_OFFSET)
		ok = _try_place(&"roadbook_sign", pos, front, role, 0.55, allow_near_gate, meta)
	if ok:
		_sign_spots.append(pos)
	return ok


# ---- 4. Viewpoints (bench looking at view + brown sign 60 m before) ----

func _place_viewpoints() -> void:
	if not _map.has_method(&"zones"):
		return
	var zone_names: Array = _map.call(&"zones")
	var view_count: int = 0
	for zn: Variant in zone_names:
		if view_count >= VIEW_MAX:
			break
		var name_l: String = String(zn).to_lower()
		var is_view: bool = false
		for word: String in VIEW_ZONE_WORDS:
			if name_l.contains(word):
				is_view = true
				break
		if not is_view:
			continue
		var zc3: Vector3 = _map.call(&"zone_center", StringName(String(zn)))
		var zc := Vector2(zc3.x, zc3.z)
		var too_close: bool = false
		for prev: Vector2 in _view_spots:
			if zc.distance_to(prev) < VIEW_GAP:
				too_close = true
				break
		if too_close or _near_gate(zc, GATE_CLEAR + 12.0):
			continue
		var view_dir: Vector2 = _pick_view_direction(zc)
		if view_dir == Vector2.ZERO:
			continue
		var placed_bench: bool = _place_bench_for_view(zc, view_dir, StringName(String(zn)), view_count == 0)
		if placed_bench:
			_view_spots.append(zc)
			view_count += 1
			_place_viewpoint_sign(zc, StringName(String(zn)))


func _pick_view_direction(at: Vector2) -> Vector2:
	# Look across water if a dam/pond lies close by.
	var best_pond_d: float = 150.0
	var pond_dir := Vector2.ZERO
	for pond: Dictionary in _ponds:
		var centre: Vector2 = pond[&"centre"]
		var d: float = at.distance_to(centre)
		if d > 8.0 and d < best_pond_d:
			best_pond_d = d
			pond_dir = (centre - at).normalized()
	if pond_dir != Vector2.ZERO:
		return pond_dir
	# Otherwise look out towards the lowest ground (valley/gorge vista).
	var h0: float = _height(at)
	var best_drop: float = 2.0
	var best_dir := Vector2.ZERO
	for i: int in 16:
		var ang: float = TAU * float(i) / 16.0
		var dir := Vector2(cos(ang), sin(ang))
		var h1: float = _height(at + dir * 50.0)
		var h2: float = _height(at + dir * 100.0)
		var h3: float = _height(at + dir * 150.0)
		var avg: float = (h1 * 0.25 + h2 * 0.4 + h3 * 0.35)
		var drop: float = h0 - avg
		if drop > best_drop:
			best_drop = drop
			best_dir = dir
	return best_dir


func _place_bench_for_view(zc: Vector2, view_dir: Vector2, zone_id: StringName, add_chai_tin: bool) -> bool:
	var road_info: Dictionary = _nearest_road_dist(zc, COUNTRY_KINDS)
	var base_pos: Vector2 = zc
	var road_pos: Vector2 = zc
	var start_off: float = 3.2
	if int(road_info[&"rid"]) >= 0 and float(road_info[&"dist"]) < 35.0:
		road_pos = road_info[&"pos"]
		start_off = float(road_info[&"half"]) + 2.4
		base_pos = road_pos
	# Step outwards along the view direction so the bench sits on the view side looking away from the road.
	for step_off: float in [start_off, start_off + 1.4, start_off + 2.8, start_off + 4.4, start_off + 6.4, start_off + 8.5, start_off + 10.5]:
		var cand: Vector2 = base_pos + view_dir * step_off
		var to_road: Vector2 = (road_pos - cand).normalized() if cand.distance_to(road_pos) > 0.1 else -view_dir
		if view_dir.dot(to_road) > 0.2:
			continue
		var ok: bool = _try_place(&"bench", cand, view_dir, &"viewpoint_bench", 0.5, false, {
			&"zone": zone_id,
			&"view_dir": view_dir,
			&"road_point": road_pos,
		})
		if ok:
			if add_chai_tin and _map is MaiMahiu:
				var side: Vector2 = _left_of(view_dir)
				for sx: float in [1.15, -1.15, 0.95, -0.95]:
					if _try_place(&"chai_tin", cand + side * sx, view_dir, &"viewpoint_chai", 0.35, false, {
						&"zone": zone_id,
					}):
						break
			return true
	return false


func _place_viewpoint_sign(zc: Vector2, zone_id: StringName) -> void:
	# Approach along the nearest country road if one passes near the viewpoint.
	var road_info: Dictionary = _nearest_road_dist(zc, COUNTRY_KINDS)
	if int(road_info[&"rid"]) >= 0 and float(road_info[&"dist"]) < 40.0:
		var road: Dictionary = _roads[int(road_info[&"rid"])]
		var s_hit: float = _closest_arc_s(road[&"pts"], road[&"cum"], zc)
		var total: float = float(road[&"length"])
		for sign_dir: float in [-1.0, 1.0]:
			var s_sign: float = s_hit + sign_dir * SIGN_BEFORE
			if s_sign < 12.0 or s_sign > total - 12.0:
				continue
			var sample: Dictionary = _sample_polyline(road[&"pts"], road[&"cum"], s_sign)
			var travel_dir: Vector2 = (sample[&"dir"] as Vector2) * (-sign_dir)
			if _place_sign_at(sample[&"pos"], travel_dir, float(road[&"half"]), &"sign_viewpoint", false, {
				&"zone": zone_id,
				&"target": zc,
				&"dist_before": SIGN_BEFORE,
			}):
				return
	# Fallback: follow the riding trail 60 m before the zone.
	if _map.has_method(&"trail") and _map.has_method(&"trail_progress"):
		var trail: Curve3D = _map.call(&"trail")
		var zc3 := Vector3(zc.x, _height(zc), zc.y)
		var s_zone: float = float(_map.call(&"trail_progress", zc3))
		if s_zone >= SIGN_BEFORE + 10.0:
			var p_here: Vector3 = trail.sample_baked(s_zone - SIGN_BEFORE)
			var p_next: Vector3 = trail.sample_baked(s_zone - SIGN_BEFORE + 4.0)
			var travel := Vector2(p_next.x - p_here.x, p_next.z - p_here.z).normalized()
			_place_sign_at(Vector2(p_here.x, p_here.z), travel, 2.8, &"sign_viewpoint", false, {
				&"zone": zone_id,
				&"target": zc,
				&"dist_before": SIGN_BEFORE,
			})


static func _closest_arc_s(pts: PackedVector2Array, cum: PackedFloat32Array, target: Vector2) -> float:
	var best_d2: float = INF
	var best_s: float = 0.0
	for i: int in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var ab: Vector2 = b - a
		var len2: float = maxf(ab.length_squared(), 0.0001)
		var t: float = clampf((target - a).dot(ab) / len2, 0.0, 1.0)
		var cp: Vector2 = a + ab * t
		var d2: float = target.distance_squared_to(cp)
		if d2 < best_d2:
			best_d2 = d2
			best_s = cum[i - 1] + (cum[i] - cum[i - 1]) * t
	return best_s


# ---- 5. Junction Signs (60 m before a junction of tracks/roads) ----

func _place_junction_signs() -> void:
	if _sign_spots.size() >= SIGN_MAX:
		return
	var junctions: Array[Dictionary] = []
	for road: Dictionary in _roads:
		if not COUNTRY_KINDS.has(road[&"kind"]):
			continue
		var pts: PackedVector2Array = road[&"pts"]
		var rid: int = int(road[&"id"])
		for end_idx: int in [0, pts.size() - 1]:
			var ep: Vector2 = pts[end_idx]
			var ep_dir: Vector2 = (pts[1] - pts[0]).normalized() if end_idx == 0 else (pts[-2] - pts[-1]).normalized()
			if not _inside_bounds(ep) or _near_gate(ep, 45.0):
				continue
			# Find another country road passing within 8 m at a genuine turning angle.
			var c: Vector2i = _cell(ep)
			var matched_rid: int = -1
			var best_d: float = 8.0
			var main_s: float = 0.0
			for cx: int in range(c.x - 1, c.x + 2):
				for cz: int in range(c.y - 1, c.y + 2):
					var segs: Variant = _seg_grid.get(Vector2i(cx, cz))
					if segs == null:
						continue
					for idx: int in segs as Array:
						var other_rid: int = _seg_rid[idx]
						if other_rid < 0 or other_rid == rid:
							continue
						var other: Dictionary = _roads[other_rid]
						if not COUNTRY_KINDS.has(other[&"kind"]) or float(other[&"length"]) < 100.0:
							continue
						var a: Vector2 = _seg_a[idx]
						var b: Vector2 = _seg_b[idx]
						var cp: Vector2 = Geometry2D.get_closest_point_to_segment(ep, a, b)
						var d: float = ep.distance_to(cp)
						if d >= best_d:
							continue
						var odir: Vector2 = (b - a).normalized()
						var ang_deg: float = rad_to_deg(acos(clampf(absf(ep_dir.dot(odir)), 0.0, 1.0)))
						if ang_deg < 25.0:
							continue
						var ab: Vector2 = b - a
						var t: float = clampf((cp - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
						best_d = d
						matched_rid = other_rid
						main_s = lerpf(_seg_s0[idx], _seg_s1[idx], t)
			if matched_rid >= 0:
				var priority: int = 2 if (road[&"kind"] == &"track" or _roads[matched_rid][&"kind"] == &"track") else 1
				junctions.append({
					&"junction": ep,
					&"main_rid": matched_rid,
					&"main_s": main_s,
					&"priority": priority,
				})
	junctions.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a[&"priority"]) > int(b[&"priority"]))
	for j: Dictionary in junctions:
		if _sign_spots.size() >= SIGN_MAX:
			break
		var main_road: Dictionary = _roads[int(j[&"main_rid"])]
		var total: float = float(main_road[&"length"])
		var s_j: float = float(j[&"main_s"])
		var half: float = float(main_road[&"half"])
		for sign_dir: float in [-1.0, 1.0]:
			var s_sign: float = s_j + sign_dir * SIGN_BEFORE
			if s_sign < 16.0 or s_sign > total - 16.0:
				continue
			var sample: Dictionary = _sample_polyline(main_road[&"pts"], main_road[&"cum"], s_sign)
			var travel_dir: Vector2 = (sample[&"dir"] as Vector2) * (-sign_dir)
			if _place_sign_at(sample[&"pos"], travel_dir, half, &"sign_junction", false, {
				&"target": j[&"junction"],
				&"dist_before": SIGN_BEFORE,
			}):
				break


# ---- 6. Props beside a few buildings (never in a doorway) ----

func _place_building_props() -> void:
	if _buildings.is_empty():
		return
	var indices: Array[int] = []
	indices.resize(_buildings.size())
	for i: int in _buildings.size():
		indices[i] = i
	# Deterministic Fisher-Yates shuffle.
	for i: int in range(indices.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = indices[i]
		indices[i] = indices[j]
		indices[j] = tmp
	var group_spots: PackedVector2Array = PackedVector2Array()
	for idx: int in indices:
		if group_spots.size() >= BUILDING_MAX_GROUPS:
			break
		var bp: Vector2 = _buildings[idx]
		if not _inside_bounds(bp) or _near_gate(bp, GATE_CLEAR + 12.0) or _in_water(bp, 4.0):
			continue
		var too_close: bool = false
		for prev: Vector2 in group_spots:
			if bp.distance_to(prev) < BUILDING_GROUP_GAP:
				too_close = true
				break
		if too_close:
			continue
		var road_info: Dictionary = _nearest_road_dist(bp, BUILDING_ROAD_KINDS)
		if int(road_info[&"rid"]) < 0:
			continue
		var dist_road: float = float(road_info[&"dist"])
		var half: float = float(road_info[&"half"])
		if dist_road < half + 7.5 or dist_road > half + 30.0:
			continue
		var to_road: Vector2 = ((road_info[&"pos"] as Vector2) - bp).normalized()
		# Keep props to the side wall (perpendicular to doorway-to-road axis).
		var side_sign: float = -1.0 if _rng.randf() < 0.5 else 1.0
		var side: Vector2 = _left_of(to_road) * side_sign
		var pattern: int = group_spots.size() % 5
		var added: bool = _place_building_pattern(bp, to_road, side, pattern)
		if added:
			group_spots.append(bp)


func _place_building_pattern(bp: Vector2, to_road: Vector2, side: Vector2, pattern: int) -> bool:
	var placed_any: bool = false
	var extra: Dictionary = {&"building": bp, &"to_road": to_road}
	match pattern:
		0:
			var p: Vector2 = bp + side * 6.5 - to_road * 0.8
			if _away_from_door(p, bp, to_road):
				placed_any = _try_place(&"water_tank", p, to_road, &"building_yard", 0.5, false, extra)
		1:
			var p1: Vector2 = bp + side * 6.0 - to_road * 0.5
			var p2: Vector2 = bp + side * 7.2 - to_road * 0.9
			if _away_from_door(p1, bp, to_road) and _away_from_door(p2, bp, to_road):
				var a: bool = _try_place(&"plastic_chair", p1, (to_road + side * 0.6).normalized(), &"building_yard", 0.4, false, extra)
				var b: bool = _try_place(&"plastic_chair", p2, (to_road - side * 0.6).normalized(), &"building_yard", 0.4, false, extra)
				placed_any = a or b
		2:
			var p: Vector2 = bp + side * 6.4 - to_road * 0.6
			if _away_from_door(p, bp, to_road):
				placed_any = _try_place(&"handcart", p, side, &"building_yard", 0.45, false, extra)
		3:
			var p: Vector2 = bp + side * 6.0 - to_road * 1.0
			if _away_from_door(p, bp, to_road):
				placed_any = _try_place(&"tyre_stack", p, to_road, &"building_yard", 0.4, false, extra)
		_:
			var pt: Vector2 = bp + side * 6.6 - to_road * 1.0
			var py: Vector2 = bp + side * 8.4 - to_road * 1.6
			if _away_from_door(pt, bp, to_road):
				placed_any = _try_place(&"water_tank", pt, to_road, &"building_yard", 0.5, false, extra)
			if _away_from_door(py, bp, to_road):
				placed_any = _try_place(&"tyre_stack", py, side, &"building_yard", 0.4, false, extra) or placed_any
	return placed_any


static func _away_from_door(p: Vector2, bp: Vector2, to_road: Vector2) -> bool:
	return (p - bp).normalized().dot(to_road) <= 0.35


func _clear_plants() -> void:
	if not _map.has_method(&"clear_ground"):
		return
	var circles := PackedVector3Array()
	circles.resize(placed.size())
	for i: int in placed.size():
		var entry: Dictionary = placed[i]
		var xf: Transform3D = entry[&"transform"]
		var kind: StringName = entry[&"kind"]
		var extra: float = 0.55
		if kind == &"roadbook_sign":
			extra = 2.2
		elif kind == &"culvert":
			extra = 1.4
		elif kind == &"milepost":
			extra = 0.9
		var r: float = float(FOOTPRINT_RADIUS[kind]) + extra
		circles[i] = Vector3(xf.origin.x, xf.origin.z, r)
	_map.call(&"clear_ground", circles)
