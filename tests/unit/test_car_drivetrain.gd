extends TestCase


func test_reverse_requires_fresh_brake_press_when_standing() -> void:
	var spec: CarSpec = CarSpec.of(&"saloon")
	var dt := CarDrivetrain.new(spec)
	# Holding brake while still moving down to standstill must NOT jump straight into reverse.
	dt.step(0.05, 0.0, 1.0, 3.0, 10.0, 10.0)
	dt.step(0.05, 0.0, 1.0, 0.0, 0.0, 0.0)
	check(dt.gear == 1, "brake held from motion stays in gear 1")

	# Release brake at standstill, then press fresh -> reverse engages.
	dt.step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0)
	dt.step(0.05, 0.0, 1.0, 0.0, 0.0, 0.0)
	check(dt.gear == -1, "fresh brake press while standing engages reverse")

	# Throttle while standing returns to gear 1.
	dt.step(0.05, 1.0, 0.0, 0.0, 0.0, 0.0)
	check(dt.gear == 1, "throttle returns from reverse to gear 1")


func test_auto_shift_respects_hold_and_shift_gap() -> void:
	var spec: CarSpec = CarSpec.of(&"saloon")
	var dt := CarDrivetrain.new(spec)
	var high_wheel: float = (spec.redline_rpm * 0.96 * TAU) / (60.0 * spec.gears[0] * spec.final_drive)

	dt.hold = true
	dt.step(0.05, 1.0, 0.0, 20.0, high_wheel, high_wheel)
	check(dt.gear == 1, "airborne hold prevents shifting")

	dt.hold = false
	dt.step(0.05, 1.0, 0.0, 20.0, high_wheel, high_wheel)
	check(dt.gear == 2, "shifts up once grounded past shift gap")
	var shift_torque: float = dt.step(0.01, 1.0, 0.0, 20.0, high_wheel, high_wheel)
	check_near(shift_torque, 0.0, 0.001, "torque cuts during shift time")


func test_beat_ring_good_decays_without_going_negative() -> void:
	var ring := BeatRing.new()
	ring.good = 0.5
	ring._process(0.1)
	check_between(ring.good, 0.15, 0.25, "good fades at 3/s")
	ring._process(1.0)
	check_near(ring.good, 0.0, 0.0001, "good clamps at zero")
	ring.free()
