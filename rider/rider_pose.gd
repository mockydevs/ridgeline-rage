class_name RiderPose
extends RefCounted
## Builds one riding pose for any skeleton with the humanoid bone names, taking every length from
## its rest pose. All work is in figure space, which is the bike's space: -Z forward, +X right.
## Hands and soles are solved last, so they stay on the bars and pegs whatever the body does.

## Index into the bone tables. Side bones come in left, right pairs.
enum {
	HIPS, SPINE, CHEST, UPPER_CHEST, NECK, HEAD,
	L_SHOULDER, R_SHOULDER, L_UPPER_ARM, R_UPPER_ARM, L_LOWER_ARM, R_LOWER_ARM, L_HAND, R_HAND,
	L_UPPER_LEG, R_UPPER_LEG, L_LOWER_LEG, R_LOWER_LEG, L_FOOT, R_FOOT,
	BONES,
}
const NAMES: PackedStringArray = ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "RightShoulder", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
	"LeftHand", "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg",
	"LeftFoot", "RightFoot"]

const MAX_REACH: float = 0.97 ## share of a limb's length; straighter looks locked and jitters
const FOLDED_REACH: float = 0.36 ## share of arm length; closer than this folds the elbow too far
const SOFT_SEAT: float = 0.08 ## m
const DIP_REACH: float = 0.56 ## share of arm length, standing
const SOFT_GIVE: float = 0.06 ## m
const SHOULDER_GIVES: float = 0.05 ## m a shoulder goes forward after a hand
const SOFT_SHOULDER: float = 0.02 ## m, how gently that begins
const SOFT_LEG: float = 0.06 ## m
const SOFT_ELBOW: float = 0.05 ## share of arm length
const PITCH_MIN: float = -0.15
const PITCH_MAX: float = 1.25
## Share of the torso's bend taken by hips, spine, chest and upper chest, cumulative.
const BEND: PackedFloat32Array = [0.45, 0.65, 0.85, 1.0]
## Taken from these when the back is rounded, so that the ribs bend more than the hips.
const ROUND: PackedFloat32Array = [0.16, 0.11, 0.04, 0.0]
const GRIP_ALONG: float = 0.83 ## grip centre from the wrist, in hand lengths (wrist to knuckles)
const GRIP_UNDER: float = 0.37 ## and out of the palm
const WRIST_DROOP: float = 0.45 ## rad the back of the hand slopes down to the knuckles
const CURL: Array[float] = [1.05, 1.45, 1.0]
const THUMB_CURL: Array[float] = [0.35, 0.6, 0.6]

## What the body should be doing. RiderFigure smooths these; the solver takes them as they are.
class Intent extends RefCounted:
	var stand: float = 0.0 ## 0 seated, 1 on the pegs
	var weight: float = 0.0 ## -1 back, +1 forward
	var tuck: float = 0.0
	var press: float = 0.0 ## leaning into the wind and the engine's pull, elbows up, 0..1
	var brake: float = 0.0
	var lean: float = 0.0 ## bike roll, right positive
	var steer: float = 0.0 ## bar angle, right positive
	var absorb: float = 0.0 ## m the hips have dropped (negative) or risen
	var foot_out: float = 0.0 ## -1 left foot fully out, +1 right
	var look: float = 0.0 ## rad of head turn, right positive
	var breath: float = 0.0 ## rad
	var buzz: Vector3 = Vector3.ZERO ## m
	var world_up: Vector3 = Vector3.UP ## in bike space
	var chest_lean: float = 0.0 ## the trunk follows the lean a touch ahead of the hips
	var sway: Vector3 = Vector3.ZERO ## bend, turn, tip of the trunk from blows and wobbles
	var nod: Vector2 = Vector2.ZERO ## head forwards, head right
	## Hands and feet can let go: 0 holds the bars or pegs, 1 puts the palm or sole at the given point.
	var hand_free: Vector2 = Vector2.ZERO
	var hand_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var foot_free: Vector2 = Vector2.ZERO
	var foot_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	## Fighting. A striking hand or foot is left, right as above: it is held within the limb's own reach
	## instead of dragging the hips after it, the hand closes and follows the forearm, and the knee leads.
	var strike_hand: Vector2 = Vector2.ZERO
	var strike_foot: Vector2 = Vector2.ZERO
	var elbow_drop: Vector2 = Vector2.ZERO ## the elbow hangs below the hand, as for a guard
	var open_hand: float = 0.0 ## a striking hand pushes flat
	var sole_face: float = 0.0 ## 0..1 the striking foot turns its sole along sole_to
	var sole_to: Vector3 = Vector3.RIGHT
	var hip_slide: float = 0.0 ## m the hips have moved across the seat, right positive
	var wheelie: float = 0.0
	var tilt: float = 0.0 ## rad the bike's nose has come up under a body that stays as it was
	var climb: float = 0.0 ## steep way up
	var descent: float = 0.0 ## steep way down
	var takeoff: float = 0.0 ## compressing for a take-off
	var flight: float = 0.0
	var corner: float = 0.0 ## fast corner, -1 left to +1 right
	var upright: float = 0.0 ## the bike's riding position: -1 attack, +1 sit up and cruise
	var dab: float = 0.0 ## -1 left foot down, +1 right
	## A foot or the hips holding the bike up: -1 falling left, +1 right.
	var save: float = 0.0
	## m from each grip to where the trunk still takes it to be: a kick of the bars ends in the elbows.
	var grip_lag: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var droop: Vector2 = Vector2.ZERO
	var foot_shift: Vector2 = Vector2.ZERO
	var shrug: float = 0.0
	var bias: float = 0.0
	var toe: Vector2 = Vector2.ZERO ## rad each toe is raised off the line of the peg


