extends TestCase

const DT: float = 1.0 / 30.0


func _deliver(runner: MissionRunner, goal: Vector3, speed_mps: float = 0.0,
		crashed: bool = false, hold_s: float = 0.6) -> Dictionary:
	var res: Dictionary = {}
	var steps: int = maxi(ceili(hold_s / DT), 1)
	for _i: int in steps:
		res = runner.step(DT, goal, 0.0, 0.0, 0.0, false, crashed, speed_mps)
		if not res.is_empty():
			return res
	return res


func test_catalog_limits_and_dynamic_goal_marker() -> void:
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
		var min_time: float = def.expected_time_s()
		check(min_time > 0.0 and def.time_limit_s >= min_time,
			"%s time_limit_s (%.1f) below trail fair time (%.1f)" % [def.id, def.time_limit_s, min_time])

	var markers := MissionMarkers.new()
	tree.root.add_child(markers)
	markers.setup(list)
	check(markers.marker_count() == list.size(), "marker count mismatch")

	var small_goal := MissionDef.new()
	small_goal.goal_position = Vector3.ZERO
	small_goal.goal_radius = 6.0
	var big_goal := MissionDef.new()
	big_goal.goal_position = Vector3(10.0, 0.0, 0.0)
	big_goal.goal_radius = 28.0
	markers.set_active_goal(small_goal)
	var r_small: float = markers.active_goal_mesh_radius()
	markers.set_active_goal(big_goal)
	var r_big: float = markers.active_goal_mesh_radius()
	check(markers.active_goal_radius() == 28.0, "active_goal_radius did not update")
	check(r_big > r_small * 3.0, "goal marker mesh did not scale with goal_radius (%.2f vs %.2f)" % [r_small, r_big])
	markers.set_active_goal(null)
	markers.queue_free()
	await physics_steps(1)


func test_arrival_requires_stopping_upright_for_half_second() -> void:
	var farm: MissionDef = MissionCatalog.mission(&"farm_delivery")
	var runner := MissionRunner.new()
	runner.start(farm)

	# Flying through at 80 km/h (~22.2 m/s) must NOT deliver.
	var fast_res: Dictionary = _deliver(runner, farm.goal_position, 22.2, false, 1.0)
	check(fast_res.is_empty(), "flying through goal at 80 km/h must not deliver")

	# Sliding through while crashed at 0.5 m/s must NOT deliver.
	var down_res: Dictionary = _deliver(runner, farm.goal_position, 0.5, true, 1.0)
	check(down_res.is_empty(), "sliding through goal crashed must not deliver")

	# Recover upright and wait briefly (< 0.5 s): still not delivered.
	var brief_res: Dictionary = runner.step(0.25, farm.goal_position, 0.0, 0.0, 0.0, false, false, 0.5)
	check(brief_res.is_empty(), "0.25 s stop must not complete delivery yet")

	# Hold upright below 2 m/s past 0.5 s: now delivered.
	var ok_res: Dictionary = runner.step(0.30, farm.goal_position, 0.0, 0.0, 0.0, false, false, 0.5)
	check(bool(ok_res.get(&"succeeded", false)), "stopped upright delivery should succeed")


func test_farm_delivery_scoring_damage_and_failure() -> void:
	var farm: MissionDef = MissionCatalog.mission(&"farm_delivery")
	var clean_run := MissionRunner.new()
	check(clean_run.start(farm), "start clean farm delivery")
	var pos: Vector3 = farm.start_position
	var res_clean: Dictionary = {}
	for _i: int in 120:
		pos = pos.lerp(farm.goal_position, 0.05)
		res_clean = clean_run.step(DT, pos, 1.0, 2.0, 0.2, false, false, 6.0)
		if not res_clean.is_empty():
			break
	check(res_clean.is_empty(), "still moving fast near goal")
	res_clean = _deliver(clean_run, farm.goal_position, 0.4, false, 0.6)
	check(bool(res_clean.get(&"succeeded", false)), "clean farm delivery should succeed")
	var clean_payout: int = int(res_clean.get(&"payout", 0))
	check(clean_payout > farm.base_reward, "fast clean delivery should include time bonus")
	check(int(res_clean.get(&"crates_intact", 0)) == farm.crate_count, "all crates intact on clean run")

	# Hard landings and a fall reduce crates and pay.
	var rough_run := MissionRunner.new()
	rough_run.start(farm)
	rough_run.step(DT, farm.start_position, 0.0, 0.0, 0.0, true, false, 5.0)
	rough_run.step(DT, farm.start_position, 0.0, 0.0, 0.0, true, false, 5.0)
	check(rough_run.hard_landings == 1, "landing cooldown failed to gate duplicate frame")
	rough_run.step(1.2, farm.start_position, 0.0, 0.0, 0.0, false, true, 0.0)
	rough_run.step(DT, farm.start_position, 0.0, 0.0, 0.0, false, true, 0.0)
	check(rough_run.falls == 1, "fall cooldown failed to gate held crash frame")
	var res_rough: Dictionary = _deliver(rough_run, farm.goal_position, 0.2, false, 0.6)
	check(bool(res_rough.get(&"succeeded", false)), "rough delivery still passable")
	check(int(res_rough.get(&"payout", 0)) < clean_payout, "damage did not reduce payout")
	check(int(res_rough.get(&"crates_intact", 0)) < farm.crate_count, "damage did not break crates")

	# Too many falls ruin cargo and fail the mission.
	var ruined_run := MissionRunner.new()
	ruined_run.start(farm)
	var fail_res: Dictionary = {}
	for _i: int in 4:
		fail_res = ruined_run.step(1.2, farm.start_position, 0.0, 0.0, 0.0, false, true, 0.0)
		if not fail_res.is_empty():
			break
		ruined_run.step(0.1, farm.start_position, 0.0, 0.0, 0.0, false, false, 0.0)
	check(not bool(fail_res.get(&"succeeded", true)), "ruined cargo should fail")
	check(fail_res.get(&"reason", &"") == &"cargo_ruined", "wrong fail reason: %s" % fail_res.get(&"reason", &""))
	check(int(fail_res.get(&"payout", -1)) == 0, "failed delivery must pay 0")


