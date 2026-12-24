extends TestCase
## Straight line driving: pulling away, top speed, braking, reverse, climbing, on simple ground.


func _seconds_to_100(id: StringName) -> float:
	var rig := CarRig.new(tree, id)
	await rig.seconds(1.0)
	rig.input.throttle = 1.0
	var steps: int = 0
	while rig.car.forward_speed() < 100.0 / 3.6 and steps < 40 * CarRig.HZ:
		await tree.physics_frame
		steps += 1
	check_near(rig.car.global_position.x, 0.0, 1.0, "%s wandered off the straight" % id)
	rig.close()
	return float(steps) / CarRig.HZ


func test_saloon_reaches_100_in_11_to_15_s() -> void:
	var time: float = await _seconds_to_100(&"saloon")
	print("     saloon 0-100 km/h: %.1f s" % time)
	check_between(time, 11.0, 15.0, "saloon 0 to 100")


func test_pickup_reaches_100_in_12_to_17_s() -> void:
	var time: float = await _seconds_to_100(&"pickup")
	print("     pickup 0-100 km/h: %.1f s" % time)
	check_between(time, 12.0, 17.0, "pickup 0 to 100")


func test_top_speed_is_near_the_class() -> void:
	# The roads' own figures for these classes, km/h (world/traffic/vehicle_kinds.gd).
	for entry: Array in [[&"saloon", 160.0], [&"pickup", 165.0]]:
		var rig := CarRig.new(tree, entry[0])
		await rig.launch(entry[1] / 3.6 * 0.8)
		rig.slab.position.z = -1500.0
		rig.input.throttle = 1.0
		var last: float = 0.0
		for n: int in 30:
			await rig.seconds(3.0)
			var now: float = rig.car.forward_speed() * 3.6
			# Carry the car back before the slab runs out.
			rig.car.global_position.z += 0.0 if rig.car.global_position.z > -2500.0 else 2500.0
			if now - last < 0.3:
				break
			last = now
		var top: float = rig.car.forward_speed() * 3.6
		print("     %s top speed: %.0f km/h" % [entry[0], top])
		check_between(top, entry[1] * 0.9, entry[1] * 1.1, "%s top speed" % entry[0])
		rig.close()


## Metres from 100 km/h to rest with the pedal hard down.
func _stopping(id: StringName, surface: StringName) -> float:
	var rig := CarRig.new(tree, id, surface)
	await rig.launch(100.0 / 3.6 + 0.3)
	while rig.car.forward_speed() > 100.0 / 3.6:
		await tree.physics_frame
	var from: Vector3 = rig.car.global_position
	rig.input.brake = 1.0
	var steps: int = 0
	while rig.car.forward_speed() > 0.3 and steps < 30 * CarRig.HZ:
		await tree.physics_frame
		steps += 1
	var distance: float = from.distance_to(rig.car.global_position)
	check(absf(rig.car.global_position.x) < 3.0, "%s on %s slewed %.1f m" % [id, surface, rig.car.global_position.x])
	await rig.seconds(1.0)
	check(rig.car.drivetrain.gear > 0, "%s went into reverse with the pedal held from moving" % id)
	rig.close()
	return distance


func test_brakes_stop_from_100_and_need_longer_on_loose_ground() -> void:
	for id: StringName in CarSpec.IDS:
		var tarmac: float = await _stopping(id, &"tarmac")
		var gravel: float = await _stopping(id, &"gravel")
		var mud: float = await _stopping(id, &"mud")
		var wet: float = await _stopping(id, &"wet_murram")
		print("     %s 100-0: tarmac %.1f m, gravel %.1f m, wet murram %.1f m, mud %.1f m" % [id, tarmac, gravel, wet, mud])
		check_between(tarmac, 38.0, 48.0, "%s on tarmac" % id)
		check(gravel > tarmac * 1.3, "%s on gravel %.1f m against %.1f m" % [id, gravel, tarmac])
		check(mud > tarmac * 1.5, "%s on mud %.1f m against %.1f m" % [id, mud, tarmac])


func test_brake_at_a_standstill_reverses_and_throttle_brings_it_back() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		await rig.seconds(1.0)
		rig.input.brake = 1.0
		await rig.seconds(3.0)
		var back: float = rig.car.global_position.z
		check(rig.car.drivetrain.gear == -1 and back > 4.0, "%s reversed %.1f m in gear %d" % [id, back, rig.car.drivetrain.gear])
		check(rig.car.forward_speed() > -10.5, "%s reverses at %.1f m/s" % [id, rig.car.forward_speed()])
		rig.input.brake = 0.0
		rig.input.throttle = 1.0
		await rig.seconds(4.0)
		check(rig.car.drivetrain.gear > 0 and rig.car.forward_speed() > 4.0,
				"%s went forwards again: gear %d at %.1f m/s" % [id, rig.car.drivetrain.gear, rig.car.forward_speed()])
		rig.close()


func test_four_wheel_drive_climbs_loose_gravel_that_front_wheel_drive_does_not() -> void:
	var climbed: Dictionary = {}
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id, &"gravel", 0.35)
		rig.input.brake = 1.0
		await rig.seconds(1.5)
		var from: float = rig.car.global_position.y
		rig.input.brake = 0.0
		rig.input.throttle = 1.0
		await rig.seconds(6.0)
		climbed[id] = rig.car.global_position.y - from
		print("     %s up 35%% gravel in 6 s: %.1f m of height" % [id, climbed[id]])
		rig.close()
	check(climbed[&"pickup"] > 6.0, "the pickup gained only %.1f m" % climbed[&"pickup"])
	check(climbed[&"saloon"] < 1.0, "the saloon gained %.1f m" % climbed[&"saloon"])


func test_same_input_gives_the_same_path() -> void:
	var runs: Array[PackedVector3Array] = []
	for n: int in 2:
		var rig := CarRig.new(tree, &"pickup", &"dry_murram")
		var path: PackedVector3Array = []
		for step: int in 6 * CarRig.HZ:
			rig.input.throttle = 1.0 if step < 3 * CarRig.HZ else 0.0
			rig.input.brake = 0.6 if step > 5 * CarRig.HZ else 0.0
			rig.input.steer = sin(step * 0.01)
			await tree.physics_frame
			if step % 30 == 0:
				path.append(rig.car.global_position)
		runs.append(path)
		rig.close()
		await steps_clear()
	var worst: float = 0.0
	for i: int in runs[0].size():
		worst = maxf(worst, runs[0][i].distance_to(runs[1][i]))
	check(runs[0][-1].length() > 20.0, "it hardly moved")
	check(worst < 0.001, "the two runs differ by %.4f m" % worst)


func steps_clear() -> void:
	await physics_steps(2)
