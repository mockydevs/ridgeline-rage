class_name BodyLife
extends RefCounted
## What a living body does on top of its steps: it gives under its own weight at every footfall, the trunk
## and the hanging arms swing on when it stops, it gets out of breath, looks round, and holds itself in a
## way of its own. PersonMotion lets it change a pose before the feet are put in their places.

const LIMB: Array[Array] = [[&"LeftShoulder", &"LeftUpperArm", &"LeftLowerArm"], [&"RightShoulder", &"RightUpperArm", &"RightLowerArm"]]
const TRUNK: Vector2 = Vector2(8.5, 0.42) ## rad/s, damping: it rocks past upright once
const GIVE: Vector2 = Vector2(21.0, 0.36) ## of the legs at a footfall
const ARMS: Vector2 = Vector2(5.6, 0.20) ## the arms hang as pendulums
const NECK: Vector2 = Vector2(7.0, 0.95)
const TIRES: float = 22.0 ## s of running until it breathes hard
const RESTS: float = 30.0 ## s until it breathes quietly again
const NARROW: float = 0.055 ## m each foot stands further in than the recorded one, who stood with the legs apart
const BREATHS: Vector2 = Vector2(13.0, 36.0) ## a minute, rested and spent

var effort: float = 0.0 ## 0 rested to 1 out of breath
var lean := Vector2.ZERO ## of the whole body: forwards, to the left; rad
var give: float = 0.0 ## m the hips are down after a footfall
var arms := Vector2.ZERO ## how far the arms swing: forwards, to the left; rad
var shift: float = 0.0 ## -1 the weight on the left leg to 1 on the right, of somebody who stands
var stance: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO] ## where the feet of somebody standing are, off the recording; m
var toes_out: PackedFloat32Array = [0.12, 0.12] ## rad
var glance := Vector2.ZERO ## the head: to the left, down; rad
var led: float = 0.0 ## 0 to 1: how much a recording has head and arms, which then do little by themselves

var _lean_speed := Vector2.ZERO
var _give_speed: float = 0.0
var _arms_speed := Vector2.ZERO
var _glance_speed := Vector2.ZERO
var _looks_at := Vector2.ZERO
var _looks_for: float = 1.5
var _follows: bool = false ## the eyes are on something
var _turns_to: float = 0.0
var _round: float = 0.0 ## rad the shoulders are turned to it
var _breath: float = 0.0
var _rests_on: float = 0.0
var _rests_for: float = 1.0
var _wide: float = 0.0
var _random := RandomNumberGenerator.new() # the player, whom nobody numbers, gets a new one each time
var _stoop: float = 0.0
var _tilt: float = 0.0
var _elbows: float = 0.0
var _swings: PackedFloat32Array = [0.0, 0.0] ## rad each arm swings more than the recorded one, or less
var _sways: float = 0.0 ## rad the trunk goes over the leg that carries, walking
var _rolls: float = 0.0 ## rad the shoulders turn against the hips, more than recorded


## who: any number; the same number holds itself the same way.
func setup(who: int) -> void:
	_random.seed = who * 7919 + 13
	_breath = _random.randf() * TAU
	_stoop = _random.randf_range(-0.02, 0.07)
	_tilt = _random.randf_range(-0.035, 0.035)
	_elbows = _random.randf_range(-0.06, 0.16)
	_looks_for = _random.randf_range(0.3, 3.0)
	_wide = _random.randf_range(-0.01, 0.045)
	_stand_anew()
	shift = _rests_on
	_rests_for = _random.randf_range(1.0, 7.0)
	# The walk: with a random of its own, or everything after it would be different too.
	var walk := RandomNumberGenerator.new()
	walk.seed = who * 104729 + 71
	var swing: float = walk.randf_range(-0.15, 0.14)
	_swings = [swing + walk.randf_range(-0.05, 0.05), swing + walk.randf_range(-0.05, 0.05)]
	_sways = walk.randf_range(-0.005, 0.05)
	_rolls = walk.randf_range(-0.03, 0.07)


## A foot has come down. hard: m/s the body then sinks at.
func lands(hard: float) -> void:
	_give_speed += hard


## The body is thrown over: forwards, to the left; rad/s.
func shoved(way: Vector2) -> void:
	_lean_speed += way


## The head goes down once and comes up again; rad/s.
func nods(much: float) -> void:
	_glance_speed.y += much


