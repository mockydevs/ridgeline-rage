extends TestCase


func _jump(index: int, speed: float) -> void:
	var rig := RideHarness.new(self)
	var jump: Array = TestPark.JUMPS[index]
	var start: float = jump[0]
	var run_up: float = minf(20.0, 30.0 if index == 0 else 25.0)
	await rig.place(TestPark.JUMPS_X, start + run_up)
	rig.launch(speed)
	var air: float = 0.0
	var best_air: float = 0.0
	var flight: PackedVector3Array = []
	var velocity: Vector3 = Vector3.ZERO
	var best_error: float = 0.0
	var error: float = 0.0
	var span: float = float(jump[2]) + float(jump[3]) + float(jump[4])
	var steps: int = 0
	var path: PackedVector3Array = []
	while rig.bike.global_position.z > start - span - 20.0 and steps < 1200 and not rig.bike.is_crashed:
		rig.hold_line(TestPark.JUMPS_X)
		rig.hold_speed(speed)
		await rig.step()
		steps += 1
		if not rig.bike.front_wheel.contact and not rig.bike.rear_wheel.contact:
			# Compare the centre of mass with a thrown stone from the moment of take-off.
			var com: Vector3 = rig.bike.global_transform * rig.bike.center_of_mass
			if path.is_empty():
				velocity = rig.bike.linear_velocity
			path.append(com)
			air = (path.size() - 1) * RideHarness.DT
			var stone: Vector3 = path[0] + velocity * air + Vector3(0.0, -4.9, 0.0) * air * air
			error = maxf(error, com.distance_to(stone))
		else:
			if air > best_air:
				best_air = air
				best_error = error
				flight = path.duplicate()
			air = 0.0
			error = 0.0
			path.clear()
	await rig.step(120)
	var length: float = flight[0].distance_to(flight[flight.size() - 1]) if flight.size() > 1 else 0.0
	print("  jump %d at %.0f m/s: air %.2f s, %.1f m, ballistic error %.3f m, crashed %s, lean %.1f" %
			[index + 1, speed, best_air, length, best_error, rig.bike.is_crashed, rad_to_deg(rig.bike.lean_angle())])
	check(best_air > 0.3, "not airborne: %.2f s" % best_air)
	# Drag and rider pitch control move the path a little; 2% of the distance flown.
	check(best_error < 0.02 * length + 0.05, "path off ballistic by %.3f m over %.1f m" % [best_error, length])
	check(not rig.bike.is_crashed, "crashed on jump %d" % (index + 1))
	check(absf(rad_to_deg(rig.bike.lean_angle())) < 10.0, "not upright after landing")
	await rig.free_bike()


func test_small_jump() -> void:
	await _jump(0, 11.0)


func test_medium_jump() -> void:
	await _jump(1, 13.0)


func test_big_jump() -> void:
	await _jump(2, 15.0)
