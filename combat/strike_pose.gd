class_name StrikePose
extends RefCounted
## What a fighter's state does to the rider's body, laid over the riding pose for one solve and
## taken off again. The motion clips of a punch and a kick were filmed standing up, so on a bike
## both are posed by hand: one hand or one foot leaves the machine, the trunk and head go with it.
## Everything is in figure space, which is the bike's space.

const FOLLOW: float = 38.0 ## 1/s, how closely the body follows the move
const LET_GO: float = 14.0 ## 1/s, more slowly when a move is cut short
const MOST_SLIDE: float = 0.14 ## m the hips go across the seat for a kick
## Trunk movement for a blow to the right, as bend, turn right, tip right; mirrored for the left.
const PUNCH_COCKED: Vector3 = Vector3(0.0, -0.18, -0.12)
const PUNCH_OUT: Vector3 = Vector3(0.10, 0.22, 0.30)
const KICK_COCKED: Vector3 = Vector3(0.0, -0.10, -0.08)
const KICK_OUT: Vector3 = Vector3(-0.05, 0.14, 0.16)
const SHOVE_COCKED: Vector3 = Vector3(0.0, 0.0, -0.10)
const SHOVE_OUT: Vector3 = Vector3(0.08, 0.14, 0.30)
const GUARD: Vector3 = Vector3(0.08, 0.0, -0.06)

var fighter: Fighter

var _side: int = 1
var _move: int = -1 ## which move the positions below belong to
var _hand: float = 0.0 ## 0 on the grip, 1 free
var _foot: float = 0.0
var _hand_at: Vector3 = Vector3.ZERO
var _foot_at: Vector3 = Vector3.ZERO
var _sway: Vector3 = Vector3.ZERO
var _drop: float = 0.0 ## elbow hanging below the hand
var _open: float = 0.0 ## 1 for a flat pushing hand instead of a fist
var _aim: Vector3 = Vector3.ZERO
var _has_aim: bool = false
var _face: float = 0.0
var _toward: Vector3 = Vector3.RIGHT
var _slide: float = 0.0
var _saved: Array = []


func _init(p_fighter: Fighter) -> void:
	fighter = p_fighter


func reset() -> void:
	_slide = 0.0
	_face = 0.0
	_hand = 0.0
	_foot = 0.0
	_sway = Vector3.ZERO
	_move = -1
	_has_aim = false


## Whether no blow has a hand or foot off the bike just now.
func idle() -> bool:
	return _saved.is_empty()


