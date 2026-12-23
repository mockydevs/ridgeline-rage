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
var _rigs: Dictionary = {}


class Rig:
	var bones: int = 0
	var order: PackedInt32Array = PackedInt32Array()
	## The bones that clips move and the bones above them, parents first.
	var posed: PackedInt32Array = PackedInt32Array()
	var parent: PackedInt32Array = PackedInt32Array()
	## Canonical bone index per skeleton bone, or -1.
	var canon: PackedInt32Array = PackedInt32Array()
	## Skeleton bone index per canonical bone, or -1.
	var bone: PackedInt32Array = PackedInt32Array()
	var rest: Array[Transform3D] = []
	var rest_global: Array[Transform3D] = []
	## Per canonical bone: the bone's global basis when the rig stands in the canonical T-pose.
	var tpose: Array[Basis] = []
	var leg: float = 1.0
	var thigh: float = 0.5
	var shin: float = 0.5
	var hips_height: float = 1.0
	var hips_to_middle: Vector3 = Vector3.ZERO
	var toe_height: float = 0.0
	var curls: Dictionary = {}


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


func sample(motion: RiderMotion, time: float, skeleton: Skeleton3D) -> Array[Transform3D]:
	var rig: Rig = _rig(skeleton)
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

	var quats: Array[Quaternion] = motion.quats()
	var base_a: int = first * 22
	var base_b: int = second * 22
	var rotation: Array[Quaternion] = []
	rotation.resize(22)
	for b: int in 22:
		rotation[b] = quats[base_a + b].slerp(quats[base_b + b], w)

	var hips: Vector3 = motion.hips[first].lerp(motion.hips[second], w)
	var middle: Vector3 = Vector3(hips.x * rig.leg, hips.y * rig.hips_height / motion.source_hips, hips.z * rig.leg)
	var origin: Vector3 = middle - Basis(rotation[0]) * rig.hips_to_middle

	var shift: float = 0.0
	var rise: Vector2 = Vector2.ZERO
	if ground.is_valid():
		for side: int in 2:
			var foot: int = rig.bone[16 + side * 4]
			if foot >= 0:
				var spot: Vector3 = _toe_target(motion, rig, side, first, second, wraps, w)
				rise[side] = float(ground.call(spot.x, spot.z))
		shift = minf(rise.x, rise.y)
	origin.y += shift

	var global: Array[Transform3D] = []
	global.resize(rig.bones)
	var pose: Array[Transform3D] = rig.rest.duplicate()
	for i: int in rig.posed:
		var up: int = rig.parent[i]
		var b: int = rig.canon[i]
		var rest: Transform3D = rig.rest[i]
		if up < 0:
			global[i] = rest if b < 0 else Transform3D(Basis(rotation[b]) * rig.tpose[b], origin if b == 0 else rest.origin)
			pose[i] = global[i]
			continue
		var above: Transform3D = global[up]
		if b < 0:
			global[i] = above * rest
		elif b == 0:
			global[i] = Transform3D(Basis(rotation[0]) * rig.tpose[0], origin)
			pose[i] = above.affine_inverse() * global[i]
		else:
			var basis: Basis = Basis(rotation[b]) * rig.tpose[b]
			global[i] = Transform3D(basis, above * rest.origin)
			# Bone lengths never change, so only the rotation is worked out.
			pose[i] = Transform3D(above.basis.transposed() * basis, rest.origin)

	if ik:
		var weights: Vector2 = Vector2(
			lerpf(motion.weights[first * 2], motion.weights[second * 2], w),
			lerpf(motion.weights[first * 2 + 1], motion.weights[second * 2 + 1], w)) / 255.0
		var goals: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		var active: Array[bool] = [false, false]
		var drop: float = 0.0
		for side: int in 2:
			var thigh: int = rig.bone[14 + side * 4]
			var foot: int = rig.bone[16 + side * 4]
			var toes: int = rig.bone[17 + side * 4]
			if thigh < 0 or foot < 0 or toes < 0 or (weights[side] <= 0.0 and not ground.is_valid()):
				continue
			var toe: Vector3 = global[toes].origin
			var flat: Vector3 = toe - Vector3(0.0, shift, 0.0)
			var wanted: Vector3 = flat.lerp(_toe_target(motion, rig, side, first, second, wraps, w), weights[side])
			wanted.y += rise[side]
			goals[side] = wanted - (toe - global[foot].origin)
			active[side] = true
			# A rig with other proportions may not reach: bring the pelvis down rather than let the foot slide.
			var reach: float = (rig.thigh + rig.shin) * 0.999
			var away: Vector3 = goals[side] - global[thigh].origin
			if away.length() > reach:
				var level: float = sqrt(maxf(reach * reach - away.x * away.x - away.z * away.z, 0.0))
				drop = maxf(drop, (-level - away.y) * weights[side])
		# A foot far out of reach must not drag the whole body down with it.
		drop = minf(drop, 0.08 * rig.leg)
		if drop > 0.0:
			for i: int in rig.posed:
				global[i].origin.y -= drop
			var pelvis: int = rig.bone[0]
			var above: int = rig.parent[pelvis]
			pose[pelvis] = global[above].affine_inverse() * global[pelvis] if above >= 0 else global[pelvis]
		for side: int in 2:
			if active[side]:
				_solve_leg(rig, global, rotation, side, goals[side])
				for link: int in 3:
					var i: int = rig.bone[14 + side * 4 + link]
					var up: int = rig.parent[i]
					pose[i] = Transform3D(global[up].basis.transposed() * global[i].basis, rig.rest[i].origin)

	if fingers:
		var curls: Dictionary = rig.curls.get(motion.hands, {})
		for i: int in curls:
			pose[i] = curls[i]
	return pose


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


