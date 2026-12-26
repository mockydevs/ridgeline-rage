extends TestCase
## Verifies RoadsidePlaces on all three country maps: grounded feet, tilt,
## clearance from roads/tracks/trails/buildings/water, milepost spacing,
## culvert pairing, viewpoint bench facing, determinism, and load time budget.

const LOAD_BUDGET_MS: float = 150.0


func _load_mai_mahiu() -> MaiMahiu:
	var map := MaiMahiu.new()
	tree.root.add_child(map)
	await physics_steps(2)
	return map


func _load_region(id: StringName) -> RegionMap:
	var map := RegionMap.new(id)
	tree.root.add_child(map)
	await physics_steps(2)
	return map


func _min_dist_to_roads(map: Node3D, p: Vector2) -> float:
	var best: float = INF
	var raw_roads: Array = map.call(&"roads")
	for raw: Variant in raw_roads:
		var rd: Dictionary = raw
		var kind := StringName(String(rd["kind"]))
		var half: float = float(RoadsidePlaces.ROAD_HALF.get(kind, 0.0))
		if half <= 0.0:
			continue
		var pts: Array = rd["points"]
		for i: int in range(1, pts.size()):
			var a := Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))
			var b := Vector2(float(pts[i][0]), float(pts[i][1]))
			var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) - half
			best = minf(best, d)
	if map.has_method(&"trail"):
		var trail: Curve3D = map.call(&"trail")
		var baked: PackedVector3Array = trail.get_baked_points()
		for i: int in range(1, baked.size()):
			var a := Vector2(baked[i - 1].x, baked[i - 1].z)
			var b := Vector2(baked[i].x, baked[i].z)
			var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) - 1.8
			best = minf(best, d)
	if map.has_method(&"shortcuts"):
		for sc_var: Variant in map.call(&"shortcuts") as Array:
			var sc: Curve3D = sc_var
			var baked: PackedVector3Array = sc.get_baked_points()
			for i: int in range(1, baked.size()):
				var a := Vector2(baked[i - 1].x, baked[i - 1].z)
				var b := Vector2(baked[i].x, baked[i].z)
				var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)) - 1.4
				best = minf(best, d)
	return best


func _buildings_of(map: Node3D) -> Array:
	if map.has_method(&"buildings"):
		return map.call(&"buildings")
	var info: Variant = map.get(&"_info")
	if info is Dictionary:
		return (info as Dictionary).get("buildings", [])
	return []


