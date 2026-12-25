class_name RiderRagdoll
extends Node3D
## The thrown rider: eleven rigid bodies of 75 kg in all, held by limited joints.
## A body's basis is its bone's rotation from the rest pose, so the skeleton reads straight off it.

enum { PELVIS, ABDOMEN, CHEST, HEAD, L_UPPER_ARM, R_UPPER_ARM, L_FOREARM, R_FOREARM, L_THIGH, R_THIGH, L_SHIN, R_SHIN, PARTS }

const MASS: PackedFloat32Array = [10.5, 9.0, 14.0, 5.5, 2.0, 2.0, 1.7, 1.7, 9.8, 9.8, 4.5, 4.5]
const LAYER: int = 4 ## layer 3
const MASK: int = 3 ## ground and bikes
const MAX_SPEED: float = 40.0
const MAX_SPIN: float = 12.0
## N m each joint can manage at full strength: spine, chest, neck, then shoulder, elbow, hip, knee a side.
const STRENGTH: PackedFloat32Array = [130.0, 100.0, 28.0, 60.0, 38.0, 150.0, 110.0, 60.0, 38.0, 150.0, 110.0]
const FRICTION: float = 1.5 ## N m a slack joint still resists with
const RESPONSE: float = 9.0 ## 1/s, how fast a muscle closes on its target
const MAX_RATE: float = 7.0 ## rad/s
const SETTLE_AFTER: float = 1.2 ## s
const BIKE_CLEAR_SECONDS: float = 0.3

## One entry per joint: parent and child part, the joint point in each body, the child's rotation in
## the parent at the middle of its range (`middle`), the joint axes there, and the half ranges.
var joints: Array[Dictionary] = []
var bodies: Array[RigidBody3D] = []

## Turn the muscles off for a limp body, which the tests compare against.
var muscles: bool = true
var reflexes: RiderReflexes = RiderReflexes.new()

var _bike: PhysicsBody3D
var _age: float = 0.0
var _excepted: Array[RigidBody3D] = []


## Puts the bodies where the posed rider is and throws them. `figure` is the figure space in the
## world; `spin` turns about `centre`.
func start(pose: RiderPose, figure: Transform3D, velocity: Vector3, spin: Vector3, centre: Vector3,
		bike: PhysicsBody3D) -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	global_transform = Transform3D.IDENTITY
	_bike = bike
	var com: PackedVector3Array = _build_bodies(pose)
	_build_joints(pose, com)
	_assemble(pose, com, figure)

	var throw: Vector3 = velocity.limit_length(MAX_SPEED)
	var turning: Vector3 = spin.limit_length(MAX_SPIN)
	for body: RigidBody3D in bodies:
		body.linear_velocity = (throw + turning.cross(body.global_position - centre)).limit_length(MAX_SPEED)
		body.angular_velocity = turning
		body.force_update_transform()
		body.reset_physics_interpolation()
		if bike != null:
			body.add_collision_exception_with(bike)
			_excepted.append(body)
	var braced: Array[Basis] = []
	for joint: Dictionary in joints:
		var parent: RigidBody3D = bodies[joint["parent"]]
		var child: RigidBody3D = bodies[joint["child"]]
		braced.append(parent.global_basis.transposed() * child.global_basis)
	var arms: Array[Vector3] = []
	for side: int in 2:
		arms.append((pose.rest[RiderPose.L_LOWER_ARM + side] - pose.rest[RiderPose.L_UPPER_ARM + side]).normalized())
	reflexes.start(braced, arms, throw, int(absf(centre.x + centre.z) * 1000.0))