## The head follows something: to the left, down; rad from straight ahead.
func watches(something: bool, way: Vector2) -> void:
	_follows = something
	if something:
		# Behind one's back it is looked at over the nearer shoulder, and that shoulder stays the same.
		var side: float = way.x
		if absf(side) > 2.2 and _looks_at.x * side < 0.0 and absf(_looks_at.x) > 0.5:
			side = -side
		_looks_at = Vector2(clampf(side, -1.15, 1.15), way.y)
		_looks_for = 0.6
		_turns_to = clampf(side - _looks_at.x * 0.75, -0.55, 0.55)
	else:
		_turns_to = 0.0


## speed m/s, push m/s^2 forwards, wanted: the lean that the movement asks for.
func step(delta: float, speed: float, push: float, turning: float, wanted: Vector2, afloat: bool) -> void:
	var works: float = 0.7 if afloat and speed > 0.5 else clampf((speed - 2.0) / 2.6, 0.0, 1.0)
	effort = move_toward(effort, works, delta / (TIRES if works > effort else RESTS))
	_breath = fmod(_breath + delta * TAU * lerpf(BREATHS.x, BREATHS.y, effort) / 60.0, TAU)
	if delta <= 0.0 or delta > 0.1:
		lean = wanted
		give = 0.0
		arms = Vector2.ZERO
		_lean_speed = Vector2.ZERO
		_give_speed = 0.0
		_arms_speed = Vector2.ZERO
		return
	_rests_for -= delta * float(speed < 0.05)
	if _rests_for <= 0.0:
		_stand_anew()
	shift = lerpf(shift, _rests_on if speed < 0.3 else 0.0, 1.0 - exp(-(2.2 if speed < 0.3 else 7.0) * delta))
	_looks_for -= delta
	_round = lerpf(_round, _turns_to, 1.0 - exp(-5.0 * delta))
	if _looks_for <= 0.0 and not _follows:
		_look_somewhere(speed)
	# What hangs stays behind when the body gathers speed, and swings on when it stops.
	var behind := Vector2(clampf(-push * 0.055, -0.45, 0.45), clampf(-speed * turning * 0.03, -0.25, 0.25))
	var parts: int = ceili(delta / 0.009)
	var h: float = delta / parts
	for i: int in parts:
		_lean_speed += (TRUNK.x * TRUNK.x * (wanted - lean) - 2.0 * TRUNK.y * TRUNK.x * _lean_speed) * h
		lean += _lean_speed * h
		_give_speed += (-GIVE.x * GIVE.x * give - 2.0 * GIVE.y * GIVE.x * _give_speed) * h
		give += _give_speed * h
		_arms_speed += (ARMS.x * ARMS.x * (behind - arms) - 2.0 * ARMS.y * ARMS.x * _arms_speed) * h
		arms += _arms_speed * h
		_glance_speed += (NECK.x * NECK.x * (_looks_at - glance) - 2.0 * NECK.y * NECK.x * _glance_speed) * h
		glance += _glance_speed * h


## The weight goes to the other leg, or the feet are set a little differently.
func _stand_anew() -> void:
	var side: float = -signf(_rests_on) if _rests_on != 0.0 and _random.randf() < 0.75 else signf(_random.randf() - 0.5)
	_rests_on = side * _random.randf_range(0.35, 1.0)
	_rests_for = _random.randf_range(4.0, 14.0) * lerpf(1.0, 0.5, effort)
	# The leg that carries nothing stands a little ahead and further out.
	for leg: int in 2:
		var free: bool = (leg == 0) == (side > 0.0)
		var out: float = -1.0 if leg == 0 else 1.0
		stance[leg] = Vector3(out * (_wide - NARROW + (0.03 if free else 0.0)), 0.0, -_random.randf_range(0.03, 0.12) if free else 0.02)
		toes_out[leg] = _random.randf_range(0.18, 0.38) if free else _random.randf_range(0.06, 0.18)


## Now and then the head turns to something; somebody who runs looks where they go.
func _look_somewhere(speed: float) -> void:
	var calm: float = 1.0 - smoothstep(1.2, 3.0, speed) * 0.85
	if _random.randf() < 0.4:
		_looks_at = Vector2(0.0, 0.0)
	else:
		_looks_at = Vector2(_random.randf_range(-0.6, 0.6), _random.randf_range(-0.10, 0.16)) * calm
	_looks_for = _random.randf_range(1.2, 5.5) * (0.6 if speed > 1.0 else 1.0)


