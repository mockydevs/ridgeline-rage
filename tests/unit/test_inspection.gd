extends TestCase
## Verifies each inspection check (a through e) detects planted faults in a tiny synthetic world
## and reports nothing on a clean one.

const Inspector = preload("res://tests/tools/inspect_kisumu.gd")


func test_clean_world_reports_no_faults() -> void:
	var w: Dictionary = _clean_world()
	check(Inspector.check_float_or_sink(w).is_empty(), "a_float_or_sink should be clean")
	check(Inspector.check_overlaps(w).is_empty(), "b_overlaps should be clean")
	check(Inspector.check_blocked_paths(w).is_empty(), "c_blocked_paths should be clean")
	check(Inspector.check_doors(w).is_empty(), "d_doors should be clean")
	check(Inspector.check_passers_ways(w).is_empty(), "e_passers_ways should be clean")


func test_a_finds_floating_and_sunken_items() -> void:
	var w: Dictionary = _clean_world()
	(w["stalls"] as Array).append(_make_stall("float_stall", Vector3(20.0, 0.8, 12.0), 0.0, 0.0))
	(w["poles"] as Array).append({
		"id": "sink_pole",
		"kind": "light_mast",
		"xf": Transform3D(Basis.IDENTITY, Vector3(30.0, -0.5, 4.0)),
		"pos": Vector3(30.0, -0.5, 4.0),
		"radius": 0.12,
		"local_min_y": 0.0,
		"min_y": -0.5,
		"max_y": 6.7,
	})
	var faults: Array[Dictionary] = Inspector.check_float_or_sink(w)
	check(faults.size() == 2, "expected 2 float/sink faults, got %d" % faults.size())
	if faults.size() == 2:
		check(faults[0]["id"] == "float_stall", "worst should be float_stall, got %s" % faults[0]["id"])
		check_near(float(faults[0]["size"]), 0.8, 0.01, "float_stall size")
		check(faults[1]["id"] == "sink_pole", "second should be sink_pole, got %s" % faults[1]["id"])
		check_near(float(faults[1]["size"]), 0.5, 0.01, "sink_pole size")


func test_b_finds_overlapping_boxes() -> void:
	var w: Dictionary = _clean_world()
	(w["buildings"] as Array).append(_make_house("overlap_house", Rect2(4.0, 12.0, 8.0, 6.0), 0.0, 3.5))
	w["building_grid"] = Inspector._index_boxes(w["buildings"])
	(w["stalls"] as Array).append(_make_stall("stall_in_house", Vector3(2.0, 0.0, 15.0), 0.0, 0.0))
	var faults: Array[Dictionary] = Inspector.check_overlaps(w)
	var found_hh: bool = false
	var found_sh: bool = false
	for f: Dictionary in faults:
		if f["id"] == "house_0__overlap_house":
			found_hh = true
		if f["id"] == "stall_in_house__house_0":
			found_sh = true
	check(found_hh, "expected house-house overlap")
	check(found_sh, "expected stall-house overlap")


func test_c_finds_road_and_narrow_pavement_blockers() -> void:
	var w: Dictionary = _clean_world()
	# Road runs along X at z in [-3, 3]; pavement is z in [3, 6] (3 m wide) and [-6, -3].
	(w["poles"] as Array).append({
		"id": "road_pole",
		"kind": "light_mast",
		"xf": Transform3D(Basis.IDENTITY, Vector3(10.0, 0.0, 0.0)),
		"pos": Vector3(10.0, 0.0, 0.0),
		"radius": 0.12,
		"local_min_y": 0.0,
		"min_y": 0.0,
		"max_y": 7.0,
	})
	# Center of a 3 m pavement: 1.38 m left and right if thin, so a stall (1.0 m half-width) leaves only 0.5 m.
	(w["stalls"] as Array).append(_make_stall("mid_pavement_stall", Vector3(25.0, 0.0, 4.5), 0.0, 0.0))
	var faults: Array[Dictionary] = Inspector.check_blocked_paths(w)
	var found_road: bool = false
	var found_pave: bool = false
	for f: Dictionary in faults:
		if f["id"] == "road_pole" and f["detail"]["where"] == "road":
			found_road = true
		if f["id"] == "mid_pavement_stall" and f["detail"]["where"] == "pavement":
			found_pave = true
	check(found_road, "expected road_pole blocked fault")
	check(found_pave, "expected mid_pavement_stall narrow pavement fault")


func test_d_finds_blocked_and_high_step_doors() -> void:
	var w: Dictionary = _clean_world()
	# High step on a second door: floor 0.8 m above ground (> 0.35 m).
	(w["doors"] as Array).append({
		"id": "high_door",
		"name": "High Clinic",
		"kind": "service",
		"wall": Vector2(40.0, 12.0),
		"out": Vector2(0.0, -1.0),
		"reach": 0.0,
		"floor_y": 0.8,
		"building_index": 0,
	})
	# Block the clean service door with a pole 0.7 m in front of wall (at z=11.3).
	(w["poles"] as Array).append({
		"id": "door_pole",
		"kind": "power_pole",
		"xf": Transform3D(Basis.IDENTITY, Vector3(4.0, 0.0, 11.3)),
		"pos": Vector3(4.0, 0.0, 11.3),
		"radius": 0.13,
		"local_min_y": 0.0,
		"min_y": 0.0,
		"max_y": 8.0,
	})
	var faults: Array[Dictionary] = Inspector.check_doors(w)
	var found_step: bool = false
	var found_block: bool = false
	for f: Dictionary in faults:
		if f["id"] == "high_door_step":
			found_step = true
			check_near(float(f["detail"]["step_m"]), 0.8, 0.02, "high_door step_m")
		if f["id"] == "service_door_0_blocked":
			found_block = true
	check(found_step, "expected high_door_step fault")
	check(found_block, "expected service_door_0_blocked fault")


