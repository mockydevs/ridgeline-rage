class_name RiderMotionPlayer
extends RefCounted
## Plays RiderMotion clips on any humanoid Skeleton3D that uses Godot's bone names.
##
## Poses are relative to the clip's root: move the rider node by root_transform() / root_delta() and set
## the sampled bone poses on the skeleton. The skeleton faces -Z and its floor is y = 0.
## Every call is per skeleton, so one player can serve any number of riders.
##
##   var player := RiderMotionPlayer.new()
##   var clip := RiderMotionPlayer.load_motion(&"walk")
##   player.apply(skeleton, player.sample(clip, time, skeleton))
## A frame is worked out the first time any rider of that model needs it, and reused from then on.
##
## Getting up from a ragdoll:
##   var up := skeleton.global_basis.inverse() * Vector3.UP
##   var name := player.best_getup(skeleton, up)
##   var clip := RiderMotionPlayer.load_motion(name)
##   var place := player.getup_root(clip, skeleton, up)        # in the skeleton's current space
##   var start := player.rebase(RiderMotionPlayer.capture_pose(skeleton), skeleton, place.affine_inverse())
##   node.global_transform = skeleton.global_transform * place # then each frame, for the first 0.4 s:
##   player.apply(skeleton, RiderMotionPlayer.blend_poses(start, player.sample(clip, t, skeleton), t / 0.4))

const MOTION_DIR: String = "res://assets/rider/motions"
const MIRROR_SUFFIX: String = "_mirror"
const GETUPS: Array[StringName] = [&"getup_front_a", &"getup_front_b", &"getup_back_a", &"getup_back_b",
	&"getup_side_a"]
const FINGER_CURL: Dictionary = {&"relaxed": 0.25, &"grip": 0.95, &"fist": 1.35}

## Leg correction that keeps planted feet still. Turn off for distant riders.
var ik: bool = true
## Hand shapes. Turn off for distant riders.
var fingers: bool = true
## Optional terrain: func(x: float, z: float) -> float, height in the skeleton's space.
var ground: Callable = Callable()

static var _motions: Dictionary = {}
## Riders built alike share one Rig, so each clip is baked once per model, not once per rider.
static var _shapes: Dictionary = {}
var _rigs: Dictionary = {}
var _rise: PackedFloat64Array = PackedFloat64Array([0.0, 0.0])
# Scratch space reused by every sample() call.
var _rotation: Array[Quaternion] = []
var _active: PackedByteArray = PackedByteArray([0, 0])
var _hip: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _knee: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _ankle: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _goal: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.ZERO])


func _init() -> void:
	_rotation.resize(22)


## A clip as one kind of skeleton plays it, filled in frame by frame as frames are first needed.
class Clip:
	var done: PackedByteArray = PackedByteArray()
	var local: Array[Quaternion] = []
	var hips: PackedVector3Array = PackedVector3Array()
	## Model-space rotations of thigh, shin and foot per side, for following terrain.
	var legs: Array[Quaternion] = []

	func _init(frames: int, slots: int) -> void:
		done.resize(frames)
		local.resize(frames * slots)
		hips.resize(frames)
		legs.resize(frames * 6)


