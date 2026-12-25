extends TestCase
## Hands and feet at work: levers, throttle, gears, a foot on the ground, an engine that shakes.

const RiderRig := preload("res://tests/unit/rider_rig.gd")
const STEP: float = 1.0 / 60.0


func _run(controls: RiderControls, input: RiderInput, seconds: float, throttle: float, gear: int, speed: float) -> void:
	for i: int in int(seconds / STEP):
		controls.step(STEP, input, throttle, gear, 3000.0, 0.3, speed, 0.0)


func test_fingers_go_to_the_levers_and_back() -> void:
	var controls := RiderControls.new()
	var input := RiderInput.new()
	controls.reset(3)
	_run(controls, input, 1.0, 0.5, 3, 15.0)
	check(controls.cover.y < 0.02 and controls.pull == Vector2.ZERO or controls.pull.length() < 0.02, "on the throttle the whole hand holds the grip")
	check_between(controls.wrist, 0.1, 0.2, "and the wrist has dropped")
	_run(controls, input, 1.0, 0.0, 3, 15.0)
	check(controls.cover.y > 0.95 and controls.pull.y < 0.02, "off the throttle two fingers wait on the lever")
	input.front_brake = 1.0
	_run(controls, input, 0.5, 0.0, 3, 15.0)
	check(controls.pull.y > 0.95, "and pull it to brake: %.2f" % controls.pull.y)
	input.front_brake = 0.0
	_run(controls, input, 1.0, 0.0, 1, 0.0)
	check(controls.pull.x > 0.95 and controls.pull.y < 0.02, "at a standstill the clutch is in")


func test_a_change_of_gear() -> void:
	var controls := RiderControls.new()
	var input := RiderInput.new()
	controls.reset(2)
	_run(controls, input, 1.0, 0.9, 2, 14.0)
	var most := Vector3.ZERO
	var kicks: float = 0.0
	for i: int in 45:
		controls.step(STEP, input, 0.9, 3, 5000.0, 0.6, 14.0, 0.0)
		kicks += controls.kick
		most = most.max(Vector3(controls.pull.x, controls.toe.x, 0.0))
	check(most.x > 0.4, "the clutch hand works: %.2f" % most.x)
	check(most.y > 0.2, "the toe lifts the gear lever: %.2f" % most.y)
	check(kicks == 1.0, "the gear bites once")
	check(controls.pull.x < 0.05 and absf(controls.toe.x) < 0.02, "then all is as before")


func test_the_engine_shakes_most_at_tick_over() -> void:
	var controls := RiderControls.new()
	controls.reset(1)
	var most: Array[float] = []
	for revs: float in [0.13, 0.55]:
		var worst: float = 0.0
		for i: int in 120:
			controls.step(STEP, null, 0.0, 1, 1300.0, revs, 0.0, 0.0)
			worst = maxf(worst, absf(controls.shake.y))
		most.append(worst)
	print("     frame shakes %.2f mm at tick-over, %.2f mm when it pulls" % [most[0] * 1000.0, most[1] * 1000.0])
	check_between(most[0], 0.001, 0.003, "seen but not silly")
	check(most[1] < most[0] * 0.2, "smooth once it pulls")


func test_a_foot_holds_the_standing_bike() -> void:
	for id: StringName in [&"savanna_450", &"tumaini_150"]:
		var rig := RiderRig.new(self, id)
		rig.input.front_brake = 0.0
		for i: int in 90:
			rig.pose_visual(0.0, 0.3)
			rig.figure.update_pose(STEP)
		# As far down as the ground under the bike, both hands on, the lever in the left one.
		var sole: Vector3 = rig.figure.pose.sole_point(0)
		check(rig.figure.intent.dab < -0.95, "%s: the left foot is down" % id)
		check_between(sole.y, -0.02, 0.2, "%s: sole at the ground" % id)
		check(sole.x < -0.25, "%s: beside the bike" % id)
		check(rig.figure.pose.sole_point(1).distance_to(rig.visual.peg_transform(true).origin) < 0.02, "%s: the right one on its peg" % id)
		check(rig.hand_error() < 0.02, "%s: hands on the grips: %.3f" % [id, rig.hand_error()])
		check(rig.visual.part_node(&"clutch_lever").rotation.length() > 0.0, "%s: the clutch lever is pulled" % id)
		rig.figure.free()
		rig.bike.free()


func test_controls_ignore_negative_dt_and_non_finite_rpm() -> void:
	var controls := RiderControls.new()
	var input := RiderInput.new()
	input.front_brake = 0.5
	controls.reset(2)
	controls.step(0.1, input, 0.8, 2, 4000.0, 0.5, 10.0, 2.0)
	var before: Vector2 = controls.pull
	controls.step(-0.5, input, 0.8, 2, NAN, NAN, 10.0, 2.0)
	check(controls.pull.is_equal_approx(before), "negative dt does not push levers backwards")
	check(controls.shake.is_finite() and is_finite(controls.wrist) and is_finite(controls.lag), "non-finite rpm stays finite")
	controls.step(STEP, input, 0.8, 2, -500.0, 0.2, 10.0, 2.0)
	check(controls.shake.is_finite(), "negative rpm keeps shake finite")
