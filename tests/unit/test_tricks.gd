extends TestCase

const DT: float = 1.0 / 60.0


func _fly_trick(engine: TrickEngine, dir: Vector2, hold_s: float, total_air_s: float,
		assist: bool, mass_kg: float, pitch_deg: float = 0.0, roll_deg: float = 0.0,
		yaw_deg: float = 0.0, speed_mps: float = 18.0, release_before_land: bool = true,
		jump_id: StringName = &"") -> Dictionary:
	var steps: int = maxi(roundi(total_air_s / DT), 2)
	var out: Dictionary = {}
	for i: int in steps:
		var t: float = float(i) * DT
		var left: float = maxf(total_air_s - t, 0.0)
		var hold: bool = t <= hold_s if release_before_land else true
		out = engine.step(DT, true, hold, dir, left, assist, mass_kg, 0.0, 0.0, 0.0, speed_mps, false, jump_id)
		check(out.is_empty(), "trick finished while still airborne")
	# Touchdown step.
	return engine.step(DT, false, not release_before_land, dir, 0.0, assist, mass_kg,
		deg_to_rad(pitch_deg), deg_to_rad(roll_deg), deg_to_rad(yaw_deg), speed_mps, false, jump_id)


func test_catalog_has_easy_and_medium_tricks_with_key_poses() -> void:
	var required: Array[StringName] = [
		&"one_hander", &"one_footer", &"no_footer",
		&"no_hander", &"can_can", &"heel_clicker", &"whip",
	]
	check(TrickCatalog.all().size() >= required.size(), "expected at least 7 tricks")
	for id: StringName in required:
		var def: TrickDef = TrickCatalog.trick(id)
		check(def != null, "missing trick %s" % id)
		if def != null:
			check(not def.key_poses.is_empty(), "%s missing prepared key poses" % id)
			var picked: TrickDef = TrickCatalog.pick_for_direction(def.direction)
			check(picked != null and picked.id == id, "direction pick failed for %s" % id)
	check(TrickCatalog.pick_for_direction(Vector2.ZERO) == null, "deadzone should pick nothing")


func test_hold_time_combos_decay_weight_bonus_and_crash_loss() -> void:
	var engine := TrickEngine.new()
	var short_out: Dictionary = _fly_trick(engine, Vector2(-1, 0), 0.25, 0.9, false, 115.0, 0.0, 0.0, 0.0, 18.0, true, &"j1")
	check(short_out.get(&"grade", 0) == TrickEngine.LandingGrade.CLEAN, "short clean landing")
	var short_pts: int = int(short_out.get(&"points", 0))
	check(short_pts > 0, "short trick awarded no points")

	# Holding longer on a fresh engine pays more.
	var long_eng := TrickEngine.new()
	var long_out: Dictionary = _fly_trick(long_eng, Vector2(-1, 0), 0.70, 1.3, false, 115.0, 0.0, 0.0, 0.0, 18.0, true, &"j1")
	check(int(long_out.get(&"points", 0)) > short_pts, "longer hold did not pay more")

	# Repeating the same trick on the same jump pays less.
	var repeat_out: Dictionary = _fly_trick(engine, Vector2(-1, 0), 0.25, 0.9, false, 115.0, 0.0, 0.0, 0.0, 18.0, true, &"j1")
	check(int(repeat_out.get(&"points", 0)) < short_pts, "repeat trick did not decay")

	# Heavy bike earns a bonus over a light bike for the same trick.
	var light_eng := TrickEngine.new()
	var heavy_eng := TrickEngine.new()
	var light_out: Dictionary = _fly_trick(light_eng, Vector2(0, 1), 0.6, 1.4, false, 105.0, 0.0, 0.0, 0.0, 18.0, true, &"j2")
	var heavy_out: Dictionary = _fly_trick(heavy_eng, Vector2(0, 1), 0.6, 1.4, false, 220.0, 0.0, 0.0, 0.0, 18.0, true, &"j2")
	check(int(heavy_out.get(&"points", 0)) > int(light_out.get(&"points", 0)), "heavy bike bonus missing")

	# Combining two distinct tricks in one jump multiplies score.
	var combo_eng := TrickEngine.new()
	for i: int in 32: # 0.53 s: one-hander
		combo_eng.step(DT, true, i < 18, Vector2(-1, 0), 1.6 - i * DT, false, 115.0, 0.0, 0.0, 0.0, 18.0, false, &"combo_j")
	for i: int in 42: # 0.70 s: one-footer
		combo_eng.step(DT, true, i < 22, Vector2(1, 0), 1.0 - i * DT, false, 115.0, 0.0, 0.0, 0.0, 18.0, false, &"combo_j")
	var combo_out: Dictionary = combo_eng.step(DT, false, false, Vector2.ZERO, 0.0, false, 115.0, 0.0, 0.0, 0.0, 18.0, false, &"combo_j")
	check(int(combo_out.get(&"combo_count", 0)) == 2, "expected 2 unique tricks in combo")
	check(float(combo_out.get(&"combo_multiplier", 1.0)) > 1.3, "expected combo multiplier > 1.3")

	# Crashing loses the entire jump's score.
	var crash_eng := TrickEngine.new()
	var before: int = crash_eng.banked_score
	var crash_out: Dictionary = _fly_trick(crash_eng, Vector2(0, 1), 0.6, 1.0, false, 115.0, 0.0, 0.0, 0.0, 18.0, false, &"j3")
	check(crash_out.get(&"grade", 0) == TrickEngine.LandingGrade.CRASH, "late release did not crash")
	check(bool(crash_out.get(&"force_crash", false)), "late release did not request force_crash")
	check(int(crash_out.get(&"points", 0)) == 0, "crash awarded points")
	check(int(crash_out.get(&"lost_points", 0)) > 0, "crash did not report lost points")
	check(crash_eng.banked_score == before, "crash changed banked score")


