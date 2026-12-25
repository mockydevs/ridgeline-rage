class_name CarDrivetrain
extends RefCounted
## Engine, clutch and automatic gearbox with a reverse gear. Turns the two pedals and the speed of the
## driven wheels into torque at those wheels, and says what the pedals mean just now.

const PRESSED: float = 0.1 ## a pedal past this is a press
const STANDING: float = 0.6 ## m/s under which a fresh press changes direction
const SHIFT_GAP: float = 0.8 ## s between one change of gear and the next

var spec: CarSpec
var gear: int = 1 ## -1 is reverse
var rpm: float = 0.0
var drive_pedal: float = 0.0 ## as understood: forwards in a forward gear, backwards in reverse
var brake_pedal: float = 0.0
var hold: bool = false ## no changes while the wheels are off the ground

var _shift_left: float = 0.0
var _since_shift: float = 0.0
## Whether the brake has been seen up since the car last stood still: only then may it engage reverse.
var _brake_free: bool = false


func _init(p_spec: CarSpec) -> void:
	spec = p_spec
	reset()


func reset() -> void:
	gear = 1
	rpm = spec.idle_rpm
	drive_pedal = 0.0
	brake_pedal = 0.0
	_shift_left = 0.0
	_since_shift = SHIFT_GAP
	_brake_free = false


## Overall ratio of the gear in use, negative in reverse.
func ratio() -> float:
	if gear < 0:
		return -spec.reverse_gear * spec.final_drive
	return spec.gears[gear - 1] * spec.final_drive


## Torque shared by the driven wheels in Nm, positive drives forwards. wheel_speed is that of the
## driven wheels and road_speed the speed over the ground, both as rad/s; speed is in m/s.
func step(dt: float, throttle: float, brake: float, speed: float, wheel_speed: float,
		road_speed: float) -> float:
	_choose_direction(throttle, brake, speed)
	drive_pedal = throttle if gear > 0 else brake
	brake_pedal = brake if gear > 0 else throttle
	_shift_left = maxf(_shift_left - dt, 0.0)
	_since_shift += dt
	if gear > 0 and not hold and _since_shift >= SHIFT_GAP:
		_auto_shift(road_speed, wheel_speed)

	var total: float = ratio()
	var coupled: float = wheel_speed * total * 60.0 / TAU
	rpm = clampf(maxf(coupled, lerpf(spec.idle_rpm, spec.stall_rpm, drive_pedal)),
			spec.idle_rpm, spec.redline_rpm)
	if _shift_left > 0.0:
		return 0.0
	var crank: float = 0.0
	if coupled < spec.redline_rpm and not (gear < 0 and speed < -spec.reverse_top_speed):
		crank = drive_pedal * torque_at(rpm)
	var torque: float = crank * total * spec.efficiency
	# Engine braking follows the wheels, and the clutch lets go towards standstill so that a
	# stopped car is never pushed backwards.
	var turned: float = clampf(absf(coupled), 0.0, spec.redline_rpm)
	var engaged: float = smoothstep(spec.idle_rpm * 0.6, spec.idle_rpm * 1.4, turned)
	torque -= signf(wheel_speed) * (1.0 - drive_pedal) * spec.engine_brake_torque * turned / spec.redline_rpm \
			* engaged * absf(total)
	return torque


func torque_at(engine_rpm: float) -> float:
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


## Reverse takes a press of the brake made while standing: a pedal held down from moving, as on a slope,
## goes on holding the car. The throttle brings it forwards again as soon as it has stopped.
func _choose_direction(throttle: float, brake: float, speed: float) -> void:
	var standing: bool = absf(speed) < STANDING
	if gear > 0 and standing and _brake_free and brake > PRESSED and throttle <= PRESSED:
		gear = -1
		_since_shift = 0.0
	elif gear < 0 and ((standing and throttle > PRESSED and brake <= PRESSED) or speed > 3.0):
		gear = 1
		_since_shift = 0.0
	_brake_free = standing and brake <= PRESSED


func _auto_shift(road_speed: float, wheel_speed: float) -> void:
	var per_wheel: float = spec.final_drive * 60.0 / TAU
	var now: float = road_speed * spec.gears[gear - 1] * per_wheel
	var slipping: float = wheel_speed * spec.gears[gear - 1] * per_wheel
	# Light feet change early and quietly, a heavy one holds on towards the redline.
	var up_at: float = lerpf(0.42, 0.93, drive_pedal) * spec.redline_rpm
	var down_at: float = lerpf(0.22, 0.48, drive_pedal) * spec.redline_rpm
	var limited: bool = slipping > 0.98 * spec.redline_rpm and now > 0.75 * spec.redline_rpm
	if gear < spec.gears.size() and (now > up_at or limited):
		_shift(gear + 1)
	elif gear > 1 and now < down_at \
			and road_speed * spec.gears[gear - 2] * per_wheel < up_at * 0.92:
		_shift(gear - 1)


func _shift(to: int) -> void:
	gear = to
	_shift_left = spec.shift_time
	_since_shift = 0.0
