class_name FightMoves
extends RefCounted
## How somebody boxes and how a blow goes through them. The movements are recorded from boxers: they
## stand, step and duck, and the blow begins in the back foot. Melee says when, this which and how.
## PersonMotion lays it under everything else and keeps the soles where they are put.

const STAND: StringName = &"fight_stand"
## For each hand: recording, how often it is chosen, whether it goes to the body.
const BLOWS: Array[Array] = [
	[[&"fight_jab", 3.0, false], [&"fight_jab_b", 2.5, false], [&"fight_hook_left", 1.6, false], [&"fight_body_left", 1.1, true]],
	[[&"fight_cross", 2.6, false], [&"fight_cross_b", 2.2, false], [&"fight_hook", 1.8, false], [&"fight_body", 1.1, true]],
]
## The same with a panga: which recording, how often, whether it goes from the side.
const CUTS: Array[Array] = [[&"fight_chop", 3.0, false], [&"fight_hook", 2.2, true]]
const SLIPS: Array[StringName] = [&"fight_duck", &"fight_lean"]
const HIT: float = 0.5 ## s into a recorded blow at which the fist is out
const LEAD: float = 0.36 ## s before that, at which it begins
const FAST: float = 0.12 ## s before that, at which the fist sets off
const STAYS: float = 0.24 ## s after it, until the stance comes back
const STOPS: float = 0.055 ## s the fist stands still where it meets something
const ARMS: float = 0.62 ## m that a blow goes by itself; what is further the hips bring
const GOES: float = 0.36 ## m they do so at most
const SHORT: float = 0.24 ## m they stay behind when the other one is already near
const DRIVE: float = 0.07 ## m that the legs push up into a hook, which is recorded from a deep duck
const BLADE: float = 0.80 ## the same as ARMS for one with a panga
const RISES: float = 0.24 ## s until they stand like that, and back
const JOLT: float = 34.0 ## 1/s, how fast the head comes back from a blow
const SWAYS: float = 13.0 ## 1/s, the same for the trunk, which follows
const TRUNK: Array[StringName] = [&"Spine", &"Chest", &"UpperChest", &"Neck", &"Head"]
const ARM: Array[String] = ["Shoulder", "UpperArm", "LowerArm", "Hand"]

var melee: Melee
var up: bool = false ## stands ready to box
var weight: float = 0.0 ## 0 not at all to 1
var far: float = 0.0 ## m to what the blow goes to
var low: bool = false ## the blow under way goes to the body

var _stands: float = 0.0
var _rate: float = 1.0
var _runs: Array[Move] = [] ## what is laid over the stance, the newest last
var _blow: Move
var _part: Melee.Part = Melee.Part.READY
var _stop: float = 0.0
var _before: StringName = &""
var _head := Vector3.ZERO # rad the head is knocked: back, round, over
var _heads := Vector3.ZERO
var _trunk := Vector3.ZERO
var _trunks := Vector3.ZERO
var _fold: float = 0.0 # 0 to 1: bent over a blow in the body
var _folds: float = 0.0
var _random := RandomNumberGenerator.new()

static var _warm: bool = false


class Move extends RefCounted:
	var name: StringName
	var at: float
	var weight: float = 0.0
	var lost: bool = false ## broken off
	var arrived: bool = false
	var met: bool = false ## came to something: it goes back, and does not swing through


func starts(who: int) -> void:
	_random.seed = who * 7907 + 11
	_rate = _random.randf_range(0.88, 1.06)
	_stands = _random.randf() * 3.0


## Unpacks the recordings, which takes some milliseconds: to be done while a place is loaded.
static func warm() -> void:
	if _warm:
		return
	_warm = true
	for name: StringName in [STAND] + SLIPS:
		RiderMotionPlayer.load_motion(name).quats()
	for hand: Array in BLOWS + [CUTS]:
		for blow: Array in hand:
			RiderMotionPlayer.load_motion(blow[0]).quats()


