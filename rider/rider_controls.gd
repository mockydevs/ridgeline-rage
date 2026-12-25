class_name RiderControls
extends RefCounted
## The small work of riding: fingers on the brake and clutch levers, the wrist that opens the throttle, the toe
## that changes gear, the body that lags behind a hard start, and the shake of an engine that ticks over.

const SHIFT_S: float = 0.34 ## a change of gear, from clutch in to clutch out
const IDLE_SHAKE: float = 0.0016 ## m of the frame at a standstill

var cover: Vector2 = Vector2.ZERO ## left, right: 0 all fingers round the grip, 1 two of them on the lever
var pull: Vector2 = Vector2.ZERO ## clutch, front brake: how far each lever is pulled
var wrist: float = 0.0 ## rad the right wrist has dropped to open the throttle
var toe: Vector2 = Vector2.ZERO ## rad each toe is raised, left at the gear lever, right on the brake pedal
var lag: float = 0.0 ## rad the trunk is left behind by a hard start
var shake: Vector3 = Vector3.ZERO ## m of the frame sideways and up, rad of the bars
var kick: float = 0.0 ## set for one step when a gear bites: +1 up, -1 down

var _gear: int = -1
var _shift: float = 0.0
var _way: int = 0
var _phase: float = 0.0


func reset(gear: int) -> void:
	cover = Vector2.ZERO
	pull = Vector2.ZERO
	wrist = 0.0
	toe = Vector2.ZERO
	lag = 0.0
	shake = Vector3.ZERO
	kick = 0.0
	_gear = gear
	_shift = 0.0
	_phase = 0.0


## accel: m/s^2 along the bike. revs: 0..1 of the redline. rpm: of the crank.
func step(dt: float, input: RiderInput, throttle: float, gear: int, rpm: float, revs: float, speed: float, accel: float) -> void:
	dt = maxf(dt, 0.0)
	if not is_finite(rpm) or rpm < 0.0:
		rpm = 0.0
	if not is_finite(revs):
		revs = 0.0
	kick = 0.0
	if gear != _gear:
		if _gear >= 0:
			_way = signi(gear - _gear)
			_shift = SHIFT_S
		_gear = gear
	if _shift > 0.0:
		var before: float = _shift
		_shift = maxf(_shift - dt, 0.0)
		if before > SHIFT_S * 0.45 and _shift <= SHIFT_S * 0.45:
			kick = _way
	var changing: float = sin(PI * _shift / SHIFT_S) if _shift > 0.0 else 0.0
	var brake: float = input.front_brake if input != null else 0.0
	var pedal: float = input.rear_brake if input != null else 0.0

	# Off the throttle, two fingers wait on the brake. Hardly moving, the clutch is in.
	var ready: float = 0.0
	if brake > 0.02 or (throttle < 0.08 and speed > 3.0):
		ready = 1.0
	var clutch: float = maxf(1.0 - smoothstep(0.8, 2.6, absf(speed)) if throttle < 0.6 else 0.0, smoothstep(0.0, 0.5, changing))
	cover.x = _ease(cover.x, 1.0 if clutch > 0.05 or absf(speed) < 4.0 else 0.0, 16.0, dt)
	cover.y = _ease(cover.y, ready, 14.0, dt)
	pull.x = _ease(pull.x, clutch, 24.0, dt) * smoothstep(0.2, 0.7, cover.x)
	pull.y = _ease(pull.y, 0.2 * signf(brake) + 0.8 * brake if brake > 0.02 else 0.0, 18.0, dt) * smoothstep(0.2, 0.7, cover.y)
	wrist = _ease(wrist, 0.3 * throttle * (1.0 - 0.7 * changing), 13.0, dt)
	toe.x = _ease(toe.x, changing * (0.34 if _way > 0 else -0.24), 26.0, dt)
	toe.y = _ease(toe.y, -0.16 * pedal, 14.0, dt)
	lag = _ease(lag, clampf(-accel * 0.012, -0.075, 0.0) * smoothstep(1.5, 4.0, accel), 7.0, dt)

	# An engine on its mounts: worst at tick-over, smooth once it pulls, a tingle near the redline.
	# Drawn at a rate that a screen can show, never as fast as the crank turns.
	_phase = fmod(_phase + dt * TAU * minf(rpm / 60.0, 23.0), TAU * 100.0)
	var rough: float = IDLE_SHAKE * (1.0 - smoothstep(0.12, 0.42, revs)) + 0.0004 * smoothstep(0.7, 1.0, revs)
	shake = Vector3(0.55 * sin(_phase * 0.5 + 0.8), sin(_phase) + 0.35 * sin(_phase * 0.5), 3.2 * sin(_phase * 0.5)) * rough


static func _ease(value: float, target: float, rate: float, dt: float) -> float:
	return lerpf(value, target, 1.0 - exp(-rate * dt))
