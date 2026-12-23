class_name Drivetrain
extends RefCounted
## Engine, clutch and gearbox. Turns throttle and rear wheel speed into rear wheel torque.

# Automatic shift points as fractions of redline. They sit far enough apart that the rpm
# right after a shift can never trigger the opposite shift.
const UPSHIFT_AT: float = 0.96
const DOWNSHIFT_AT: float = 0.50

var spec: BikeSpec
var gear: int = 1
var rpm: float
var automatic: bool = true

var _shift_left: float = 0.0


func _init(p_spec: BikeSpec) -> void:
	spec = p_spec
	reset()


func reset() -> void:
	gear = 1
	rpm = spec.idle_rpm
	_shift_left = 0.0


## Torque at the rear wheel in Nm, positive drives forward. rear_wheel_speed is in rad/s.
func step(dt: float, throttle: float, gear_up: bool, gear_down: bool, rear_wheel_speed: float) -> float:
	var shifting: bool = _shift_left > 0.0
	_shift_left = maxf(_shift_left - dt, 0.0)

	if automatic:
		if not shifting:
			_auto_shift(rear_wheel_speed)
	elif gear_up != gear_down:
		_shift_to(gear + (1 if gear_up else -1))

	var coupled_rpm: float = _coupled_rpm(rear_wheel_speed, gear)
	# Below idle the clutch slips, so the engine stays at idle while the wheel catches up.
	rpm = clampf(coupled_rpm, spec.idle_rpm, spec.redline_rpm)

	if _shift_left > 0.0:
		return 0.0

	var open: float = clampf(throttle, 0.0, 1.0)
	var crank: float = 0.0
	if coupled_rpm < spec.redline_rpm:
		crank = open * _torque_at(rpm)
	# Engine braking follows the speed the wheel is really turning the engine at, and the
	# clutch lets go towards standstill so a stopped bike is never pushed backwards.
	var turned: float = clampf(coupled_rpm, 0.0, spec.redline_rpm)
	var engaged: float = smoothstep(0.0, spec.idle_rpm, turned)
	crank -= (1.0 - open) * spec.engine_brake_torque * turned / spec.redline_rpm * engaged
	return crank * spec.overall_ratios[gear - 1]


func _auto_shift(wheel_speed: float) -> void:
	var now: float = _coupled_rpm(wheel_speed, gear)
	if now >= UPSHIFT_AT * spec.redline_rpm:
		_shift_to(gear + 1)
	elif gear > 1 and now < DOWNSHIFT_AT * spec.redline_rpm:
		_shift_to(gear - 1)


func _shift_to(target: int) -> void:
	var next: int = clampi(target, 1, spec.overall_ratios.size())
	if next == gear:
		return
	gear = next
	_shift_left = spec.shift_time


func _coupled_rpm(wheel_speed: float, in_gear: int) -> float:
	return wheel_speed * spec.overall_ratios[in_gear - 1] * 60.0 / TAU


func _torque_at(engine_rpm: float) -> float:
	var curve: PackedVector2Array = spec.torque_curve
	if engine_rpm <= curve[0].x:
		return curve[0].y
	for i: int in range(1, curve.size()):
		if engine_rpm <= curve[i].x:
			return remap(engine_rpm, curve[i - 1].x, curve[i].x, curve[i - 1].y, curve[i].y)
	return curve[curve.size() - 1].y