func test_tricks_assist_and_balance_shaken() -> void:
	var no_assist := TrickEngine.new()
	var late_out: Dictionary = _fly_trick(no_assist, Vector2(-1, 0), 1.2, 1.0, false, 115.0, 0.0, 0.0, 0.0, 18.0, false, &"a1")
	check(bool(late_out.get(&"force_crash", false)), "without assist, holding past landing must crash")
	var bal_crash := Balance.new()
	var trigger: bool = no_assist.apply_landing_to_balance(bal_crash, late_out)
	check(trigger and bal_crash.shaken >= 0.99, "balance.shaken not maxed on late release crash")

	var with_assist := TrickEngine.new()
	var safe_out: Dictionary = _fly_trick(with_assist, Vector2(-1, 0), 1.2, 1.0, true, 115.0, 0.0, 0.0, 0.0, 18.0, false, &"a1")
	check(not bool(safe_out.get(&"force_crash", false)), "Tricks assist did not release in time")
	check(bool(safe_out.get(&"used_assist", false)), "used_assist flag missing")
	check(int(safe_out.get(&"points", 0)) > 0, "assist landing should still award reduced points")

	# Assist pays less than a clean manual release of the same duration.
	var manual := TrickEngine.new()
	var manual_out: Dictionary = _fly_trick(manual, Vector2(-1, 0), 0.78, 1.0, false, 115.0, 0.0, 0.0, 0.0, 18.0, true, &"a1")
	check(int(safe_out.get(&"points", 0)) < int(manual_out.get(&"points", 0)),
		"assist score (%d) should be lower than manual (%d)" % [int(safe_out.get(&"points", 0)), int(manual_out.get(&"points", 0))])