## Whether it changes the pose at all.
func goes_on() -> bool:
	return weight > 0.0


## How much the fist is where it hits, 0 to 1.
func reaches() -> float:
	if _blow == null or _blow.lost:
		return 0.0
	return smoothstep(HIT - FAST, HIT, _blow.at) * (1.0 - smoothstep(HIT + 0.02, HIT + 0.20, _blow.at)) * _blow.weight


## m the hips go in with the blow.
func goes_in() -> float:
	if _blow == null or _blow.lost:
		return 0.0
	return clampf(far - (BLADE if _is_armed() else ARMS), -SHORT, GOES) * smoothstep(HIT - 0.20, HIT - 0.02, _blow.at) * (1.0 - smoothstep(HIT + 0.05, HIT + 0.40, _blow.at)) * _blow.weight


## m the legs push the body up with the blow.
func drives() -> float:
	if _blow == null or _blow.lost or low or _blow.name != &"fight_hook" or _is_armed():
		return 0.0
	return DRIVE * smoothstep(HIT - 0.16, HIT, _blow.at) * (1.0 - smoothstep(HIT + 0.05, HIT + 0.30, _blow.at)) * _blow.weight


func _is_armed() -> bool:
	return melee != null and melee.weapon == &"panga"


## How much the pose is the blow's own, 0 to 1.
func blow_weight() -> float:
	return _blow.weight if _blow != null and not _blow.lost else 0.0


## s into the recorded blow; it lands at HIT.
func blow_at() -> float:
	return _blow.at if _blow != null else 0.0


## 1 for a cut from the side.
func is_flat() -> float:
	return float(_blow != null and _is_armed() and _blow.name == &"fight_hook")


## The fist has met somebody.
func meets() -> void:
	_stop = STOPS
	if _blow != null:
		_blow.met = true


## Out of the way of a blow, which then goes past. False if they are in the middle of something.
func slip() -> bool:
	if weight < 0.5 or _blow != null and not _blow.lost and _blow.at < HIT + 0.1:
		return false
	_begin(SLIPS[_random.randi() % 2], 0.12)
	_blow = null
	return true


func is_slipping() -> bool:
	return not _runs.is_empty() and _runs.back().name in SLIPS and _runs.back().at < 0.75


## Hit. here: which way it pushes, in the person's space. side: -1 to 1, the cheek it came to.
func struck(here: Vector3, side: float, hard: float, body: bool) -> void:
	var some: float = _random.randf_range(0.8, 1.25)
	if body and here.z < 0.3:
		# In the back or the side: the trunk goes, and the head stays behind.
		_trunks += Vector3(here.z * 4.0, side * 4.0, -here.x * 6.0) * hard
		return
	if body:
		_folds = clampf(_folds + 0.65 * hard * some, 0.0, 0.9)
		_trunks += Vector3(-here.z * 1.5, side * 3.0, -here.x * 3.0) * hard
		return
	_heads += Vector3(here.z * _random.randf_range(5.0, 11.0), side * _random.randf_range(8.0, 14.0), -here.x * 7.0 + _random.randf_range(-3.0, 3.0)) * hard * some


func calms() -> void:
	_head = Vector3.ZERO
	_heads = Vector3.ZERO
	_trunk = Vector3.ZERO
	_trunks = Vector3.ZERO
	_folds = 0.0
	_fold = 0.0


