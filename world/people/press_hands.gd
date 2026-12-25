class_name PressHands
extends FoodHands
## A hand laid flat on a wound: one's own, or somebody else's.

const LIES: float = 0.028 ## m from the middle of the hand to its skin


## at_: the place, skin: which way it faces; both in the person's space.
func lay_on(side: int, at_: Vector3, skin: Vector3, weight: float) -> void:
	var out: float = side * 2.0 - 1.0
	var limb: Array = ARMS[side]
	var from: Vector3 = (_whole[["LeftShoulder", "RightShoulder"][side]] as Transform3D) * (_rest[limb[0]][4] as Vector3)
	# The palm lies on it, the fingers go on the way the arm comes, along the skin.
	var fingers: Vector3 = (at_ - from).normalized() + Vector3(-0.8 * out, 0.0, 0.0)
	fingers = fingers - skin * fingers.dot(skin)
	fingers = fingers.normalized() if fingers.length() > 0.05 else Vector3(-out, 0.0, 0.0)
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	reach(limb, at_ + skin * LIES - fingers * GRIP * 0.75, Vector3(1.0 * out, -0.55, 0.15))
	hand(side, fingers, -skin)
	share_twist(side)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
	_curled[side] = -1.0
	curl(side, lerpf(HandLife.HANGS, 0.26, weight))
