extends TestCase
## Regressions for the bike feel and stability fixes.


class FlatGround extends RefCounted:
	var surface: SurfaceSpec

	func surface_at(_at: Vector3) -> SurfaceSpec:
		return surface


func _spawn(id: StringName, surface_id: StringName = &"tarmac",
		assist: Bike.Assist = Bike.Assist.STANDARD) -> Array:
	var slab := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1200.0, 2.0, 6000.0)
	var col := CollisionShape3D.new()
	col.shape = shape
	slab.add_child(col)
	slab.position = Vector3(0.0, -1.0, 0.0)
	tree.root.add_child(slab)
	var ground := FlatGround.new()
	ground.surface = Surfaces.get_surface(surface_id)
	var bike := Bike.new()
	bike.setup(BikeCatalog.bike(id).spec)
	bike.ground = ground
	var input := RiderInput.new()
	bike.input = input
	bike.assist = assist
	tree.root.add_child(bike)
	bike.reset_to(Transform3D.IDENTITY)
	return [slab, bike, input]


func _launch(bike: Bike, speed_ms: float) -> void:
	await physics_steps(10)
	var state: BikeState = bike.get_state()
	state.linear_velocity = -bike.global_basis.z * speed_ms
	state.front_wheel_speed = speed_ms / bike.spec.front_radius
	state.rear_wheel_speed = speed_ms / bike.spec.rear_radius
	var gear: int = 1
	while gear < bike.spec.overall_ratios.size() \
			and state.rear_wheel_speed * bike.spec.overall_ratios[gear - 1] * 60.0 / TAU > 0.85 * bike.spec.redline_rpm:
		gear += 1
	state.gear = gear
	bike.apply_state(state)
	await physics_steps(2)


func _cleanup(parts: Array) -> void:
	(parts[1] as Node).free()
	(parts[0] as Node).free()


func test_high_speed_full_stick_never_spins() -> void:
	var bikes: Array[BikeModel] = BikeCatalog.bikes()
	for model: BikeModel in bikes:
		for kmh: float in [100.0, 120.0, 150.0]:
			var parts: Array = _spawn(model.id, &"tarmac", Bike.Assist.STANDARD)
			var bike: Bike = parts[1]
			var input: RiderInput = parts[2]
			var target: float = kmh / 3.6
			await _launch(bike, target)
			input.steer = 1.0
			var worst_yaw: float = 0.0
			var min_speed: float = target
			for i: int in 360:
				var spd: float = bike.forward_speed()
				input.throttle = clampf((target - spd) * 0.6 + target * target * 0.0005, 0.0, 1.0)
				input.front_brake = clampf((spd - target - 0.5) * 0.3, 0.0, 1.0)
				input.rear_brake = input.front_brake * 0.5
				await tree.physics_frame
				worst_yaw = maxf(worst_yaw, absf(bike.angular_velocity.y))
				min_speed = minf(min_speed, bike.forward_speed())
			check(not bike.is_crashed, "%s crashed at %.0f km/h in STANDARD" % [model.id, kmh])
			check(worst_yaw < 1.25, "%s spun at %.0f km/h: yaw %.2f rad/s" % [model.id, kmh, worst_yaw])
			check(min_speed > 0.0, "%s went backwards at %.0f km/h: %.1f m/s" % [model.id, kmh, min_speed])
			_cleanup(parts)
	for id: StringName in [&"savanna_450", &"duma_450", &"marsabit_900"]:
		var parts: Array = _spawn(id, &"tarmac", Bike.Assist.SIMULATION)
		var bike: Bike = parts[1]
		var input: RiderInput = parts[2]
		var target: float = 120.0 / 3.6
		await _launch(bike, target)
		input.steer = 1.0
		var min_speed: float = target
		for i: int in 360:
			var spd: float = bike.forward_speed()
			input.throttle = clampf((target - spd) * 0.6 + target * target * 0.0005, 0.0, 1.0)
			await tree.physics_frame
			min_speed = minf(min_speed, bike.forward_speed())
			if bike.is_crashed:
				break
		check(bike.is_crashed, "%s did not lowside at 120 km/h in SIMULATION" % id)
		check(min_speed > 0.0, "%s went backwards before crashing: %.1f m/s" % [id, min_speed])
		_cleanup(parts)


