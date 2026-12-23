extends RefCounted
## Stand-in skeletons with Godot bone names and any proportions, for the rider motion tests.


## Rest joint positions of a rig facing -Z. "apose" hangs the arms; "twisted" gives every bone odd axes.
static func make(size: float = 1.0, thigh: float = 0.43, shin: float = 0.40, hip_width: float = 0.095,
		apose: bool = false, twisted: bool = false) -> Skeleton3D:
	var ankle: float = 0.11
	var hip: float = ankle + shin + thigh
	var at: Dictionary = {
		"Hips": Vector3(0, hip + 0.03, 0), "Spine": Vector3(0, hip + 0.13, 0), "Chest": Vector3(0, hip + 0.25, 0),
		"UpperChest": Vector3(0, hip + 0.37, 0), "Neck": Vector3(0, hip + 0.55, 0), "Head": Vector3(0, hip + 0.65, 0),
	}
	for side: String in ["Left", "Right"]:
		var s: float = -1.0 if side == "Left" else 1.0
		var shoulder: Vector3 = Vector3(s * 0.18, hip + 0.50, 0)
		var arm: Vector3 = Vector3(s * 0.7, -0.7, 0).normalized() if apose else Vector3(s, 0, 0)
		at[side + "Shoulder"] = Vector3(s * 0.03, hip + 0.50, 0)
		at[side + "UpperArm"] = shoulder
		at[side + "LowerArm"] = shoulder + arm * 0.29
		at[side + "Hand"] = shoulder + arm * 0.55
		at[side + "IndexProximal"] = shoulder + arm * 0.64
		at[side + "UpperLeg"] = Vector3(s * hip_width, hip, 0)
		at[side + "LowerLeg"] = Vector3(s * hip_width, ankle + shin, 0)
		at[side + "Foot"] = Vector3(s * hip_width, ankle, 0)
		at[side + "Toes"] = Vector3(s * hip_width, 0.035, -0.13)
	var skeleton: Skeleton3D = Skeleton3D.new()
	var names: Array = []
	var parents: Array = []
	for i: int in RiderMotion.BONES.size():
		names.append(String(RiderMotion.BONES[i]))
		parents.append(RiderMotion.PARENTS[i])
	for side: String in ["Left", "Right"]:
		names.append(side + "IndexProximal")
		parents.append(names.find(side + "Hand"))
	var globals: Array[Transform3D] = []
	for i: int in names.size():
		var basis: Basis = Basis(Vector3(1, 2, 3).normalized(), 0.7 * i) if twisted else Basis.IDENTITY
		globals.append(Transform3D(basis, at[names[i]] * size))
		skeleton.add_bone(names[i])
		var above: Transform3D = Transform3D.IDENTITY
		if parents[i] >= 0:
			skeleton.set_bone_parent(i, parents[i])
			above = globals[parents[i]]
		skeleton.set_bone_rest(i, above.affine_inverse() * globals[i])
	skeleton.reset_bone_poses()
	return skeleton


static func globals_of(skeleton: Skeleton3D, pose: Array[Transform3D]) -> Dictionary:
	var out: Dictionary = {}
	var by_index: Array[Transform3D] = []
	for i: int in pose.size():
		var up: int = skeleton.get_bone_parent(i)
		assert(up < i)
		by_index.append(by_index[up] * pose[i] if up >= 0 else pose[i])
		out[StringName(skeleton.get_bone_name(i))] = by_index[i]
	return out
