class_name Climber
extends Poser
## What getting into a car and onto a motorbike have in common: a path through time, limbs of a body that is
## turned, and going over from one figure's pose to another's.


## A smooth way through points at given times: [[s, Vector3], ...].
static func way(points: Array, t: float) -> Vector3:
	if t <= points[0][0]:
		return points[0][1]
	for i: int in points.size() - 1:
		if t < points[i + 1][0]:
			var a: Array = points[i]
			var b: Array = points[i + 1]
			var span: float = b[0] - a[0]
			var before: Array = points[maxi(i - 1, 0)]
			var after: Array = points[mini(i + 2, points.size() - 1)]
			var from: Vector3 = (b[1] - before[1]) / (b[0] - before[0]) * span if i > 0 else Vector3.ZERO
			var to: Vector3 = (after[1] - a[1]) / (after[0] - a[0]) * span if i + 2 < points.size() else Vector3.ZERO
			var u: float = (t - a[0]) / span
			var uu: float = u * u
			var uuu: float = uu * u
			return a[1] * (2.0 * uuu - 3.0 * uu + 1.0) + from * (uuu - 2.0 * uu + u) + b[1] * (3.0 * uu - 2.0 * uuu) + to * (uuu - uu)
	return points[-1][1]


## The pose of another figure with the same bones, its hips where they are in this person's space.
func taken(from: Skeleton3D) -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for i: int in from.get_bone_count():
		all.append(from.get_bone_pose(i))
	if from != skeleton:
		var hips: int = skeleton.find_bone("Hips")
		all[hips] = person.global_transform.affine_inverse() * from.global_transform * all[hips]
	return all


## Leads the pose over to another one of the same skeleton.
func mix(other: Array[Transform3D], share: float) -> void:
	for i: int in other.size():
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp(other[i].basis.get_rotation_quaternion(), share))
	var hips: int = skeleton.find_bone("Hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips).lerp(other[hips].origin, share))


## reach() turns a limb the shortest way from how it lies in somebody who faces forwards. Whoever is turned
## has it turned with them.
func limb_turned(limb: Array, body: Basis) -> void:
	var runs: Array[Vector3] = [(at(limb[1]) - at(limb[0])).normalized(), (at(limb[2]) - at(limb[1])).normalized()]
	for i: int in 2:
		var lies: Vector3 = ((_rest[limb[i + 1]][2] as Transform3D).origin - (_rest[limb[i]][2] as Transform3D).origin).normalized()
		turn(limb[i], body * Basis(Quaternion(lies, body.inverse() * runs[i])))
	turn_with(limb[2])


## How a bone is turned from its rest.
func turned(bone: String) -> Basis:
	return (_whole[bone] as Transform3D).basis.orthonormalized() * (_rest[bone][3] as Basis).inverse()


## Where a hand is that hangs down beside the body, a little bent.
func hangs(side: int) -> Vector3:
	var called: String = "Left" if side == 0 else "Right"
	var out: float = side * 2.0 - 1.0
	var arm_: float = length(called + "UpperArm", called + "LowerArm") + length(called + "LowerArm", called + "Hand")
	turn_with(called + "UpperArm")
	var body: Basis = (_whole["Hips"] as Transform3D).basis.orthonormalized()
	return at(called + "UpperArm") + Vector3.DOWN * arm_ * 0.95 + body * Vector3(out * 0.10, 0.0, -0.06)


## busy: 0 hanging, with the hand in the line of the arm, to 1 turned as told.
func arm(side: int, to: Vector3, busy: float, fingers: Vector3, palm: Vector3) -> void:
	var called: String = "Left" if side == 0 else "Right"
	var out: float = side * 2.0 - 1.0
	var around: Basis = turned("Hips")
	reach([called + "UpperArm", called + "LowerArm", called + "Hand"], to, around * Vector3(0.55 * out, -0.7, 0.6))
	limb_turned([called + "UpperArm", called + "LowerArm", called + "Hand"], Basis(Vector3.UP, around.get_euler().y))
	var end: String = called + "Hand"
	var loose: Basis = turned(end)
	if busy > 0.0:
		hand(side, fingers, palm)
		turn(end, loose.orthonormalized().slerp(turned(end).orthonormalized(), busy))
	curl(side, lerpf(0.22, 0.72, busy))