## Everything sample() needs from a skeleton, worked out once.
class Rig:
	var bones: int = 0
	## Skeleton bones, parents first.
	var order: PackedInt32Array = PackedInt32Array()
	## Skeleton bone index per canonical bone, or -1.
	var bone: PackedInt32Array = PackedInt32Array()
	var rest: Array[Transform3D] = []
	var rest_global: Array[Transform3D] = []
	## Per canonical bone: the bone's global basis when the rig stands in the canonical T-pose.
	var tpose: Array[Basis] = []
	var tpose_turn: Array[Quaternion] = []
	## One slot per moved bone except the hips. "canon" and "above" are canonical indices of the bone and
	## of its nearest moved ancestor; the local rotation is before * above^-1 * bone * after.
	var limbs: PackedInt32Array = PackedInt32Array()
	var index: PackedInt32Array = PackedInt32Array()
	var canon: PackedInt32Array = PackedInt32Array()
	var above: PackedInt32Array = PackedInt32Array()
	var before: Array[Quaternion] = []
	var after: Array[Quaternion] = []
	## Inverse rest of whatever the hips hang from.
	var above_hips: Transform3D = Transform3D.IDENTITY
	## Leg joint offsets per side, each in the upper bone's own space.
	var thigh_from_hips: PackedVector3Array = PackedVector3Array()
	var shin_from_thigh: PackedVector3Array = PackedVector3Array()
	var foot_from_shin: PackedVector3Array = PackedVector3Array()
	var toes_from_foot: PackedVector3Array = PackedVector3Array()
	var leg: float = 1.0
	var thigh: float = 0.5
	var shin: float = 0.5
	var hips_height: float = 1.0
	var hips_to_middle: Vector3 = Vector3.ZERO
	var toe_height: float = 0.0
	## Slots of the thighs, shins and feet, rewritten after the legs are solved.
	var leg_slots: PackedInt32Array = PackedInt32Array()
	## RiderMotion -> Clip, with and without the leg solve.
	var solved: Dictionary = {}
	var unsolved: Dictionary = {}
	## Rest poses with the fingers curled, one per hand shape.
	var relaxed: Array[Transform3D] = []
	var grip: Array[Transform3D] = []
	var fist: Array[Transform3D] = []


static func load_motion(name: StringName) -> RiderMotion:
	if not _motions.has(name):
		var text: String = String(name)
		if text.ends_with(MIRROR_SUFFIX):
			var base: RiderMotion = load_motion(StringName(text.trim_suffix(MIRROR_SUFFIX)))
			_motions[name] = base.mirrored() if base != null else null
		else:
			_motions[name] = load(MOTION_DIR.path_join(text + ".res")) as RiderMotion
	return _motions[name]


## Leg length (thigh plus shin) of a skeleton, the unit all clip distances are stored in.
func leg_length(skeleton: Skeleton3D) -> float:
	return _rig(skeleton).leg


## A fresh array of bone poses (indexed like the skeleton) for one moment of a clip.
func sample(motion: RiderMotion, time: float, skeleton: Skeleton3D) -> Array[Transform3D]:
	# Up to 30 riders call this every frame. Each 60 fps frame is worked out once per kind of skeleton
	# (retargeting and, with ik, the leg solve), so a call normally only blends two stored frames.
	# The only allocation is the returned array.
	var rig: Rig = _rig(skeleton)
	if motion == null or motion.frame_count <= 0:
		return rig.rest.duplicate()
	var count: int = motion.frame_count
	var at: float = time * RiderMotion.FPS
	var first: int
	var second: int
	var wraps: int = 0
	if motion.loop:
		at = fposmod(at, float(count))
		first = mini(int(at), count - 1)
		second = first + 1
		if second == count:
			second = 0
			wraps = 1
	else:
		at = clampf(at, 0.0, float(count - 1))
		first = int(at)
		second = mini(first + 1, count - 1)
	var w: float = at - first

	var table: Dictionary = rig.solved if ik else rig.unsolved
	var clip: Clip = table.get(motion)
	if clip == null:
		clip = Clip.new(motion.frame_count, rig.index.size())
		table[motion] = clip
	if clip.done[first] == 0:
		_bake(rig, motion, clip, first, ik)
	if clip.done[second] == 0:
		_bake(rig, motion, clip, second, ik)

	var pose: Array[Transform3D]
	if not fingers:
		pose = rig.rest.duplicate()
	elif motion.hands == &"grip":
		pose = rig.grip.duplicate()
	elif motion.hands == &"fist":
		pose = rig.fist.duplicate()
	else:
		pose = rig.relaxed.duplicate()
	# The templates already hold every bone's rest offset, so only rotations are written.
	var local: Array[Quaternion] = clip.local
	var from: int = first * rig.index.size()
	var to: int = second * rig.index.size()
	for s: int in rig.limbs:
		pose[rig.index[s]].basis = Basis(local[from + s].slerp(local[to + s], w))

	var origin: Vector3 = clip.hips[first].lerp(clip.hips[second], w)
	var hips: Quaternion = motion.quats()[first * 22].slerp(motion.quats()[second * 22], w)
	if ground.is_valid():
		if ik:
			origin = _follow_ground(motion, rig, clip, pose, first, second, w, hips, origin)
		else:
			var left: Vector3 = _toe_target(motion, rig, 0, first, second, wraps, w)
			var right: Vector3 = _toe_target(motion, rig, 1, first, second, wraps, w)
			origin.y += minf(float(ground.call(left.x, left.z)), float(ground.call(right.x, right.z)))
	pose[rig.bone[0]] = rig.above_hips * Transform3D(Basis(hips * rig.tpose_turn[0]), origin)
	return pose