## What the bike offers, in figure space.
class Mounts extends RefCounted:
	var grips: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY] ## left, right
	var pegs: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var seat: Vector3 = Vector3.ZERO
	## Height of the ground under the feet: the springs have let the bike down to it.
	var ground: float = 0.1
	var knee_width: float = 0.19 ## half width where the knees meet the tank


var skeleton: Skeleton3D
## This rider's size against a 1.78 m one, for the few thicknesses no bone can tell.
var size: float = 1.0
## Skeleton space to figure space.
var to_figure: Transform3D
var joint: PackedVector3Array = PackedVector3Array() ## posed joint positions, figure space
var turn: Array[Basis] = [] ## posed rotation from the rest pose, figure space
var rest: PackedVector3Array = PackedVector3Array() ## rest joint positions, figure space

var _index: PackedInt32Array = PackedInt32Array()
var _rest_basis: Array[Basis] = [] ## figure space
var _hips_parent_inverse: Transform3D
var _parent_slot: PackedInt32Array = PackedInt32Array()
var _sole: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## contact point from the ankle, at rest
var _palm: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## grip centre from the wrist, at rest
var _finger_frame: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY] ## x fingers, y palm, z x cross y
var _fingers: Array[Array] = [] ## [bone, curled local rotation, rest local rotation, side]
var _round: float = 0.0 ## this pose's back, 0 straight to 1 rounded
var _save: float = 0.0 ## this pose's save, -1 falling left to +1 right


static func has_all_bones(p_skeleton: Skeleton3D) -> bool:
	for name: String in NAMES:
		if p_skeleton.find_bone(name) < 0:
			return false
	return true


func bind(p_skeleton: Skeleton3D, p_to_figure: Transform3D) -> void:
	skeleton = p_skeleton
	to_figure = p_to_figure
	joint.resize(BONES)
	rest.resize(BONES)
	turn.resize(BONES)
	_rest_basis.resize(BONES)
	_index.resize(BONES)
	_parent_slot.resize(BONES)
	skeleton.reset_bone_poses()
	for slot: int in BONES:
		_index[slot] = skeleton.find_bone(NAMES[slot])
		var global_rest: Transform3D = to_figure * skeleton.get_bone_global_rest(_index[slot])
		rest[slot] = global_rest.origin
		_rest_basis[slot] = global_rest.basis.orthonormalized()
		turn[slot] = Basis.IDENTITY
		joint[slot] = rest[slot]
	_parent_slot[HIPS] = -1
	_parent_slot[SPINE] = HIPS
	_parent_slot[CHEST] = SPINE
	_parent_slot[UPPER_CHEST] = CHEST
	_parent_slot[NECK] = UPPER_CHEST
	_parent_slot[HEAD] = NECK
	for side: int in 2:
		_parent_slot[L_SHOULDER + side] = UPPER_CHEST
		_parent_slot[L_UPPER_ARM + side] = L_SHOULDER + side
		_parent_slot[L_LOWER_ARM + side] = L_UPPER_ARM + side
		_parent_slot[L_HAND + side] = L_LOWER_ARM + side
		_parent_slot[L_UPPER_LEG + side] = HIPS
		_parent_slot[L_LOWER_LEG + side] = L_UPPER_LEG + side
		_parent_slot[L_FOOT + side] = L_LOWER_LEG + side
	var above: int = skeleton.get_bone_parent(_index[HIPS])
	_hips_parent_inverse = Transform3D.IDENTITY if above < 0 else skeleton.get_bone_global_rest(above).affine_inverse()
	size = rest[HEAD].y / 1.58
	_measure_hands()
	_measure_feet()


func arm_length(side: int) -> float:
	return rest[L_UPPER_ARM + side].distance_to(rest[L_LOWER_ARM + side]) \
			+ rest[L_LOWER_ARM + side].distance_to(rest[L_HAND + side])


func leg_length(side: int) -> float:
	return rest[L_UPPER_LEG + side].distance_to(rest[L_LOWER_LEG + side]) \
			+ rest[L_LOWER_LEG + side].distance_to(rest[L_FOOT + side])


## The point of the posed palm that wraps round the grip.
func palm_point(side: int) -> Vector3:
	return joint[L_HAND + side] + turn[L_HAND + side] * _palm[side]


## The point of the posed boot sole that rests on the peg.
func sole_point(side: int) -> Vector3:
	return joint[L_FOOT + side] + turn[L_FOOT + side] * _sole[side]


## Index and middle finger of one hand: 1 round the grip, less to lie on the lever in front of it. They
## stretch at the knuckles and stay hooked at the tips, as far as `hook` says (0 bends all joints alike).
func set_lever_fingers(curl: float, side: int, hook: float = 1.0) -> void:
	for finger: Array in _fingers:
		if finger[3] == side and finger[4]:
			var bend: float = clampf(curl - (1.0 - curl) * (0.75 if finger[5] == 0 else -0.45) * hook, 0.0, 1.0)
			skeleton.set_bone_pose_rotation(finger[0], (finger[2] as Quaternion).slerp(finger[1], bend))


## Wraps the fingers round the grips: 1 closed, 0 open. A side of -1 does both hands.
func set_fingers(curl: float, side: int = -1) -> void:
	for finger: Array in _fingers:
		if side < 0 or finger[3] == side:
			skeleton.set_bone_pose_rotation(finger[0], (finger[2] as Quaternion).slerp(finger[1], curl))