func _check_map(label: String, map: Node3D, expect_mileposts: bool, expect_gate_sign: bool, expect_buildings: bool) -> void:
	var rp := map.get_node_or_null(^"RoadsidePlaces") as RoadsidePlaces
	check(rp != null, "%s has RoadsidePlaces node" % label)
	if rp == null:
		return
	check(RoadsidePlaces.put_on(map) == rp, "%s put_on is idempotent" % label)
	print("     %s roadside: %.2f ms, total=%d, counts=%s" % [label, rp.build_ms, rp.placed.size(), str(rp.summary())])
	check(rp.build_ms <= LOAD_BUDGET_MS, "%s build time %.2f ms <= %.0f ms" % [label, rp.build_ms, LOAD_BUDGET_MS])
	check(rp.placed.size() > 0, "%s placed some roadside props" % label)

	var detail_count: int = 0
	var mm_count: int = 0
	for batch: Node in rp.get_children():
		if not (batch is RoadsideDetail):
			continue
		detail_count += 1
		var batch_node := batch as RoadsideDetail
		for child: Node in batch_node.get_children():
			if child is MultiMeshInstance3D:
				mm_count += 1
				var mmi := child as MultiMeshInstance3D
				var mm: MultiMesh = mmi.multimesh
				check(mm != null and mm.mesh != null and mm.instance_count > 0, "%s: %s has mesh and instances" % [label, child.name])
				var mat: Material = mm.mesh.surface_get_material(0)
				check(mat != null, "%s: %s has material" % [label, child.name])
				if mmi.visibility_range_end > 0.0:
					var aabb: AABB = mmi.get_aabb()
					var aabb_centre: Vector3 = mmi.global_transform * aabb.get_center()
					for i: int in mm.instance_count:
						var inst_pos: Vector3 = mmi.global_transform * mm.get_instance_transform(i).origin
						check(inst_pos.distance_to(aabb_centre) < mmi.visibility_range_end * 0.5,
								"%s: %s instance within visibility range of AABB centre" % [label, child.name])
	check(detail_count > 0 and mm_count > 0, "%s has RoadsideDetail batches and MultiMeshes" % label)

	var buildings: Array = _buildings_of(map)
	var ponds: Array = map.call(&"ponds") if map.has_method(&"ponds") else []
	var max_foot_err: float = 0.0
	var worst_tilt_over: float = 0.0
	var min_road_edge: float = INF
	var min_building_dist: float = INF
	var water_hits: int = 0
	var doorway_hits: int = 0

	var milepost_chains: Dictionary = {}
	var culvert_pairs: Dictionary = {}
	var bench_count: int = 0
	var building_prop_count: int = 0
	var gate_sign_count: int = 0

	for entry: Dictionary in rp.placed:
		var kind: StringName = entry[&"kind"]
		var xf: Transform3D = entry[&"transform"]
		var role: StringName = entry[&"role"]
		var pos2 := Vector2(xf.origin.x, xf.origin.z)
		var ground_y: float = float(map.call(&"height_at", xf.origin))
		var ground_n: Vector3 = map.call(&"normal_at", xf.origin)
		var foot_err: float = absf(xf.origin.y - ground_y)
		max_foot_err = maxf(max_foot_err, foot_err)
		var prop_tilt: float = acos(clampf(xf.basis.y.normalized().y, -1.0, 1.0))
		var ground_tilt: float = acos(clampf(ground_n.normalized().y, -1.0, 1.0))
		worst_tilt_over = maxf(worst_tilt_over, prop_tilt - ground_tilt)

		var edge_d: float = _min_dist_to_roads(map, pos2)
		min_road_edge = minf(min_road_edge, edge_d)

		for b: Variant in buildings:
			var ba: Array = b
			var bd: float = pos2.distance_to(Vector2(float(ba[0]), float(ba[1])))
			min_building_dist = minf(min_building_dist, bd)

		for pond: Variant in ponds:
			var pd: Dictionary = pond
			if Geometry2D.is_point_in_polygon(pos2, pd["ring"] as PackedVector2Array):
				water_hits += 1

		if role == &"milepost":
			var cid: int = int(entry[&"road_chain"])
			if not milepost_chains.has(cid):
				milepost_chains[cid] = []
			(milepost_chains[cid] as Array).append(entry)
			var road_pt: Vector2 = entry[&"road_point"]
			var to_road: Vector2 = (road_pt - pos2).normalized()
			var fwd := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
			check(fwd.dot(to_road) > 0.9, "%s milepost faces road (dot=%.2f)" % [label, fwd.dot(to_road)])
			check(absf(pos2.distance_to(road_pt) - _tarmac_half_at(map, road_pt) - RoadsidePlaces.MILEPOST_OFFSET) < 0.08,
					"%s milepost sits 1.2 m beside tarmac edge" % label)

		if role == &"culvert":
			var pid: int = int(entry[&"pair_id"])
			if not culvert_pairs.has(pid):
				culvert_pairs[pid] = []
			(culvert_pairs[pid] as Array).append(entry)

		if role == &"viewpoint_bench":
			bench_count += 1
			var view_dir: Vector2 = entry[&"view_dir"]
			var road_pt: Vector2 = entry[&"road_point"]
			var fwd := Vector2(xf.basis.z.x, xf.basis.z.z).normalized()
			check(fwd.dot(view_dir) > 0.7, "%s bench looks at view (dot=%.2f)" % [label, fwd.dot(view_dir)])
			if pos2.distance_to(road_pt) > 0.2:
				var to_road: Vector2 = (road_pt - pos2).normalized()
				check(fwd.dot(to_road) < 0.25, "%s bench does not look at road (dot=%.2f)" % [label, fwd.dot(to_road)])

		if role == &"sign_gate":
			gate_sign_count += 1

		if role == &"building_yard":
			building_prop_count += 1
			var bp: Vector2 = entry[&"building"]
			var to_road: Vector2 = entry[&"to_road"]
			if (pos2 - bp).normalized().dot(to_road) > 0.35:
				doorway_hits += 1

		check(RoadsideDetail.KINDS.has(kind), "%s valid prop kind %s" % [label, kind])

	check(max_foot_err <= 0.05, "%s feet within 5 cm of ground (worst=%.4f m)" % [label, max_foot_err])
	check(worst_tilt_over <= 0.002, "%s tilt never exceeds ground tilt (worst=%.4f rad)" % [label, worst_tilt_over])
	check(min_road_edge >= 0.25, "%s nothing on road/track/trail (closest edge=%.3f m)" % [label, min_road_edge])
	if not buildings.is_empty():
		check(min_building_dist >= 5.0, "%s nothing on buildings (closest=%.2f m)" % [label, min_building_dist])
	check(water_hits == 0, "%s nothing in water (%d hits)" % [label, water_hits])
	check(doorway_hits == 0, "%s no building props in doorway (%d hits)" % [label, doorway_hits])

	if expect_mileposts:
		check(not milepost_chains.is_empty(), "%s has mileposts" % label)
	var spaced_pairs: int = 0
	for cid: Variant in milepost_chains:
		var list: Array = milepost_chains[cid]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a[&"road_s"]) < float(b[&"road_s"]))
		for i: int in range(1, list.size()):
			var gap: float = float(list[i][&"road_s"]) - float(list[i - 1][&"road_s"])
			check_near(gap, 1000.0, 1.0, "%s milepost spacing %.1f m" % [label, gap])
			spaced_pairs += 1
	if expect_mileposts and label == "mai_mahiu":
		check(spaced_pairs >= 5, "%s has at least 5 consecutive 1 km milepost pairs (got %d)" % [label, spaced_pairs])

	for pid: Variant in culvert_pairs:
		var pair: Array = culvert_pairs[pid]
		check(pair.size() == 2, "%s culvert pair %s has both sides" % [label, str(pid)])
		if pair.size() == 2:
			check(int(pair[0][&"side"]) * int(pair[1][&"side"]) == -1, "%s culvert pair sits on opposite sides" % label)

	check(bench_count >= 1, "%s has at least 1 viewpoint bench (got %d)" % [label, bench_count])
	if expect_gate_sign:
		check(gate_sign_count == 1, "%s has 1 brown sign 60 m before park gate" % label)
	if expect_buildings:
		check(building_prop_count >= 1, "%s has props beside roadside buildings (got %d)" % [label, building_prop_count])

	# Determinism: placing a second time produces identical kinds and transforms.
	var second := RoadsidePlaces.new()
	second._populate(map)
	check(second.placed.size() == rp.placed.size(), "%s deterministic count (%d vs %d)" % [label, second.placed.size(), rp.placed.size()])
	var same: bool = true
	for i: int in mini(second.placed.size(), rp.placed.size()):
		var a: Dictionary = rp.placed[i]
		var b: Dictionary = second.placed[i]
		if a[&"kind"] != b[&"kind"]:
			same = false
			break
		var xa: Transform3D = a[&"transform"]
		var xb: Transform3D = b[&"transform"]
		if xa.origin.distance_to(xb.origin) > 0.0001 or not xa.basis.is_equal_approx(xb.basis):
			same = false
			break
	check(same, "%s deterministic transforms match" % label)
	second.free()


