class_name RiderCorrectives
extends SkeletonModifier3D
## Holds the rider's shoulders, elbows, hips and knees full as they bend, and lets the chest breathe.
##
## Runs after whatever poses the skeleton. RiderLook.apply_to adds one to each rider; set `active`
## to false on distant riders to save the work.

## The bends the blend shapes were made for. Must match assets/rider/build_rider.py.
const ELBOW_REF: float = 1.91986 # 110 degrees
const KNEE_REF: float = 1.91986
const HIP_REF: float = 1.5708 # 90 degrees
const SHOULDER_DIR := Vector3(0.35, -0.68, -0.65)

@export var breaths_per_minute: float = 16.0
@export_range(0.0, 1.0) var breath_depth: float = 1.0

var _meshes: Array[MeshInstance3D] = []
var _time: float = 0.0


func _process_modification_with_delta(delta: float) -> void:
	_time += delta
	refresh()


## Sets every blend shape from the current pose.
func refresh() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if _meshes.is_empty():
		for child: Node in skeleton.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).get_blend_shape_count() > 0:
				_meshes.append(child)
	var breath: float = breath_depth * (0.5 - 0.5 * cos(_time * TAU * breaths_per_minute / 60.0))
	_put(&"breathe", breath)
	for side: String in ["Left", "Right"]:
		var short: String = side[0]
		var s: float = -1.0 if side == "Left" else 1.0
		_put(StringName("flex_elbow_" + short),
				_bend(skeleton, side + "UpperArm", side + "LowerArm", side + "Hand") / ELBOW_REF)
		_put(StringName("flex_knee_" + short),
				_bend(skeleton, side + "UpperLeg", side + "LowerLeg", side + "Foot") / KNEE_REF)
		_put(StringName("flex_hip_" + short), _hip(skeleton, side) / HIP_REF)
		_put(StringName("flex_shoulder_" + short), _shoulder(skeleton, side, s))


func _put(shape: StringName, value: float) -> void:
	for mesh: MeshInstance3D in _meshes:
		var i: int = mesh.find_blend_shape_by_name(shape)
		if i >= 0:
			mesh.set_blend_shape_value(i, clampf(value, 0.0, 1.0))


## How much further a joint is bent than at rest, radians.
func _bend(skeleton: Skeleton3D, a: String, b: String, c: String) -> float:
	var ia: int = skeleton.find_bone(a)
	var ib: int = skeleton.find_bone(b)
	var ic: int = skeleton.find_bone(c)
	var now: float = _angle(skeleton.get_bone_global_pose(ia).origin, skeleton.get_bone_global_pose(ib).origin,
			skeleton.get_bone_global_pose(ic).origin)
	var rest: float = _angle(skeleton.get_bone_global_rest(ia).origin, skeleton.get_bone_global_rest(ib).origin,
			skeleton.get_bone_global_rest(ic).origin)
	return maxf(now - rest, 0.0)


func _angle(a: Vector3, b: Vector3, c: Vector3) -> float:
	return (b - a).angle_to(c - b)


## Direction of a limb bone as seen by its anchor bone, in rest-pose axes.
func _direction(skeleton: Skeleton3D, anchor: String, from: String, to: String) -> Vector3:
	var i: int = skeleton.find_bone(anchor)
	var turned: Basis = skeleton.get_bone_global_pose(i).basis.orthonormalized() \
			* skeleton.get_bone_global_rest(i).basis.orthonormalized().inverse()
	var limb: Vector3 = skeleton.get_bone_global_pose(skeleton.find_bone(to)).origin \
			- skeleton.get_bone_global_pose(skeleton.find_bone(from)).origin
	return (turned.inverse() * limb).normalized()


## Forward swing of the thigh against the pelvis.
func _hip(skeleton: Skeleton3D, side: String) -> float:
	var d: Vector3 = _direction(skeleton, "Hips", side + "UpperLeg", side + "LowerLeg")
	var rest: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone(side + "LowerLeg")).origin \
			- skeleton.get_bone_global_rest(skeleton.find_bone(side + "UpperLeg")).origin
	return maxf(atan2(-d.z, -d.y) - atan2(-rest.z, -rest.y), 0.0)


func _shoulder(skeleton: Skeleton3D, side: String, s: float) -> float:
	var d: Vector3 = _direction(skeleton, "UpperChest", side + "UpperArm", side + "LowerArm")
	var out := Vector3(s, 0, 0)
	var target: Vector3 = Vector3(s * SHOULDER_DIR.x, SHOULDER_DIR.y, SHOULDER_DIR.z).normalized()
	if out.angle_to(d) < 0.01:
		return 0.0
	# Only as much as the arm has swung toward the riding reach.
	var share: float = maxf(out.cross(d).normalized().dot(out.cross(target).normalized()), 0.0)
	return out.angle_to(d) / out.angle_to(target) * share
