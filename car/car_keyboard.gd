class_name CarKeyboard
extends RefCounted
## W A S D and Space as a CarInput. Keys ramp, so that a tap is not a step change.

const PEDAL_RAMP_S: float = 0.2 ## from off to full
const STEER_IN_S: float = 0.25
const STEER_OUT_S: float = 0.15

var _input := CarInput.new()


func sample(dt: float) -> CarInput:
	_input.throttle = move_toward(_input.throttle, _key(KEY_W), dt / PEDAL_RAMP_S)
	_input.brake = move_toward(_input.brake, _key(KEY_S), dt / PEDAL_RAMP_S)
	var steer: float = _key(KEY_D) - _key(KEY_A)
	_input.steer = move_toward(_input.steer, steer, dt / (STEER_IN_S if steer != 0.0 else STEER_OUT_S))
	_input.handbrake = Input.is_physical_key_pressed(KEY_SPACE)
	return _input


static func _key(code: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(code) else 0.0
