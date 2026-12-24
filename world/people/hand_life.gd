class_name HandLife
extends RefCounted
## What hands do by themselves: they hang half open, close to a loose fist when somebody runs, lie flat in
## the water, and the wrist follows the arm a moment late. Each finger moves in its own time.

const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Little"]
const PARTS: Array[String] = ["Proximal", "Intermediate", "Distal"]
const FIST: Array[float] = [1.25, 1.55, 0.95] ## rad each part bends in a fist
const HANGS: float = 0.24 ## how far closed a hand is that does nothing; 1 is a fist
const RUNS: float = 0.66
const WRIST := Vector2(14.0, 0.6) ## rad/s and damping of the hand on its wrist
const LAG: float = 0.0075 ## rad the hand stays behind for every m/s^2 of the arm
const FAR: float = 0.32 ## rad, at most
const TURNS: float = 8.0 ## rad/s a wrist turns at most
const QUICK: float = 9.0 ## 1/s the first finger follows; the others are later

var curls: Array[PackedFloat32Array] = [[], []] ## of each hand, the four fingers and the thumb

var _skeleton: Skeleton3D
var _own: Array[Array] = [[], []] ## per hand, per finger: [[bone, turn at rest, axis of the bend], ...]
var _close: Array[PackedFloat32Array] = [[], []] ## rad each finger comes in towards the middle one
var _hand: PackedInt32Array = []
var _arm: PackedInt32Array = []
var _shown: Array[PackedFloat32Array] = [[], []]
var _was: PackedVector3Array = [Vector3.INF, Vector3.INF]
var _pace: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
var _lags: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO] ## where the fingertips are against the arm, rad
var _lag_speed: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO]
var _wrists: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _known_wrists: bool = false
var _plays: PackedFloat32Array = [-1.0, -1.0] ## s into a small movement
var _plays_in: float = 3.0
var _plays_to: float = 0.6
var _own_way: PackedFloat32Array = [0.0, 0.0]
var _random := RandomNumberGenerator.new()