func solve(intent: Intent, mounts: Mounts) -> void:
	_save = intent.save
	# On the pegs the body already hangs forward over the bars.
	var press: float = intent.press * (1.0 - 0.75 * intent.stand)
	_round = maxf(press, 0.6 * intent.tuck)
	var saving: float = absf(_save)
	var feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var foot_turn: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
	var wrists: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var hand_turn: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
	for side: int in 2:
		var s: float = -1.0 if side == 0 else 1.0
		var out: float = clampf(intent.foot_out * s, 0.0, 1.0)
		foot_turn[side] = Basis(Vector3.UP, -s * (0.1 + 0.25 * out + 0.6 * intent.strike_foot[side])) \
				* Basis(Vector3.RIGHT, -0.08 * intent.stand * (1.0 - out) + 0.15 * out + intent.toe[side] * (1.0 - out))
		var contact: Vector3 = mounts.pegs[side]
		if out > 0.0:
			# Forward and wide, skimming the ground, lifted over the peg on the way.
			# Just off the ground, which is nearer in bike space the further the bike leans over it.
			var tilt: float = clampf(intent.lean * s, -0.9, 0.9)
			var down := Vector3(s * 0.47, 0.0, mounts.pegs[side].z - 0.36)
			down.y = clampf((mounts.ground + 0.03 + 0.47 * sin(tilt)) / cos(tilt), mounts.ground + 0.02, mounts.pegs[side].y - 0.05)
			contact = contact.lerp(down, out) + Vector3(s * 0.05, 0.08, 0.0) * sin(out * PI)
		contact.z += intent.foot_shift[side]
		var catching: float = saving if _save * s > 0.0 else 0.0
		var dab: float = maxf(clampf(intent.dab * s, 0.0, 1.0), catching)
		if dab > 0.0:
			var tilt: float = clampf(intent.lean * s, -0.9, 0.9)
			# A save plants the boot wider and ahead, where it can push.
			var wide: float = 0.44 + 0.1 * catching
			var down := Vector3(s * wide, clampf((mounts.ground + wide * sin(tilt)) / cos(tilt), mounts.ground - 0.02, mounts.pegs[side].y - 0.05), mounts.pegs[side].z - 0.02 - 0.16 * catching)
			contact = contact.lerp(down, dab) + Vector3(s * 0.05, 0.07, 0.0) * sin(dab * PI)
		# Fast corners: the inside leg reaches forward, clear of the ground.
		var ahead_leg: float = clampf(intent.corner * s, 0.0, 1.0)
		if ahead_leg > 0.0:
			var forward_spot := Vector3(s * 0.36, mounts.pegs[side].y + 0.07, mounts.pegs[side].z - 0.4)
			contact = contact.lerp(forward_spot, ahead_leg) + Vector3(s * 0.05, 0.08, 0.0) * sin(ahead_leg * PI)
		contact = contact.lerp(intent.foot_at[side], intent.foot_free[side])
		var face: float = intent.sole_face * intent.strike_foot[side]
		if face > 0.0:
			foot_turn[side] = Basis(foot_turn[side].get_rotation_quaternion().slerp(_sole_first(intent.sole_to).get_rotation_quaternion(), face))
		feet[side] = contact - foot_turn[side] * _sole[side]

		var grip: Transform3D = mounts.grips[side]
		var outward: Vector3 = grip.basis.x.normalized() * s
		var ahead: Vector3 = -grip.basis.z.normalized()
		var above: Vector3 = grip.basis.y.normalized()
		var slope: float = WRIST_DROOP + intent.droop[side]
		var fingers: Vector3 = (ahead * cos(slope) - above * sin(slope)).normalized()
		var palm: Vector3 = fingers.cross(outward) * s
		var posed := Basis(fingers, palm, fingers.cross(palm))
		# Across the palm, thumb to little finger, lies along the grip.
		hand_turn[side] = posed * _finger_frame[side].transposed()
		wrists[side] = grip.origin - hand_turn[side] * _palm[side]
		wrists[side] = wrists[side].lerp(intent.hand_at[side] - hand_turn[side] * _palm[side], intent.hand_free[side])

	# A striking hand is not one the trunk has to reach with: the body is fitted as if it still held on.
	var held: Array[Vector3] = [wrists[0], wrists[1]]
	for side: int in 2:
		if intent.strike_hand[side] > 0.0:
			var on_grip: Vector3 = mounts.grips[side].origin - hand_turn[side] * _palm[side]
			held[side] = wrists[side].lerp(on_grip, intent.strike_hand[side])
		held[side] += intent.grip_lag[side] * (1.0 - clampf(intent.hand_free[side], 0.0, 1.0))
	var hips: Vector3 = _place_hips(intent, mounts, feet)
	var pitch: float = lerpf(0.3, 0.8, intent.stand)
	pitch = lerpf(pitch, 1.0, intent.tuck)
	pitch += 0.12 * intent.weight - 0.16 * intent.brake
	pitch -= 0.25 * intent.upright
	pitch += 0.36 * press
	# Steep ground: the body answers to gravity, so the bike's own pitch is added back.
	var slope: float = -asin(clampf(intent.world_up.z, -1.0, 1.0))
	pitch = lerpf(pitch, slope + 0.27, intent.wheelie)
	pitch = lerpf(pitch, slope + 0.75, intent.climb)
	pitch = lerpf(pitch, 0.35, intent.descent)
	pitch = lerpf(pitch, 0.6, intent.flight)
	# The bike pitches under a trunk that does not.
	pitch += intent.tilt * lerpf(0.35, 1.0, intent.stand)
	# Landings are taken in the back and elbows as well as the knees.
	pitch += 0.12 * intent.takeoff + _soft_start(-intent.absorb, SOFT_GIVE) * lerpf(1.6, 0.8, intent.stand)
	var roll: float = clampf(-intent.chest_lean * lerpf(0.24, 0.42, intent.stand), -0.28, 0.28)
	var yaw: float = clampf(intent.steer * 0.75, -0.45, 0.45)
	# The trunk throws itself away from the fall.
	roll = clampf(roll - 0.22 * saving * signf(_save), -0.36, 0.36)

	# Bend the torso until both arms have a comfortable reach, then move the hips if that is not enough.
	var braced: float = maxf(intent.brake, maxf(intent.wheelie, intent.descent))
	var relaxed: float = 0.66 - 0.08 * maxf(intent.upright, 0.0) + 0.14 * minf(intent.upright, 0.0)
	var near: float = lerpf(relaxed, 0.86, braced)
	# In a dip the elbows give about as much as the knees: folding further, the chest would drop onto the bars.
	near = lerpf(near, minf(near, lerpf(0.38, DIP_REACH, intent.stand)), smoothstep(0.0, 0.18, -intent.absorb))
	near = lerpf(near, 0.38, intent.climb)
	# Elbows that stick out leave the chest room to come down to the bars.
	near = lerpf(near, minf(near, 0.52), press)
	# The arms fold as the bars come up and stretch as they drop away: the chest stays where it is.
	near = lerpf(near, minf(_soft_floor(near - 1.05 * intent.tilt, 0.43, SOFT_ELBOW * (1.0 - intent.climb)), 0.86), intent.stand)
	# A wheelie hangs off all but straight arms.
	near = lerpf(near, 0.92, intent.wheelie)
	var far: float = lerpf(0.9, 0.96, braced)
	# High, wide bars turned far: the shoulders follow round to give the inner arm room.
	var reach := PackedFloat32Array([0.0, 0.0])
	_reach(hips, _fit_pitch(hips, pitch, yaw, roll, held, near, far), yaw, roll, held, reach)
	var folded: float = FOLDED_REACH - minf(reach[0], reach[1])
	yaw += signf(intent.steer) * clampf(folded * 2.0, 0.0, 0.25)
	# And the outer arm straightens before the chest is brought down onto the inner hand.
	far = maxf(far, lerpf(far, 0.965, clampf((folded + 0.04) * 12.0, 0.0, 1.0)))
	for attempt: int in 3:
		var bend: float = _fit_pitch(hips, pitch, yaw, roll, held, near, far)
		_torso(hips, bend + intent.sway.x, yaw + intent.sway.y, roll + intent.sway.z, intent.breath)
		for side: int in 2:
			# Shoulders up towards the ears.
			var up := Basis(Vector3.BACK, (1.0 if side == 0 else -1.0) * -intent.shrug)
			var collar: int = L_SHOULDER + side
			turn[collar] = turn[UPPER_CHEST] * up
			joint[L_UPPER_ARM + side] = joint[collar] + turn[collar] * (rest[L_UPPER_ARM + side] - rest[collar])
			if intent.strike_hand[side] <= 0.0:
				_reach_out(side, wrists[side])
		var short: float = 0.0
		var pull := Vector3.ZERO
		for side: int in 2:
			# No arm is longer than it is, however slowly the trunk follows.
			var end: Vector3 = held[side] if intent.strike_hand[side] > 0.0 else wrists[side]
			var to: Vector3 = end - joint[L_UPPER_ARM + side]
			var over: float = to.length() - arm_length(side) * MAX_REACH
			if over > short:
				short = over
				pull = to.normalized()
		if short <= 0.0:
			break
		hips += pull * (short + minf(short, 0.005))

	for side: int in 2:
		var s: float = -1.0 if side == 0 else 1.0
		if intent.strike_hand[side] > 0.0:
			# Knuckles first: the wrist stops short of the spot by the length of the fist.
			var way: Vector3 = (intent.hand_at[side] - joint[L_UPPER_ARM + side]).normalized()
			wrists[side] = wrists[side].lerp(intent.hand_at[side] - way * _palm[side].length(), intent.strike_hand[side])
			wrists[side] = _within(joint[L_UPPER_ARM + side], wrists[side], arm_length(side), FOLDED_REACH + 0.02, 0.985)
		_arm(side, s, wrists[side], intent)
		# A fist is in line with the forearm, not wrapped round a grip that is not there.
		turn[L_HAND + side] = hand_turn[side] if intent.strike_hand[side] <= 0.0 else Basis(hand_turn[side].get_rotation_quaternion() \
				.slerp(turn[L_LOWER_ARM + side].get_rotation_quaternion(), intent.strike_hand[side]))
		if intent.strike_foot[side] > 0.0:
			feet[side] = _within(joint[L_UPPER_LEG + side], feet[side], leg_length(side), 0.45, 0.975)
		_leg(side, s, feet[side], mounts, clampf(intent.foot_out * s, 0.0, 1.0), intent.brake, intent.strike_foot[side])
		turn[L_FOOT + side] = foot_turn[side]
	_head(intent)
	turn[HEAD] = Basis(Vector3.RIGHT, -intent.nod.x) * Basis(Vector3.BACK, -intent.nod.y) * turn[HEAD]
	apply()


