extends TestCase

const FOUR: Array[StringName] = [&"mbuzi_300", &"tumaini_150", &"savanna_450", &"tsavo_1000"]

static var _course: RivalCourse
static var _line: RacingLine


func _track() -> RacingLine:
	if not is_instance_valid(_course):
		_course = RivalCourse.new()
		tree.root.add_child(_course)
		_line = RacingLine.new(_course.curve, _course)
		await physics_steps(2)
	return _line


func _rival(line: RacingLine, id: StringName, skill: float, shown: bool = false, start: float = 2.0) -> Rival:
	var rival := Rival.new()
	tree.root.add_child(rival)
	rival.setup(BikeBuild.stock(id), line, skill, 5, shown, start)
	# They pass through each other: overtaking is not this rider's job yet.
	rival.bike.collision_mask = 1
	return rival


## Rides until every rival has finished, keeping the farthest each strayed within every metre.
func _ride(line: RacingLine, rivals: Array[Rival], seconds: float, until: float = INF) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for rival: Rival in rivals:
		var strayed := PackedFloat32Array()
		strayed.resize(int(line.length) + 2)
		results.append({"strayed": strayed, "top": 0.0})
	for step: int in int(seconds * 120.0):
		await tree.physics_frame
		var riding: int = 0
		for n: int in rivals.size():
			var rival: Rival = rivals[n]
			if rival.driver.finished or rival.driver.progress >= until:
				if not results[n].has("time"):
					results[n]["time"] = rival.time
				continue
			riding += 1
			if rival.is_down():
				continue
			var metre: int = int(rival.driver.progress)
			var strayed: PackedFloat32Array = results[n]["strayed"]
			strayed[metre] = maxf(strayed[metre], absf(line.offset_at(rival.bike.global_position, rival.driver.progress)))
			results[n]["strayed"] = strayed
			results[n]["top"] = maxf(results[n]["top"], rival.bike.linear_velocity.length())
		if riding == 0:
			break
	for n: int in rivals.size():
		var rival: Rival = rivals[n]
		var sorted: PackedFloat32Array = results[n]["strayed"]
		sorted.sort()
		var result: Dictionary = results[n]
		result["p95"] = sorted[int(sorted.size() * 0.95)]
		result["worst"] = sorted[sorted.size() - 1]
		print("  %-13s skill %.1f: %s in %.1f s, avg %.1f top %.1f m/s, %d crashes, %d placed back, off line 95%% %.2f worst %.2f m, %.0f us" % [
				rival.name, rival.driver.skill,
				"done" if rival.driver.finished else "at %.0f m" % rival.driver.progress, rival.time,
				rival.driver.progress / maxf(rival.time, 0.1), result["top"], rival.crashes, rival.placed_back,
				result["p95"], result["worst"], float(rival.driver_usec) / maxi(rival.driver_steps, 1)])
	return results


func _free(rivals: Array[Rival]) -> void:
	for rival: Rival in rivals:
		rival.queue_free()
	await physics_steps(1)


func test_middle_skill_finishes_on_four_bikes() -> void:
	var line: RacingLine = await _track()
	check(line.length > 800.0, "course too short")
	var rivals: Array[Rival] = []
	for id: StringName in FOUR:
		var rival: Rival = _rival(line, id, 0.5)
		rival.name = String(id)
		rivals.append(rival)
	var results: Array[Dictionary] = await _ride(line, rivals, 130.0)
	for n: int in rivals.size():
		check(rivals[n].driver.finished, "%s did not finish" % FOUR[n])
		check(rivals[n].placed_back == 0, "%s placed back %d times" % [FOUR[n], rivals[n].placed_back])
		check(rivals[n].crashes == 0, "%s crashed %d times" % [FOUR[n], rivals[n].crashes])
		check(results[n]["p95"] < 2.0, "%s 95%% off line %.2f" % [FOUR[n], results[n]["p95"]])
		check(results[n]["worst"] < 3.0, "%s strayed %.2f" % [FOUR[n], results[n]["worst"]])
		check(float(rivals[n].driver_usec) / rivals[n].driver_steps < 150.0, "driver far too slow")
	await _free(rivals)


