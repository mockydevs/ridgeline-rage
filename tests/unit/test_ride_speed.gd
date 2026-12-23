extends TestCase


func test_acceleration_and_top_speed() -> void:
	var rig := RideHarness.new(self)
	await rig.place(0.0, 195.0)
	var to_100: float = 0.0
	var top: float = 0.0
	var time: float = 0.0
	rig.input.throttle = 1.0
	while rig.bike.global_position.z > -195.0 and time < 20.0:
		rig.hold_line(0.0)
		await rig.step()
		time += RideHarness.DT
		top = maxf(top, rig.speed())
		if to_100 == 0.0 and rig.speed() >= 100.0 / 3.6:
			to_100 = time
	print("  0-100 %.2f s, speed at end of 390 m %.1f km/h" % [to_100, top * 3.6])
	check_between(to_100, 2.8, 6.5, "0-100 time")
	check(not rig.bike.is_crashed, "crashed accelerating")
	# The flat is too short for top speed, so carry on from a rolling start.
	await rig.place(0.0, 195.0)
	rig.launch(36.0)
	top = 0.0
	while rig.bike.global_position.z > -195.0:
		rig.hold_line(0.0)
		await rig.step()
		top = maxf(top, rig.speed())
	print("  top speed %.1f km/h in gear %d" % [top * 3.6, rig.bike.drivetrain.gear])
	check_between(top * 3.6, 135.0, 155.0, "top speed")
	await rig.free_bike()


## Returns the stopping distance from 80 km/h and checks the bike stayed tidy.
func _brake(rig: RideHarness, x: float, z: float, label: String) -> float:
	await rig.place(x, z)
	rig.input.throttle = 0.0
	rig.input.front_brake = 0.0
	rig.input.rear_brake = 0.0
	rig.launch(80.0 / 3.6)
	await rig.step(30)
	var from: Vector3 = rig.bike.global_position
	var begin_speed: float = rig.speed()
	rig.input.front_brake = 1.0
	rig.input.rear_brake = 1.0
	var worst_lean: float = 0.0
	var worst_pitch: float = 0.0
	var worst_heading: float = 0.0
	var steps: int = 0
	while rig.speed() > 0.3 and steps < 1200:
		await rig.step()
		steps += 1
		worst_lean = maxf(worst_lean, absf(rig.bike.lean_angle()))
		worst_pitch = maxf(worst_pitch, absf(rig.bike.global_basis.z.y))
		worst_heading = maxf(worst_heading, absf(rig.heading()))
	var distance: float = rig.bike.global_position.distance_to(from)
	print("  brake %s: %.1f m from %.1f km/h, lean %.1f, pitch %.1f, heading %.1f deg" % [label, distance,
			begin_speed * 3.6, rad_to_deg(worst_lean), rad_to_deg(asin(worst_pitch)), rad_to_deg(worst_heading)])
	check(rad_to_deg(worst_lean) < 5.0, "%s leans while braking" % label)
	check(rad_to_deg(worst_heading) < 8.0, "%s yaws while braking" % label)
	check(rad_to_deg(asin(worst_pitch)) < 20.0, "%s pitches too far" % label)
	check(not rig.bike.is_crashed, "%s crashed braking" % label)
	return distance


func test_braking_distance() -> void:
	var rig := RideHarness.new(self)
	var hard: float = await _brake(rig, 0.0, 150.0, "hardpack")
	check_between(hard, 28.0, 50.0, "hardpack braking distance")
	var gravel: float = await _brake(rig, RideHarness.park.strip_center(&"gravel").x, 170.0, "gravel")
	check(rig.bike.rear_wheel.surface_id == &"gravel", "not on gravel")
	check(gravel > hard * 1.15, "gravel %.1f not longer than hardpack %.1f" % [gravel, hard])
	await rig.free_bike()