## Works out one stored frame: the local rotation of every moved bone, and where the hips are.
func _bake(rig: Rig, motion: RiderMotion, clip: Clip, frame: int, solve: bool) -> void:
	var quats: Array[Quaternion] = motion.quats()
	for b: int in 22:
		_rotation[b] = quats[frame * 22 + b]
	var origin: Vector3 = _hips_at(motion, rig, frame, frame, 0.0)
	if solve:
		var left: float = motion.weights[frame * 2] / 255.0
		var right: float = motion.weights[frame * 2 + 1] / 255.0
		# Legs are only solved for a planted foot.
		if left > 0.0 or right > 0.0:
			origin = _plant(motion, rig, frame, left, right, origin)
	var slots: int = rig.index.size()
	for s: int in slots:
		clip.local[frame * slots + s] = _local(rig, s)
	for side: int in 2:
		for link: int in 3:
			clip.legs[frame * 6 + side * 3 + link] = _rotation[14 + side * 4 + link]
	clip.hips[frame] = origin
	clip.done[frame] = 1


func _local(rig: Rig, slot: int) -> Quaternion:
	return (rig.before[slot] * _rotation[rig.above[slot]].inverse() * _rotation[rig.canon[slot]]
		* rig.after[slot]).normalized()


func _hips_at(motion: RiderMotion, rig: Rig, first: int, second: int, w: float) -> Vector3:
	var hips: Vector3 = motion.hips[first].lerp(motion.hips[second], w)
	var turn: Quaternion = motion.quats()[first * 22].slerp(motion.quats()[second * 22], w)
	return Vector3(hips.x * rig.leg, hips.y * rig.hips_height / motion.source_hips, hips.z * rig.leg) \
		- turn * rig.hips_to_middle


## Terrain cannot be stored ahead: start from the stored legs, move each foot by the height of the ground
## under it and solve again. Returns the hips position and rewrites the legs in "pose".
func _follow_ground(motion: RiderMotion, rig: Rig, clip: Clip, pose: Array[Transform3D], first: int,
		second: int, w: float, hips: Quaternion, origin: Vector3) -> Vector3:
	var pelvis: Quaternion = hips * rig.tpose_turn[0]
	_rotation[0] = hips
	for side: int in 2:
		var upper: int = 14 + side * 4
		for link: int in 3:
			_rotation[upper + link] = clip.legs[first * 6 + side * 3 + link].slerp(
				clip.legs[second * 6 + side * 3 + link], w)
		var hip: Vector3 = origin + pelvis * rig.thigh_from_hips[side]
		var knee: Vector3 = hip + (_rotation[upper] * rig.tpose_turn[upper]) * rig.shin_from_thigh[side]
		var ankle: Vector3 = knee + (_rotation[upper + 1] * rig.tpose_turn[upper + 1]) * rig.foot_from_shin[side]
		var toe: Vector3 = ankle + (_rotation[upper + 2] * rig.tpose_turn[upper + 2]) * rig.toes_from_foot[side]
		_hip[side] = hip
		_knee[side] = knee
		_ankle[side] = ankle
		_rise[side] = float(ground.call(toe.x, toe.z))
	if absf(_rise[0]) < 0.001 and absf(_rise[1]) < 0.001:
		return origin

	# The hips sink with the lower foot, and further if the other leg then cannot reach.
	var shift: float = minf(_rise[0], _rise[1])
	var reach: float = (rig.thigh + rig.shin) * 0.999
	var drop: float = 0.0
	for side: int in 2:
		var away: Vector3 = _ankle[side] - _hip[side] + Vector3(0.0, _rise[side] - shift, 0.0)
		if away.length_squared() > reach * reach:
			var weight: float = lerpf(motion.weights[first * 2 + side], motion.weights[second * 2 + side], w) / 255.0
			var level: float = sqrt(maxf(reach * reach - away.x * away.x - away.z * away.z, 0.0))
			drop = maxf(drop, (-level - away.y) * weight)
	var moved: Vector3 = Vector3(0.0, shift - clampf(drop, 0.0, 0.08 * rig.leg), 0.0)
	for side: int in 2:
		# The lower foot comes down with the hips and keeps its stored leg.
		if absf(_rise[side] - shift) < 0.001 and moved.y == shift:
			continue
		_solve_leg(side, _hip[side] + moved, _knee[side] + moved, _ankle[side] + moved,
			_ankle[side] + Vector3(0.0, _rise[side], 0.0))
		for link: int in 3:
			var s: int = rig.leg_slots[side * 3 + link]
			pose[rig.index[s]].basis = Basis(_local(rig, s))
	return origin + moved