## Writes turn[] and the hip position to the skeleton.
func apply() -> void:
	var from_figure: Basis = to_figure.basis.orthonormalized().transposed()
	var global_basis: Array[Basis] = []
	global_basis.resize(BONES)
	for slot: int in BONES:
		var bone: int = _index[slot]
		global_basis[slot] = from_figure * turn[slot] * _rest_basis[slot]
		var parent: Basis
		var above: int = _parent_slot[slot]
		var actual: int = skeleton.get_bone_parent(bone)
		if above >= 0 and actual == _index[above]:
			parent = global_basis[above]
		elif actual >= 0:
			# A bone between two of ours, such as a twist bone, stays at rest.
			var chain: Basis = Basis.IDENTITY
			while actual >= 0 and (above < 0 or actual != _index[above]):
				chain = skeleton.get_bone_rest(actual).basis * chain
				actual = skeleton.get_bone_parent(actual)
			parent = chain if above < 0 else global_basis[above] * chain
		else:
			parent = Basis.IDENTITY
		skeleton.set_bone_pose_rotation(bone, (parent.orthonormalized().transposed() * global_basis[slot]).get_rotation_quaternion())
	skeleton.set_bone_pose_position(_index[HIPS], _hips_parent_inverse * (to_figure.affine_inverse() * joint[HIPS]))


