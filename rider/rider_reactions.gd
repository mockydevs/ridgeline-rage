class_name RiderReactions
extends RefCounted
## The unplanned part of riding: blows and hard landings that move the upper body, a hand knocked
## off the grip, a foot dabbed when the bike nearly falls, fighting a wobble, getting out of breath,
## and the small restless adjustments that keep one second from looking like the next.

const SWAY_RATE: float = 10.0 ## rad/s, how quickly the trunk gets itself back
const SWAY_DAMPING: float = 0.35 ## of critical: it overshoots once
const HEAD_RATE: float = 12.0
const HEAD_DAMPING: float = 0.3
const TRUNK_INERTIA: float = 11.0 ## kg m^2 about the hips
const SLIP_SECONDS: float = 0.6
const SLIP_IMPULSE: float = 55.0 ## N s that tears a hand off the grip

var sway: Vector3 = Vector3.ZERO ## bend forwards, turn right, tip right; rad
var nod: Vector2 = Vector2.ZERO ## head forwards, head right; rad
var hand_off: Vector2 = Vector2.ZERO ## left, right: 0 gripping, 1 fully off
const DAB_QUICK: float = 14.0 ## 1/s, down in a good quarter of a second
const DAB_CALM: float = 9.0 ## 1/s, in not quite half a second

var dab: float = 0.0 ## -1 left foot down, +1 right
var effort: float = 0.0 ## 0 resting, 1 blowing hard
var breath: float = 0.0 ## rad
var droop: Vector2 = Vector2.ZERO ## wrist angle, a little different after each regrip
var foot_shift: Vector2 = Vector2.ZERO ## m along each peg
var shrug: float = 0.0
var glance: float = 0.0 ## rad
var bias: float = 0.0 ## -1..1, this rider never sits quite square
var sits: bool = true ## not on a trials bike, whose rider balances at a standstill
var buzz_time: float = 0.0 ## s of riding, for the engine's shake

var _sway_speed: Vector3 = Vector3.ZERO
var _nod_speed: Vector2 = Vector2.ZERO
var _slip_time: Vector2 = Vector2(SLIP_SECONDS, SLIP_SECONDS)
var _dab_wanted: float = 0.0
var _dab_speed: float = 0.0
var _dab_left: float = 0.0
var _halted: float = 0.0 ## s the bike has all but stood still
var _rests: bool = false ## a foot is down because the bike stands
var _unhurried: bool = false ## and has not come all the way up again
var _phase: float = 0.0
var _lean: float = 0.0
var _lean_rate: float = 0.0
var _rate_average: float = 0.0
var _wobble: float = 0.0
var _bump: float = 0.0 ## g above 1.25 of an ordinary bump, below the hard-landing threshold
var _blow: float = 0.0 ## g over the usual of the landing that is being taken, 0 when none is
var _next_fidget: float = 1.0
var _clock: float = 0.0
var _droop_wanted: Vector2 = Vector2.ZERO
var _shift_wanted: Vector2 = Vector2.ZERO
var _shrug_wanted: float = 0.0
var _glance_wanted: float = 0.0
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func reset(seed_: int, lean: float) -> void:
	_random.seed = seed_
	bias = _random.randf_range(-1.0, 1.0)
	sway = Vector3.ZERO
	_sway_speed = Vector3.ZERO
	nod = Vector2.ZERO
	_nod_speed = Vector2.ZERO
	hand_off = Vector2.ZERO
	_slip_time = Vector2(SLIP_SECONDS, SLIP_SECONDS)
	dab = 0.0
	_dab_wanted = 0.0
	_dab_speed = 0.0
	_dab_left = 0.0
	_halted = 0.0
	_rests = false
	_unhurried = false
	effort = 0.0
	breath = 0.0
	_phase = _random.randf_range(0.0, TAU)
	droop = Vector2.ZERO
	_droop_wanted = Vector2.ZERO
	foot_shift = Vector2.ZERO
	_shift_wanted = Vector2.ZERO
	shrug = 0.0
	_shrug_wanted = 0.0
	glance = 0.0
	_glance_wanted = 0.0
	_lean = lean
	_lean_rate = 0.0
	_rate_average = 0.0
	_wobble = 0.0
	_bump = 0.0
	_blow = 0.0
	_clock = 0.0
	buzz_time = 0.0
	_next_fidget = _random.randf_range(0.6, 2.0)


