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

## Each rider has its own skeleton and several meshes for different viewing distances.
## Resolve names once and keep every mesh ready for a detail switch.
class Shape extends RefCounted:
	var meshes: Array[MeshInstance3D] = []
	var indices := PackedInt32Array()

	func _init(skeleton: Skeleton3D, shape: StringName) -> void:
		for child: Node in skeleton.get_children():
			var mesh := child as MeshInstance3D
			if mesh == null or mesh.get_blend_shape_count() == 0:
				continue
			var index: int = mesh.find_blend_shape_by_name(shape)
			if index >= 0:
				meshes.append(mesh)
				indices.append(index)

	func put(value: float) -> void:
		var weight: float = clampf(value, 0.0, 1.0)
		for i: int in meshes.size():
			meshes[i].set_blend_shape_value(indices[i], weight)


class Limb extends RefCounted:
	var upper: int
	var lower: int
	var tip: int
	var rest_bend: float
	var rest_swing: float
	var bend: Shape
	var swing: Shape

	func _init(skeleton: Skeleton3D, side: String, arm: bool) -> void:
		var limb: String = "Arm" if arm else "Leg"
		upper = skeleton.find_bone(side + "Upper" + limb)
		lower = skeleton.find_bone(side + "Lower" + limb)
		tip = skeleton.find_bone(side + ("Hand" if arm else "Foot"))
		bend = Shape.new(skeleton, StringName(("flex_elbow_" if arm else "flex_knee_") + side[0]))
		swing = Shape.new(skeleton, StringName(("flex_shoulder_" if arm else "flex_hip_") + side[0]))
		if upper < 0 or lower < 0 or tip < 0:
			return
		var a: Vector3 = skeleton.get_bone_global_rest(upper).origin
		var b: Vector3 = skeleton.get_bone_global_rest(lower).origin
		var c: Vector3 = skeleton.get_bone_global_rest(tip).origin
		rest_bend = (b - a).angle_to(c - b)
		rest_swing = atan2(a.z - b.z, a.y - b.y)

	func update(skeleton: Skeleton3D, into_rest: Basis, reference: float) -> Vector3:
		if upper < 0 or lower < 0 or tip < 0:
			return Vector3.ZERO
		var a: Vector3 = skeleton.get_bone_global_pose(upper).origin
		var b: Vector3 = skeleton.get_bone_global_pose(lower).origin
		var c: Vector3 = skeleton.get_bone_global_pose(tip).origin
		bend.put(((b - a).angle_to(c - b) - rest_bend) / reference)
		return (into_rest * (b - a)).normalized()


var _breath: Shape
var _arms: Array[Limb] = []
var _legs: Array[Limb] = []
var _hips: int
var _chest: int
var _time: float = 0.0


func _process_modification_with_delta(delta: float) -> void:
	_time += delta
	refresh()


func _bind_rig(skeleton: Skeleton3D) -> void:
	_breath = Shape.new(skeleton, &"breathe")
	_hips = skeleton.find_bone("Hips")
	_chest = skeleton.find_bone("UpperChest")
	for side: String in ["Left", "Right"]:
		_arms.append(Limb.new(skeleton, side, true))
		_legs.append(Limb.new(skeleton, side, false))


## Sets every blend shape from the current pose.
func refresh() -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if _breath == null:
		_bind_rig(skeleton)
	_breath.put(breath_depth * (0.5 - 0.5 * cos(_time * TAU * breaths_per_minute / 60.0)))
	if _hips < 0 or _chest < 0:
		return
	var pelvis: Basis = _into_rest(skeleton, _hips)
	var torso: Basis = _into_rest(skeleton, _chest)
	for i: int in 2:
		var leg: Limb = _legs[i]
		var thigh: Vector3 = leg.update(skeleton, pelvis, KNEE_REF)
		if thigh.length_squared() > 0.0:
			leg.swing.put((atan2(-thigh.z, -thigh.y) - leg.rest_swing) / HIP_REF)
		var arm: Limb = _arms[i]
		var reach: Vector3 = arm.update(skeleton, torso, ELBOW_REF)
		if reach.length_squared() > 0.0:
			arm.swing.put(_shoulder(reach, -1.0 if i == 0 else 1.0))


func _into_rest(skeleton: Skeleton3D, anchor: int) -> Basis:
	var turned: Basis = skeleton.get_bone_global_pose(anchor).basis.orthonormalized() \
			* skeleton.get_bone_global_rest(anchor).basis.orthonormalized().inverse()
	return turned.inverse()


func _shoulder(d: Vector3, s: float) -> float:
	var out := Vector3(s, 0, 0)
	var target: Vector3 = Vector3(s * SHOULDER_DIR.x, SHOULDER_DIR.y, SHOULDER_DIR.z).normalized()
	var angle: float = out.angle_to(d)
	if angle < 0.01:
		return 0.0
	# Only as much as the arm has swung toward the riding reach.
	var share: float = maxf(out.cross(d).normalized().dot(out.cross(target).normalized()), 0.0)
	return angle / out.angle_to(target) * share
