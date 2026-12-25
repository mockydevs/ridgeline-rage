extends TestCase

const DT: float = 1.0 / 120.0
const RADIUS: float = 0.33


func _speed(kmh: float) -> float:
	return kmh / 3.6 / RADIUS


func _manual(in_gear: int) -> Drivetrain:
	var spec := BikeSpec.new()
	var box := Drivetrain.new(spec)
	box.automatic = false
	for i: int in in_gear - 1:
		box.step(DT, 0.0, true, false, 0.0)
	for i: int in 30:
		box.step(DT, 0.0, false, false, 0.0)
	return box


func test_pulls_away_from_rest() -> void:
	var box := Drivetrain.new(BikeSpec.new())
	var torque: float = box.step(DT, 1.0, false, false, 0.0)
	check_between(torque, 350.0, 800.0, "useful torque at standstill")
	check_near(box.rpm, 1700.0, 0.1, "idles, never stalls")


func test_gear_speed_range_at_redline() -> void:
	var first: Drivetrain = _manual(1)
	check(first.step(DT, 1.0, false, false, _speed(53.0)) > 0.0, "first still drives at 53 km/h")
	check(first.step(DT, 1.0, false, false, _speed(57.0)) <= 0.0, "first is on the limiter at 57 km/h")
	check_near(first.rpm, 9500.0, 0.1, "rpm held at redline")
	var fifth: Drivetrain = _manual(5)
	check(fifth.step(DT, 1.0, false, false, _speed(141.0)) > 0.0, "fifth still drives at 141 km/h")
	check(fifth.step(DT, 1.0, false, false, _speed(148.0)) <= 0.0, "fifth is on the limiter at 148 km/h")


func test_engine_braking() -> void:
	var box: Drivetrain = _manual(2)
	var slow: float = box.step(DT, 0.0, false, false, _speed(20.0))
	var fast: float = box.step(DT, 0.0, false, false, _speed(70.0))
	check(slow < 0.0 and fast < 2.0 * slow, "drags, and harder at higher rpm: %.1f, %.1f" % [slow, fast])
	check_near(box.step(DT, 0.0, false, false, 0.0), 0.0, 0.0, "nothing when stopped")
	check(box.step(DT, 0.0, false, false, -5.0) == 0.0, "nothing rolling backwards")
	check(absf(box.step(DT, 0.0, false, false, 0.2)) < 0.2, "fades out near standstill")


func test_no_drive_while_shifting() -> void:
	var box: Drivetrain = _manual(1)
	var cut: int = 0
	var torque: float = box.step(DT, 1.0, true, false, _speed(30.0))
	while torque == 0.0 and cut < 100:
		cut += 1
		torque = box.step(DT, 1.0, false, false, _speed(30.0))
	check_between(cut * DT, 0.10, 0.14, "torque interruption")
	check(torque > 0.0, "drive returns")


func test_manual_stays_in_gear_and_range() -> void:
	var box: Drivetrain = _manual(1)
	box.step(DT, 1.0, false, false, _speed(100.0))
	check(box.gear == 1, "no automatic upshift in manual")
	box.step(DT, 1.0, false, true, 0.0)
	check(box.gear == 1, "cannot go below first")
	for i: int in 10:
		box.step(DT, 1.0, true, false, 0.0)
	check(box.gear == 5, "cannot go above fifth")


## Full-throttle run of a 185 kg point mass, with force capped at what a tyre could hold.
func test_full_throttle_pull_through_the_gears() -> void:
	var box := Drivetrain.new(BikeSpec.new())
	var v: float = 0.0
	var seen: Array[int] = [1]
	var to_hundred: float = -1.0
	for i: int in int(40.0 / DT):
		var torque: float = box.step(DT, 1.0, false, false, v / RADIUS)
		var push: float = minf(torque / RADIUS, 0.8 * 185.0 * 9.81)
		var resist: float = 0.5 * 1.2 * 0.7 * v * v + 0.02 * 185.0 * 9.81
		v += (push - resist) / 185.0 * DT
		if box.gear != seen.back():
			seen.append(box.gear)
		if to_hundred < 0.0 and v >= 100.0 / 3.6:
			to_hundred = i * DT
	check(seen == [1, 2, 3, 4, 5], "each gear once, in order: %s" % [seen])
	check_between(to_hundred, 3.0, 7.0, "0-100 km/h seconds")
	check_between(v * 3.6, 135.0, 148.0, "top speed km/h")


func test_no_hunting_at_steady_speed_around_shift_points() -> void:
	for kmh: int in range(5, 140, 3):
		var box := Drivetrain.new(BikeSpec.new())
		for i: int in 240:
			box.step(DT, 0.5, false, false, _speed(kmh))
		var settled: int = box.gear
		var changes: int = 0
		for i: int in 240:
			# A little wheel speed ripple, as a rough surface gives.
			box.step(DT, 0.5, false, false, _speed(kmh + (1.0 if i % 20 < 10 else -1.0)))
			if box.gear != settled:
				changes += 1
				settled = box.gear
		check(changes <= 1, "%d km/h changed gear %d times" % [kmh, changes])


func test_downshifts_when_slowing_and_reset() -> void:
	var box := Drivetrain.new(BikeSpec.new())
	for i: int in 240:
		box.step(DT, 1.0, false, false, _speed(130.0))
	check(box.gear >= 4, "high gear at speed")
	for i: int in 240:
		box.step(DT, 0.0, false, false, _speed(10.0))
	check(box.gear == 1, "back to first when slow")
	for i: int in 240:
		box.step(DT, 1.0, false, false, _speed(130.0))
	box.reset()
	check(box.gear == 1, "reset to first")
	check_near(box.rpm, 1700.0, 0.1, "reset to idle")


func test_torque_curve_empty_and_duplicate_rpm_safe() -> void:
	var empty_spec := BikeSpec.new()
	empty_spec.torque_curve = PackedVector2Array()
	var empty_box := Drivetrain.new(empty_spec)
	var empty_t: float = empty_box.step(DT, 1.0, false, false, _speed(30.0))
	check(is_finite(empty_t) and empty_t == 0.0, "empty torque curve safe: %s" % empty_t)

	var dup_spec := BikeSpec.new()
	dup_spec.torque_curve = PackedVector2Array([Vector2(3000, 40), Vector2(3000, 55), Vector2(6000, 60)])
	var dup_box := Drivetrain.new(dup_spec)
	var dup_t: float = dup_box.step(DT, 1.0, false, false, _speed(20.0))
	check(is_finite(dup_t), "duplicate rpm torque curve produced NaN/Inf")