## Writes the bodies' positions into the pose and on to the skeleton.
func drive(pose: RiderPose, figure: Transform3D) -> void:
	if pose == null or bodies.size() < PARTS:
		return
	var to_figure: Transform3D = figure.affine_inverse()
	var at: Array[Basis] = []
	at.resize(PARTS)
	for part: int in PARTS:
		at[part] = (to_figure.basis * bodies[part].get_global_transform_interpolated().basis).orthonormalized()
	var turn: Array[Basis] = pose.turn
	turn[RiderPose.HIPS] = at[PELVIS]
	turn[RiderPose.SPINE] = at[PELVIS].slerp(at[ABDOMEN], 0.6)
	turn[RiderPose.CHEST] = at[ABDOMEN]
	turn[RiderPose.UPPER_CHEST] = at[CHEST]
	turn[RiderPose.NECK] = at[CHEST].slerp(at[HEAD], 0.5)
	turn[RiderPose.HEAD] = at[HEAD]
	for side: int in 2:
		turn[RiderPose.L_SHOULDER + side] = at[CHEST]
		turn[RiderPose.L_UPPER_ARM + side] = at[L_UPPER_ARM + side]
		turn[RiderPose.L_LOWER_ARM + side] = at[L_FOREARM + side]
		turn[RiderPose.L_HAND + side] = at[L_FOREARM + side]
		turn[RiderPose.L_UPPER_LEG + side] = at[L_THIGH + side]
		turn[RiderPose.L_LOWER_LEG + side] = at[L_SHIN + side]
		turn[RiderPose.L_FOOT + side] = at[L_SHIN + side]
	var pelvis: Transform3D = bodies[PELVIS].get_global_transform_interpolated()
	var origin: Vector3 = pelvis * (-(bodies[PELVIS].get_meta(&"centre") as Vector3))
	pose.joint[RiderPose.HIPS] = to_figure * origin
	pose.apply()


func pelvis_position() -> Vector3:
	if bodies.is_empty():
		return global_position if is_inside_tree() else position
	return bodies[PELVIS].get_global_transform_interpolated().origin


func _physics_process(delta: float) -> void:
	_age += delta
	if bodies.is_empty():
		return
	reflexes.update(delta, bodies[PELVIS], bodies[CHEST], bodies[HEAD])
	_drive_muscles()

	# A tumbling body rolls for ever on capsules; once it has all but stopped, let it lie.
	if _age > SETTLE_AFTER and reflexes.grounded:
		var settle: float = clampf((_age - SETTLE_AFTER) * 1.5, 0.0, 2.5)
		for body: RigidBody3D in bodies:
			if body.linear_velocity.length_squared() < 4.0:
				body.linear_damp = settle
				body.angular_damp = 0.5 + settle * 2.0

	if _age > BIKE_CLEAR_SECONDS and not _excepted.is_empty():
		_restore_bike_collisions()


## Motors turn each child towards its target, within that joint's strength.
func _drive_muscles() -> void:
	for i: int in joints.size():
		var entry: Dictionary = joints[i]
		var parent: RigidBody3D = bodies[entry["parent"]]
		var child: RigidBody3D = bodies[entry["child"]]
		var effort: float = reflexes.effort[i] if muscles else 0.0
		var rate := Vector3.ZERO
		if effort > 0.0:
			var now: Basis = parent.global_basis.orthonormalized().transposed() * child.global_basis.orthonormalized()
			var error: Quaternion = (reflexes.targets[i] * now.transposed()).orthonormalized().get_rotation_quaternion()
			if error.w < 0.0:
				error = -error
			if error.get_angle() > 0.002:
				rate = (entry["axes"] as Basis).transposed() * error.get_axis().normalized() * error.get_angle() * RESPONSE
				rate = rate.limit_length(MAX_RATE)
		var joint: Generic6DOFJoint3D = entry["node"]
		var limit: float = FRICTION + STRENGTH[i] * effort
		# The motor turns the child against the sign of its target speed.
		joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -rate.x)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -rate.y)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, -rate.z)
		joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, limit)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, limit)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, limit)


func _restore_bike_collisions() -> void:
	if not is_instance_valid(_bike):
		_excepted.clear()
		return
	for i: int in range(_excepted.size() - 1, -1, -1):
		var local: Vector3 = _bike.global_transform.affine_inverse() * _excepted[i].global_position
		# Only once clear of the bike's shapes, or the two would be flung apart.
		if absf(local.x) > 0.65 or local.y > 1.7 or local.y < -0.2 or absf(local.z) > 1.3:
			_excepted[i].remove_collision_exception_with(_bike)
			_excepted.remove_at(i)