func test_endo_crashes_before_75_deg_without_punishing_air_or_wheelies() -> void:
	for id: StringName in [&"savanna_450", &"duma_450", &"marsabit_900"]:
		var parts: Array = _spawn(id, &"tarmac", Bike.Assist.SIMULATION)
		var bike: Bike = parts[1]
		var input: RiderInput = parts[2]
		await _launch(bike, 100.0 / 3.6)
		input.weight = 1.0
		input.front_brake = 1.0
		var min_pitch: float = 0.0
		for i: int in 240:
			await tree.physics_frame
			min_pitch = minf(min_pitch, rad_to_deg(asin(clampf(-bike.global_basis.z.y, -1.0, 1.0))))
			if bike.is_crashed:
				break
		check(bike.is_crashed, "%s endo did not crash in SIMULATION" % id)
		check(min_pitch > -75.0, "%s endo went past -75 deg before crashing: %.1f" % [id, min_pitch])
		_cleanup(parts)

	for assist: Bike.Assist in [Bike.Assist.ARCADE, Bike.Assist.STANDARD]:
		var parts: Array = _spawn(&"savanna_450", &"tarmac", assist)
		var bike: Bike = parts[1]
		var input: RiderInput = parts[2]
		await _launch(bike, 60.0 / 3.6)
		input.weight = 1.0
		input.front_brake = 1.0
		# Tip it past the stoppie balance point while braking front to verify every mode catches an endo.
		var min_pitch: float = 0.0
		for i: int in 195:
			if i < 15:
				bike.apply_torque_impulse(Vector3(-45.0, 0.0, 0.0))
			await tree.physics_frame
			min_pitch = minf(min_pitch, rad_to_deg(asin(clampf(-bike.global_basis.z.y, -1.0, 1.0))))
			if bike.is_crashed:
				break
		check(bike.is_crashed, "forced endo did not crash in assist %d (min pitch %.1f)" % [assist, min_pitch])
		check(min_pitch > -75.0, "forced endo passed -75 deg in assist %d: %.1f" % [assist, min_pitch])
		_cleanup(parts)

	var air_parts: Array = _spawn(&"savanna_450", &"tarmac", Bike.Assist.STANDARD)
	var air_bike: Bike = air_parts[1]
	var air_state: BikeState = air_bike.get_state()
	air_state.position.y = 30.0
	air_state.rotation = Quaternion(Vector3.RIGHT, deg_to_rad(-82.0))
	air_state.linear_velocity = Vector3(0.0, 2.0, -15.0)
	air_bike.apply_state(air_state)
	await physics_steps(20)
	check(not air_bike.is_crashed, "airborne nose-down pitch triggered an endo crash")
	_cleanup(air_parts)


func test_braking_strong_without_lifting() -> void:
	var cases: Array = [
		[&"ndama_125", 80.0, 26.0, 35.0],
		[&"tumaini_150", 80.0, 26.0, 34.0],
		[&"savanna_450", 100.0, 39.0, 47.0],
		[&"duma_450", 100.0, 38.0, 46.0],
		[&"marsabit_900", 100.0, 38.0, 46.0],
		[&"nyati_650", 100.0, 40.0, 48.0],
	]
	for entry: Array in cases:
		var id: StringName = entry[0]
		var kmh: float = entry[1]
		var parts: Array = _spawn(id, &"tarmac", Bike.Assist.STANDARD)
		var bike: Bike = parts[1]
		var input: RiderInput = parts[2]
		await _launch(bike, (kmh + 1.0) / 3.6)
		while bike.forward_speed() > kmh / 3.6:
			await tree.physics_frame
		var start: Vector3 = bike.global_position
		input.front_brake = 1.0
		input.rear_brake = 1.0
		var rear_air: int = 0
		var steps: int = 0
		while bike.forward_speed() > 0.3 and steps < 1200 and not bike.is_crashed:
			await tree.physics_frame
			steps += 1
			if not bike.rear_wheel.contact:
				rear_air += 1
		var dist: float = start.distance_to(bike.global_position)
		check(not bike.is_crashed, "%s crashed braking" % id)
		check_between(dist, entry[2], entry[3], "%s %.0f->0 distance" % [id, kmh])
		check(rear_air <= 15, "%s rear lifted %d ticks while braking" % [id, rear_air])
		_cleanup(parts)


