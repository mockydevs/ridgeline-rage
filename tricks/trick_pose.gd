class_name TrickPose
extends RefCounted
## A trick's key pose laid over the riding pose for one solve and taken off again, as StrikePose does
## for blows. Hands and feet leave their grips and pegs by the trick's offsets, in the bike's space.

const FOLLOW: float = 24.0 ## 1/s
const LET_GO_AT: float = 0.06 ## m off the grip or peg by which the limb no longer belongs to it

var want: Dictionary = {} ## TrickEngine.active_pose(), or empty

var _hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## off the grips, m
var _feet: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## off the pegs, m
var _hips: Vector3 = Vector3.ZERO
var _sway: Vector3 = Vector3.ZERO ## bend, turn, tip
var _saved: Array = []


func reset() -> void:
	want = {}
	_hands = [Vector3.ZERO, Vector3.ZERO]
	_feet = [Vector3.ZERO, Vector3.ZERO]
	_hips = Vector3.ZERO
	_sway = Vector3.ZERO


## Whether any of the rider is off the machine now.
func busy() -> bool:
	for off: Vector3 in [_hands[0], _hands[1], _feet[0], _feet[1], _hips, _sway]:
		if off.length() > 0.004:
			return true
	return false


## Changes intent for this solve. Call restore() after it.
func apply(intent: RiderPose.Intent, mounts: RiderPose.Mounts, size: float, delta: float) -> void:
	_saved = []
	var follow: float = 1.0 - exp(-FOLLOW * delta)
	_hands[0] = _hands[0].lerp(_offset(&"left_hand"), follow)
	_hands[1] = _hands[1].lerp(_offset(&"right_hand"), follow)
	_feet[0] = _feet[0].lerp(_offset(&"left_foot"), follow)
	_feet[1] = _feet[1].lerp(_offset(&"right_foot"), follow)
	_hips = _hips.lerp(_offset(&"pelvis_offset"), follow)
	_sway = _sway.lerp(Vector3(deg_to_rad(float(want.get(&"torso_pitch_deg", 0.0))), 0.0,
			deg_to_rad(float(want.get(&"torso_roll_deg", 0.0)))), follow)
	if not busy():
		return
	_saved = [intent.stand, intent.sway, intent.hand_free, intent.hand_at[0], intent.hand_at[1],
			intent.foot_free, intent.foot_at[0], intent.foot_at[1], intent.absorb]
	intent.sway += _sway
	intent.hip_slide = _hips.x * size
	intent.absorb += _hips.y * size
	intent.open_hand = 1.0
	for side: int in 2:
		var hand: float = smoothstep(0.0, LET_GO_AT, _hands[side].length())
		if hand > 0.0:
			intent.hand_free[side] = lerpf(intent.hand_free[side], 1.0, hand)
			intent.hand_at[side] = mounts.grips[side].origin + _hands[side] * size
			intent.strike_hand[side] = hand
		var foot: float = smoothstep(0.0, LET_GO_AT, _feet[side].length())
		if foot > 0.0:
			intent.foot_free[side] = foot
			intent.foot_at[side] = mounts.pegs[side] + _feet[side] * size
			intent.strike_foot[side] = foot


func restore(intent: RiderPose.Intent) -> void:
	if _saved.is_empty():
		return
	intent.stand = _saved[0]
	intent.sway = _saved[1]
	intent.hand_free = _saved[2]
	intent.hand_at[0] = _saved[3]
	intent.hand_at[1] = _saved[4]
	intent.foot_free = _saved[5]
	intent.foot_at[0] = _saved[6]
	intent.foot_at[1] = _saved[7]
	intent.absorb = _saved[8]
	intent.hip_slide = 0.0
	intent.open_hand = 0.0
	intent.strike_hand = Vector2.ZERO
	intent.strike_foot = Vector2.ZERO


func _offset(key: StringName) -> Vector3:
	return want.get(key, Vector3.ZERO)
