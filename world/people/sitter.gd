class_name Sitter
extends Climber
## Somebody who sits on something that moves: feet on the floor, trunk balancing, head level, hands where
## people put them. Person calls sit(); it never poses by itself.

enum Hands { THIGHS, BETWEEN, BENCH, ONE_DOWN }

const LEGS: Array[Array] = [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot"], ["RightUpperLeg", "RightLowerLeg", "RightFoot"]]
const ARMS: Array[Array] = [["LeftUpperArm", "LeftLowerArm", "LeftHand"], ["RightUpperArm", "RightLowerArm", "RightHand"]]
const OVER: float = 0.10 ## m the hips are over the seat
const THIGH: float = 0.112 ## m from the bone to where a wrist lies on it
const LEVELS: float = 0.75 ## how much of a tilt of the seat the trunk makes good
const THROWN: float = 0.045 ## rad the trunk gives for every m/s^2 of the seat
const FAR: float = 0.42 ## rad it leans at most
const ROUGH: float = 0.16 ## rad of swaying after which the hands look for the bench
const HELM: float = 0.62 ## rad the one at the tiller sits turned towards it
const ASIDE: float = 0.17 ## m further from it than somebody who only sits there
const MOVES: float = 1.1 ## s a hand takes to another place

var hands: Hands = Hands.THIGHS
var sway := Spring.new(5.2, 0.42) ## the trunk against upright in the person's space: x right, z back; rad
var nod := Spring.new(9.0, 0.5)
var bob := Spring.new(13.0, 0.35) ## m the body goes up on what it sits on

var _was := Vector3.INF
var _pace := Vector3.ZERO
var _push := Vector3.ZERO
var _restless: float = 0.0 ## s until they sit differently
var _tossed: float = 0.0 ## rad, how much they have been swaying
var _from: Array[Array] = [[], []] ## per hand: wrist, way of the fingers, way of the palm, curl
var _now: Array[Array] = [[], []]
var _moving: PackedFloat32Array = [1.0, 1.0]
var _random := RandomNumberGenerator.new()
var _body := Basis.IDENTITY ## how they sit turned
var _apart: float = 0.13
var _ahead: PackedFloat32Array = [0.0, 0.0]


func setup(who: Person) -> void:
	super(who)
	_random.seed = who.motion.life._random.seed + 5
	_apart = _random.randf_range(0.10, 0.17)
	_ahead = [_random.randf_range(-0.07, 0.05), _random.randf_range(-0.07, 0.05)]
	hands = _random.randi() % 4 as Hands
	_restless = _random.randf_range(8.0, 40.0)


## Sat down somewhere else.
func placed() -> void:
	_was = Vector3.INF
	_moving = [1.0, 1.0]
	_curled = [-1.0, -1.0]


func sit(delta: float) -> void:
	_whole.clear()
	var level: Vector3 = _feel(delta)
	var life: BodyLife = person.motion.life
	life.step(delta, 0.0, 0.0, 0.0, Vector2.ZERO, false)
	_settle(delta)
	var bows: float = [0.10, 0.42, 0.04, 0.12][hands]
	var trunk: Vector3 = sway.value + Vector3(0.0, 0.0, -bows * _calm())
	var steers: bool = person.reaching_back and _boat() != null
	_body = Basis(Vector3.UP, HELM) if steers else Basis.IDENTITY
	var aside: float = ASIDE if steers else 0.0
	var hips := Vector3(hips_at_rest().x + aside, person.seat + OVER + clampf(bob.value.y, -0.02, 0.05), hips_at_rest().z)
	place_hips(hips, _tilt(sway.value * 0.3) * _body * Basis(Vector3.RIGHT, 0.06))
	var air: float = life.breath() * lerpf(0.022, 0.06, life.effort)
	turn("Spine", _tilt(trunk * 0.55) * _body)
	turn("Chest", _tilt(trunk * 0.85) * _body * Basis(Vector3.RIGHT, air * 0.5))
	turn("UpperChest", _tilt(trunk) * _body * Basis(Vector3.RIGHT, air))
	# The eyes stay on the horizon, a little late.
	var up: Vector3 = nod.value
	turn("Neck", _tilt(trunk.lerp(up, 0.55)) * Basis(Vector3.UP, _body.get_euler().y * 0.6 + life.glance.x * 0.45))
	turn("Head", _tilt(up) * Basis(Vector3.UP, _body.get_euler().y * 0.25 + life.glance.x) * Basis(Vector3.RIGHT, -life.glance.y - bows * 0.15))
	for side: int in 2:
		var out: float = side * 2.0 - 1.0
		var foot: Vector3 = Vector3(aside, person.ankle, 0.0) + _body * Vector3(out * _apart, 0.0, -0.40 + _ahead[side])
		reach(LEGS[side], foot, _body * Vector3(out * 0.10, 0.55, -1.0))
		if steers:
			limb_turned(LEGS[side], _body)
		turn(LEGS[side][2], _body * Basis(Vector3.UP, -out * 0.14))
		turn_with("LeftToes" if side == 0 else "RightToes")
	for side: int in 2:
		turn_with(["LeftShoulder", "RightShoulder"][side])
		_place_hand(side, delta, level)


## What the seat does to the body. Returns the way up in the person's space.
func _feel(delta: float) -> Vector3:
	var world: Transform3D = person.get_global_transform_interpolated() if person.is_inside_tree() else person.transform
	var back: Basis = world.basis.orthonormalized().transposed()
	var up: Vector3 = back * Vector3.UP
	var level := Vector3(up.x, 0.0, up.z) * LEVELS
	if delta <= 0.0 or delta > 0.4 or _was == Vector3.INF or world.origin.distance_to(_was) > 3.0:
		_was = world.origin
		_pace = Vector3.ZERO
		_push = Vector3.ZERO
		sway.value = level
		sway.speed = Vector3.ZERO
		nod.value = level * 1.2
		nod.speed = Vector3.ZERO
		bob.value = Vector3.ZERO
		bob.speed = Vector3.ZERO
		return up
	var pace: Vector3 = (world.origin - _was) / delta
	_was = world.origin
	if _pace == Vector3.ZERO:
		_pace = pace
	var smooth: Vector3 = _pace.lerp(pace, 1.0 - exp(-10.0 * delta))
	_push = _push.lerp((smooth - _pace) / delta, 1.0 - exp(-14.0 * delta)).limit_length(9.0)
	_pace = smooth
	var push: Vector3 = back * _push
	sway.step((level - Vector3(push.x, 0.0, push.z) * THROWN).limit_length(FAR), delta)
	nod.step(level * 1.2 - Vector3(push.x, 0.0, push.z) * THROWN * 0.3, delta)
	bob.step(Vector3(0.0, -clampf(push.y, -6.0, 6.0) * 0.004, 0.0), delta)
	_tossed = maxf(_tossed * exp(-0.25 * delta), (sway.value - level).length())
	return up


## 1 in a calm, 0 when it is so rough that nobody lounges.
func _calm() -> float:
	return 1.0 - smoothstep(ROUGH * 0.6, ROUGH * 1.3, _tossed)


func _settle(delta: float) -> void:
	_restless -= delta
	var wanted: Hands = hands
	if _tossed > ROUGH and hands != Hands.BENCH:
		wanted = Hands.BENCH
		_restless = _random.randf_range(8.0, 16.0)
	elif _restless <= 0.0:
		wanted = _random.randi() % 4 as Hands
		_restless = _random.randf_range(12.0, 45.0)
	if wanted != hands:
		hands = wanted
		for side: int in 2:
			_from[side] = _now[side].duplicate()
			_moving[side] = 0.0 if not _now[side].is_empty() else 1.0


## Where a hand belongs: wrist, way of the fingers, way of the palm, curl.
func _belongs(side: int) -> Array:
	var out: float = side * 2.0 - 1.0
	var hip: Vector3 = at(LEGS[side][0])
	var knee: Vector3 = at(LEGS[side][1])
	var along: Vector3 = (knee - hip).normalized()
	var top: Vector3 = (Vector3.UP - along * along.y).normalized()
	if person.reaching_back and side == 0:
		var grip: Vector3 = _tiller()
		var towards: Vector3 = (grip - at(ARMS[0][0])).normalized()
		return [grip - towards * 0.02 + Vector3.UP * 0.04 + _body * Vector3(-0.02, 0.0, 0.05), _body * Vector3(0.25, -0.15, -1.0), Vector3(0.0, -1.0, 0.0), 0.62]
	var down: bool = hands == Hands.BENCH or hands == Hands.ONE_DOWN and (side == 0) == (_apart > 0.135)
	if down:
		return [Vector3(hip.x + out * 0.135, person.seat + 0.065, hip.z - 0.05), Vector3(0.0, -0.28, -1.0), Vector3(0.0, -1.0, 0.28), 0.34]
	if hands == Hands.BETWEEN:
		return [Vector3(knee.x - out * 0.055, knee.y + 0.075, knee.z + 0.03), Vector3(-out * 0.35, -0.8, -0.55), Vector3(-out, -0.1, 0.35), 0.34]
	return [hip.lerp(knee, 0.62) + top * THIGH + _body * Vector3(out * 0.01, 0.0, 0.0), along + _body * Vector3(-out * 0.22, 0.0, 0.0), -top, 0.10]


func _boat() -> BoatModel:
	var boat := person.get_parent() as BoatModel
	return boat if boat != null and boat.engine != null else null


## The grip of the outboard engine, wherever it is turned to; without one, the edge behind.
func _tiller() -> Vector3:
	var boat: BoatModel = _boat()
	if boat != null:
		return person.transform.affine_inverse() * (boat.engine.transform * BoatModel.GRIP)
	return Vector3(-0.32, person.seat + 0.20, 0.42)


func _place_hand(side: int, delta: float, _up: Vector3) -> void:
	var out: float = side * 2.0 - 1.0
	var to: Array = _belongs(side)
	if _moving[side] < 1.0:
		# The second hand goes a little later than the first.
		_moving[side] = minf(_moving[side] + delta / (MOVES * (1.0 + 0.25 * side)), 1.0)
		var t: float = smoothstep(0.0, 1.0, _moving[side])
		var from: Array = _from[side]
		to = [(from[0] as Vector3).lerp(to[0], t) + Vector3(out * 0.03, 0.07, 0.0) * sin(t * PI),
				(from[1] as Vector3).normalized().slerp((to[1] as Vector3).normalized(), t),
				(from[2] as Vector3).normalized().slerp((to[2] as Vector3).normalized(), t), lerpf(from[3], to[3], t)]
	_now[side] = to
	reach(ARMS[side], to[0], _body * Vector3(out * 0.65, -0.55, 0.6))
	if _body != Basis.IDENTITY:
		limb_turned(ARMS[side], _body)
	hand(side, to[1], to[2])
	curl(side, to[3])


## Leans by a vector: its way is where the top goes, its length the angle.
static func _tilt(by: Vector3) -> Basis:
	var far: float = by.length()
	return Basis(Vector3.UP.cross(by / far), far) if far > 0.0005 else Basis.IDENTITY