func test_auto_shift_scales_with_throttle_without_hunting() -> void:
	var dt: float = 1.0 / 120.0
	var savanna: BikeSpec = BikeCatalog.bike(&"savanna_450").spec
	var box := Drivetrain.new(savanna)
	var first_shift_low: float = 0.0
	var speed: float = 0.0
	for i: int in 1200:
		var rpm_before: float = box.rpm
		var gear_before: int = box.gear
		var torque: float = box.step(dt, 0.3, false, false, speed / savanna.rear_radius)
		var drag: float = 0.5 * 1.2 * savanna.drag_area * speed * speed
		speed = maxf(speed + (torque / savanna.rear_radius - drag) / savanna.total_mass() * dt, 0.0)
		if first_shift_low == 0.0 and box.gear > gear_before:
			first_shift_low = rpm_before
	check_between(first_shift_low, 4800.0, 6400.0, "savanna_450 1->2 at 0.3 throttle")

	box.reset()
	speed = 0.0
	var first_shift_full: float = 0.0
	for i: int in 1200:
		var rpm_before: float = box.rpm
		var gear_before: int = box.gear
		var torque: float = box.step(dt, 1.0, false, false, speed / savanna.rear_radius)
		var drag: float = 0.5 * 1.2 * savanna.drag_area * speed * speed
		speed = maxf(speed + (torque / savanna.rear_radius - drag) / savanna.total_mass() * dt, 0.0)
		if first_shift_full == 0.0 and box.gear > gear_before:
			first_shift_full = rpm_before
	check_between(first_shift_full, 8800.0, 9500.0, "savanna_450 1->2 at full throttle")

	# Feathering throttle near a shift point on the widest-ratio bike must not hunt between gears.
	for id: StringName in [&"tumaini_150", &"savanna_450"]:
		var spec: BikeSpec = BikeCatalog.bike(id).spec
		var b := Drivetrain.new(spec)
		var w: float = (0.55 * spec.redline_rpm) * TAU / 60.0 / spec.overall_ratios[1]
		for i: int in 240:
			b.step(dt, 0.4, false, false, w)
		var last: int = b.gear
		var changes: int = 0
		for i: int in 600:
			var thr: float = 0.25 if (i / 60) % 2 == 0 else 0.55
			b.step(dt, thr, false, false, w * (1.0 + 0.04 * sin(float(i) * 0.05)))
			if b.gear != last:
				changes += 1
				last = b.gear
		check(changes <= 2, "%s hunted %d times when throttle feathered" % [id, changes])


func test_quicker_turn_in_with_countersteer() -> void:
	for entry: Array in [[&"savanna_450", 40.0, -2.0], [&"tumaini_150", 40.0, -1.8], [&"ndama_125", 80.0, -0.9]]:
		var id: StringName = entry[0]
		var kmh: float = entry[1]
		var min_cs: float = entry[2]
		var parts: Array = _spawn(id, &"tarmac", Bike.Assist.STANDARD)
		var bike: Bike = parts[1]
		var input: RiderInput = parts[2]
		var target: float = kmh / 3.6
		await _launch(bike, target)
		await physics_steps(20)
		input.steer = 1.0
		var yaw_rates: PackedFloat32Array = []
		var cs_peak: float = 0.0
		for i: int in 360:
			var spd: float = bike.forward_speed()
			input.throttle = clampf((target - spd) * 0.6 + target * target * 0.0005, 0.0, 1.0)
			await tree.physics_frame
			if i < 60:
				cs_peak = minf(cs_peak, rad_to_deg(bike.balance.steer_angle))
			yaw_rates.append(-bike.angular_velocity.y)
		var settled: float = 0.0
		for i: int in range(240, 360):
			settled += yaw_rates[i] / 120.0
		var peak: float = 0.0
		var t90: float = -1.0
		for i: int in yaw_rates.size():
			peak = maxf(peak, yaw_rates[i])
			if t90 < 0.0 and settled > 0.01 and yaw_rates[i] >= 0.9 * settled:
				t90 = (i + 1) / 120.0
		check_between(t90, 0.3, 0.75, "%s t90 at %.0f km/h" % [id, kmh])
		check(peak < settled * 1.1, "%s yaw overshot at %.0f km/h" % [id, kmh])
		check(cs_peak < min_cs, "%s countersteer too weak at %.0f km/h: %.2f deg" % [id, kmh, cs_peak])
		_cleanup(parts)