func test_boda_ride_comfort_late_pay_and_give_up() -> void:
	var boda: MissionDef = MissionCatalog.mission(&"boda_ride")
	var smooth := MissionRunner.new()
	smooth.start(boda)
	for _i: int in 60:
		smooth.step(0.5, boda.start_position, 1.5, 2.0, deg_to_rad(12.0), false, false, 7.0)
	var res_smooth: Dictionary = _deliver(smooth, boda.goal_position, 0.3, false, 0.6)
	check(bool(res_smooth.get(&"succeeded", false)), "smooth boda ride succeeded")
	check(String(res_smooth.get(&"rating", "")) == "smooth", "expected smooth rating")

	# Harsh braking, bumps and steep lean degrade comfort, rating and payout.
	var scary := MissionRunner.new()
	scary.start(boda)
	for _i: int in 10:
		scary.step(0.2, boda.start_position, 14.0, 12.0, deg_to_rad(45.0), false, false, 8.0)
	var res_scary: Dictionary = _deliver(scary, boda.goal_position, 0.3, false, 0.6)
	check(scary.brake_hits >= 1 and scary.bump_hits >= 1 and scary.lean_hits >= 1, "comfort hits not tracked")
	check(bool(res_scary.get(&"succeeded", false)), "moderate harsh ride should still finish")
	check(float(res_scary.get(&"condition", 1.0)) < 0.80, "harsh riding did not lower comfort")
	check(String(res_scary.get(&"rating", "")) != "smooth", "harsh ride rated smooth")
	check(int(res_scary.get(&"payout", 0)) < int(res_smooth.get(&"payout", 0)), "lower comfort did not reduce pay")

	# Sustained awful riding makes the passenger bail out.
	var bail := MissionRunner.new()
	bail.start(boda)
	var bail_res: Dictionary = {}
	for _i: int in 60:
		bail_res = bail.step(0.2, boda.start_position, 16.0, 13.0, deg_to_rad(48.0), false, false, 8.0)
		if not bail_res.is_empty():
			break
	check(not bool(bail_res.get(&"succeeded", true)) and bail_res.get(&"reason", &"") == &"passenger_left",
		"sustained harsh riding should fail with passenger_left: %s" % bail_res)

	# Being late reduces pay steadily down to ~30%, instead of failing immediately.
	var late := MissionRunner.new()
	late.start(boda)
	var halfway_late: float = (boda.time_limit_s + boda.give_up_time_s()) * 0.5
	late.step(halfway_late, boda.start_position, 0.0, 0.0, 0.0, false, false, 6.0)
	check(late.state == MissionRunner.State.ACTIVE, "late inside give-up window must stay active")
	var late_res: Dictionary = _deliver(late, boda.goal_position, 0.3, false, 0.6)
	check(bool(late_res.get(&"succeeded", false)), "late delivery inside give-up window should succeed")
	check(late_res.get(&"reason", &"") == &"delivered_late", "expected delivered_late reason")
	var expected_late_pay: int = roundi(float(boda.base_reward) * 0.65)
	check_between(float(late_res.get(&"payout", 0)), float(expected_late_pay - 20), float(expected_late_pay + 20),
		"halfway late payout should be ~65% of base")

	# Far past the limit (past give_up_time_s), the client gives up.
	var expired := MissionRunner.new()
	expired.start(boda)
	var exp_res: Dictionary = expired.step(boda.give_up_time_s() + 5.0, boda.start_position, 0.0, 0.0, 0.0, false, false, 6.0)
	check(not bool(exp_res.get(&"succeeded", true)) and exp_res.get(&"reason", &"") == &"time_expired",
		"past give_up_time_s should fail with time_expired")