func setup(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	for side: int in 2:
		var called: String = "Left" if side == 0 else "Right"
		var out: float = -1.0 if side == 0 else 1.0
		_hand.append(skeleton.find_bone(called + "Hand"))
		_arm.append(skeleton.find_bone(called + "LowerArm"))
		var ways: PackedFloat32Array = []
		for finger: String in FINGERS:
			var bones: Array = []
			for part: String in PARTS:
				bones.append(_known(called + finger + part, Vector3(0.0, 0.0, -out)))
			_own[side].append(bones)
			var way: Vector3 = _place(called + finger + "Intermediate") - _place(called + finger + "Proximal")
			ways.append(atan2(-way.z, way.x * out))
		_own[side].append([_known(called + "ThumbMetacarpal", Vector3(0.0, -out, 0.0)),
				_known(called + "ThumbProximal", Vector3(0.0, -out, 0.0)), _known(called + "ThumbDistal", Vector3(0.0, -out, 0.0))])
		for finger: int in 4:
			_close[side].append((ways[finger] - ways[1]) * out)
		curls[side] = [HANGS, HANGS, HANGS, HANGS, HANGS]
		_shown[side] = [-1.0, -1.0, -1.0, -1.0, -1.0]


func starts(who: int) -> void:
	_random.seed = who * 104729 + 7
	_plays_in = _random.randf_range(1.0, 8.0)
	for side: int in 2:
		_own_way[side] = _random.randf_range(-0.07, 0.12)


## The fingers were set by something else: they are set anew next time.
func forget() -> void:
	for side: int in 2:
		_shown[side].fill(-1.0)
		_was[side] = Vector3.INF
	_known_wrists = false


## runs: 0 walking to 1 running; water: 0 to 1. arms: the two forearms, hands: the two hands, in the
## skeleton's space. Returns how far each hand turns on its wrist, there.
func step(delta: float, runs: float, water: float, still: bool, arms: Array[Transform3D], hands: Array[Transform3D]) -> Array[Quaternion]:
	var turns: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
	_play(delta, still and water <= 0.0)
	for side: int in 2:
		var wanted: float = lerpf(lerpf(HANGS + _own_way[side], RUNS + _own_way[side], runs), 0.07, water)
		for finger: int in 5:
			var to: float = wanted
			if _plays[side] >= 0.0 and finger < 5:
				# One finger after the other, the little one first.
				var t: float = clampf((_plays[side] - 0.09 * (3 - mini(finger, 3))) / 0.9, 0.0, 1.0)
				to = lerpf(to, _plays_to, sin(t * PI))
			var ease: float = 1.0 - exp(-QUICK * (1.0 - 0.13 * (3 - mini(finger, 3))) * delta) if delta > 0.0 else 1.0
			curls[side][finger] = lerpf(curls[side][finger], to, ease)
		_set_fingers(side, water)
		if delta <= 0.0 or delta > 0.1 or _was[side] == Vector3.INF:
			_was[side] = hands[side].origin
			_pace[side] = Vector3.ZERO
			_lags[side] = Vector3.ZERO
			_lag_speed[side] = Vector3.ZERO
			continue
		var pace: Vector3 = (hands[side].origin - _was[side]) / delta
		_was[side] = hands[side].origin
		var push: Vector3 = ((pace - _pace[side]) / delta).limit_length(55.0)
		_pace[side] = _pace[side].lerp(pace, 1.0 - exp(-30.0 * delta))
		var along: Vector3 = (hands[side].origin - arms[side].origin).normalized()
		var behind: Vector3 = (-push * LAG * (1.0 - water)).slide(along).limit_length(FAR)
		var parts: int = ceili(delta / 0.009)
		var h: float = delta / parts
		for i: int in parts:
			_lag_speed[side] += (WRIST.x * WRIST.x * (behind - _lags[side]) - 2.0 * WRIST.y * WRIST.x * _lag_speed[side]) * h
			_lags[side] += _lag_speed[side] * h
		var far: float = _lags[side].length()
		if far > 0.003:
			var axis: Vector3 = along.cross(_lags[side])
			if axis.length_squared() > 1e-9:
				turns[side] = Quaternion(axis.normalized(), minf(far, FAR))
	return turns


## A wrist as the pose wants it, against the arm; what it can turn to by now.
func wrist(side: int, wanted: Quaternion, delta: float) -> Quaternion:
	var far: float = _wrists[side].angle_to(wanted)
	if _known_wrists and delta > 0.0 and delta < 0.1 and far > TURNS * delta:
		wanted = _wrists[side].slerp(wanted, TURNS * delta / far)
	_wrists[side] = wanted
	_known_wrists = _known_wrists or side == 1
	return wanted


## Standing about, a hand closes a little and opens again, now and then.
func _play(delta: float, still: bool) -> void:
	for side: int in 2:
		if _plays[side] >= 0.0:
			_plays[side] += delta
			if _plays[side] > 1.3:
				_plays[side] = -1.0
	_plays_in -= delta * float(still)
	if _plays_in <= 0.0:
		_plays_in = _random.randf_range(4.0, 15.0)
		_plays_to = _random.randf_range(0.4, 0.85) if _random.randf() < 0.75 else 0.03
		_plays[_random.randi() % 2] = 0.0


func _set_fingers(side: int, water: float) -> void:
	for finger: int in 5:
		var curl: float = curls[side][finger]
		if absf(curl - _shown[side][finger]) < 0.004:
			continue
		_shown[side][finger] = curl
		var bones: Array = _own[side][finger]
		if finger == 4:
			var over: float = smoothstep(0.3, 0.75, curl)
			var angles: Array[float] = [0.25 * over, 0.2 + 0.5 * curl, 0.08 + 0.6 * over]
			for part: int in 3:
				_skeleton.set_bone_pose_rotation(bones[part][0], (bones[part][1] as Quaternion) * Quaternion(bones[part][2], angles[part]))
			continue
		for part: int in 3:
			var bend: float = FIST[part] * curl + 0.05 * finger * (1.0 - water)
			var turn := Quaternion(bones[part][2], bend)
			if part == 0:
				# Fingers that hang, and more so a fist, lie side by side.
				turn = Quaternion(bones[part][3], _close[side][finger] * 0.75) * turn
			_skeleton.set_bone_pose_rotation(bones[part][0], (bones[part][1] as Quaternion) * turn)


## [index, own turn at rest, `axis` of the T-pose in the bone's own space, that of up]
func _known(bone: String, axis: Vector3) -> Array:
	var index: int = _skeleton.find_bone(bone)
	var rest: Basis = _skeleton.get_bone_global_rest(index).basis.orthonormalized()
	var above: Basis = _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(index)).basis.orthonormalized()
	return [index, (above.inverse() * rest).get_rotation_quaternion(), (rest.inverse() * axis).normalized(), (rest.inverse() * Vector3.UP).normalized()]


func _place(bone: String) -> Vector3:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(bone)).origin