func step(delta: float) -> void:
	_reel(delta)
	var strikes: bool = melee != null and melee.part != Melee.Part.READY
	weight = move_toward(weight, float(up or strikes), delta / (RISES * (0.5 if strikes else 1.0)))
	if weight <= 0.0:
		_runs.clear()
		_blow = null
		_part = Melee.Part.READY
		return
	_stands += delta * _rate
	if melee != null:
		_follow(delta)
	for n: int in range(_runs.size() - 1, -1, -1):
		var move: Move = _runs[n]
		if move != _blow or move.arrived or move.lost:
			var slow: float = 0.08 if move == _blow and _stop > 0.0 else 1.0
			move.at += delta * slow
		var ends: float = RiderMotionPlayer.load_motion(move.name).duration()
		var stays: bool = move.at < (ends - 0.32 if move.name in SLIPS else HIT + (0.03 if move.met else STAYS)) and not move.lost
		move.weight = move_toward(move.weight, float(stays), delta / ((0.10 if move.name not in SLIPS and not _is_armed() else 0.16) if stays else (0.15 if move.lost else (0.22 if move.met else 0.34))))
		if move.weight <= 0.0 and not stays:
			if move == _blow:
				_blow = null
			_runs.remove_at(n)
	_stop -= delta


## Which part of the recording belongs to where the blow is now.
func _follow(_delta: float) -> void:
	var part: Melee.Part = melee.part
	if part == Melee.Part.WIND and _part != Melee.Part.WIND:
		_blow = _begin(_choose(melee.hand), HIT - LEAD)
	_part = part
	if _blow == null or _blow.arrived:
		return
	match part:
		Melee.Part.WIND:
			_blow.at = maxf(_blow.at, lerpf(HIT - LEAD, HIT - FAST, melee.share()))
		Melee.Part.STRIKE:
			_blow.at = maxf(_blow.at, lerpf(HIT - FAST, HIT, minf(melee.share() / float(Melee.WEAPONS[melee.weapon][&"land"]), 1.0)))
			_blow.arrived = _blow.at >= HIT - 0.001
		Melee.Part.RECOVER:
			_blow.at = maxf(_blow.at, HIT)
			_blow.arrived = true
		Melee.Part.READY:
			_blow.lost = true


func _begin(name: StringName, at: float) -> Move:
	var move := Move.new()
	move.name = name
	move.at = at
	_runs.append(move)
	if _runs.size() > 3:
		_runs.pop_front()
	return move


func _choose(hand: int) -> StringName:
	var blows: Array = CUTS if _is_armed() else BLOWS[hand]
	if _is_armed():
		low = false
		_before = blows[0][0] if _random.randf() * (float(blows[0][1]) + float(blows[1][1])) < float(blows[0][1]) else blows[1][0]
		return _before
	var sum: float = 0.0
	for blow: Array in blows:
		sum += 0.0 if blow[0] == _before else float(blow[1])
	var pick: float = _random.randf() * sum
	for blow: Array in blows:
		if blow[0] == _before:
			continue
		pick -= float(blow[1])
		if pick <= 0.0:
			_before = blow[0]
			low = blow[2]
			break
	return _before