func _tarmac_half_at(map: Node3D, p: Vector2) -> float:
	var best_d: float = INF
	var best_half: float = 0.0
	for raw: Variant in map.call(&"roads") as Array:
		var rd: Dictionary = raw
		var kind := StringName(String(rd["kind"]))
		if not RoadsidePlaces.PAVED_KINDS.has(kind):
			continue
		var pts: Array = rd["points"]
		for i: int in range(1, pts.size()):
			var a := Vector2(float(pts[i - 1][0]), float(pts[i - 1][1]))
			var b := Vector2(float(pts[i][0]), float(pts[i][1]))
			var d: float = p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			if d < best_d:
				best_d = d
				best_half = float(RoadsidePlaces.ROAD_HALF[kind])
	return best_half


func test_mai_mahiu_roadside_places() -> void:
	var map: MaiMahiu = await _load_mai_mahiu()
	_check_map("mai_mahiu", map, true, false, true)
	map.free()
	await physics_steps(2)


func test_hells_gate_roadside_places() -> void:
	var map: RegionMap = await _load_region(&"hells_gate")
	_check_map("hells_gate", map, true, false, true)
	map.free()
	await physics_steps(2)


func test_nairobi_park_roadside_places() -> void:
	var map: RegionMap = await _load_region(&"nairobi_park")
	_check_map("nairobi_park", map, false, true, false)
	map.free()
	await physics_steps(2)
