class_name DriveInput
extends PlayerInput
## Keyboard and gamepad as a driver: one CarInput per physics step, and what was asked of the lamps,
## the horn and the view. Keys ramp so a tap is not a step change; sticks and triggers pass straight
## through.

const PEDAL_RAMP: float = 0.2 ## s from off to full
const STEER_SLOW_S: float = 0.2 ## s of key to full steering when slow
const STEER_FAST_S: float = 0.5 ## and at FAST: a tap on the highway is a small move, not a swerve
const STEER_BACK_S: float = 0.15
## At speed only the first part of the wheel's travel bends the path, the tyres give no more than that.
## So a held key goes that far quickly and takes its time over the rest, and it starts softly, which
## keeps a tap small.
const PART: float = 0.6 ## of full steering
const PART_SLOW_S: float = 0.12 ## s of key to reach it when slow
const PART_FAST_S: float = 0.16 ## and at FAST
const SOFT_START: float = 1.3 ## power of the first part
const FAST: float = 28.0 ## m/s

var car_input: CarInput = CarInput.new()
var flash: bool = false ## the headlamps, this step
var high_beam: bool = false ## switch the beam, this step
var indicator: int = 0 ## -1 or 1 on the press
var hazards: bool = false
var horn: bool = false ## held
var reset: bool = false
var view: bool = false ## next view, on the press
var look: float = 0.0 ## the head turned, held: -1 left to 1 right
var leave: bool = false ## get out, on the press

var _pedal_keys: Vector2 = Vector2.ZERO ## throttle, brake
var _wheel: float = 0.0
var _lamp_down: float = -1.0
var _lamp_done: bool = false


func _init() -> void:
	super()
	_add_action(&"drive_throttle", [_key(KEY_W), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add_action(&"drive_brake", [_key(KEY_S), _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_add_action(&"drive_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add_action(&"drive_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add_action(&"drive_handbrake", [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	_add_action(&"drive_lamp", [_key(KEY_L), _button(JOY_BUTTON_RIGHT_STICK)])
	_add_action(&"drive_indicate_left", [_key(KEY_Z), _button(JOY_BUTTON_X)])
	_add_action(&"drive_indicate_right", [_key(KEY_C), _button(JOY_BUTTON_Y)])
	_add_action(&"drive_hazards", [_key(KEY_X), _button(JOY_BUTTON_LEFT_STICK)])
	_add_action(&"drive_horn", [_key(KEY_H), _button(JOY_BUTTON_B)])
	_add_action(&"drive_reset", [_key(KEY_BACKSPACE), _button(JOY_BUTTON_BACK)])
	_add_action(&"drive_leave", [_key(KEY_F), _button(JOY_BUTTON_LEFT_SHOULDER)])
	_add_action(&"drive_view", [_key(KEY_V), _button(JOY_BUTTON_RIGHT_SHOULDER)])
	_add_action(&"drive_look_left", [_key(KEY_Q), _axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add_action(&"drive_look_right", [_key(KEY_E), _axis(JOY_AXIS_RIGHT_X, 1.0)])


## Called once per physics step. speed is the car's, in m/s: the steering keys are slower at speed.
func sample_car(dt: float, speed: float) -> CarInput:
	_pedal_keys.x = _ramp(_pedal_keys.x, _digital_target(&"drive_throttle"), dt, PEDAL_RAMP, PEDAL_RAMP)
	_pedal_keys.y = _ramp(_pedal_keys.y, _digital_target(&"drive_brake"), dt, PEDAL_RAMP, PEDAL_RAMP)
	car_input.throttle = clampf(maxf(_analog(&"drive_throttle"), _pedal_keys.x), 0.0, 1.0)
	car_input.brake = clampf(maxf(_analog(&"drive_brake"), _pedal_keys.y), 0.0, 1.0)

	var stick: float = _analog(&"drive_right") - _analog(&"drive_left")
	var keys: float = _digital_target(&"drive_right") - _digital_target(&"drive_left")
	if stick != 0.0:
		_wheel = 0.0
		car_input.steer = clampf(stick, -1.0, 1.0)
	else:
		var fast: float = clampf(absf(speed) / FAST, 0.0, 1.0)
		var turn_in: float = lerpf(STEER_SLOW_S, STEER_FAST_S, fast)
		_wheel = _ramp(_wheel, keys, dt, turn_in, STEER_BACK_S)
		car_input.steer = signf(_wheel) * _travel(absf(_wheel), lerpf(PART_SLOW_S, PART_FAST_S, fast) / turn_in)
	car_input.handbrake = Input.is_action_pressed(&"drive_handbrake")

	_sample_headlamps(dt)
	var left: bool = _one_shot(&"drive_indicate_left")
	var right: bool = _one_shot(&"drive_indicate_right")
	indicator = int(right) - int(left)
	hazards = _one_shot(&"drive_hazards")
	horn = Input.is_action_pressed(&"drive_horn")
	reset = _one_shot(&"drive_reset")
	view = _one_shot(&"drive_view")
	var glance: float = _analog(&"drive_look_right") - _analog(&"drive_look_left")
	look = glance if glance != 0.0 else _digital_target(&"drive_look_right") - _digital_target(&"drive_look_left")
	leave = _one_shot(&"drive_leave")
	return car_input


## Steering for a key held for this share of the whole ramp; PART of it is reached at the share `at`.
static func _travel(held: float, at: float) -> float:
	if held < at:
		return PART * pow(held / at, SOFT_START)
	return PART + (1.0 - PART) * (held - at) / (1.0 - at)


## As on the bike: a tap flashes, given on release; holding on switches low and high beam.
func _sample_headlamps(dt: float) -> void:
	flash = false
	high_beam = false
	var down: bool = Input.is_action_pressed(&"drive_lamp")
	if _lamp_down < 0.0:
		if not (down or Input.is_action_just_pressed(&"drive_lamp")):
			return
		_lamp_down = 0.0
		_lamp_done = false
	elif down:
		_lamp_down += dt
	if down and not _lamp_done and _lamp_down >= LAMP_HOLD_S - 0.0001:
		_lamp_done = true
		high_beam = true
	elif not down:
		flash = not _lamp_done
		_lamp_down = -1.0