## A foot with its sole facing `way` and its toes up.
static func _sole_first(way: Vector3) -> Basis:
	var y: Vector3 = -way.normalized()
	var toes := Vector3(0.0, 1.0, -0.35)
	var z: Vector3 = -(toes - y * toes.dot(y)).normalized()
	return Basis(y.cross(z), y, z)


## `target`, moved if need be to where a limb of this length can put its end.
static func _within(root: Vector3, target: Vector3, limb: float, near: float, far: float) -> Vector3:
	var to: Vector3 = target - root
	if to.length() < 0.001:
		return target
	return root + to.normalized() * clampf(to.length(), limb * near, limb * far)


func _place_hips(intent: Intent, mounts: Mounts, feet: Array[Vector3]) -> Vector3:
	var peg: Vector3 = (mounts.pegs[0] + mounts.pegs[1]) * 0.5
	var leg: float = leg_length(0)
	var ankle_y: float = peg.y + rest[L_FOOT].y
	# Hip joints sit a little below the Hips bone.
	var above_joint: float = rest[HIPS].y - rest[L_UPPER_LEG].y

	var seated := Vector3(0.0, mounts.seat.y + 0.08 * size + above_joint, mounts.seat.z + 0.08)
	seated.z += -0.17 * maxf(intent.weight, 0.0) + 0.15 * maxf(-intent.weight, 0.0) + 0.08 * intent.tuck + 0.06 * intent.brake \
			+ 0.07 * intent.press * size
	var standing := Vector3(0.0, ankle_y + leg * lerpf(0.85, 0.82, intent.tuck) + above_joint, peg.z + 0.13 * size)
	standing.y = maxf(standing.y, mounts.seat.y + 0.17 * size + above_joint)
	standing.z += -0.16 * maxf(intent.weight, 0.0) + 0.2 * maxf(-intent.weight, 0.0) + 0.09 * intent.brake
	standing.y -= 0.07 * absf(intent.weight) + 0.06 * intent.brake + 0.05 * intent.tuck
	# Over the rear wheel for a wheelie or a drop, up over the bars for a climb.
	standing.z += (0.09 * intent.wheelie + 0.23 * intent.descent + 0.14 * intent.climb) * size
	standing.y -= (-0.03 * intent.wheelie + 0.14 * intent.descent + 0.07 * intent.climb + 0.13 * intent.takeoff + 0.045 * intent.flight) * size
	seated.z += (0.12 * intent.wheelie - 0.12 * intent.climb + 0.14 * intent.descent + 0.04 * maxf(intent.upright, 0.0) + 0.04 * minf(intent.upright, 0.0)) * size

	# Over the pegs as gravity has it, whichever way the bike points.
	standing = Vector3(0.0, peg.y, peg.z) + Basis(Vector3.RIGHT, -intent.tilt * 0.95) * (standing - Vector3(0.0, peg.y, peg.z))
	var hips: Vector3 = seated.lerp(standing, smoothstep(0.0, 1.0, intent.stand))
	# Out over the outside peg in corners.
	hips.x -= sin(clampf(intent.lean, -0.9, 0.9)) * lerpf(0.03, 0.09, intent.stand)
	# Hips out to the high side, and up off the seat.
	var saving: float = absf(_save)
	hips.x -= 0.09 * saving * signf(_save) * size
	hips.y += 0.03 * saving * size
	# Nobody sits crooked with the bars turned far: the inner arm needs the room.
	var square: float = 1.0 - clampf(absf(intent.steer) * 1.6, 0.0, 1.0)
	hips.x += intent.foot_out * 0.03 - intent.dab * 0.04 + intent.sway.z * 0.1 + intent.bias * square * 0.012 * size
	hips.x += intent.hip_slide
	# The legs take the bumps when standing; on the seat there is only a little give.
	hips.y += intent.absorb * lerpf(0.3, 1.0, intent.stand)
	hips.z += _soft_start(-intent.absorb, SOFT_GIVE) * 0.3 * intent.stand
	# Coming down from the pegs the legs brake before the seat does.
	hips.y = _soft_floor(hips.y, mounts.seat.y + 0.07 * size + above_joint, SOFT_SEAT * intent.stand)
	hips += intent.buzz

	for side: int in 2:
		var socket: Vector3 = hips + rest[L_UPPER_LEG + side] - rest[HIPS]
		var to: Vector3 = feet[side] - socket
		var length: float = to.length()
		var longest: float = leg_length(side) * 0.955
		if intent.strike_foot[side] > 0.0:
			continue
		var s: float = -1.0 if side == 0 else 1.0
		# A leg on its way to the ground or back takes the hips along and lets go of them by and by.
		var short: float = _soft_floor(length - longest, 0.0, SOFT_LEG * clampf(maxf(intent.dab * s, _save * s), 0.0, 1.0))
		if short > 0.0 and length > 0.0001 and intent.foot_out * s <= 0.0:
			hips += to * (short / length)
		elif length < leg * 0.55:
			# Very low seats: sit further up and back so the knees are not folded flat.
			hips += Vector3(0.0, 0.8, 0.6) * (leg * 0.55 - length)
	return hips


