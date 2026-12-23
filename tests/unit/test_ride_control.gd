extends TestCase


func test_throttle_with_weight_back_lifts_front() -> void:
	var rig := RideHarness.new(self, Bike.Assist.SIMULATION)
	await rig.place(0.0, 180.0)
	rig.input.weight = -1.0
	await rig.step(60)
	rig.input.throttle = 1.0
	var lifted: int = 0
	var highest: float = 0.0
	for i: int in 180:
		await rig.step()
		if not rig.bike.front_wheel.contact and rig.bike.rear_wheel.contact:
			lifted += 1
		highest = maxf(highest, asin(clampf(-rig.bike.global_basis.z.y, -1.0, 1.0)))
	print("  wheelie: front up for %d steps, peak pitch %.1f deg" % [lifted, rad_to_deg(highest)])
	check(lifted > 30, "front did not lift")
	await rig.free_bike()


func test_front_brake_loads_front() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 150.0)
	rig.launch(20.0)
	await rig.step(60)
	var before: float = rig.bike.front_wheel.load
	rig.input.front_brake = 0.8
	await rig.step(90)
	print("  front load %.0f N -> %.0f N braking, rear %.0f N" %
			[before, rig.bike.front_wheel.load, rig.bike.rear_wheel.load])
	check(rig.bike.front_wheel.load > before * 1.4, "no forward weight transfer")
	check(rig.bike.rear_wheel.load < before * 0.6, "rear not unloaded")
	await rig.free_bike()


func test_sideways_landing_crashes_and_reset_recovers() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 100.0)
	var signals: Array[float] = []
	rig.bike.crashed.connect(func(change: float) -> void: signals.append(change))
	var state: BikeState = rig.bike.get_state()
	state.position.y += 1.5
	state.rotation = Quaternion(Vector3.UP, PI / 2.0) * state.rotation
	state.linear_velocity = Vector3(0.0, 0.0, -15.0)
	rig.bike.apply_state(state)
	rig.input.throttle = 1.0
	await rig.step(600)
	var height: float = rig.bike.global_position.y
	print("  crash: crashed %s, signals %d, final lean %.0f, speed %.2f, origin y %.2f" % [rig.bike.is_crashed,
			signals.size(), rad_to_deg(rig.bike.lean_angle()), rig.speed(), height])
	check(rig.bike.is_crashed, "sideways landing did not crash")
	check(signals.size() == 1, "signal count %d" % signals.size())
	check(rig.speed() < 1.5, "did not settle: %.2f" % rig.speed())
	check((rig.bike.global_transform * rig.bike.center_of_mass).y > 0.0, "sank into the ground")
	rig.input.throttle = 0.0
	await rig.place(0.0, 100.0)
	await rig.step(240)
	check(not rig.bike.is_crashed, "still crashed after reset")
	check(rig.speed() < 0.05, "moving after reset")
	check(rad_to_deg(absf(rig.bike.lean_angle())) < 1.0, "leaning after reset")
	check(rig.bike.body_contacts == 0, "body touching after reset")
	rig.input.throttle = 1.0
	await rig.step(240)
	check(rig.speed() > 5.0, "cannot ride after reset")
	await rig.free_bike()


func test_no_wobble_0_to_35() -> void:
	var rig := RideHarness.new(self)
	var worst: float = 0.0
	var at: float = 0.0
	for speed: float in [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 7.0, 10.0, 15.0, 20.0, 25.0, 30.0, 35.0]:
		await rig.place(0.0, 180.0)
		rig.launch(speed)
		var sum: float = 0.0
		for i: int in 360:
			if speed > 0.0:
				rig.hold_speed(speed)
			await rig.step()
			var rate: float = rig.bike.angular_velocity.dot(-rig.bike.global_basis.z)
			sum += rate * rate
		var rms: float = rad_to_deg(sqrt(sum / 360.0))
		if rms > worst:
			worst = rms
			at = speed
		rig.input.throttle = 0.0
	print("  wobble: worst RMS roll rate %.3f deg/s at %.0f m/s" % [worst, at])
	check(worst < 1.0, "wobble %.3f deg/s" % worst)
	await rig.free_bike()


func test_lean_response() -> void:
	var rig := RideHarness.new(self)
	rig.pave(&"hardpack")
	for speed: float in [8.0, 15.0, 25.0]:
		await rig.place(-20.0, 180.0)
		rig.input.steer = 0.0
		rig.launch(speed)
		await rig.step(60)
		rig.input.steer = 1.0
		var leans: PackedFloat32Array = []
		for i: int in 240:
			rig.hold_speed(speed)
			await rig.step()
			leans.append(rig.bike.lean_angle())
		var settled: float = 0.0
		for i: int in range(180, 240):
			settled += leans[i] / 60.0
		var t90: float = 0.0
		var peak: float = 0.0
		for i: int in leans.size():
			peak = maxf(peak, leans[i])
			if t90 == 0.0 and leans[i] >= 0.9 * settled:
				t90 = (i + 1) * RideHarness.DT
		print("  lean step at %.0f m/s: t90 %.2f s, settled %.1f deg, overshoot %.1f%%" %
				[speed, t90, rad_to_deg(settled), (peak / settled - 1.0) * 100.0])
		check_between(t90, 0.35, 0.8, "t90 at %.0f m/s" % speed)
		check(peak < settled * 1.12, "overshoot at %.0f m/s" % speed)
		check(settled > 0.3, "did not lean at %.0f m/s" % speed)
	await rig.free_bike()


func test_walking_pace_full_lock() -> void:
	var rig := RideHarness.new(self)
	rig.pave(&"hardpack")
	for speed: float in [1.5, 3.0, 5.0]:
		await rig.place(0.0, 100.0)
		rig.input.steer = 0.0
		rig.input.throttle = 0.0
		rig.launch(speed)
		rig.input.steer = -1.0
		var turned: float = 0.0
		var last: float = rig.heading()
		var touched: int = 0
		for i: int in 360:
			rig.hold_speed(speed)
			await rig.step()
			turned += wrapf(rig.heading() - last, -PI, PI)
			last = rig.heading()
			touched += rig.bike.body_contacts
		print("  full lock at %.1f m/s: turned %.0f deg in 3 s, lean %.1f, contacts %d" %
				[speed, rad_to_deg(turned), rad_to_deg(rig.bike.lean_angle()), touched])
		check(turned < -0.6, "barely turns at %.1f m/s" % speed)
		check(not rig.bike.is_crashed, "fell over at %.1f m/s" % speed)
		check(touched == 0, "chassis touched at %.1f m/s" % speed)
	await rig.free_bike()


func test_standard_tames_the_wheelie() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 180.0)
	rig.input.weight = -1.0
	await rig.step(60)
	rig.input.throttle = 1.0
	var highest: float = 0.0
	for i: int in 360:
		await rig.step()
		highest = maxf(highest, asin(clampf(-rig.bike.global_basis.z.y, -1.0, 1.0)))
	print("  standard wheelie: peak pitch %.1f deg, crashed %s" % [rad_to_deg(highest), rig.bike.is_crashed])
	check(rad_to_deg(highest) < 40.0, "loops out in STANDARD: %.1f" % rad_to_deg(highest))
	check(not rig.bike.is_crashed, "crashed wheelying in STANDARD")
	await rig.free_bike()