func test_e_finds_passers_ways_in_wall_stall_and_water() -> void:
	var w: Dictionary = _clean_world()
	var ways: Array[PackedVector3Array] = [
		PackedVector3Array([Vector3(-5.0, 0.0, 15.0), Vector3(12.0, 0.0, 15.0)]), # through house_0
		PackedVector3Array([Vector3(18.0, 0.0, 14.0), Vector3(24.0, 0.0, 14.0)]), # through stall_0
		PackedVector3Array([Vector3(-25.0, 0.0, 4.5), Vector3(-15.0, 0.0, 4.5)]), # through water (x < -18)
	]
	w["ways"] = ways
	var faults: Array[Dictionary] = Inspector.check_passers_ways(w)
	var got: Dictionary = {}
	for f: Dictionary in faults:
		got[String(f["detail"]["obstacle"])] = true
	check(got.has("wall"), "expected way through wall")
	check(got.has("stall"), "expected way through stall")
	check(got.has("water"), "expected way through water")


func _clean_world() -> Dictionary:
	var buildings: Array[Dictionary] = [
		_make_house("house_0", Rect2(0.0, 12.0, 8.0, 6.0), 0.0, 3.5),
	]
	var stalls: Array[Dictionary] = [
		_make_stall("stall_0", Vector3(21.0, 0.0, 14.0), 0.0, 0.0),
	]
	var plants: Array[Dictionary] = [
		{
			"id": "tree_0",
			"kind": "tree_round_a",
			"category": "tree",
			"xf": Transform3D(Basis.IDENTITY, Vector3(-6.0, 0.0, 14.0)),
			"pos": Vector3(-6.0, 0.0, 14.0),
			"yaw": 0.0,
			"scale": 1.0,
			"radius": 2.5,
			"foot_radius": 0.35,
			"local_min_y": 0.0,
			"min_y": 0.0,
			"max_y": 6.0,
		},
	]
	# Street runs east-west at z=0 with width 6 m ([-3, 3]) and 3 m pavements ([-6, -3], [3, 6]).
	var streets: Array = [
		{"kind": "primary", "width": 6.0, "walk": 3.0, "bridge": false, "line": [[-30.0, 0.0], [50.0, 0.0]]},
	]
	var road_clr: Callable = func(v: Vector3) -> float: return absf(v.z) - 3.0
	var street_clr: Callable = func(v: Vector3) -> float: return absf(v.z) - 6.0
	var on_pave: Callable = func(v: Vector3) -> bool: return absf(v.z) >= 3.0 and absf(v.z) < 6.0
	var water_d: Callable = func(v: Vector3) -> float: return 1.0 if v.x < -18.0 else 0.0
	var height_at: Callable = func(_v: Vector3) -> float: return 0.0
	var ways: Array[PackedVector3Array] = [
		PackedVector3Array([Vector3(-10.0, 0.0, 4.5), Vector3(30.0, 0.0, 4.5)]),
	]
	return {
		"height_at": height_at,
		"road_clearance": road_clr,
		"street_clearance": street_clr,
		"on_pavement": on_pave,
		"water_depth": water_d,
		"buildings": buildings,
		"building_grid": Inspector._index_boxes(buildings),
		"stalls": stalls,
		"plants": plants,
		"poles": [],
		"tanks": [],
		"fences": [],
		"stands": [],
		"doors": [
			{
				"id": "service_door_0",
				"name": "Clean Clinic",
				"kind": "service",
				"wall": Vector2(4.0, 12.0),
				"out": Vector2(0.0, -1.0),
				"reach": 0.0,
				"floor_y": 0.2,
				"building_index": 0,
			},
		],
		"ways": ways,
		"people": [Vector3(21.0, 0.0, 15.0)],
		"streets": streets,
		"pavement_samples": [],
		"lamps": [],
	}


func _make_house(id: String, rect: Rect2, min_y: float, max_y: float) -> Dictionary:
	var ring := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	return {
		"id": id,
		"index": 0,
		"kind": "house",
		"ring": ring,
		"box": rect,
		"floor_y": min_y + 0.2,
		"roof_y": max_y,
		"min_y": min_y,
		"max_y": max_y,
		"named": false,
	}


func _make_stall(id: String, pos: Vector3, yaw: float, local_min_y: float) -> Dictionary:
	var xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var half: Vector2 = MarketStall.SIZE * 0.5
	var ring: PackedVector2Array = Inspector._xf_rect(xf, half)
	return {
		"id": id,
		"index": 0,
		"xf": xf,
		"pos": pos,
		"half": half,
		"yaw": yaw,
		"ring": ring,
		"box": Inspector._ring_box(ring),
		"local_min_y": local_min_y,
		"min_y": pos.y + local_min_y,
		"max_y": pos.y + 2.2,
		"model": "stall_s0_c0",
	}