## x, but never below the floor; the last stretch, about as long as soft, slows down instead of stopping dead.
static func _soft_floor(x: float, floor_: float, soft: float) -> float:
	var above: float = x - floor_
	return floor_ + 0.5 * (above + sqrt(above * above + soft * soft))


## Bars that are kicked away take the shoulder along before they take the trunk.
func _reach_out(side: int, wrist: Vector3) -> void:
	var collar: int = L_SHOULDER + side
	var to: Vector3 = wrist - joint[L_UPPER_ARM + side]
	var over: float = _soft_floor(to.length() - arm_length(side) * MAX_REACH, 0.0, SOFT_SHOULDER)
	var bone: Vector3 = joint[L_UPPER_ARM + side] - joint[collar]
	var moved: Vector3 = bone + to.normalized() * minf(over, SHOULDER_GIVES * size)
	var swing := Basis(Quaternion(bone.normalized(), moved.normalized()))
	turn[collar] = swing * turn[collar]
	joint[L_UPPER_ARM + side] = joint[collar] + swing * bone


## Nothing below nought, x above it; the first stretch, as long as soft, gathers speed instead of starting at once.
static func _soft_start(x: float, soft: float) -> float:
	x = maxf(x, 0.0)
	return x * x / (2.0 * soft) if x < soft else x - soft * 0.5


func _torso_turn(bend: float, yaw: float, roll: float, share: float) -> Basis:
	return Basis(Vector3.UP, -yaw * share) * Basis(Vector3.BACK, -roll * share) * Basis(Vector3.RIGHT, -bend * share)


## Where the two shoulder joints land for a given bend; the larger reach as a share of arm length.
func _reach(hips: Vector3, bend: float, yaw: float, roll: float, wrists: Array[Vector3], out: PackedFloat32Array) -> void:
	var at: Vector3 = hips
	var last: int = HIPS
	var basis := Basis.IDENTITY
	for slot: int in [SPINE, CHEST, UPPER_CHEST]:
		basis = _torso_turn(bend, yaw, roll, BEND[slot - 1] - ROUND[slot - 1] * _round)
		at += basis * (rest[slot] - rest[last])
		last = slot
	basis = _torso_turn(bend, yaw, roll, 1.0)
	for side: int in 2:
		var shoulder: Vector3 = at + basis * (rest[L_UPPER_ARM + side] - rest[UPPER_CHEST])
		out[side] = shoulder.distance_to(wrists[side]) / arm_length(side)


## The bend closest to the wanted one that keeps the arms between near and far.
func _fit_pitch(hips: Vector3, wanted: float, yaw: float, roll: float, wrists: Array[Vector3],
		near: float, far: float) -> float:
	var reach := PackedFloat32Array([0.0, 0.0])
	wanted = clampf(wanted, PITCH_MIN, PITCH_MAX)
	_reach(hips, wanted, yaw, roll, wrists, reach)
	var longest: float = maxf(reach[0], reach[1])
	var shortest: float = minf(reach[0], reach[1])
	var target: float
	var limit: float
	var too_far: bool = longest > far
	if too_far:
		target = far
		limit = PITCH_MAX
	elif shortest < near + 3.0 * SOFT_ELBOW and longest < far:
		# Elbows give more and more way, they do not lock at an angle.
		target = _soft_floor(shortest, near, SOFT_ELBOW)
		limit = PITCH_MIN
	else:
		return wanted
	var low: float = wanted
	var high: float = limit
	for i: int in 9:
		var mid: float = (low + high) * 0.5
		_reach(hips, mid, yaw, roll, wrists, reach)
		var keep_going: bool
		if too_far:
			keep_going = maxf(reach[0], reach[1]) > target
		else:
			keep_going = minf(reach[0], reach[1]) < target and maxf(reach[0], reach[1]) < far
		if keep_going:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


func _torso(hips: Vector3, bend: float, yaw: float, roll: float, breath: float) -> void:
	joint[HIPS] = hips
	for slot: int in [HIPS, SPINE, CHEST, UPPER_CHEST]:
		turn[slot] = _torso_turn(bend, yaw, roll, BEND[slot] - ROUND[slot] * _round)
	turn[CHEST] = turn[CHEST] * Basis(Vector3.RIGHT, breath * 0.6)
	turn[UPPER_CHEST] = turn[UPPER_CHEST] * Basis(Vector3.RIGHT, breath)
	for slot: int in [SPINE, CHEST, UPPER_CHEST, NECK]:
		var above: int = _parent_slot[slot]
		joint[slot] = joint[above] + turn[above] * (rest[slot] - rest[above])
	for side: int in 2:
		var shoulder: int = L_SHOULDER + side
		joint[shoulder] = joint[UPPER_CHEST] + turn[UPPER_CHEST] * (rest[shoulder] - rest[UPPER_CHEST])
		turn[shoulder] = turn[UPPER_CHEST]
		joint[L_UPPER_ARM + side] = joint[shoulder] + turn[shoulder] * (rest[L_UPPER_ARM + side] - rest[shoulder])
		joint[L_UPPER_LEG + side] = joint[HIPS] + turn[HIPS] * (rest[L_UPPER_LEG + side] - rest[HIPS])


