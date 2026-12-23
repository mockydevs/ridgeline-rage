extends TestCase
## Every bike in the range must be rideable, not only the one the physics was tuned on.
## All of them ride at once and pass through each other, which keeps this quick.


func _line_up(x: float, z: float, gap: float) -> Array[RideHarness]:
	var rigs: Array[RideHarness] = []
	for model: BikeModel in BikeCatalog.bikes():
		var rig := RideHarness.new(self)
		rig.bike.setup(model.spec)
		rig.bike.name = String(model.id)
		rig.bike.collision_mask = 1
		rigs.append(rig)
	for i: int in rigs.size():
		var at := Vector3(x + gap * i, 0.0, z)
		at.y = RideHarness.park.height_at(at)
		rigs[i].bike.reset_to(Transform3D(Basis.IDENTITY, at))
	await physics_steps(1)
	return rigs


func _finish(rigs: Array[RideHarness]) -> void:
	for rig: RideHarness in rigs:
		rig.bike.queue_free()
	await physics_steps(1)


func test_stand_accelerate_and_brake() -> void:
	var rigs: Array[RideHarness] = await _line_up(-25.0, 190.0, 4.5)
	await physics_steps(240)
	for rig: RideHarness in rigs:
		check(rig.speed() < 0.05 and absf(rig.bike.lean_angle()) < 0.02, "%s stands still" % rig.bike.name)
	var lines: PackedFloat32Array = []
	for rig: RideHarness in rigs:
		lines.append(rig.bike.global_position.x)
		rig.input.throttle = 1.0
	for i: int in 600:
		for n: int in rigs.size():
			rigs[n].hold_line(lines[n])
		await physics_steps(1)
	var fastest: PackedFloat32Array = []
	for rig: RideHarness in rigs:
		fastest.append(rig.speed() * 3.6)
		check(not rig.bike.is_crashed, "%s crashed accelerating" % rig.bike.name)
		check_between(rig.speed() * 3.6, 45.0, 170.0, "%s km/h after 5 s" % rig.bike.name)
		rig.input.throttle = 0.0
		rig.input.front_brake = 1.0
		rig.input.rear_brake = 0.6
	var stopped: PackedFloat32Array = []
	stopped.resize(rigs.size())
	for i: int in 840:
		for n: int in rigs.size():
			rigs[n].hold_line(lines[n])
			if stopped[n] == 0.0 and rigs[n].speed() < 0.5:
				stopped[n] = i / 120.0
		await physics_steps(1)
	for n: int in rigs.size():
		print("  %-14s %4.0f km/h after 5 s, stops in %.1f s" % [rigs[n].bike.name, fastest[n], stopped[n]])
		check(not rigs[n].bike.is_crashed, "%s crashed braking" % rigs[n].bike.name)
		var rate: float = fastest[n] / 3.6 / maxf(stopped[n], 0.01)
		check(stopped[n] > 0.0 and rate > 4.0, "%s brakes at %.1f m/s2" % [rigs[n].bike.name, rate])
	await _finish(rigs)


func test_corner_and_return_upright() -> void:
	var rigs: Array[RideHarness] = await _line_up(-20.0, 40.0, 0.0)
	for rig: RideHarness in rigs:
		rig.launch(10.0)
	for i: int in 480:
		for rig: RideHarness in rigs:
			rig.hold_speed(10.0)
			rig.input.steer = 0.7 if i < 300 else 0.0
		await physics_steps(1)
		if i == 299:
			for rig: RideHarness in rigs:
				# Lean must match the turn it is really making.
				var turn: float = -rig.bike.angular_velocity.y * rig.speed() / 9.81
				print("  %-14s lean %.1f deg, turn needs %.1f" % [rig.bike.name, rad_to_deg(rig.bike.lean_angle()), rad_to_deg(atan(turn))])
				check_near(rad_to_deg(rig.bike.lean_angle()), rad_to_deg(atan(turn)), 5.0, "%s lean" % rig.bike.name)
				check(rig.bike.lean_angle() > 0.2, "%s leans into the corner" % rig.bike.name)
	for rig: RideHarness in rigs:
		check(not rig.bike.is_crashed, "%s crashed cornering" % rig.bike.name)
		check_near(rad_to_deg(rig.bike.lean_angle()), 0.0, 3.0, "%s stands up again" % rig.bike.name)
	await _finish(rigs)


func test_two_metre_drop() -> void:
	var rigs: Array[RideHarness] = await _line_up(-25.0, 0.0, 4.5)
	for rig: RideHarness in rigs:
		rig.launch(8.0)
		rig.bike.global_position.y += 2.0
	for i: int in 360:
		await physics_steps(1)
		for rig: RideHarness in rigs:
			if rig.bike.global_position.y < -0.6:
				check(false, "%s sank into the ground" % rig.bike.name)
	for rig: RideHarness in rigs:
		check(not rig.bike.is_crashed, "%s crashed landing" % rig.bike.name)
		check(absf(rig.clearance()) < 0.6, "%s is back on its wheels" % rig.bike.name)
	await _finish(rigs)