## Makes the bodies with shapes described in the rest pose. Returns each one's centre there.
func _build_bodies(pose: RiderPose) -> PackedVector3Array:
	var rest: PackedVector3Array = pose.rest
	var com := PackedVector3Array()
	com.resize(PARTS)
	var material := PhysicsMaterial.new()
	material.friction = 0.75

	var hip_width: float = rest[RiderPose.L_UPPER_LEG].distance_to(rest[RiderPose.R_UPPER_LEG])
	var shoulder_width: float = rest[RiderPose.L_UPPER_ARM].distance_to(rest[RiderPose.R_UPPER_ARM])
	var shapes: Array[Array] = []
	shapes.resize(PARTS)

	var pelvis: Vector3 = (rest[RiderPose.HIPS] + rest[RiderPose.SPINE]) * 0.5 + Vector3(0, -0.04 * pose.size, 0)
	com[PELVIS] = pelvis
	shapes[PELVIS] = [[pelvis - Vector3(hip_width * 0.45, 0, 0), pelvis + Vector3(hip_width * 0.45, 0, 0), 0.11]]
	var belly: Vector3 = (rest[RiderPose.SPINE] + rest[RiderPose.UPPER_CHEST]) * 0.5
	com[ABDOMEN] = belly
	shapes[ABDOMEN] = [[belly - Vector3(0.07, 0, 0), belly + Vector3(0.07, 0, 0), 0.115]]
	var chest: Vector3 = rest[RiderPose.UPPER_CHEST].lerp(rest[RiderPose.NECK], 0.35)
	com[CHEST] = chest
	shapes[CHEST] = [[chest - Vector3(shoulder_width * 0.3, 0, 0), chest + Vector3(shoulder_width * 0.3, 0, 0), 0.13]]
	var skull: Vector3 = rest[RiderPose.HEAD] + Vector3(0, (rest[RiderPose.HEAD].y - rest[RiderPose.NECK].y) * 0.9, 0)
	com[HEAD] = skull
	shapes[HEAD] = [[skull, skull, 0.135]]
	for side: int in 2:
		var shoulder: Vector3 = rest[RiderPose.L_UPPER_ARM + side]
		var elbow: Vector3 = rest[RiderPose.L_LOWER_ARM + side]
		var wrist: Vector3 = rest[RiderPose.L_HAND + side]
		var knuckle: Vector3 = wrist + (wrist - elbow) * 0.27
		var hip: Vector3 = rest[RiderPose.L_UPPER_LEG + side]
		var knee: Vector3 = rest[RiderPose.L_LOWER_LEG + side]
		var ankle: Vector3 = rest[RiderPose.L_FOOT + side]
		com[L_UPPER_ARM + side] = shoulder.lerp(elbow, 0.48)
		shapes[L_UPPER_ARM + side] = [[shoulder, elbow, 0.052]]
		com[L_FOREARM + side] = elbow.lerp(wrist, 0.6)
		shapes[L_FOREARM + side] = [[elbow, knuckle, 0.042]]
		com[L_THIGH + side] = hip.lerp(knee, 0.45)
		shapes[L_THIGH + side] = [[hip, knee, 0.08]]
		com[L_SHIN + side] = knee.lerp(ankle, 0.55)
		# Shin, and the boot with its sole on the ground of the rest pose.
		shapes[L_SHIN + side] = [[knee, ankle, 0.062],
			[Vector3(ankle.x, 0.055 * pose.size, ankle.z + 0.01), Vector3(ankle.x, 0.055 * pose.size, ankle.z - 0.15 * pose.size), 0.055]]

	bodies.clear()
	for part: int in PARTS:
		var body := RigidBody3D.new()
		body.name = "Part%d" % part
		body.mass = MASS[part]
		body.collision_layer = LAYER
		body.collision_mask = MASK
		body.continuous_cd = true
		body.physics_material_override = material
		body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		body.linear_damp = 0.05
		body.angular_damp = 0.5
		body.set_meta(&"centre", com[part] - rest[RiderPose.HIPS] if part == PELVIS else com[part])
		body.set_meta(&"shapes", shapes[part])
		for shape: Array in shapes[part]:
			var from: Vector3 = shape[0]
			var to: Vector3 = shape[1]
			var radius: float = float(shape[2]) * pose.size
			var node := CollisionShape3D.new()
			var length: float = from.distance_to(to)
			if length < 0.001:
				var sphere := SphereShape3D.new()
				sphere.radius = radius
				node.shape = sphere
			else:
				var capsule := CapsuleShape3D.new()
				capsule.radius = radius
				capsule.height = length + radius * 2.0
				node.shape = capsule
				node.basis = Basis(Quaternion(Vector3.UP, (to - from) / length))
			node.position = (from + to) * 0.5 - com[part]
			body.add_child(node)
		bodies.append(body)
		add_child(body)
	return com