## Keeps planted feet where the clip pinned them: turns the thighs and shins in _rotation and returns
## the hips position, lowered if a leg cannot reach. Flat ground at height 0.
func _plant(motion: RiderMotion, rig: Rig, frame: int, left: float, right: float, origin: Vector3) -> Vector3:
	var drop: float = 0.0
	var reach: float = (rig.thigh + rig.shin) * 0.999
	var pelvis: Quaternion = _rotation[0] * rig.tpose_turn[0]
	for side: int in 2:
		var weight: float = left if side == 0 else right
		_active[side] = 0
		if weight <= 0.0:
			continue
		var upper: int = 14 + side * 4
		var hip: Vector3 = origin + pelvis * rig.thigh_from_hips[side]
		var knee: Vector3 = hip + (_rotation[upper] * rig.tpose_turn[upper]) * rig.shin_from_thigh[side]
		var ankle: Vector3 = knee + (_rotation[upper + 1] * rig.tpose_turn[upper + 1]) * rig.foot_from_shin[side]
		var toe: Vector3 = ankle + (_rotation[upper + 2] * rig.tpose_turn[upper + 2]) * rig.toes_from_foot[side]
		var wanted: Vector3 = toe.lerp(_toe_target(motion, rig, side, frame, frame, 0, 0.0), weight)
		var goal: Vector3 = wanted - (toe - ankle)
		_active[side] = 1
		_hip[side] = hip
		_knee[side] = knee
		_ankle[side] = ankle
		_goal[side] = goal
		# A rig with other proportions may not reach: bring the pelvis down rather than let the foot slide.
		var away: Vector3 = goal - hip
		if away.length_squared() > reach * reach:
			var level: float = sqrt(maxf(reach * reach - away.x * away.x - away.z * away.z, 0.0))
			drop = maxf(drop, (-level - away.y) * weight)
	# A foot far out of reach must not drag the whole body down with it.
	drop = clampf(drop, 0.0, 0.08 * rig.leg)
	var lowered: Vector3 = Vector3(0.0, drop, 0.0)
	for side: int in 2:
		if _active[side] == 1:
			_solve_leg(side, _hip[side] - lowered, _knee[side] - lowered, _ankle[side] - lowered, _goal[side])
	return origin - lowered


func apply(skeleton: Skeleton3D, pose: Array[Transform3D]) -> void:
	for i: int in pose.size():
		skeleton.set_bone_pose(i, pose[i])


static func capture_pose(skeleton: Skeleton3D) -> Array[Transform3D]:
	var pose: Array[Transform3D] = []
	for i: int in skeleton.get_bone_count():
		pose.append(skeleton.get_bone_pose(i))
	return pose