## Changes intent for this solve. Call restore() after it.
func apply(intent: RiderPose.Intent, mounts: RiderPose.Mounts, pose: RiderPose, figure_at: Transform3D,
		delta: float) -> void:
	_saved = []
	if not is_instance_valid(fighter):
		return
	var state: Fighter.State = fighter.state
	var move: int = -1
	var hand: float = 0.0
	var foot: float = 0.0
	var sway := Vector3.ZERO
	if state != Fighter.State.IDLE:
		if fighter.side != _side or _move < 0:
			_side = fighter.side
		move = RiderInput.Attack.NONE if state == Fighter.State.BLOCKING else fighter.kind
	var s: float = _side
	var i: int = 0 if _side < 0 else 1
	var size: float = pose.size
	var kicking: bool = fighter.kind == RiderInput.Attack.KICK
	var root: int = (RiderPose.L_UPPER_LEG if kicking else RiderPose.L_UPPER_ARM) + i
	# Follow the target until the limb is on its way back, then draw in from where it was.
	if state == Fighter.State.WIND_UP or state == Fighter.State.STRIKE:
		var aim: Variant = fighter.touch_point(figure_at * pose.joint[root])
		_has_aim = aim != null
		if _has_aim:
			_aim = figure_at.affine_inverse() * (aim as Vector3)

	var hand_at: Vector3 = _hand_at
	var foot_at: Vector3 = _foot_at
	var drop: float = 0.0
	var open: float = 0.0
	var face: float = 0.0
	var toward: Vector3 = _toward
	var slide: float = 0.0
	var arriving: float = 0.0 ## 1 once the limb has to be exactly where it is aimed
	if state == Fighter.State.BLOCKING:
		var shoulder: Vector3 = pose.joint[RiderPose.L_UPPER_ARM + i]
		# Forearm upright beside the head.
		hand = 1.0
		hand_at = shoulder + Vector3(s * 0.17, 0.17, -0.24) * size
		sway = GUARD
		drop = 1.0
	elif state != Fighter.State.IDLE:
		var u: float = clampf(fighter.state_time / maxf(fighter.duration(), 0.001), 0.0, 1.0)
		var off: float = 1.0 ## how far off the machine
		var out: float = 0.0 ## 0 drawn back, 1 full stretch
		if state == Fighter.State.WIND_UP:
			off = smoothstep(0.0, 1.0, u)
		elif state == Fighter.State.STRIKE:
			# Fast out, and fully there at the moment the blow is decided.
			arriving = minf(u / maxf(fighter.land_share(), 0.01), 1.0)
			out = smoothstep(0.0, 1.0, arriving)
		else:
			# Slower back: draw the limb in first, then put it back where it belongs.
			out = 1.0 - smoothstep(0.0, 0.55, u)
			off = 1.0 - smoothstep(0.3, 1.0, u)
		if kicking:
			foot = off
			var socket: Vector3 = pose.joint[root]
			var cocked: Vector3 = mounts.pegs[i] + Vector3(s * 0.17, 0.30, 0.0) * size
			var spot: Vector3 = _aim
			if not _has_aim:
				spot = socket + Vector3(s, -0.35, -0.12).normalized() * (pose.leg_length(i) + 0.06)
			toward = (spot - socket).normalized()
			# What the leg cannot reach from the middle of the seat, the hips slide across for.
			var short: float = (spot - (socket - Vector3(_slide, 0.0, 0.0))).length() - pose.leg_length(i) * 0.95 - 0.08 * size
			slide = s * clampf(short + 0.04, 0.0, MOST_SLIDE * size) * out
			foot_at = cocked.lerp(spot, out)
			face = out
			sway = KICK_COCKED.lerp(KICK_OUT, out) * off
		else:
			hand = off
			var shoulder: Vector3 = pose.joint[root]
			var shove: bool = fighter.kind == RiderInput.Attack.SHOVE
			var cocked: Vector3 = shoulder + Vector3(s * 0.02, -0.13, -0.24) * size
			var spot: Vector3 = _aim
			if not _has_aim:
				spot = shoulder + Vector3(s, -0.08, -0.25).normalized() * (pose.arm_length(i) + 0.06 * size)
			hand_at = cocked.lerp(spot, out)
			drop = 0.8 * (1.0 - out)
			open = 1.0 if shove else 0.0
			sway = (SHOVE_COCKED.lerp(SHOVE_OUT, out) if shove else PUNCH_COCKED.lerp(PUNCH_OUT, out)) * off
	sway = Vector3(sway.x, sway.y * s, sway.z * s)

	var follow: float = 1.0 - exp(-FOLLOW * delta)
	follow = lerpf(follow, 1.0, arriving)
	var release: float = 1.0 - exp(-LET_GO * delta)
	var rate: float = release if state == Fighter.State.IDLE else follow
	# A new move starts where the body is, not where the last one ended.
	if move >= 0 and move != _move:
		if _foot < 0.01:
			_foot_at = foot_at
		if _hand < 0.01:
			_hand_at = hand_at
		_move = move
	elif move < 0 and _hand < 0.001 and _foot < 0.001:
		_move = -1
	_hand = lerpf(_hand, hand, rate)
	_foot = lerpf(_foot, foot, rate)
	_hand_at = _hand_at.lerp(hand_at, follow)
	_foot_at = _foot_at.lerp(foot_at, follow)
	_sway = _sway.lerp(sway, rate)
	_drop = lerpf(_drop, drop, follow)
	_open = lerpf(_open, open, follow)
	_face = lerpf(_face, face, rate)
	_toward = toward
	_slide = lerpf(_slide, slide, rate)
	if _hand < 0.001 and _foot < 0.001:
		return

	_saved = [intent.stand, intent.look, intent.sway, intent.hand_free, intent.hand_at[0], intent.hand_at[1],
			intent.foot_free, intent.foot_at[0], intent.foot_at[1]]
	intent.sole_face = _face
	intent.sole_to = _toward
	intent.hip_slide = _slide
	var most: float = maxf(_hand, _foot)
	# Whatever else is going on, the other hand stays on the grip.
	intent.hand_free[1 - i] *= 1.0 - most
	intent.hand_free[i] = lerpf(intent.hand_free[i], 1.0, _hand)
	intent.hand_at[i] = _hand_at
	intent.strike_hand[i] = _hand
	intent.open_hand = _open
	intent.elbow_drop[i] = _drop * _hand
	intent.foot_free[i] = _foot
	intent.foot_at[i] = _foot_at
	intent.strike_foot[i] = _foot
	intent.stand = maxf(intent.stand, 0.45 * _foot)
	intent.look = lerpf(intent.look, s * 1.05, most)
	intent.sway += _sway


func restore(intent: RiderPose.Intent) -> void:
	if _saved.is_empty():
		return
	intent.stand = _saved[0]
	intent.look = _saved[1]
	intent.sway = _saved[2]
	intent.hand_free = _saved[3]
	intent.hand_at[0] = _saved[4]
	intent.hand_at[1] = _saved[5]
	intent.foot_free = _saved[6]
	intent.foot_at[0] = _saved[7]
	intent.foot_at[1] = _saved[8]
	intent.strike_hand = Vector2.ZERO
	intent.strike_foot = Vector2.ZERO
	intent.elbow_drop = Vector2.ZERO
	intent.open_hand = 0.0
	intent.sole_face = 0.0
	intent.hip_slide = 0.0
	_saved = []