## Joints are created with every limb in the middle of its range, so each limit is a plain
## plus or minus that needs no sign conventions.
func _build_joints(pose: RiderPose, com: PackedVector3Array) -> void:
	var rest: PackedVector3Array = pose.rest
	var middle: Array[Basis] = []
	middle.resize(PARTS)
	var axes: Array[Basis] = []
	axes.resize(PARTS)
	middle[PELVIS] = Basis.IDENTITY
	middle[ABDOMEN] = Basis(Vector3.RIGHT, -0.15)
	axes[ABDOMEN] = Basis.IDENTITY
	middle[CHEST] = middle[ABDOMEN] * Basis(Vector3.RIGHT, -0.05)
	axes[CHEST] = middle[ABDOMEN]
	middle[HEAD] = middle[CHEST]
	axes[HEAD] = middle[CHEST]
	for side: int in 2:
		var s: float = -1.0 if side == 0 else 1.0
		# Arm forward, down and out, elbow half bent.
		var upper: Vector3 = middle[CHEST] * Vector3(s * 0.45, -0.65, -0.6).normalized()
		var bend_axis: Vector3 = upper.cross(Vector3(0.0, 0.45, -0.9)).normalized()
		var fore: Vector3 = upper.rotated(bend_axis, deg_to_rad(72.0))
		_middle_limb(pose, RiderPose.L_UPPER_ARM + side, RiderPose.L_LOWER_ARM + side, RiderPose.L_HAND + side,
				upper, fore, Vector3.BACK, middle, L_UPPER_ARM + side, L_FOREARM + side)
		axes[L_UPPER_ARM + side] = middle[CHEST]
		axes[L_FOREARM + side] = _hinge_frame(bend_axis, upper)
		# Hip flexed 52 degrees, knee 70.
		var thigh := Vector3(0.0, -cos(deg_to_rad(52.0)), -sin(deg_to_rad(52.0)))
		var shin := Vector3(0.0, -cos(deg_to_rad(-18.0)), -sin(deg_to_rad(-18.0)))
		_middle_limb(pose, RiderPose.L_UPPER_LEG + side, RiderPose.L_LOWER_LEG + side, RiderPose.L_FOOT + side,
				thigh, shin, Vector3.FORWARD, middle, L_THIGH + side, L_SHIN + side)
		axes[L_THIGH + side] = Basis.IDENTITY
		axes[L_SHIN + side] = _hinge_frame(Vector3.RIGHT, thigh)

	var table: Array[Array] = [
		[PELVIS, ABDOMEN, rest[RiderPose.SPINE], Vector3(0.45, 0.3, 0.25)],
		[ABDOMEN, CHEST, rest[RiderPose.UPPER_CHEST], Vector3(0.35, 0.25, 0.2)],
		[CHEST, HEAD, rest[RiderPose.NECK], Vector3(0.75, 0.9, 0.55)],
	]
	for side: int in 2:
		table.append([CHEST, L_UPPER_ARM + side, rest[RiderPose.L_UPPER_ARM + side], Vector3(1.9, 1.3, 1.35)])
		table.append([L_UPPER_ARM + side, L_FOREARM + side, rest[RiderPose.L_LOWER_ARM + side], Vector3(1.26, 0.12, 0.12)])
		table.append([PELVIS, L_THIGH + side, rest[RiderPose.L_UPPER_LEG + side], Vector3(1.27, 0.65, 0.65)])
		table.append([L_THIGH + side, L_SHIN + side, rest[RiderPose.L_LOWER_LEG + side], Vector3(1.22, 0.08, 0.08)])

	# Place every body at the middle of its ranges, parents first.
	var placed: Array[Transform3D] = []
	placed.resize(PARTS)
	placed[PELVIS] = Transform3D(middle[PELVIS], Vector3(0.0, 100.0, 0.0))
	joints.clear()
	for entry: Array in table:
		var parent: int = entry[0]
		var child: int = entry[1]
		var point: Vector3 = entry[2]
		var in_parent: Vector3 = point - com[parent]
		var in_child: Vector3 = point - com[child]
		var at: Vector3 = placed[parent] * in_parent
		placed[child] = Transform3D(middle[child], at - middle[child] * in_child)
		joints.append({"parent": parent, "child": child, "in_parent": in_parent, "in_child": in_child,
				"middle": middle[parent].transposed() * middle[child], "limits": entry[3],
				"axes": middle[parent].transposed() * axes[child]})

	# Well away from the world while the joints are made, so nothing touches.
	var away: Vector3 = global_position
	for part: int in PARTS:
		bodies[part].global_transform = Transform3D(placed[part].basis, placed[part].origin + away)
	for i: int in joints.size():
		var entry: Dictionary = joints[i]
		var parent: int = entry["parent"]
		var child: int = entry["child"]
		var joint := Generic6DOFJoint3D.new()
		joint.name = "Joint%d" % i
		add_child(joint)
		var at: Vector3 = bodies[parent].global_transform * (entry["in_parent"] as Vector3)
		joint.global_transform = Transform3D(bodies[parent].global_basis * (entry["axes"] as Basis), at)
		var limits: Vector3 = entry["limits"]
		joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -limits.x)
		joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, limits.x)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -limits.y)
		joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, limits.y)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -limits.z)
		joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, limits.z)
		joint.solver_priority = 2
		joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
		joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
		joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
		entry["node"] = joint
		joint.node_a = joint.get_path_to(bodies[parent])
		joint.node_b = joint.get_path_to(bodies[child])