func test_springs_softer_and_alive() -> void:
	for entry: Array in [[&"ndama_125", 5.5], [&"tumaini_150", 5.0], [&"duma_450", 3.6]]:
		var id: StringName = entry[0]
		var max_g: float = entry[1]
		var parts: Array = _spawn(id, &"tarmac", Bike.Assist.STANDARD)
		var bike: Bike = parts[1]
		var input: RiderInput = parts[2]
		var bump := StaticBody3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(20.0, 0.12, 0.6)
		var col := CollisionShape3D.new()
		col.shape = box
		bump.add_child(col)
		bump.position = Vector3(0.0, 0.06, -30.0)
		tree.root.add_child(bump)
		var target: float = 50.0 / 3.6
		await _launch(bike, target)
		var peak_g: float = 0.0
		var prev_vy: float = 0.0
		var passed: bool = false
		for i: int in 360:
			var spd: float = bike.forward_speed()
			input.throttle = clampf((target - spd) * 0.6 + target * target * 0.0005, 0.0, 1.0)
			await tree.physics_frame
			if bike.global_position.z < -28.0:
				passed = true
			if passed:
				peak_g = maxf(peak_g, absf(bike.linear_velocity.y - prev_vy) * 120.0 / 9.81)
			prev_vy = bike.linear_velocity.y
		check(not bike.is_crashed, "%s crashed on 12 cm bump" % id)
		check(peak_g < max_g, "%s 12 cm bump too harsh: %.2f g" % [id, peak_g])
		bump.free()
		_cleanup(parts)

	var duma_parts: Array = _spawn(&"duma_450", &"tarmac", Bike.Assist.STANDARD)
	var duma: Bike = duma_parts[1]
	await physics_steps(60)
	var f0: float = duma.front_wheel.compression
	duma.apply_impulse(Vector3.DOWN * (duma.mass * 0.9), Vector3(0.0, 0.0, -duma.spec.wheelbase * 0.5))
	var samples: PackedFloat32Array = []
	for i: int in 360:
		await tree.physics_frame
		samples.append(duma.front_wheel.compression - f0)
	var peaks: int = 0
	for i: int in range(1, samples.size() - 1):
		if (samples[i] > samples[i - 1] and samples[i] >= samples[i + 1] and samples[i] > 0.002) \
				or (samples[i] < samples[i - 1] and samples[i] <= samples[i + 1] and samples[i] < -0.002):
			peaks += 1
	check(peaks >= 3, "duma_450 front suspension is overdamped: only %d peaks" % peaks)
	_cleanup(duma_parts)


