extends TestCase

const STEP: float = 1.0 / 120.0
const ALL_ACTIONS: Array[StringName] = [
	&"ride_throttle", &"ride_brake", &"ride_rear_brake", &"ride_left", &"ride_right",
	&"ride_weight_forward", &"ride_weight_back", &"ride_gear_up", &"ride_gear_down", &"ride_reset",
]


func _input() -> PlayerInput:
	return PlayerInput.new()


func _release_all() -> void:
	for action: StringName in ALL_ACTIONS:
		Input.action_release(action)
	_set_axis(JOY_AXIS_LEFT_X, 0.0)
	_set_axis(JOY_AXIS_LEFT_Y, 0.0)
	_set_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_set_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)


## Injects a stick or trigger position the way a real pad would.
func _set_axis(axis: JoyAxis, value: float) -> void:
	var ev: InputEventJoypadMotion = InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _run(input: PlayerInput, steps: int) -> RiderInput:
	var last: RiderInput = null
	for i: int in steps:
		last = input.sample(STEP)
	return last


func _has_key(action: StringName, keycode: int) -> bool:
	for ev: InputEvent in InputMap.action_get_events(action):
		var key: InputEventKey = ev as InputEventKey
		if key != null and key.physical_keycode == keycode:
			return true
	return false


func test_default_actions_are_registered_with_physical_keys() -> void:
	var input: PlayerInput = _input()
	for action: StringName in ALL_ACTIONS:
		check(InputMap.has_action(action), "action %s must exist" % action)
	check(_has_key(&"ride_throttle", KEY_W), "W must throttle")
	check(_has_key(&"ride_brake", KEY_S), "S must brake")
	check(_has_key(&"ride_rear_brake", KEY_SPACE), "Space must brake the rear")
	check(_has_key(&"ride_reset", KEY_BACKSPACE), "Backspace must reset")
	check(_has_key(&"ride_gear_up", KEY_SHIFT), "Shift must shift up")
	check(_has_key(&"ride_gear_down", KEY_CTRL), "Ctrl must shift down")
	input.free()


func test_throttle_ramps_up_and_down_over_about_015_seconds() -> void:
	_release_all()
	var input: PlayerInput = _input()
	Input.action_press(&"ride_throttle")
	check_near(_run(input, 1).throttle, 1.0 / 18.0, 0.02, "first step is a small ramp, not a jump")
	var half: float = _run(input, 8).throttle
	check_between(half, 0.45, 0.55, "throttle halfway at about 0.075 s")
	check_near(_run(input, 20).throttle, 1.0, 0.001, "throttle full after 0.15 s")
	Input.action_release(&"ride_throttle")
	check_between(_run(input, 9).throttle, 0.45, 0.55, "throttle falls to half in about 0.075 s")
	check_near(_run(input, 20).throttle, 0.0, 0.001, "throttle is off after release")
	input.free()
	_release_all()


func test_steer_eases_in_slower_than_it_returns() -> void:
	_release_all()
	var input: PlayerInput = _input()
	Input.action_press(&"ride_right")
	check_between(_run(input, 12).steer, 0.45, 0.55, "steer halfway at 0.1 s with a 0.2 s ramp in")
	check_near(_run(input, 40).steer, 1.0, 0.001, "steer full after 0.2 s")
	Input.action_release(&"ride_right")
	check_between(_run(input, 7).steer, 0.45, 0.55, "steer halfway back at about 0.06 s when returning")
	check_near(_run(input, 30).steer, 0.0, 0.001, "steer centred after release")
	input.free()
	_release_all()


func test_left_key_steers_negative() -> void:
	_release_all()
	var input: PlayerInput = _input()
	Input.action_press(&"ride_left")
	check_between(_run(input, 40).steer, -1.0, -0.999, "A steers full left")
	Input.action_release(&"ride_left")
	input.free()
	_release_all()


func test_brake_drives_front_fully_and_rear_at_point_six() -> void:
	_release_all()
	var input: PlayerInput = _input()
	Input.action_press(&"ride_brake")
	var rider: RiderInput = _run(input, 40)
	check_near(rider.front_brake, 1.0, 0.001, "ride_brake full front")
	check_near(rider.rear_brake, 0.6, 0.001, "ride_brake rear at 0.6")
	Input.action_release(&"ride_brake")
	input.free()
	_release_all()