## A blow at `point` with `impulse` in N s, both in bike space, the trunk hinged at `hips`.
func hit(point: Vector3, impulse: Vector3, hips: Vector3, speed: float) -> void:
	if not point.is_finite() or not impulse.is_finite() or not hips.is_finite() or not is_finite(speed):
		return
	# A blow level with the hips still throws the trunk about.
	var arm: Vector3 = point - hips
	arm.y = maxf(arm.y, 0.3)
	var spin: Vector3 = arm.cross(impulse) / TRUNK_INERTIA
	_sway_speed += Vector3(-spin.x, -spin.y, -spin.z).limit_length(7.0)
	# The head lags behind whatever the trunk does.
	_nod_speed += Vector2(spin.x, spin.z).limit_length(6.0) * 0.8
	var strength: float = impulse.length()
	effort = minf(effort + strength / 250.0, 1.0)
	if strength > SLIP_IMPULSE:
		var side: int = 1 if point.x > 0.0 else 0
		if _slip_time[side] >= SLIP_SECONDS:
			_slip_time[side] = 0.0
	if speed < 4.0 and absf(impulse.x) > 40.0:
		_dab_wanted = signf(impulse.x)
		_dab_left = 0.7


## A gear that bites: the body rocks, the head after it.
func nudge(way: float) -> void:
	_sway_speed.x += 0.32 * way
	_nod_speed.x += 0.5 * way