func _arm(side: int, s: float, wrist: Vector3, intent: Intent) -> void:
	var shoulder: int = L_SHOULDER + side
	var upper: int = L_UPPER_ARM + side
	var lower: int = L_LOWER_ARM + side
	var hand: int = L_HAND + side
	# Shoulders come forward with a long reach.
	var collar: Vector3 = joint[upper] - joint[shoulder]
	var over: float = joint[upper].distance_to(wrist) / arm_length(side) - 0.88
	if over > 0.0:
		var want: Vector3 = (wrist - joint[shoulder]).normalized()
		var axis: Vector3 = collar.cross(want)
		if axis.length_squared() > 1e-8:
			var swing := Basis(axis.normalized(), minf(over * 3.0, 0.3))
			turn[shoulder] = swing * turn[shoulder]
			joint[upper] = joint[shoulder] + swing * collar
	# Elbows up and out; they drop in when tucked.
	var raise: float = 0.3 + 0.35 * intent.climb - 0.25 * maxf(intent.upright, 0.0) + 0.12 * maxf(-intent.upright, 0.0)
	# Bars near shoulder height: the elbows hang below the shoulders instead of sticking up like wings.
	var drop: float = (joint[upper].y - wrist.y) / size
	raise -= 1.3 * smoothstep(0.42, 0.12, drop)
	raise += 0.2 * intent.press * (1.0 - 0.75 * intent.stand)
	# Folded far, high elbows would look like wings.
	raise -= 6.0 * maxf(intent.tilt, 0.0) * intent.stand
	# Outside elbow high through a fast corner.
	raise += 0.6 * clampf(-intent.corner * s, 0.0, 1.0)
	# Elbows out to wrestle the bars through a save, the outside one most.
	raise += absf(_save) * (0.5 if _save * s < 0.0 else 0.25)
	var pole: Vector3 = turn[UPPER_CHEST] * Vector3(s * 1.0, lerpf(raise, -0.45, intent.tuck), 0.35 + s * intent.bias * 0.12)
	# The arm left holding on while the other one strikes keeps its elbow out as the trunk turns away.
	pole.x = s * maxf(s * pole.x, 0.4 + 0.7 * intent.strike_hand[1 - side])
	pole = pole.lerp(Vector3(s * 0.45, -1.0, 0.3), intent.elbow_drop[side])
	_two_bone(upper, lower, hand, wrist, pole, Vector3.BACK)


func _leg(side: int, s: float, ankle: Vector3, mounts: Mounts, out: float, grip: float, kick: float = 0.0) -> void:
	var upper: int = L_UPPER_LEG + side
	var lower: int = L_LOWER_LEG + side
	var socket: Vector3 = joint[upper]
	var a: float = rest[upper].distance_to(rest[lower])
	var b: float = rest[lower].distance_to(rest[L_FOOT + side])
	var to: Vector3 = ankle - socket
	var d: float = clampf(to.length(), absf(a - b) + 0.01, (a + b) * 0.999)
	var u: Vector3 = to.normalized()
	var along: float = (a * a + d * d - b * b) / (2.0 * d)
	var radius: float = sqrt(maxf(a * a - along * along, 0.0))
	var centre: Vector3 = socket + u * along
	var ahead: Vector3 = Vector3(0.0, 0.35, -1.0)
	ahead = (ahead - u * ahead.dot(u)).normalized()
	var sideways: Vector3 = ahead.cross(u).normalized()
	if sideways.x * s < 0.0:
		sideways = -sideways
	# Pick the point on the knee's circle that touches the tank.
	var want: float = s * (mounts.knee_width + 0.1 * out - 0.02 * grip)
	var sine: float = 0.0
	if radius > 0.02 and absf(sideways.x) > 0.2:
		sine = clampf((want - centre.x - radius * ahead.x) / (radius * sideways.x), -0.45, 0.75)
	var pole: Vector3 = ahead * sqrt(1.0 - sine * sine) + sideways * sine
	# A kicking knee comes up and leads, clear of the tank.
	if kick > 0.0:
		pole = pole.lerp(Vector3(s * 0.15, 0.8, -0.6), kick).normalized()
	_two_bone(upper, lower, L_FOOT + side, ankle, pole, Vector3.FORWARD)


## Analytic two bone reach. pole says which way the middle joint points; rest_pole is that
## direction in the rest pose, which fixes the twist of both bones.
func _two_bone(upper: int, lower: int, end: int, target: Vector3, pole: Vector3, rest_pole: Vector3) -> void:
	var from: Vector3 = joint[upper]
	var a: float = rest[upper].distance_to(rest[lower])
	var b: float = rest[lower].distance_to(rest[end])
	var to: Vector3 = target - from
	var d: float = clampf(to.length(), absf(a - b) + 0.01, (a + b) * 0.999)
	var u: Vector3 = to.normalized()
	var p: Vector3 = (pole - u * pole.dot(u)).normalized()
	var cosine: float = clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	joint[lower] = from + (u * cosine + p * sqrt(1.0 - cosine * cosine)) * a
	joint[end] = from + u * d
	# The bend plane's normal fixes the twist and stays well defined when the limb is straight.
	var normal: Vector3 = p.cross(u)
	turn[upper] = _align(rest[lower] - rest[upper], rest_pole.cross(rest[end] - rest[upper]),
			joint[lower] - from, normal)
	turn[lower] = _align(rest[end] - rest[lower], rest_pole.cross(rest[end] - rest[upper]),
			joint[end] - joint[lower], normal)