## weight 0 gives "from", 1 gives "to". Works from any pose, so it also leads out of a ragdoll.
static func blend_poses(from: Array[Transform3D], to: Array[Transform3D], weight: float) -> Array[Transform3D]:
	var w: float = clampf(weight, 0.0, 1.0)
	var out: Array[Transform3D] = []
	out.resize(to.size())
	for i: int in to.size():
		var a: Quaternion = from[i].basis.get_rotation_quaternion()
		var b: Quaternion = to[i].basis.get_rotation_quaternion()
		out[i] = Transform3D(Basis(a.slerp(b, w)), from[i].origin.lerp(to[i].origin, w))
	return out


func crossfade(a: RiderMotion, time_a: float, b: RiderMotion, time_b: float, weight: float,
		skeleton: Skeleton3D) -> Array[Transform3D]:
	return blend_poses(sample(a, time_a, skeleton), sample(b, time_b, skeleton), weight)


## Re-expresses a pose after the node holding the skeleton moved; "move" maps old space to new space.
func rebase(pose: Array[Transform3D], skeleton: Skeleton3D, move: Transform3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = pose.duplicate()
	for i: int in out.size():
		if skeleton.get_bone_parent(i) < 0:
			out[i] = move * out[i]
	return out


## Where the clip has carried the rider, relative to where it started.
func root_transform(motion: RiderMotion, time: float, skeleton: Skeleton3D) -> Transform3D:
	if motion == null or motion.frame_count <= 0 or motion.root.is_empty():
		return Transform3D.IDENTITY
	var at: float = time * RiderMotion.FPS
	var cycles: float = 0.0
	if motion.loop:
		cycles = floorf(at / motion.frame_count)
		at -= cycles * motion.frame_count
	var last: int = motion.root.size() - 1
	at = clampf(at, 0.0, float(last))
	var first: int = int(at)
	var here: Vector3 = motion.root[first].lerp(motion.root[mini(first + 1, last)], at - first)
	var travel: Vector3 = (motion.root[last] - motion.root[0]) * cycles
	var leg: float = _rig(skeleton).leg
	return Transform3D(Basis(Vector3.UP, here.z), Vector3((here.x + travel.x) * leg, 0.0, (here.y + travel.y) * leg))


## Movement between two times, in the rider's own space at time "from": node.transform *= root_delta(...).
func root_delta(motion: RiderMotion, from: float, to: float, skeleton: Skeleton3D) -> Transform3D:
	return root_transform(motion, from, skeleton).affine_inverse() * root_transform(motion, to, skeleton)


## Playback speed that makes a walking or running clip cover ground at "speed" metres a second.
func playback_rate(motion: RiderMotion, speed: float, skeleton: Skeleton3D) -> float:
	var natural: float = motion.speed * _rig(skeleton).leg
	return speed / natural if natural > 0.15 else 1.0


## The get-up (possibly mirrored) whose first pose is closest to how the skeleton lies now.
## "up" is the world's up direction in the skeleton's space.
func best_getup(skeleton_pose: Skeleton3D, up: Vector3) -> StringName:
	var now: Array[Vector3] = _directions_of(skeleton_pose, up)
	var best: StringName = &""
	var lowest: float = INF
	for base: StringName in GETUPS:
		for suffix: String in ["", MIRROR_SUFFIX]:
			var name: StringName = StringName(String(base) + suffix)
			var motion: RiderMotion = load_motion(name)
			if motion == null:
				continue
			var first: Array[Vector3] = _directions(motion.quats().slice(0, 22))
			var turn: Basis = Basis(Vector3.UP, _best_yaw(first, now))
			var cost: float = 0.0
			for i: int in now.size():
				cost += (turn * first[i]).distance_squared_to(now[i])
			if cost < lowest:
				lowest = cost
				best = name
	return best


## Where to put the clip root, in the skeleton's current space, so that the first frame lies over the
## current pose. The origin is on the plane through the skeleton's origin; drop it onto the ground.
func getup_root(motion: RiderMotion, skeleton: Skeleton3D, up: Vector3) -> Transform3D:
	var rig: Rig = _rig(skeleton)
	var yaw: float = _best_yaw(_directions(motion.quats().slice(0, 22)), _directions_of(skeleton, up))
	var vertical: Vector3 = up.normalized()
	var basis: Basis = Basis(Quaternion(Vector3.UP, vertical)) * Basis(Vector3.UP, yaw)
	var pelvis: Transform3D = _current(skeleton, rig)[rig.bone[0]]
	var middle: Vector3 = pelvis.origin + (pelvis.basis * rig.tpose[0].inverse()).orthonormalized() * rig.hips_to_middle
	var clip: Vector3 = Vector3(motion.hips[0].x, 0.0, motion.hips[0].z) * rig.leg
	var origin: Vector3 = middle - basis * clip
	origin -= vertical * origin.dot(vertical)
	return Transform3D(basis, origin)


func _toe_target(motion: RiderMotion, rig: Rig, side: int, first: int, second: int, wraps: int, w: float) -> Vector3:
	var a: Vector3 = motion.toes[first * 2 + side]
	var b: Vector3 = motion.toes[second * 2 + side]
	var from: Vector3 = motion.root[first]
	var to: Vector3 = motion.root[second]
	if wraps == 1:
		var end: Vector3 = motion.root[motion.root.size() - 1]
		var travel: Vector3 = end - motion.root[0]
		b += Vector3(travel.x, 0.0, travel.y)
		to = end
	var spot: Vector3 = a.lerp(b, w)
	var root: Vector3 = from.lerp(to, w)
	var local: Vector3 = Vector3(spot.x - root.x, 0.0, spot.z - root.y).rotated(Vector3.UP, -root.z) * rig.leg
	local.y = rig.toe_height + (spot.y - 0.035) * rig.leg
	return local


func _solve_leg(side: int, hip: Vector3, knee: Vector3, ankle: Vector3, goal: Vector3) -> void:
	if ankle.distance_squared_to(goal) < 1e-10:
		return
	var thigh: int = 14 + side * 4
	var upper: float = hip.distance_to(knee)
	var lower: float = knee.distance_to(ankle)
	var toward: Vector3 = goal - hip
	var length: float = clampf(toward.length(), absf(upper - lower) + 0.001, upper + lower - 0.0001)
	var axis: Vector3 = toward.normalized()
	# The knee keeps pointing where it did; a nearly straight leg falls back to the thigh's own front.
	var old_axis: Vector3 = (ankle - hip).normalized()
	var pole: Vector3 = knee - hip
	pole -= old_axis * pole.dot(old_axis)
	pole += (_rotation[thigh] * Vector3.FORWARD) * upper * 0.05
	pole -= axis * pole.dot(axis)
	pole = pole.normalized()
	var cosine: float = clampf((upper * upper + length * length - lower * lower) / (2.0 * upper * length), -1.0, 1.0)
	var bent: Vector3 = hip + axis * upper * cosine + pole * upper * sqrt(1.0 - cosine * cosine)
	var end: Vector3 = hip + axis * length
	var turn_upper: Quaternion = Quaternion((knee - hip).normalized(), (bent - hip).normalized())
	var carried: Vector3 = turn_upper * (ankle - knee)
	var turn_lower: Quaternion = Quaternion(carried.normalized(), (end - bent).normalized()) * turn_upper
	# The foot keeps its own direction: only thigh and shin turn.
	_rotation[thigh] = turn_upper * _rotation[thigh]
	_rotation[thigh + 1] = turn_lower * _rotation[thigh + 1]


## Bone axes plus the facing of hips and chest, used to compare poses regardless of rig.
static func _directions(rotation: Array[Quaternion]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for b: int in 22:
		out.append(rotation[b] * _axis(b))
	for b: int in [0, 3]:
		for i: int in 3:
			out.append(rotation[b] * Vector3.FORWARD)
	return out


## Current bone transforms in skeleton space, correct even before the engine has refreshed them.
func _current(skeleton: Skeleton3D, rig: Rig) -> Array[Transform3D]:
	var global: Array[Transform3D] = []
	global.resize(rig.bones)
	for i: int in rig.order:
		var up: int = skeleton.get_bone_parent(i)
		global[i] = global[up] * skeleton.get_bone_pose(i) if up >= 0 else skeleton.get_bone_pose(i)
	return global


func _directions_of(skeleton: Skeleton3D, up: Vector3) -> Array[Vector3]:
	var rig: Rig = _rig(skeleton)
	var global: Array[Transform3D] = _current(skeleton, rig)
	var level: Quaternion = Quaternion(up.normalized(), Vector3.UP)
	var rotation: Array[Quaternion] = []
	for b: int in 22:
		var i: int = rig.bone[b]
		var basis: Basis = Basis.IDENTITY
		if i >= 0:
			basis = (global[i].basis * rig.tpose[b].inverse()).orthonormalized()
		rotation.append(level * basis.get_rotation_quaternion())
	return _directions(rotation)


static func _best_yaw(from: Array[Vector3], to: Array[Vector3]) -> float:
	var cosine: float = 0.0
	var sine: float = 0.0
	for i: int in from.size():
		cosine += from[i].x * to[i].x + from[i].z * to[i].z
		sine += from[i].z * to[i].x - from[i].x * to[i].z
	return atan2(sine, cosine)


static func _axis(bone: int) -> Vector3:
	if bone >= 6 and bone <= 9:
		return Vector3.LEFT
	if bone >= 10 and bone <= 13:
		return Vector3.RIGHT
	if bone == 16 or bone == 17 or bone >= 20:
		return Vector3.FORWARD
	if bone >= 14:
		return Vector3.DOWN
	return Vector3.UP


func _rig(skeleton: Skeleton3D) -> Rig:
	var key: int = skeleton.get_instance_id()
	var rig: Rig = _rigs.get(key)
	if rig != null:
		return rig
	var shape: Array = []
	for i: int in skeleton.get_bone_count():
		shape.append([skeleton.get_bone_name(i), skeleton.get_bone_parent(i), skeleton.get_bone_rest(i)])
	rig = _shapes.get(shape)
	if rig != null:
		_rigs[key] = rig
		return rig
	rig = Rig.new()
	rig.bones = skeleton.get_bone_count()
	for i: int in rig.bones:
		rig.rest.append(skeleton.get_bone_rest(i))
		rig.rest_global.append(skeleton.get_bone_global_rest(i))
	var pending: Array[int] = []
	pending.assign(Array(skeleton.get_parentless_bones()))
	while not pending.is_empty():
		var i: int = pending.pop_back()
		rig.order.append(i)
		pending.append_array(Array(skeleton.get_bone_children(i)))
	for b: int in 22:
		var i: int = skeleton.find_bone(RiderMotion.BONES[b])
		rig.bone.append(i)
		rig.tpose.append(rig.rest_global[i].basis if i >= 0 else Basis.IDENTITY)
	for b: int in [0, 14, 15, 16, 18, 19, 20]:
		assert(rig.bone[b] >= 0, "Rider skeleton lacks " + String(RiderMotion.BONES[b]))
	# Limbs resting in an A-pose or with bent knees are first turned to the canonical T-pose.
	for chain: Array in [[7, 8, 9], [11, 12, 13], [14, 15, 16], [18, 19, 20]]:
		var last: Quaternion = Quaternion.IDENTITY
		for link: int in 2:
			var b: int = chain[link]
			if rig.bone[b] < 0 or rig.bone[chain[link + 1]] < 0:
				continue
			var along: Vector3 = rig.rest_global[rig.bone[chain[link + 1]]].origin - rig.rest_global[rig.bone[b]].origin
			last = Quaternion(along.normalized(), _axis(b))
			rig.tpose[b] = Basis(last) * rig.tpose[b]
		if chain[2] == 9 or chain[2] == 13:
			rig.tpose[chain[2]] = Basis(last) * rig.tpose[chain[2]]
	var hip: Vector3 = rig.rest_global[rig.bone[14]].origin
	rig.thigh = hip.distance_to(rig.rest_global[rig.bone[15]].origin)
	rig.shin = rig.rest_global[rig.bone[15]].origin.distance_to(rig.rest_global[rig.bone[16]].origin)
	rig.leg = rig.thigh + rig.shin
	var middle: Vector3 = (hip + rig.rest_global[rig.bone[18]].origin) * 0.5
	rig.hips_height = middle.y
	rig.hips_to_middle = middle - rig.rest_global[rig.bone[0]].origin
	rig.toe_height = rig.rest_global[rig.bone[17]].origin.y if rig.bone[17] >= 0 else 0.035 * rig.leg
	_build_tables(skeleton, rig)
	_build_hands(skeleton, rig)
	_shapes[shape] = rig
	_rigs[key] = rig
	return rig


## The constant parts of each moved bone's pose.
static func _build_tables(skeleton: Skeleton3D, rig: Rig) -> void:
	for b: int in 22:
		rig.tpose_turn.append(rig.tpose[b].get_rotation_quaternion())
	for b: int in range(1, 22):
		var i: int = rig.bone[b]
		if i < 0:
			continue
		var parent: int = skeleton.get_bone_parent(i)
		var up: int = parent
		while up >= 0 and not rig.bone.has(up):
			up = skeleton.get_bone_parent(up)
		var a: int = rig.bone.find(up)
		assert(a >= 0, "Rider bones must hang from the hips")
		# Unmoved bones in between stay at rest, so they are a constant turn.
		var between: Basis = rig.rest_global[up].basis.inverse() * rig.rest_global[parent].basis
		rig.limbs.append(rig.index.size())
		rig.index.append(i)
		rig.canon.append(b)
		rig.above.append(a)
		rig.before.append(between.get_rotation_quaternion().inverse() * rig.tpose_turn[a].inverse())
		rig.after.append(rig.tpose_turn[b])
		if b >= 14 and b != 17 and b != 21:
			rig.leg_slots.append(rig.index.size() - 1)
	var hips_parent: int = skeleton.get_bone_parent(rig.bone[0])
	if hips_parent >= 0:
		rig.above_hips = rig.rest_global[hips_parent].affine_inverse()
	for side: int in 2:
		var chain: Array[int] = [rig.bone[0]]
		for link: int in 4:
			chain.append(rig.bone[14 + side * 4 + link])
		var offsets: Array[Vector3] = []
		for link: int in 4:
			var at: int = chain[link + 1]
			offsets.append(rig.rest_global[chain[link]].affine_inverse() * rig.rest_global[at].origin
				if at >= 0 else Vector3.ZERO)
		rig.thigh_from_hips.append(offsets[0])
		rig.shin_from_thigh.append(offsets[1])
		rig.foot_from_shin.append(offsets[2])
		rig.toes_from_foot.append(offsets[3])


## Finger poses for each hand shape, worked out once per skeleton.
func _build_hands(skeleton: Skeleton3D, rig: Rig) -> void:
	var found: Array = []
	for i: int in rig.bones:
		var name: String = skeleton.get_bone_name(i)
		for finger: String in ["Thumb", "Index", "Middle", "Ring", "Little"]:
			if name.contains(finger):
				var left: bool = name.begins_with("Left")
				# Fingers close towards the palm, which faces down in the T-pose.
				var axis: Vector3 = Vector3.BACK if left else Vector3.FORWARD
				found.append([i, rig.rest_global[i].basis.orthonormalized().inverse() * axis,
					0.35 if finger == "Thumb" else 1.0])
	for shape: StringName in FINGER_CURL:
		var poses: Array[Transform3D] = rig.rest.duplicate()
		for entry: Array in found:
			var i: int = entry[0]
			var rest: Transform3D = rig.rest[i]
			poses[i] = Transform3D(rest.basis * Basis((entry[1] as Vector3).normalized(), FINGER_CURL[shape] * entry[2]), rest.origin)
		rig.set(shape, poses)