## `jolt` is a sudden change of the bike's own velocity in bike space; `load_` the g felt upwards.
func update(dt: float, lean: float, speed: float, jolt: Vector3, load_: float, rough: float,
		grounded: bool, hips: Vector3) -> void:
	dt = maxf(dt, 0.0)
	_clock += dt
	# The bike is knocked one way and the body carries on the other.
	var sideways := Vector3(jolt.x, 0.0, jolt.z)
	if sideways.length() > 0.9:
		hit(hips + Vector3(0.0, 0.5, 0.0), -sideways * 18.0, hips, speed)
	# Ordinary bumps stay below the hard-landing threshold once smoothed, so let the trunk give softly here.
	var bump: float = clampf(load_ - 1.25, 0.0, 0.85)
	if bump > _bump:
		_sway_speed.x += bump - _bump
	_bump = bump
	# A hard landing folds the trunk and drops the chin, by as much as the blow grows.
	if load_ > 2.1 or _blow > 0.0 and load_ > 1.6:
		var blow: float = clampf(load_ - 1.5, _blow, 2.5)
		if _blow == 0.0:
			effort = minf(effort + 0.15, 1.0)
		_sway_speed.x += (blow - _blow) * 0.9
		_nod_speed.x += (blow - _blow) * 1.4
		_blow = blow
	else:
		_blow = 0.0

	if dt > 0.0:
		var rate: float = (lean - _lean) / dt
		_lean_rate = lerpf(_lean_rate, clampf(rate, -6.0, 6.0), 1.0 - exp(-20.0 * dt))
		_lean = lean
		_rate_average = lerpf(_rate_average, _lean_rate, 1.0 - exp(-3.0 * dt))
		_wobble = lerpf(_wobble, absf(_lean_rate - _rate_average), 1.0 - exp(-4.0 * dt))
	# Against a wobble the trunk is thrown the other way, hard.
	var fight: float = smoothstep(0.25, 0.8, _wobble)
	var target := Vector3(0.05 * fight, 0.0, clampf(-_lean_rate * 0.12, -0.25, 0.25) * fight)
	# Nobody holds still: the trunk drifts on rhythms that never line up again.
	target += Vector3(0.011 * sin(_clock * 0.83) + 0.007 * sin(_clock * 2.17 + bias), 0.009 * sin(_clock * 0.47 + 2.0 * bias),
			0.008 * sin(_clock * 1.31) * sin(_clock * 0.29))
	buzz_time = _clock

	var steps: int = maxi(ceili(dt * 240.0), 1)
	var h: float = dt / steps
	for i: int in steps:
		_sway_speed += (SWAY_RATE * SWAY_RATE * (target - sway) - 2.0 * SWAY_DAMPING * SWAY_RATE * _sway_speed) * h
		sway = (sway + _sway_speed * h).clamp(Vector3(-0.5, -0.45, -0.5), Vector3(0.6, 0.45, 0.5))
		_nod_speed += (-HEAD_RATE * HEAD_RATE * nod - 2.0 * HEAD_DAMPING * HEAD_RATE * _nod_speed) * h
		nod = (nod + _nod_speed * h).clamp(Vector2(-0.5, -0.45), Vector2(0.6, 0.45))

	for side: int in 2:
		_slip_time[side] = minf(_slip_time[side] + dt, SLIP_SECONDS)
		var t: float = _slip_time[side]
		# Off quickly, a moment in the air, back and grab.
		hand_off[side] = smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.3, SLIP_SECONDS, t))

	# A foot goes down on the side the bike is falling to.
	_dab_left = maxf(_dab_left - dt, 0.0)
	if grounded and speed < 3.5 and speed > -1.0 and absf(lean) > 0.3:
		_dab_wanted = signf(lean)
		_dab_left = maxf(_dab_left, 0.35)
	# Standing still, the left foot holds the bike up: the right one has the brake. It comes up again as
	# the bike rolls off.
	if sits and grounded and absf(speed) < (1.7 if _rests else 0.6):
		_halted += dt
		if _halted > 0.12 and _dab_left <= 0.0:
			_rests = true
			_dab_wanted = -1.0
			_dab_left = 0.05
	elif absf(lean) > 0.3:
		_halted = 0.0
		_unhurried = false
		_rests = false
	else:
		_halted = 0.0
		_rests = false
	# Quick when it saves a fall; put down and taken up without hurry when the bike just stops.
	var asked: float = _dab_wanted if _dab_left > 0.0 else 0.0
	if _rests or _unhurried:
		_unhurried = _rests or absf(dab) > 0.02
	# A leg has weight, and the hips go with it: it neither starts nor stops at full speed.
	var pace: float = DAB_CALM if _rests or _unhurried else DAB_QUICK
	var swings: int = ceili(dt * 240.0)
	for i: int in swings:
		var part: float = dt / swings
		_dab_speed += (pace * pace * (asked - dab) - 2.0 * pace * _dab_speed) * part
		dab = clampf(dab + _dab_speed * part, -1.0, 1.0)

	var working: float = clampf(rough * 0.9 + absf(lean) * 0.4 + absf(speed) / 60.0 + _wobble, 0.0, 1.0)
	# Wind is lost far faster than it comes back.
	effort = lerpf(effort, working, 1.0 - exp(-(0.3 if working > effort else 0.08) * dt))
	_phase += dt * (1.6 + 2.4 * effort) * (1.0 + 0.18 * sin(_clock * 0.53) + 0.11 * sin(_clock * 0.219))
	breath = sin(_phase) * (0.014 + 0.026 * effort)

	if _clock >= _next_fidget:
		_fidget(speed)
	var ease_: float = 1.0 - exp(-6.0 * dt)
	droop = droop.lerp(_droop_wanted, ease_)
	foot_shift = foot_shift.lerp(_shift_wanted, ease_)
	shrug = lerpf(shrug, _shrug_wanted, ease_)
	glance = lerpf(glance, _glance_wanted, ease_)


func _fidget(speed: float) -> void:
	_next_fidget = _clock + _random.randf_range(0.5, 3.5)
	_shrug_wanted = 0.0
	_glance_wanted = 0.0
	var side: int = _random.randi_range(0, 1)
	match _random.randi_range(0, 3):
		0:
			_droop_wanted[side] = _random.randf_range(-0.1, 0.1)
		1:
			_shift_wanted[side] = _random.randf_range(-0.008, 0.008)
		2:
			_shrug_wanted = _random.randf_range(0.04, 0.09)
		3:
			if absf(speed) < 15.0:
				_glance_wanted = _random.randf_range(-0.22, 0.22)
