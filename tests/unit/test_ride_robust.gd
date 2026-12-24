extends TestCase


func test_random_input_stays_sane() -> void:
	var rig := RideHarness.new(self)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	await rig.place(0.0, 100.0)
	var zones: Array[StringName] = RideHarness.park.zones()
	var crashes: int = 0
	var broken: int = 0
	var lowest: float = 1e9
	var fastest: float = 0.0
	var spin: float = 0.0
	for i: int in 60 * 120:
		if i % 60 == 0:
			rig.input.throttle = rng.randf()
			rig.input.steer = rng.randf_range(-1.0, 1.0)
			rig.input.weight = rng.randf_range(-1.0, 1.0)
			rig.input.front_brake = rng.randf() if rng.randf() < 0.2 else 0.0
			rig.input.rear_brake = rng.randf() if rng.randf() < 0.2 else 0.0
		if i % 720 == 719:
			crashes += int(rig.bike.is_crashed)
			var zone: Vector3 = RideHarness.park.zone_center(zones[rng.randi() % zones.size()])
			await rig.place(zone.x, zone.z, rng.randf_range(-PI, PI))
			rig.launch(rng.randf_range(0.0, 20.0))
		await rig.step()
		var com: Vector3 = rig.bike.global_transform * rig.bike.center_of_mass
		if not (com.is_finite() and rig.bike.linear_velocity.is_finite() and is_finite(rig.bike.rear_wheel.spin)):
			broken += 1
			continue
		if absf(com.x) < 256.0 and absf(com.z) < 256.0:
			lowest = minf(lowest, com.y - RideHarness.park.height_at(com))
		fastest = maxf(fastest, rig.bike.linear_velocity.length())
		spin = maxf(spin, rig.bike.angular_velocity.length())
	print("  random: crashes %d, lowest com %.2f m, fastest %.1f m/s, spin %.1f rad/s, bad values %d" %
			[crashes, lowest, fastest, spin, broken])
	check(broken == 0, "non-finite values")
	check(lowest > 0.0, "went under the ground: %.2f" % lowest)
	check(fastest < 50.0, "absurd speed %.1f" % fastest)
	check(spin < 25.0, "absurd spin %.1f" % spin)
	await rig.free_bike()


func _ride(rig: RideHarness) -> Vector3:
	await rig.place(0.0, 180.0)
	for i: int in 360:
		rig.input.throttle = 0.7
		rig.input.steer = 0.4 * sin(i / 60.0)
		await rig.step()
	return rig.bike.global_position


func test_repeatable() -> void:
	var first_rig := RideHarness.new(self)
	var first: Vector3 = await _ride(first_rig)
	await first_rig.free_bike()
	var second_rig := RideHarness.new(self)
	var second: Vector3 = await _ride(second_rig)
	print("  repeat: %.5f m apart after 3 s" % first.distance_to(second))
	check(first.distance_to(Vector3(0.0, 0.0, 180.0)) > 20.0, "did not move")
	check(first.distance_to(second) < 0.01, "not repeatable: %.4f" % first.distance_to(second))
	await second_rig.free_bike()


func test_state_round_trip() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 180.0)
	rig.launch(15.0)
	rig.input.steer = 0.5
	rig.input.throttle = 0.5
	# Saved well clear of a gear change: BikeState has no shift timer, so a state taken mid-shift
	# cannot replay exactly.
	await rig.step(240)
	check(rig.bike.drivetrain.gear >= 2, "should have settled into a higher gear")
	var saved: BikeState = rig.bike.get_state()
	await rig.step(120)
	var later: Vector3 = rig.bike.global_position
	rig.bike.apply_state(saved)
	var back: BikeState = rig.bike.get_state()
	check(back.position.distance_to(saved.position) < 0.001, "position")
	check(back.rotation.angle_to(saved.rotation) < 0.001, "rotation")
	check(back.linear_velocity.distance_to(saved.linear_velocity) < 0.001, "velocity")
	check(back.angular_velocity.distance_to(saved.angular_velocity) < 0.001, "spin")
	check(back.gear == saved.gear and back.tick == saved.tick and back.crashed == saved.crashed, "flags")
	check_near(back.steer, saved.steer, 0.001, "steer")
	check_near(back.rear_wheel_speed, saved.rear_wheel_speed, 0.001, "rear wheel")
	await rig.step(120)
	print("  round trip: replay ends %.3f m from the original after 1 s" % rig.bike.global_position.distance_to(later))
	check(rig.bike.global_position.distance_to(later) < 0.1, "restored ride diverges")
	await rig.free_bike()


func test_cost_per_step() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 180.0)
	rig.input.throttle = 0.6
	var total: int = 0
	var costs := PackedInt32Array()
	var yards := PackedFloat32Array()
	for i: int in 1200:
		rig.input.steer = 0.3 * sin(i / 90.0)
		rig.input.weight = sin(i / 45.0)
		await rig.step()
		total += rig.bike.last_step_usec
		costs.append(rig.bike.last_step_usec)
		if i % 10 == 0:
			yards.append(yard())
	# The typical step: steps that the machine interrupted would spoil an average.
	costs.sort()
	yards.sort()
	print("  cost: %d us for the typical step in the bike script, %.0f us on average, yard %.0f us" % [costs[600], total / 1200.0, yards[60]])
	check(costs[600] < 400.0 * slower(yards[60]), "too slow: %d usec" % costs[600])
	await rig.free_bike()
