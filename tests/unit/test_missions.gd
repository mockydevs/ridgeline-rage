extends TestCase

const DT: float = 1.0 / 30.0


func test_catalog_and_mai_mahiu_markers() -> void:
	var list: Array[MissionDef] = MissionCatalog.for_map(&"mai_mahiu")
	check(list.size() >= 2, "expected at least 2 Mai Mahiu missions")
	var farm: MissionDef = MissionCatalog.mission(&"farm_delivery")
	var boda: MissionDef = MissionCatalog.mission(&"boda_ride")
	check(farm != null and farm.crate_count > 0 and farm.load_kg > 0.0, "farm_delivery data")
	check(boda != null and boda.kind == "boda_ride" and boda.load_kg > 50.0, "boda_ride data")
	for def: MissionDef in list:
		check(absf(def.start_position.x) < 2048.0 and absf(def.start_position.z) < 2048.0,
			"%s start outside Mai Mahiu" % def.id)
		check(absf(def.goal_position.x) < 2048.0 and absf(def.goal_position.z) < 2048.0,
			"%s goal outside Mai Mahiu" % def.id)

	var markers := MissionMarkers.new()
	tree.root.add_child(markers)
	markers.setup(list)
	check(markers.marker_count() == list.size(), "marker count mismatch")
	markers.set_active_goal(farm)
	markers.set_active_goal(null)
	markers.queue_free()
	await physics_steps(1)


func test_farm_delivery_scoring_damage_and_failure() -> void:
	var farm: MissionDef = MissionCatalog.mission(&"farm_delivery")
	var clean_run := MissionRunner.new()
	check(clean_run.start(farm), "start clean farm delivery")
	var pos: Vector3 = farm.start_position
	var res_clean: Dictionary = {}
	for i: int in 120:
		pos = pos.lerp(farm.goal_position, 0.05)
		res_clean = clean_run.step(DT, pos, 1.0, 2.0, 0.2, false, false)
		if not res_clean.is_empty():
			break
	check(bool(res_clean.get(&"succeeded", false)), "clean farm delivery should succeed")
	var clean_payout: int = int(res_clean.get(&"payout", 0))
	check(clean_payout > farm.base_reward, "fast clean delivery should include time bonus")
	check(int(res_clean.get(&"crates_intact", 0)) == farm.crate_count, "all crates intact on clean run")

	# Hard landings and a fall reduce crates and pay.
	var rough_run := MissionRunner.new()
	rough_run.start(farm)
	rough_run.step(DT, farm.start_position, 0.0, 0.0, 0.0, true, false)
	# Immediate repeated landing inside cooldown must not double-count.
	rough_run.step(DT, farm.start_position, 0.0, 0.0, 0.0, true, false)
	check(rough_run.hard_landings == 1, "landing cooldown failed to gate duplicate frame")
	rough_run.step(1.2, farm.start_position, 0.0, 0.0, 0.0, false, true)
	rough_run.step(DT, farm.start_position, 0.0, 0.0, 0.0, false, true)
	check(rough_run.falls == 1, "fall cooldown failed to gate held crash frame")
	var res_rough: Dictionary = rough_run.step(DT, farm.goal_position, 0.0, 0.0, 0.0, false, false)
	check(bool(res_rough.get(&"succeeded", false)), "rough delivery still passable")
	check(int(res_rough.get(&"payout", 0)) < clean_payout, "damage did not reduce payout")
	check(int(res_rough.get(&"crates_intact", 0)) < farm.crate_count, "damage did not break crates")

	# Too many falls ruin cargo and fail the mission.
	var ruined_run := MissionRunner.new()
	ruined_run.start(farm)
	var fail_res: Dictionary = {}
	for i: int in 4:
		fail_res = ruined_run.step(1.2, farm.start_position, 0.0, 0.0, 0.0, false, true)
		if not fail_res.is_empty():
			break
		ruined_run.step(0.1, farm.start_position, 0.0, 0.0, 0.0, false, false)
	check(not bool(fail_res.get(&"succeeded", true)), "ruined cargo should fail")
	check(fail_res.get(&"reason", &"") == &"cargo_ruined", "wrong fail reason: %s" % fail_res.get(&"reason", &""))
	check(int(fail_res.get(&"payout", -1)) == 0, "failed delivery must pay 0")