func test_rear_brake_action_drives_rear_fully_and_leaves_front_alone() -> void:
	_release_all()
	var input: PlayerInput = _input()
	Input.action_press(&"ride_rear_brake")
	var rider: RiderInput = _run(input, 40)
	check_near(rider.rear_brake, 1.0, 0.001, "ride_rear_brake full rear")
	check_near(rider.front_brake, 0.0, 0.001, "ride_rear_brake leaves front off")
	Input.action_release(&"ride_rear_brake")
	input.free()
	_release_all()


func test_weight_keys_lean_the_rider_forward_and_back() -> void:
	_release_all()
	var input: PlayerInput = _input()
	Input.action_press(&"ride_weight_forward")
	check_between(_run(input, 40).weight, 0.999, 1.0, "Up leans the rider forward")
	Input.action_release(&"ride_weight_forward")
	Input.action_press(&"ride_weight_back")
	check_between(_run(input, 60).weight, -1.0, -0.999, "Down leans the rider back")
	Input.action_release(&"ride_weight_back")
	input.free()
	_release_all()


func test_stick_is_not_ramped_and_full_travel_is_one() -> void:
	_release_all()
	var input: PlayerInput = _input()
	_set_axis(JOY_AXIS_LEFT_X, 1.0)
	check_near(input.sample(STEP).steer, 1.0, 0.001, "full stick steer is 1 on the first step")
	_set_axis(JOY_AXIS_LEFT_X, -1.0)
	check_near(input.sample(STEP).steer, -1.0, 0.001, "full stick left is -1")
	_set_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	check_near(input.sample(STEP).throttle, 1.0, 0.001, "full right trigger is 1")
	_release_all()
	input.free()


func test_stick_just_past_deadzone_is_near_zero() -> void:
	_release_all()
	var input: PlayerInput = _input()
	_set_axis(JOY_AXIS_LEFT_X, 0.13)
	check_between(input.sample(STEP).steer, 0.0, 0.02, "just past the deadzone must not jump to 0.12")
	_set_axis(JOY_AXIS_LEFT_X, 0.0)
	input.free()


func test_stick_output_rises_monotonically_past_deadzone() -> void:
	_release_all()
	var input: PlayerInput = _input()
	_set_axis(JOY_AXIS_LEFT_X, 0.5)
	var mid: float = input.sample(STEP).steer
	_set_axis(JOY_AXIS_LEFT_X, 0.9)
	var high: float = input.sample(STEP).steer
	check(mid > 0.0 and mid < high and high < 1.0, "stick output rises with deflection, got %.3f then %.3f" % [mid, high])
	_set_axis(JOY_AXIS_LEFT_X, 0.0)
	input.free()


func test_stick_inside_deadzone_is_ignored() -> void:
	_release_all()
	var input: PlayerInput = _input()
	_set_axis(JOY_AXIS_LEFT_X, 0.1)
	check_near(input.sample(STEP).steer, 0.0, 0.001, "0.10 is inside the 0.12 deadzone")
	_set_axis(JOY_AXIS_LEFT_X, 0.0)
	input.free()


func test_gear_up_fires_once_per_press() -> void:
	_release_all()
	# "Just pressed" counts in the kind of frame the caller is in, so start in a known one and let
	# the second press fall in a later frame, as a real one does.
	await tree.physics_frame
	var input: PlayerInput = _input()
	Input.action_press(&"ride_gear_up")
	var fires: int = 0
	for i: int in 5:
		if input.sample(STEP).gear_up:
			fires += 1
	check_near(fires, 1.0, 0.001, "holding gear up for 5 steps fires once")
	Input.action_release(&"ride_gear_up")
	input.sample(STEP)
	await tree.physics_frame
	Input.action_press(&"ride_gear_up")
	check(input.sample(STEP).gear_up, "a second press fires again")
	Input.action_release(&"ride_gear_up")
	input.free()
	_release_all()


func test_gear_down_and_reset_are_one_shot_not_held() -> void:
	_release_all()
	var input: PlayerInput = _input()
	Input.action_press(&"ride_gear_down")
	Input.action_press(&"ride_reset")
	var first: RiderInput = input.sample(STEP)
	check(first.gear_down, "gear down fires on press")
	check(first.reset, "reset fires on press")
	var second: RiderInput = input.sample(STEP)
	check(not second.gear_down, "gear down does not repeat while held")
	check(not second.reset, "reset does not repeat while held")
	Input.action_release(&"ride_gear_down")
	Input.action_release(&"ride_reset")
	input.free()
	_release_all()
