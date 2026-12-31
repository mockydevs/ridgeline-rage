class_name Drivetrain
extends RefCounted
## Engine, clutch and gearbox. Turns throttle and rear wheel speed into rear wheel torque.

# Automatic shift points as fractions of redline. They sit far enough apart that the rpm
# right after a shift can never trigger the opposite shift.
const UPSHIFT_MIN: float = 0.54
const UPSHIFT_AT: float = 0.96
const DOWNSHIFT_MIN: float = 0.30
const DOWNSHIFT_AT: float = 0.50
const DEMAND_TIME: float = 0.35 ## s, smooths feathered throttle so shift points do not flap
const AUTO_HOLD_TIME: float = 0.35 ## s between automatic shifts to stop hunting on hills
const LIMITED_AT: float = 0.98
const LIMITED_ROAD: float = 0.80

var spec: BikeSpec
var gear: int = 1
var rpm: float
var automatic: bool = true
var hold: bool = false ## set while airborne: the automatic box leaves the gear alone

var _shift_left: float = 0.0
var _auto_wait: float = 0.0
var _demand: float = 0.0


func _init(p_spec: BikeSpec) -> void:
	spec = p_spec
	reset()


func reset() -> void:
	gear = 1
	rpm = spec.idle_rpm
	_shift_left = 0.0
	_auto_wait = 0.0
	_demand = 0.0
	hold = false


## Restores the smoothed throttle demand after a state snapshot so replay keeps the same shift point.
func set_demand(value: float) -> void:
	_demand = clampf(value, 0.0, 1.0)


## Torque at the rear wheel in Nm, positive drives forward. rear_wheel_speed is in rad/s.
## road_wheel_speed is the speed over the ground as rear wheel rad/s: automatic shifting uses it
## so that a spinning wheel cannot fool the gearbox. Left out, the wheel is taken as rolling.
func step(dt: float, throttle: float, gear_up: bool, gear_down: bool, rear_wheel_speed: float,
		road_wheel_speed: float = NAN) -> float:
	var shifting: bool = _shift_left > 0.0
	_shift_left = maxf(_shift_left - dt, 0.0)
	_auto_wait = maxf(_auto_wait - dt, 0.0)
	var open: float = clampf(throttle, 0.0, 1.0)
	_demand = lerpf(_demand, open, 1.0 - exp(-maxf(dt, 0.0) / DEMAND_TIME))

	if automatic:
		if not shifting and not hold and _auto_wait <= 0.0:
			_auto_shift(rear_wheel_speed if is_nan(road_wheel_speed) else road_wheel_speed,
					rear_wheel_speed, open)
	elif gear_up != gear_down:
		_shift_to(gear + (1 if gear_up else -1))

	var coupled_rpm: float = _coupled_rpm(rear_wheel_speed, gear)
	# Below idle the clutch slips, so the engine stays at idle while the wheel catches up.
	rpm = clampf(coupled_rpm, spec.idle_rpm, spec.redline_rpm)

	if _shift_left > 0.0:
		return 0.0

	var crank: float = 0.0
	if coupled_rpm < spec.redline_rpm:
		crank = open * _torque_at(rpm)
	# Engine braking follows the speed the wheel is really turning the engine at, and the
	# clutch lets go towards standstill so a stopped bike is never pushed backwards.
	var turned: float = clampf(coupled_rpm, 0.0, spec.redline_rpm)
	var engaged: float = smoothstep(0.0, spec.idle_rpm, turned)
	crank -= (1.0 - open) * spec.engine_brake_torque * turned / spec.redline_rpm * engaged
	return crank * spec.overall_ratios[gear - 1]


func _auto_shift(road_speed: float, wheel_speed: float, open: float) -> void:
	var now: float = _coupled_rpm(road_speed, gear)
	var up_at: float = lerpf(UPSHIFT_MIN, UPSHIFT_AT, _demand)
	var down_at: float = lerpf(DOWNSHIFT_MIN, DOWNSHIFT_AT, _demand)
	# A little slip can park the wheel on the limiter before the road speed reaches the shift point.
	var limited: bool = _coupled_rpm(wheel_speed, gear) >= LIMITED_AT * spec.redline_rpm \
			and now >= LIMITED_ROAD * spec.redline_rpm
	# Wait for real throttle before shifting up so coasting into a corner keeps engine braking.
	if (open > 0.05 and now >= up_at * spec.redline_rpm) or limited:
		if gear < spec.overall_ratios.size():
			_shift_to(gear + 1)
			_auto_wait = AUTO_HOLD_TIME
	elif gear > 1 and now < down_at * spec.redline_rpm:
		_shift_to(gear - 1)
		_auto_wait = AUTO_HOLD_TIME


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
	if curve.is_empty():
		return 0.0
	if engine_rpm <= curve[0].x:
		return curve[0].y
	for i: int in range(1, curve.size()):
		if engine_rpm <= curve[i].x:
			var span: float = curve[i].x - curve[i - 1].x
			if absf(span) < 0.0001:
				return curve[i].y
			return remap(engine_rpm, curve[i - 1].x, curve[i].x, curve[i - 1].y, curve[i].y)
	return curve[curve.size() - 1].y