func test_bike_comfort_meter_kinematics() -> void:
	var meter := BikeComfortMeter.new()
	var slope_up: Vector3 = Vector3(0.0, 0.96, -0.28).normalized()
	var fwd: Vector3 = Vector3(0.0, -0.28, -0.96).normalized()
	var b_up: Vector3 = slope_up
	meter.sample_kinematics(0.02, fwd * 12.0, fwd, b_up, slope_up, false, 0.0, false)
	# Hard braking step (deceleration of 10 m/s^2) and no vertical spike.
	meter.sample_kinematics(0.05, fwd * 11.5, fwd, b_up, slope_up, false, 0.0, false)
	check_between(meter.brake_decel_mps2, 9.5, 10.5, "brake deceleration mismatch")
	check(not meter.hard_landing, "grounded step should not flag hard_landing")

	# Airborne drop then touchdown flags hard_landing.
	meter.sample_kinematics(0.05, Vector3(0.0, -6.0, -10.0), Vector3.FORWARD, Vector3.UP, Vector3.UP, true, 0.55, false)
	meter.sample_kinematics(0.05, Vector3(0.0, 0.0, -10.0), Vector3.FORWARD, Vector3.UP, Vector3.UP, false, 0.0, false)
	check(meter.hard_landing, "touchdown from 6 m/s drop should flag hard_landing")
	check(meter.vertical_jolt_mps2 > 50.0, "hard drop should report high vertical jolt")

	# Lean angle measured relative to ground normal.
	var tilted_up: Vector3 = (Vector3.UP * cos(deg_to_rad(30.0)) + Vector3.RIGHT * sin(deg_to_rad(30.0))).normalized()
	meter.sample_kinematics(0.05, Vector3.FORWARD * 8.0, Vector3.FORWARD, tilted_up, Vector3.UP, false, 0.0, false)
	check_between(absf(rad_to_deg(meter.lean_rad)), 28.0, 32.0, "lean angle mismatch")


func test_mission_save_round_trip_bad_backup_and_2000_mutations() -> void:
	var path: String = "user://test_missions_save_tmp.json"
	var bad_path: String = path + ".bad"
	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_bad: String = ProjectSettings.globalize_path(bad_path)
	for p: String in [abs_path, abs_bad]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)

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

	# Corrupt file must be preserved as .bad and never leave dirty state.
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{not valid json!!!")
	f.close()
	var broken := MissionSave.new(path)
	check(broken.load_from_disk() == ERR_PARSE_ERROR, "corrupt json should return ERR_PARSE_ERROR")
	check(broken.total_earned == 0 and broken.records.is_empty(), "corrupt load left dirty state")
	check(FileAccess.file_exists(bad_path), "corrupt save was not preserved as .bad")
	check(FileAccess.get_file_as_string(bad_path) == "{not valid json!!!", ".bad content mismatch")

	# Fuzz 2,000 mutated JSON/binary payloads: no script errors, never crashes.
	var rng := RandomNumberGenerator.new()
	rng.seed = 4042026
	var samples: Array[String] = [
		"{\"version\": [1], \"total_earned\": {\"a\": 1}, \"records\": []}",
		"{\"version\": 1, \"total_earned\": \"lots\", \"records\": {\"m\": {\"completed\": [1,2], \"best_payout\": {}, \"best_time_s\": null, \"best_condition\": \"bad\", \"last_rating\": [9]}}}",
		"{\"version\": 1, \"total_earned\": 1e99, \"records\": {\"m\": {\"completed\": -5, \"best_condition\": 99.0}}}",
		"{\"version\": {}, \"total_earned\": 10, \"records\": {}}",
		"{\"version\": 1, \"total_earned\": null, \"records\": {\"\": {}}}",
		"[]",
		"12345",
		"\"hello\"",
		"",
		"{\"version\": 99, \"total_earned\": 5}",
	]
	for i: int in 2000:
		var wf: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if i < samples.size():
			wf.store_string(samples[i])
		elif i % 3 == 0:
			var base: String = samples[i % samples.size()]
			var cut: int = rng.randi_range(0, base.length())
			wf.store_string(base.left(cut) + char(rng.randi_range(32, 126)) + base.substr(mini(cut + 1, base.length())))
		else:
			var raw := PackedByteArray()
			var n: int = rng.randi_range(0, 64)
			raw.resize(n)
			for j: int in n:
				raw[j] = rng.randi_range(0, 255)
			wf.store_buffer(raw)
		wf.close()
		var probe := MissionSave.new(path)
		var _err: Error = probe.load_from_disk()
		check(probe.total_earned >= 0 and probe.total_earned <= MissionSave.MAX_PAYOUT,
			"mutation %d produced out-of-range total_earned: %d" % [i, probe.total_earned])

	# Original .bad file must not have been overwritten by subsequent corrupt loads.
	check(FileAccess.get_file_as_string(bad_path) == "{not valid json!!!", ".bad file was overwritten")

	for p: String in [abs_path, abs_bad]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