func test_boda_ride_comfort_and_timeout() -> void:
	var boda: MissionDef = MissionCatalog.mission(&"boda_ride")
	var smooth := MissionRunner.new()
	smooth.start(boda)
	for i: int in 60:
		smooth.step(0.5, boda.start_position, 1.5, 2.0, deg_to_rad(12.0), false, false)
	var res_smooth: Dictionary = smooth.step(0.5, boda.goal_position, 0.0, 0.0, 0.0, false, false)
	check(bool(res_smooth.get(&"succeeded", false)), "smooth boda ride succeeded")
	check(String(res_smooth.get(&"rating", "")) == "smooth", "expected smooth rating")

	# Harsh braking, bumps and steep lean degrade comfort, rating and payout.
	var scary := MissionRunner.new()
	scary.start(boda)
	for i: int in 5:
		scary.step(0.2, boda.start_position, 12.0, 11.0, deg_to_rad(45.0), false, false)
	var res_scary: Dictionary = scary.step(0.1, boda.goal_position, 0.0, 0.0, 0.0, false, false)
	check(scary.brake_hits >= 1 and scary.bump_hits >= 1 and scary.lean_hits >= 1, "comfort hits not tracked")
	check(bool(res_scary.get(&"succeeded", false)), "moderate harsh ride should still finish")
	check(float(res_scary.get(&"condition", 1.0)) < 0.75, "harsh riding did not lower comfort")
	check(String(res_scary.get(&"rating", "")) != "smooth", "harsh ride rated smooth")
	check(int(res_scary.get(&"payout", 0)) < int(res_smooth.get(&"payout", 0)), "lower comfort did not reduce pay")

	# Sustained awful riding makes the passenger bail out.
	var bail := MissionRunner.new()
	bail.start(boda)
	var bail_res: Dictionary = {}
	for i: int in 20:
		bail_res = bail.step(0.2, boda.start_position, 12.0, 11.0, deg_to_rad(45.0), false, false)
		if not bail_res.is_empty():
			break
	check(not bool(bail_res.get(&"succeeded", true)) and bail_res.get(&"reason", &"") == &"passenger_left",
		"sustained harsh riding should fail with passenger_left: %s" % bail_res)

	# Time expiry fails cleanly.
	var late := MissionRunner.new()
	late.start(boda)
	var late_res: Dictionary = late.step(boda.time_limit_s + 5.0, boda.start_position, 0.0, 0.0, 0.0, false, false)
	check(not bool(late_res.get(&"succeeded", true)) and late_res.get(&"reason", &"") == &"time_expired",
		"timeout did not fail mission")


func test_mission_save_round_trip_and_corrupt_recovery() -> void:
	var path: String = "user://test_missions_save_tmp.json"
	var abs_path: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(abs_path)

	var save := MissionSave.new(path)
	check(save.load_from_disk() == ERR_FILE_NOT_FOUND, "missing save should return ERR_FILE_NOT_FOUND")
	save.record_result({
		&"mission_id": &"farm_delivery",
		&"succeeded": true,
		&"payout": 710,
		&"elapsed_s": 142.5,
		&"condition": 0.92,
		&"rating": "smooth",
	})
	save.record_result({
		&"mission_id": &"boda_ride",
		&"succeeded": false,
		&"payout": 0,
		&"elapsed_s": 90.0,
		&"condition": 0.1,
		&"rating": "terrifying",
	})
	check(save.save_to_disk() == OK, "save_to_disk failed")

	var reloaded := MissionSave.new(path)
	check(reloaded.load_from_disk() == OK, "load_from_disk failed")
	check(reloaded.total_earned == 710, "total_earned mismatch")
	check(int(reloaded.record_for(&"farm_delivery").get("completed", 0)) == 1, "completed count mismatch")
	check(int(reloaded.record_for(&"boda_ride").get("failed", 0)) == 1, "failed count mismatch")

	# Corrupt file must not crash or leak stale values.
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{not valid json!!!")
	f.close()
	var broken := MissionSave.new(path)
	check(broken.load_from_disk() == ERR_PARSE_ERROR, "corrupt json should return ERR_PARSE_ERROR")
	check(broken.total_earned == 0 and broken.records.is_empty(), "corrupt load left dirty state")

	DirAccess.remove_absolute(abs_path)