func test_camera_feel_and_rider_bump_sway() -> void:
	# 1. RideSession camera look-into-corner, surface rumble, and landing shake.
	var session := RideSession.new()
	tree.root.add_child(session)
	await tree.physics_frame
	var bike: Bike = session.bike
	var cam: ChaseCamera = session._camera

	# Smooth tarmac at speed gives zero rumble.
	var state: BikeState = bike.get_state()
	state.linear_velocity = -bike.global_basis.z * 25.0
	state.front_wheel_speed = 25.0 / bike.spec.front_radius
	state.rear_wheel_speed = 25.0 / bike.spec.rear_radius
	bike.apply_state(state)
	bike.front_wheel.contact = true
	bike.rear_wheel.contact = true
	bike.front_wheel.surface_id = &"tarmac"
	bike.rear_wheel.surface_id = &"tarmac"
	session._update_camera_feel(1.0 / 60.0)
	check(cam.h_offset == 0.0 and cam.v_offset == 0.0, "smooth tarmac should not shake the camera")

	# Gravel at speed adds small rumble that grows with speed.
	bike.rear_wheel.surface_id = &"gravel"
	var slow_mag: float = 0.0
	var fast_mag: float = 0.0
	state.linear_velocity = -bike.global_basis.z * 8.0
	bike.apply_state(state)
	bike.front_wheel.contact = true
	bike.rear_wheel.contact = true
	for i: int in 20:
		session._update_camera_feel(1.0 / 60.0)
		slow_mag = maxf(slow_mag, absf(cam.h_offset))
	state.linear_velocity = -bike.global_basis.z * 28.0
	bike.apply_state(state)
	bike.front_wheel.contact = true
	bike.rear_wheel.contact = true
	for i: int in 20:
		session._update_camera_feel(1.0 / 60.0)
		fast_mag = maxf(fast_mag, absf(cam.h_offset))
	check(slow_mag > 0.0 and fast_mag > slow_mag, "gravel rumble must grow with speed: %.4f vs %.4f" % [slow_mag, fast_mag])
	check(fast_mag < 0.03, "gravel rumble too large: %.4f m" % fast_mag)

	# Leaning right (+42 deg around FORWARD) turns the camera right (negative look_yaw), clamped at 0.18 rad.
	state.rotation = Quaternion(Vector3.FORWARD, deg_to_rad(42.0))
	state.linear_velocity = -Basis(state.rotation).z * 20.0
	bike.apply_state(state)
	for i: int in 90:
		session._update_camera_feel(1.0 / 60.0)
	check_between(cam.look_yaw, -0.1801, -0.12, "camera look_yaw into right corner")

	# Landing after meaningful air triggers a decaying thump.
	session._was_air_time = 0.7
	bike.front_wheel.contact = true
	bike.rear_wheel.contact = true
	session._update_camera_feel(1.0 / 60.0)
	var hit: float = session._landing_shake
	check(hit > 0.25, "landing did not trigger camera shake: %.2f" % hit)
	for i: int in 60:
		session._update_camera_feel(1.0 / 60.0)
	check(session._landing_shake < hit * 0.2, "landing shake did not decay")
	session.queue_free()
	await physics_steps(2)

	# 2. Rider upper body sways 2.5 to 5.5 deg on a 3 g bump and settles softly.
	var parts: Array = _spawn(&"savanna_450", &"tarmac", Bike.Assist.STANDARD)
	var b: Bike = parts[1]
	var input: RiderInput = parts[2]
	var model: BikeModel = BikeCatalog.bike(&"savanna_450")
	var visual := BikeVisual.new()
	visual.build(model.spec, model.look)
	b.add_child(visual)
	var rider := RiderFigure.new()
	tree.root.add_child(rider)
	rider.setup(b, visual)
	var bump := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20.0, 0.12, 0.6)
	var col := CollisionShape3D.new()
	col.shape = box
	bump.add_child(col)
	bump.position = Vector3(0.0, 0.06, -30.0)
	tree.root.add_child(bump)
	var target: float = 50.0 / 3.6
	await _launch(b, target)
	var max_sway: float = 0.0
	for i: int in 360:
		input.throttle = clampf((target - b.forward_speed()) * 0.6 + target * target * 0.0005, 0.0, 1.0)
		await tree.physics_frame
		visual.global_transform = b.global_transform
		visual.pose(b.balance.steer_angle, b.front_wheel.compression, b.rear_wheel.compression,
				b.front_wheel.spin_angle, b.rear_wheel.spin_angle)
		rider.update_pose(1.0 / 120.0)
		if b.global_position.z < -28.0:
			max_sway = maxf(max_sway, rad_to_deg(rider.reactions.sway.length()))
	check_between(max_sway, 2.5, 5.5, "rider sway on 12 cm bump")
	rider.free()
	bump.free()
	_cleanup(parts)


## A road is never quite even: the least nudge must die out under the brakes, not grow until the tail comes round.
func test_braking_hard_from_speed_stays_in_line() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		for nudge: float in [0.06, -0.06]:
			var parts: Array = _spawn(model.id, &"tarmac", Bike.Assist.STANDARD)
			var bike: Bike = parts[1]
			var input: RiderInput = parts[2]
			await _launch(bike, minf(145.0, bike.spec.top_speed_kmh if "top_speed_kmh" in bike.spec else 145.0) / 3.6)
			bike.angular_velocity.y += nudge
			var lean: float = 0.0
			var slip: float = 0.0
			var steps: int = 0
			while bike.forward_speed() > 1.0 and steps < 1200 and not bike.is_crashed:
				input.front_brake = move_toward(input.front_brake, 1.0, 0.05)
				input.rear_brake = input.front_brake * 0.6
				await tree.physics_frame
				steps += 1
				lean = maxf(lean, absf(bike.lean_angle()))
				if bike.forward_speed() > 6.0:
					slip = maxf(slip, absf(bike.rear_wheel.slip_angle))
			check(not bike.is_crashed, "%s fell under the brakes at %.0f km/h" % [model.id, bike.forward_speed() * 3.6])
			check(rad_to_deg(lean) < 10.0, "%s leaned over to %.0f degrees under the brakes" % [model.id, rad_to_deg(lean)])
			check(rad_to_deg(slip) < 4.0, "%s: the tail came round by %.1f degrees" % [model.id, rad_to_deg(slip)])
			_cleanup(parts)