func test_200_automated_landings_and_no_stuck_state() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var engine := TrickEngine.new()
	var bal := Balance.new()
	var tricks: Array[TrickDef] = TrickCatalog.all()
	var clean_count: int = 0
	var crash_count: int = 0
	var hard_or_sketchy: int = 0

	for i: int in 200:
		var def: TrickDef = tricks[i % tricks.size()]
		var air_s: float = rng.randf_range(0.65, 1.9)
		var mode: int = i % 5
		var assist: bool = (mode == 3)
		var hold_until_land: bool = (mode == 2 or mode == 3)
		var hold_s: float = air_s + 0.5 if hold_until_land else rng.randf_range(0.18, maxf(air_s - 0.35, 0.2))
		var pitch_deg: float = 0.0
		var roll_deg: float = 0.0
		var yaw_deg: float = 0.0
		var speed: float = rng.randf_range(12.0, 26.0)
		if mode == 1:
			pitch_deg = rng.randf_range(15.0, 38.0)
			roll_deg = rng.randf_range(-20.0, 20.0)
		elif mode == 4:
			pitch_deg = rng.randf_range(62.0, 82.0)

		bal.reset()
		var out: Dictionary = _fly_trick(engine, def.direction, hold_s, air_s, assist,
			rng.randf_range(105.0, 225.0), pitch_deg, roll_deg, yaw_deg, speed, not hold_until_land,
			StringName("jump_%d" % (i % 4)))
		engine.apply_landing_to_balance(bal, out)

		# No trick may ever leave a stuck state after touchdown.
		check(engine.phase == TrickEngine.Phase.IDLE, "stuck phase after landing %d" % i)
		check(engine.active_trick == null, "stuck active_trick after landing %d" % i)
		check(engine.active_pose().is_empty(), "stuck active_pose after landing %d" % i)

		var grade: int = int(out.get(&"grade", TrickEngine.LandingGrade.NONE))
		if mode == 2 or mode == 4:
			check(grade == TrickEngine.LandingGrade.CRASH, "landing %d mode %d expected crash, got %d" % [i, mode, grade])
			check(bal.shaken >= 0.99, "landing %d expected shaken=1.0" % i)
			crash_count += 1
		elif mode == 3:
			check(grade != TrickEngine.LandingGrade.CRASH, "assist landing %d crashed unexpectedly: %s" % [i, out])
			clean_count += 1
		elif grade == TrickEngine.LandingGrade.CLEAN or grade == TrickEngine.LandingGrade.GOOD:
			clean_count += 1
		elif grade == TrickEngine.LandingGrade.SKETCHY or grade == TrickEngine.LandingGrade.HARD:
			hard_or_sketchy += 1
		elif grade == TrickEngine.LandingGrade.CRASH:
			crash_count += 1

	check(clean_count >= 40 and crash_count >= 60 and hard_or_sketchy >= 10,
		"unexpected 200-landing spread: clean=%d sketchy/hard=%d crash=%d" % [clean_count, hard_or_sketchy, crash_count])


func test_readout_and_test_park_trick_ramps() -> void:
	var readout := TrickReadout.new()
	tree.root.add_child(readout)
	var eng := TrickEngine.new()
	eng.step(DT, true, true, Vector2(-1, 0), 1.0, false, 115.0, 0.0, 0.0, 0.0, 18.0, false)
	eng.step(0.2, true, true, Vector2(-1, 0), 0.8, false, 115.0, 0.0, 0.0, 0.0, 18.0, false)
	readout.update_from(eng.snapshot(), DT)
	check(readout._panel.visible, "readout panel should show active trick")
	var done: Dictionary = eng.step(DT, false, false, Vector2.ZERO, 0.0, false, 115.0, 0.0, 0.0, 0.0, 18.0, false)
	check(not done.is_empty(), "expected late crash outcome")
	readout.update_from(eng.snapshot(), DT)
	check(not readout._panel.visible and readout._toast.visible, "readout should show landing toast")
	readout.queue_free()

	var park: TestPark = (load("res://world/test_park.tscn") as PackedScene).instantiate()
	tree.root.add_child(park)
	await physics_steps(1)
	check(park.zones().has(&"big_jump") and park.zones().has(&"flip_ramp"), "TestPark missing trick zones")
	var big_peak: float = 0.0
	var flip_peak: float = 0.0
	var flip_max_angle: float = 0.0
	for z: int in range(170, 100, -1):
		big_peak = maxf(big_peak, park.height_at(Vector3(TestPark.TRICK_JUMPS_X, 0.0, z)))
	for z: int in range(68, 20, -1):
		var h0: float = park.height_at(Vector3(TestPark.TRICK_JUMPS_X, 0.0, z))
		var h1: float = park.height_at(Vector3(TestPark.TRICK_JUMPS_X, 0.0, z - 1))
		flip_peak = maxf(flip_peak, h0)
		flip_max_angle = maxf(flip_max_angle, rad_to_deg(atan(h1 - h0)))
	check_between(big_peak, 4.2, 4.7, "big jump height")
	check_between(flip_peak, 4.9, 5.4, "flip ramp height")
	check_between(flip_max_angle, 27.0, 34.9, "flip ramp launch angle")
	park.queue_free()
	await physics_steps(1)