## How much of their own way of walking somebody has left: whoever is out of breath thinks of nothing but air.
func own_walk() -> float:
	return (1.0 - led) * (1.0 - 0.6 * effort)


## 0 breathed out to 1 in.
func breath() -> float:
	# Breathing in is quicker than letting it go.
	var t: float = _breath / TAU
	return smoothstep(0.0, 0.4, t) * (1.0 - smoothstep(0.42, 0.95, t))


## Changes a pose. turn: Callable(bone name, Quaternion in the skeleton's space). striding: 0 standing to 1
## in full stride, where the recording already swings the arms. beat: rad into a stride, 0 with the left leg furthest ahead.
func shape(turn: Callable, striding: float, runs: float, beat: float = 0.0) -> void:
	var walks: float = striding * (1.0 - runs) * own_walk()
	var air: float = breath() * lerpf(0.022, 0.075, effort)
	var own: float = 1.0 - led
	var looks: Vector2 = glance * own
	# Spent, the trunk hangs forward and the shoulders go up and down with every breath.
	var bow: float = _stoop * (1.0 - runs * 0.6) + effort * 0.10 * (1.0 - striding)
	turn.call(&"Spine", Quaternion(Vector3.RIGHT, -bow * 0.5 - give * 1.3))
	turn.call(&"Chest", Quaternion(Vector3.RIGHT, -bow * 0.5 - give * 1.6 + air * 0.5))
	turn.call(&"UpperChest", Quaternion(Vector3.RIGHT, air * 0.6))
	turn.call(&"Neck", Quaternion(Vector3.UP, looks.x * 0.4) * Quaternion(Vector3.RIGHT, bow * 0.6 + give * 1.2 - air * 0.5 - looks.y * 0.4))
	turn.call(&"Head", Quaternion(Vector3.UP, looks.x * 0.6) * Quaternion(Vector3.RIGHT, bow * 0.4 + give * 1.0 - air * 0.6 - looks.y * 0.6)
			* Quaternion(Vector3.BACK, _tilt))
	if absf(_round) > 0.004:
		turn.call(&"Spine", Quaternion(Vector3.UP, _round * 0.35))
		turn.call(&"Chest", Quaternion(Vector3.UP, _round * 0.35))
		turn.call(&"UpperChest", Quaternion(Vector3.UP, _round * 0.3))
	# The hip rises over the leg that carries; the trunk bends back over it and the shoulders level.
	var rests: float = shift * (1.0 - striding)
	turn.call(&"Spine", Quaternion(Vector3.BACK, -rests * 0.05))
	turn.call(&"UpperChest", Quaternion(Vector3.BACK, -rests * 0.035) * Quaternion(Vector3.UP, rests * 0.04))
	turn.call(&"Neck", Quaternion(Vector3.BACK, rests * 0.03))
	if walks > 0.01:
		var over: float = sin(beat) * _sways * walks
		var against: float = -cos(beat) * _rolls * walks
		turn.call(&"Spine", Quaternion(Vector3.BACK, over) * Quaternion(Vector3.UP, against * 0.5))
		turn.call(&"UpperChest", Quaternion(Vector3.BACK, -over * 0.6) * Quaternion(Vector3.UP, against * 0.5))
		turn.call(&"Neck", Quaternion(Vector3.UP, -against))
		for side: int in 2:
			turn.call(LIMB[side][1], Quaternion(Vector3.RIGHT, cos(beat) * (side * 2.0 - 1.0) * _swings[side] * walks))
	var loose: float = lerpf(1.0, 0.35, striding)
	for side: int in 2:
		var out: float = -1.0 if side == 0 else 1.0
		turn.call(LIMB[side][0], Quaternion(Vector3.BACK, out * (air * 0.9 - give * 2.2)))
		# Not both alike: one arm always hangs a little freer.
		var free: float = loose * (1.0 if side == 0 else 0.86)
		turn.call(LIMB[side][1], Quaternion(Vector3.RIGHT, arms.x * free) * Quaternion(Vector3.BACK, -arms.y * free))
		turn.call(LIMB[side][2], Quaternion(Vector3.RIGHT, maxf(arms.x * free * 0.7, -0.05) + _elbows * (1.0 - runs) * own))