## The rotations of a two bone limb bent to the given directions.
func _middle_limb(pose: RiderPose, upper: int, lower: int, end: int, first: Vector3, second: Vector3,
		rest_pole: Vector3, middle: Array[Basis], upper_part: int, lower_part: int) -> void:
	var rest: PackedVector3Array = pose.rest
	var line: Vector3 = (first * rest[upper].distance_to(rest[lower])
			+ second * rest[lower].distance_to(rest[end])).normalized()
	var pole: Vector3 = (first - line * first.dot(line)).normalized()
	var normal: Vector3 = pole.cross(line)
	var rest_normal: Vector3 = rest_pole.cross(rest[end] - rest[upper])
	middle[upper_part] = RiderPose._align(rest[lower] - rest[upper], rest_normal, first, normal)
	middle[lower_part] = RiderPose._align(rest[end] - rest[lower], rest_normal, second, normal)


static func _hinge_frame(axis: Vector3, along: Vector3) -> Basis:
	var x: Vector3 = axis.normalized()
	var y: Vector3 = (along - x * along.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## Moves the jointed bodies into the riding pose, from the pelvis out, and lifts them clear of the ground.
func _assemble(pose: RiderPose, com: PackedVector3Array, figure: Transform3D) -> void:
	var slots: PackedInt32Array = [RiderPose.HIPS, RiderPose.CHEST, RiderPose.UPPER_CHEST, RiderPose.HEAD,
		RiderPose.L_UPPER_ARM, RiderPose.R_UPPER_ARM, RiderPose.L_LOWER_ARM, RiderPose.R_LOWER_ARM,
		RiderPose.L_UPPER_LEG, RiderPose.R_UPPER_LEG, RiderPose.L_LOWER_LEG, RiderPose.R_LOWER_LEG]
	var frame: Basis = figure.basis.orthonormalized()
	var placed: Array[Transform3D] = []
	placed.resize(PARTS)
	var hips: Vector3 = figure * pose.joint[RiderPose.HIPS]
	var basis: Basis = (frame * pose.turn[RiderPose.HIPS]).orthonormalized()
	placed[PELVIS] = Transform3D(basis, hips + basis * (com[PELVIS] - pose.rest[RiderPose.HIPS]))
	for joint: Dictionary in joints:
		var parent: int = joint["parent"]
		var child: int = joint["child"]
		var at: Vector3 = placed[parent] * (joint["in_parent"] as Vector3)
		basis = (frame * pose.turn[slots[child]]).orthonormalized()
		placed[child] = Transform3D(basis, at - basis * (joint["in_child"] as Vector3))

	var lift: float = 0.0
	var world: World3D = get_world_3d()
	if world != null:
		var space: PhysicsDirectSpaceState3D = world.direct_space_state
		for part: int in PARTS:
			for shape: Array in bodies[part].get_meta(&"shapes"):
				for end: int in 2:
					var point: Vector3 = placed[part] * ((shape[end] as Vector3) - com[part])
					var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.9, point + Vector3.DOWN * 0.5, 1)
					var hit: Dictionary = space.intersect_ray(ray)
					if not hit.is_empty():
						lift = maxf(lift, (hit["position"] as Vector3).y + float(shape[2]) * pose.size + 0.01 - point.y)
	for part: int in PARTS:
		bodies[part].global_transform = Transform3D(placed[part].basis, placed[part].origin + Vector3.UP * lift)