## The whole pose. mix: PersonMotion's, of two poses.
func pose(player: RiderMotionPlayer, skeleton: Skeleton3D, mix: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = player.sample(RiderMotionPlayer.load_motion(STAND), _stands, skeleton)
	for move: Move in _runs:
		if move.weight > 0.0:
			var left: Array[Transform3D] = out
			out = mix.call(out, player.sample(RiderMotionPlayer.load_motion(move.name), move.at, skeleton), smoothstep(0.0, 1.0, move.weight))
			if move.name == &"fight_chop":
				# Recorded with both hands on an axe: the left one stays up before the chest.
				for part: String in ARM:
					var bone: int = skeleton.find_bone("Left" + part)
					out[bone] = Transform3D(left[bone].basis, out[bone].origin)
	return out


## Bit 0 the left foot is on the ground, bit 1 the right one.
func planted() -> int:
	var motion: RiderMotion = RiderMotionPlayer.load_motion(STAND)
	var frame: int = int(fposmod(_stands, motion.duration()) * RiderMotion.FPS)
	if not _runs.is_empty() and _runs.back().weight > 0.5:
		motion = RiderMotionPlayer.load_motion(_runs.back().name)
		frame = int(_runs.back().at * RiderMotion.FPS)
	frame = clampi(frame, 0, motion.frame_count - 1)
	return int(motion.weights[frame * 2] > 200) | int(motion.weights[frame * 2 + 1] > 200) << 1


## Walking with the fists up: only the arms, and a little of the trunk.
func lay_over(pose_: Array[Transform3D], theirs: Array[Transform3D], index: Callable, much: float) -> void:
	for bone: StringName in TRUNK:
		_turn(pose_, theirs, index.call(String(bone)), much * 0.35)
	for side: String in (["Right"] if _is_armed() else ["Left", "Right"]): # with a panga the left arm swings
		for part: String in ARM:
			_turn(pose_, theirs, index.call(side + part), much)


static func _turn(pose_: Array[Transform3D], theirs: Array[Transform3D], bone: int, much: float) -> void:
	pose_[bone].basis = Basis(pose_[bone].basis.get_rotation_quaternion().slerp(theirs[bone].basis.get_rotation_quaternion(), much))


## The head goes first and is quick to come back; the trunk is heavy and goes after it.
func _reel(delta: float) -> void:
	if _head == Vector3.ZERO and _heads == Vector3.ZERO and _fold <= 0.0 and _folds <= 0.0 and _trunks == Vector3.ZERO and _trunk == Vector3.ZERO:
		return
	var parts: int = ceili(delta * 120.0)
	var small: float = delta / maxi(parts, 1)
	for n: int in parts:
		_heads += (-_head * JOLT * JOLT * 0.32 - _heads * JOLT * 0.62) * small
		_head += _heads * small
		_trunks += ((_head * 0.75 - _trunk) * SWAYS * SWAYS - _trunks * SWAYS * 0.9) * small
		_trunk += _trunks * small
	_folds = maxf(_folds - delta * 0.9, 0.0)
	_fold = lerpf(_fold, minf(_folds * 1.5, 1.0), 1.0 - exp(-(22.0 if _folds * 1.5 > _fold else 6.0) * delta))
	if _head.length_squared() + _trunk.length_squared() + _heads.length_squared() * 0.01 < 1e-6 and _folds <= 0.0 and _fold < 0.004:
		calms()


## m the hips give way.
func sinks() -> float:
	return 0.06 * _fold + 0.03 * minf(_trunk.length(), 0.6)


## turn: see BodyLife.shape.
func shape(turn: Callable) -> void:
	if _head != Vector3.ZERO or _trunk != Vector3.ZERO:
		var head: Vector3 = _head.limit_length(1.1)
		var trunk: Vector3 = _trunk.limit_length(0.6)
		for part: Array in [[&"Spine", 0.0, 0.30], [&"Chest", 0.0, 0.34], [&"UpperChest", 0.10, 0.30], [&"Neck", 0.40, 0.0], [&"Head", 0.62, -0.25]]:
			var much: Vector3 = head * float(part[1]) + trunk * float(part[2])
			turn.call(part[0], Quaternion(Vector3.UP, much.y) * Quaternion(Vector3.RIGHT, much.x) * Quaternion(Vector3.BACK, much.z))
	if _fold <= 0.004:
		return
	for part: Array in [[&"Spine", -0.34], [&"Chest", -0.24], [&"UpperChest", -0.14], [&"Neck", 0.10], [&"Head", 0.16]]:
		turn.call(part[0], Quaternion(Vector3.RIGHT, float(part[1]) * _fold))
	# The hands go to where it hurts.
	var free: float = _fold * (1.0 - weight * 0.75)
	for side: int in 2:
		var out: float = -1.0 if side == 0 else 1.0
		var name: String = "Left" if side == 0 else "Right"
		turn.call(StringName(name + "UpperArm"), Quaternion(Vector3.UP, out * 0.25 * free) * Quaternion(Vector3.RIGHT, 0.42 * free))
		turn.call(StringName(name + "LowerArm"), Quaternion(Vector3.UP, out * 0.85 * free) * Quaternion(Vector3.RIGHT, 1.25 * free))
