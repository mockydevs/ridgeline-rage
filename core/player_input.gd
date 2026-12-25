class_name PlayerInput
extends Node
## Turns keyboard, gamepad and stick input into one RiderInput per physics step.
## Digital keys ramp so a tap is not a step change; analogue input passes straight through.

const STICK_DEADZONE: float = 0.12
const THROTTLE_RAMP_S: float = 0.15 ## time from off to full
const BRAKE_RAMP_S: float = 0.15
const STEER_IN_S: float = 0.20
const STEER_OUT_S: float = 0.12 ## time to return to centre
const WEIGHT_IN_S: float = 0.20
const WEIGHT_OUT_S: float = 0.12
const REAR_BRAKE_FROM_FRONT: float = 0.6 ## ride_brake also applies this share to the rear
const LAMP_HOLD_S: float = 0.35 ## a shorter press flashes, a longer one switches the beam

var _latched: Dictionary = {} ## action -> was active on the previous sample
var _throttle_ramp: float = 0.0
var _brake_ramp: float = 0.0
var _rear_ramp: float = 0.0
var _steer_ramp: float = 0.0
var _weight_ramp: float = 0.0
var _held: PackedFloat32Array = [-1.0, -1.0] ## s each attack button, left then right, has been down; -1 up
var _kicked: Array[bool] = [false, false] ## this press has already been spent on a kick
var _kick_hold: float = CombatTuning.standard().kick_hold
var _lamp_held: float = -1.0 ## s the headlamp button has been down; -1 up
var _lamp_switched: bool = false


func _init() -> void:
	_register_actions()