func test_skill_is_quicker_and_runs_repeat() -> void:
	var line: RacingLine = await _track()
	var rivals: Array[Rival] = [_rival(line, &"savanna_450", 0.1), _rival(line, &"savanna_450", 0.9),
			_rival(line, &"savanna_450", 0.9)]
	for n: int in rivals.size():
		rivals[n].name = "savanna_%d" % n
	# The first jump, the gravel descent and the hairpin are enough to tell riders apart.
	var far: float = 500.0
	var results: Array[Dictionary] = await _ride(line, rivals, 70.0, far)
	for rival: Rival in rivals:
		check(rival.driver.progress >= far and rival.placed_back == 0, "did not ride it cleanly")
	var slow: float = results[0].get("time", INF)
	var quick: float = results[1].get("time", INF)
	print("  to %.0f m: skill 0.1 %.1f s, skill 0.9 %.1f s" % [far, slow, quick])
	check(quick < slow * 0.92, "skill buys little: %.1f against %.1f s" % [quick, slow])
	check_near(results[2].get("time", 0.0), quick, 0.02, "same seed, different ride")
	await _free(rivals)


func test_laps_the_test_park() -> void:
	var park := TestPark.new()
	tree.root.add_child(park)
	var curve := Curve3D.new()
	# A stadium on the paved flat and the grass beside it, ridden clockwise from above.
	for i: int in 101:
		curve.add_point(Vector3(-24.3, 0.0, 50.0 - i))
	for i: int in range(1, 76):
		curve.add_point(Vector3(-24.3 * cos(PI * i / 76.0), 0.0, -50.0 - 24.3 * sin(PI * i / 76.0)))
	for i: int in 101:
		curve.add_point(Vector3(24.3, 0.0, -50.0 + i))
	for i: int in range(1, 77):
		curve.add_point(Vector3(24.3 * cos(PI * i / 76.0), 0.0, 50.0 + 24.3 * sin(PI * i / 76.0)))
	var line := RacingLine.new(curve, park, true)
	await physics_steps(2)
	var rival: Rival = _rival(line, &"kongoni_240", 0.5, false, 0.0)
	var travelled: float = 0.0
	var last: float = 0.0
	var worst: float = 0.0
	for step: int in 120 * 70:
		await tree.physics_frame
		travelled += wrapf(rival.driver.progress - last, -line.length * 0.5, line.length * 0.5)
		last = rival.driver.progress
		worst = maxf(worst, absf(line.offset_at(rival.bike.global_position, last)))
		if travelled > line.length * 1.05:
			break
	print("  park loop: %.0f m in %.1f s, worst %.2f m off" % [travelled, rival.time, worst])
	check(travelled > line.length * 1.05, "did not get round and on: %.0f of %.0f m" % [travelled, line.length])
	check(rival.crashes == 0 and rival.placed_back == 0, "fell or was placed back")
	check(worst < 2.0, "strayed %.2f m" % worst)
	await _free([rival])
	park.queue_free()
	await physics_steps(1)


func _knock_down(rival: Rival) -> void:
	await physics_steps(240)
	var state: BikeState = rival.bike.get_state()
	state.rotation = Quaternion(-rival.bike.global_basis.z.normalized(), 1.4) * state.rotation
	rival.bike.apply_state(state)


func test_stuck_and_fallen_riders_are_put_back_and_counted() -> void:
	var line: RacingLine = await _track()
	var held: Rival = _rival(line, &"savanna_450", 0.5)
	held.bike.freeze = true
	await physics_steps(int((Rival.STUCK_SECONDS - 0.5) * 120.0))
	check(held.placed_back == 0, "placed back too soon")
	await physics_steps(120)
	check(held.placed_back == 1, "stuck rider not placed back: %d" % held.placed_back)
	await _free([held])

	var fallen: Rival = _rival(line, &"savanna_450", 0.5)
	await _knock_down(fallen)
	await physics_steps(120 * 6)
	check(fallen.crashes == 1 and fallen.placed_back == 1, "crashes %d, placed back %d" % [fallen.crashes, fallen.placed_back])
	check(not fallen.is_down() and fallen.bike.forward_speed() > 3.0, "not riding again")
	await _free([fallen])


func test_rider_figure_gets_up_and_rides_on() -> void:
	var line: RacingLine = await _track()
	var rival: Rival = _rival(line, &"savanna_450", 0.5, true)
	await _knock_down(rival)
	var steps: int = 0
	while rival.recoveries == 0 and rival.placed_back == 0 and steps < 120 * 20:
		await tree.physics_frame
		steps += 1
	await physics_steps(240)
	print("  up and riding after %.1f s" % (steps / 120.0))
	check(rival.crashes == 1 and rival.recoveries == 1, "crashes %d, got up %d" % [rival.crashes, rival.recoveries])
	check(rival.placed_back == 0, "had to be placed back")
	check(not rival.is_down() and rival.bike.forward_speed() > 3.0, "not riding again")
	await _free([rival])
	# The last to use the course.
	_course.free()