## Rotation taking direction a (with secondary b) onto direction c (with secondary d).
static func _align(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> Basis:
	return _frame(c, d) * _frame(a, b).transposed()


static func _frame(x: Vector3, hint: Vector3) -> Basis:
	var u: Vector3 = x.normalized()
	var w: Vector3 = u.cross(hint)
	if w.length_squared() < 1e-10:
		var fallback: Vector3 = Vector3.UP if absf(u.y) < 0.9 else Vector3.RIGHT
		w = u.cross(fallback)
	w = w.normalized()
	return Basis(u, w.cross(u), w)


## Eyes on the road: the head stays near level and turns into the corner.
func _head(intent: Intent) -> void:
	var up: Vector3 = (turn[UPPER_CHEST] * Vector3.UP).lerp(intent.world_up, 0.85).normalized()
	var ahead: Vector3 = Basis(up, -intent.look) * Vector3.FORWARD
	ahead = (ahead - up * ahead.dot(up)).normalized()
	ahead = ahead.rotated(ahead.cross(up).normalized(), -0.12)
	var x: Vector3 = ahead.cross(up).normalized()
	var wanted := Basis(x, x.cross(ahead), -ahead).orthonormalized()
	# A neck only goes so far.
	var chest: Quaternion = turn[UPPER_CHEST].get_rotation_quaternion()
	var head: Quaternion = wanted.get_rotation_quaternion()
	var angle: float = chest.angle_to(head)
	if angle > 1.15:
		head = chest.slerp(head, 1.15 / angle)
	turn[NECK] = Basis(chest.slerp(head, 0.5))
	turn[HEAD] = Basis(head)
	joint[HEAD] = joint[NECK] + turn[NECK] * (rest[HEAD] - rest[NECK])


func _measure_hands() -> void:
	_fingers.clear()
	for side: int in 2:
		var prefix: String = "Left" if side == 0 else "Right"
		var s: float = -1.0 if side == 0 else 1.0
		var wrist: Vector3 = rest[L_HAND + side]
		var along: Vector3 = (wrist - rest[L_LOWER_ARM + side]).normalized()
		var middle: int = skeleton.find_bone(prefix + "MiddleProximal")
		var index: int = skeleton.find_bone(prefix + "IndexProximal")
		var little: int = skeleton.find_bone(prefix + "LittleProximal")
		var across: Vector3 = Vector3.BACK
		if middle >= 0:
			along = (_figure_rest(middle) - wrist).normalized()
		if index >= 0 and little >= 0:
			across = (_figure_rest(little) - _figure_rest(index)).normalized()
		across = (across - along * across.dot(along)).normalized()
		var palm: Vector3 = along.cross(across) * s
		_finger_frame[side] = Basis(along, palm, along.cross(palm))
		var hand: float = wrist.distance_to(rest[L_LOWER_ARM + side]) * 0.35 if middle < 0 else _figure_rest(middle).distance_to(wrist)
		_palm[side] = (along * GRIP_ALONG + palm * GRIP_UNDER) * hand
		for finger: String in ["Index", "Middle", "Ring", "Little"]:
			_curl(side, prefix + finger, ["Proximal", "Intermediate", "Distal"], CURL, palm, Vector3.ZERO)
		_curl(side, prefix + "Thumb", ["Metacarpal", "Proximal", "Distal"], THUMB_CURL, palm, along)


func _curl(side: int, finger: String, parts: Array, angles: Array[float], palm: Vector3, extra: Vector3) -> void:
	var direction := Vector3.ZERO
	for i: int in 3:
		var bone: int = skeleton.find_bone(finger + String(parts[i]))
		if bone < 0:
			continue
		var global_rest: Basis = (to_figure.basis * skeleton.get_bone_global_rest(bone).basis).orthonormalized()
		if direction == Vector3.ZERO:
			var next: int = skeleton.find_bone(finger + String(parts[mini(i + 1, 2)]))
			direction = (_figure_rest(next) - _figure_rest(bone)).normalized() if next >= 0 and next != bone else extra
		var axis: Vector3 = (direction + extra * 0.6).normalized().cross(palm).normalized()
		if axis.length_squared() < 0.5:
			continue
		var local: Quaternion = skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var bend: Quaternion = (global_rest.transposed() * Basis(axis, angles[i]) * global_rest).get_rotation_quaternion()
		_fingers.append([bone, local * bend, local, side, finger.ends_with("Index") or finger.ends_with("Middle"), i])


func _figure_rest(bone: int) -> Vector3:
	return to_figure * skeleton.get_bone_global_rest(bone).origin


func _measure_feet() -> void:
	for side: int in 2:
		var ankle: Vector3 = rest[L_FOOT + side]
		var toes: int = skeleton.find_bone(("Left" if side == 0 else "Right") + "Toes")
		var ball: float = ankle.z - 0.12 if toes < 0 else lerpf(ankle.z, _figure_rest(toes).z, 0.7)
		# The soles stand on y = 0 in the rest pose.
		_sole[side] = Vector3(0.0, -ankle.y, ball - ankle.z)