## Adds the ride actions unless the project already defines them.
static func _register_actions() -> void:
	_add_action(&"ride_throttle", [_key(KEY_W), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add_action(&"ride_brake", [_key(KEY_S), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_add_action(&"ride_rear_brake", [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	_add_action(&"ride_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add_action(&"ride_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add_action(&"ride_weight_forward", [_key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add_action(&"ride_weight_back", [_key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add_action(&"ride_gear_up", [_key(KEY_SHIFT), _button(JOY_BUTTON_DPAD_UP)])
	_add_action(&"ride_gear_down", [_key(KEY_CTRL), _button(JOY_BUTTON_DPAD_DOWN)])
	_add_action(&"ride_reset", [_key(KEY_BACKSPACE), _button(JOY_BUTTON_BACK)])
	_add_action(&"ride_attack_left", [_key(KEY_Q), _button(JOY_BUTTON_LEFT_SHOULDER)])
	_add_action(&"ride_attack_right", [_key(KEY_E), _button(JOY_BUTTON_RIGHT_SHOULDER)])
	_add_action(&"ride_block", [_key(KEY_F), _button(JOY_BUTTON_B)])
	_add_action(&"ride_trick", [_key(KEY_G), _button(JOY_BUTTON_Y)])
	_add_action(&"ride_lamp", [_key(KEY_L), _button(JOY_BUTTON_RIGHT_STICK)])
	_add_action(&"ride_indicate_left", [_key(KEY_Z), _button(JOY_BUTTON_X)])
	_add_action(&"ride_indicate_right", [_key(KEY_C), _button(JOY_BUTTON_Y)])
	_add_action(&"ride_hazards", [_key(KEY_X), _button(JOY_BUTTON_LEFT_STICK)])


## Called once per physics step. dt is the step length in seconds.
func sample(dt: float) -> RiderInput:
	var out: RiderInput = RiderInput.new()

	_throttle_ramp = _ramp(_throttle_ramp, _digital_target(&"ride_throttle"), dt,
		THROTTLE_RAMP_S, THROTTLE_RAMP_S)
	out.throttle = clampf(maxf(_analog(&"ride_throttle"), _throttle_ramp), 0.0, 1.0)

	_brake_ramp = _ramp(_brake_ramp, _digital_target(&"ride_brake"), dt, BRAKE_RAMP_S, BRAKE_RAMP_S)
	_rear_ramp = _ramp(_rear_ramp, _digital_target(&"ride_rear_brake"), dt, BRAKE_RAMP_S, BRAKE_RAMP_S)
	out.front_brake = clampf(maxf(_analog(&"ride_brake"), _brake_ramp), 0.0, 1.0)
	out.rear_brake = clampf(maxf(out.front_brake * REAR_BRAKE_FROM_FRONT,
		maxf(_analog(&"ride_rear_brake"), _rear_ramp)), 0.0, 1.0)

	var steer_stick: float = _analog(&"ride_right") - _analog(&"ride_left")
	var steer_digital: float = _digital_target(&"ride_right") - _digital_target(&"ride_left")
	_steer_ramp = _ramp(_steer_ramp, steer_digital, dt, STEER_IN_S, STEER_OUT_S)
	out.steer = clampf(steer_stick, -1.0, 1.0) if steer_stick != 0.0 else _steer_ramp
	_steer_ramp = out.steer

	var weight_stick: float = _analog(&"ride_weight_forward") - _analog(&"ride_weight_back")
	var weight_digital: float = _digital_target(&"ride_weight_forward") - _digital_target(&"ride_weight_back")
	_weight_ramp = _ramp(_weight_ramp, weight_digital, dt, WEIGHT_IN_S, WEIGHT_OUT_S)
	out.weight = clampf(weight_stick, -1.0, 1.0) if weight_stick != 0.0 else _weight_ramp
	_weight_ramp = out.weight

	out.trick = Input.is_action_pressed(&"ride_trick")
	out.trick_way = Vector2(out.steer, -out.weight)
	out.gear_up = _one_shot(&"ride_gear_up")
	out.gear_down = _one_shot(&"ride_gear_down")
	out.reset = _one_shot(&"ride_reset")
	_sample_attack(out, 0, &"ride_attack_left", dt)
	_sample_attack(out, 1, &"ride_attack_right", dt)
	out.block = Input.is_action_pressed(&"ride_block")
	_sample_lamp(out, dt)
	var left: bool = _one_shot(&"ride_indicate_left")
	var right: bool = _one_shot(&"ride_indicate_right")
	out.indicator = int(right) - int(left)
	out.hazards = _one_shot(&"ride_hazards")
	return out


## A tap flashes to pass, given on release; holding on switches low and high beam.
func _sample_lamp(out: RiderInput, dt: float) -> void:
	var down: bool = Input.is_action_pressed(&"ride_lamp")
	if _lamp_held < 0.0:
		if not (down or Input.is_action_just_pressed(&"ride_lamp")):
			return
		_lamp_held = 0.0
		_lamp_switched = false
	elif down:
		_lamp_held += dt
	if down and not _lamp_switched and _lamp_held >= LAMP_HOLD_S - 0.0001:
		_lamp_switched = true
		out.high_beam = true
	elif not down:
		out.flash = not _lamp_switched
		_lamp_held = -1.0


## A tap is a punch, given on release; holding on is a kick, given the moment it has been held long
## enough.
func _sample_attack(out: RiderInput, index: int, action: StringName, dt: float) -> void:
	var down: bool = Input.is_action_pressed(action)
	if _held[index] < 0.0:
		if not (down or Input.is_action_just_pressed(action)):
			return
		_held[index] = 0.0
		_kicked[index] = false
	elif down:
		_held[index] += dt
	var asked := RiderInput.Attack.NONE
	if down and not _kicked[index] and _held[index] >= _kick_hold - 0.0001:
		_kicked[index] = true
		asked = RiderInput.Attack.KICK
	elif not down:
		if not _kicked[index]:
			asked = RiderInput.Attack.PUNCH
		_held[index] = -1.0
	if asked != RiderInput.Attack.NONE:
		out.attack = asked
		out.attack_side = -1 if index == 0 else 1


## Strength of the analogue sources (sticks, triggers) bound to an action, 0..1, after deadzone.
func _analog(action: StringName) -> float:
	var best: float = 0.0
	var devices: Array = Input.get_connected_joypads()
	if devices.is_empty():
		devices = [0] ## no pad: device 0 reads zero, and it keeps injected test axes visible
	for ev: InputEvent in InputMap.action_get_events(action):
		var motion: InputEventJoypadMotion = ev as InputEventJoypadMotion
		if motion == null:
			continue
		var direction: float = signf(motion.axis_value)
		for device: int in devices:
			var raw: float = Input.get_joy_axis(device, motion.axis) * direction
			if raw > STICK_DEADZONE:
				## rescale so output rises from 0 at the deadzone edge to 1 at full travel
				best = maxf(best, minf((raw - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 1.0))
	return best


## 1 when the action is held on a digital source (key or button), otherwise 0.
func _digital_target(action: StringName) -> float:
	return 1.0 if Input.is_action_pressed(action) and _analog(action) <= 0.0 else 0.0


## True once per press: on the first sample that sees the action active.
func _one_shot(action: StringName) -> bool:
	var active: bool = Input.is_action_pressed(action) or Input.is_action_just_pressed(action)
	var was_active: bool = _latched.get(action, false)
	_latched[action] = active
	return active and not was_active


## Whatever is held down now counts as pressed long ago, for when the controls change hands.
func forget_presses() -> void:
	for action: StringName in InputMap.get_actions():
		_latched[action] = Input.is_action_pressed(action)


## Moves current towards target at a constant rate: full travel in rise_s going up, fall_s going down.
static func _ramp(current: float, target: float, dt: float, rise_s: float, fall_s: float) -> float:
	var seconds: float = rise_s if absf(target) > absf(current) else fall_s
	return move_toward(current, target, dt / maxf(seconds, 0.0001))


static func _add_action(action: StringName, events: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, STICK_DEADZONE)
	for ev: InputEvent in events:
		InputMap.action_add_event(action, ev)


static func _key(code: int) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = code as Key ## physical, so the keys stay put on other layouts
	return ev


static func _button(button: int) -> InputEventJoypadButton:
	var ev: InputEventJoypadButton = InputEventJoypadButton.new()
	ev.button_index = button as JoyButton
	return ev


static func _axis(axis: int, direction: float) -> InputEventJoypadMotion:
	var ev: InputEventJoypadMotion = InputEventJoypadMotion.new()
	ev.axis = axis as JoyAxis
	ev.axis_value = direction
	return ev
