class_name FootInput
extends PlayerInput
## Keyboard, mouse and gamepad of somebody on foot.

const MOUSE: float = 0.0032 ## rad a pixel
const STICK: float = 2.6 ## rad a second at full stick

var move := Vector2.ZERO ## x right, y forward, length 0 to 1
var run: bool = false
var act: bool = false ## on the press
var reset: bool = false
var turned := Vector2.ZERO ## rad the view was turned by hand since it was last taken


func _init() -> void:
	super()
	_add_action(&"foot_forward", [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add_action(&"foot_back", [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add_action(&"foot_left", [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add_action(&"foot_right", [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add_action(&"foot_run", [_key(KEY_SHIFT), _button(JOY_BUTTON_A)])
	_add_action(&"foot_act", [_key(KEY_F), _button(JOY_BUTTON_LEFT_SHOULDER)])
	_add_action(&"foot_reset", [_key(KEY_BACKSPACE), _button(JOY_BUTTON_BACK)])
	_add_action(&"foot_look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_add_action(&"foot_look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_add_action(&"foot_look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_add_action(&"foot_look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])


## Called once per physics step.
func sample_foot(dt: float) -> void:
	move = Vector2(_strength(&"foot_right") - _strength(&"foot_left"), _strength(&"foot_forward") - _strength(&"foot_back")).limit_length(1.0)
	run = Input.is_action_pressed(&"foot_run")
	act = _one_shot(&"foot_act")
	reset = _one_shot(&"foot_reset")
	turned += Vector2(_analog(&"foot_look_right") - _analog(&"foot_look_left"),
			_analog(&"foot_look_down") - _analog(&"foot_look_up")) * STICK * dt


func take_turned() -> Vector2:
	var result: Vector2 = turned
	turned = Vector2.ZERO
	return result


func _strength(action: StringName) -> float:
	return maxf(_analog(action), _digital_target(action))


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		turned += motion.relative * MOUSE