func _solve_leg(rig: Rig, global: Array[Transform3D], rotation: Array[Quaternion], side: int, goal: Vector3) -> void:
	var thigh: int = rig.bone[14 + side * 4]
	var shin: int = rig.bone[15 + side * 4]
	var foot: int = rig.bone[16 + side * 4]
	var toes: int = rig.bone[17 + side * 4]
	var hip: Vector3 = global[thigh].origin
	var knee: Vector3 = global[shin].origin
	var ankle: Vector3 = global[foot].origin
	if ankle.distance_squared_to(goal) < 1e-10:
		return
	var upper: float = hip.distance_to(knee)
	var lower: float = knee.distance_to(ankle)
	var toward: Vector3 = goal - hip
	var length: float = clampf(toward.length(), absf(upper - lower) + 0.001, upper + lower - 0.0001)
	var axis: Vector3 = toward.normalized()
	# The knee keeps pointing where it did; a nearly straight leg falls back to the thigh's own front.
	var old_axis: Vector3 = (ankle - hip).normalized()
	var pole: Vector3 = knee - hip
	pole -= old_axis * pole.dot(old_axis)
	pole += (Basis(rotation[14 + side * 4]) * Vector3.FORWARD) * upper * 0.05
	pole -= axis * pole.dot(axis)
	pole = pole.normalized()
	var cosine: float = clampf((upper * upper + length * length - lower * lower) / (2.0 * upper * length), -1.0, 1.0)
	var bent: Vector3 = hip + axis * upper * cosine + pole * upper * sqrt(1.0 - cosine * cosine)
	var end: Vector3 = hip + axis * length
	var turn_upper: Quaternion = Quaternion((knee - hip).normalized(), (bent - hip).normalized())
	global[thigh].basis = Basis(turn_upper) * global[thigh].basis
	var carried: Vector3 = turn_upper * (ankle - knee)
	var turn_lower: Quaternion = Quaternion(carried.normalized(), (end - bent).normalized()) * turn_upper
	global[shin] = Transform3D(Basis(turn_lower) * global[shin].basis, bent)
	global[foot].origin = end
	global[toes].origin = global[foot] * rig.rest[toes].origin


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
		var up: int = rig.parent[i]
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
	if _rigs.has(key):
		return _rigs[key]
	var rig: Rig = Rig.new()
	rig.bones = skeleton.get_bone_count()
	rig.canon.resize(rig.bones)
	rig.canon.fill(-1)
	for i: int in rig.bones:
		rig.parent.append(skeleton.get_bone_parent(i))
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
		if i >= 0:
			rig.canon[i] = b
		rig.tpose.append(rig.rest_global[i].basis if i >= 0 else Basis.IDENTITY)
	var needed: Dictionary = {}
	for i: int in rig.bone:
		var at: int = i
		while at >= 0:
			needed[at] = true
			at = rig.parent[at]
	for i: int in rig.order:
		if needed.has(i):
			rig.posed.append(i)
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
	_build_hands(skeleton, rig)
	_rigs[key] = rig
	return rig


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
		var poses: Dictionary = {}
		for entry: Array in found:
			var i: int = entry[0]
			var rest: Transform3D = rig.rest[i]
			poses[i] = Transform3D(rest.basis * Basis((entry[1] as Vector3).normalized(), FINGER_CURL[shape] * entry[2]), rest.origin)
		rig.curls[shape] = poses
