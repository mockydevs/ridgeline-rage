extends TestCase
## The thrown rider: stays in one piece, keeps its joints in a human range, comes to rest.

const Rig = preload("res://tests/unit/rider_rig.gd")
const CRASHES: int = 50
const AT_REST: float = 0.3 ## m/s
const SPACING: float = 12.0
const HEIGHT: float = 500.0 ## top of the test floor
const TOLERANCE: float = 0.26 ## rad past a joint limit


func _floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1200.0, 4.0, 1200.0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0.0, HEIGHT - 2.0, 0.0)
	tree.root.add_child(body)
	return body


func test_fifty_seeded_crashes() -> void:
	var ground: StaticBody3D = _floor()
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var models: Array[BikeModel] = BikeCatalog.bikes()
	var rigs: Array = []
	var nodes_before: int = tree.root.get_child_count()
	for i: int in CRASHES:
		var at := Vector3((i % 10) * SPACING - 54.0, HEIGHT + random.randf_range(0.0, 0.8), (i / 10) * SPACING)
		var rig: Rig = Rig.new(self, models[i % models.size()].id, at)
		rig.bike.basis = Basis(Vector3.UP, random.randf_range(-PI, PI)) \
				* Basis(Vector3.BACK, random.randf_range(-1.2, 1.2)) * Basis(Vector3.RIGHT, random.randf_range(-0.5, 0.5))
		rig.visual.global_transform = rig.bike.global_transform
		rig.bike.linear_velocity = -rig.bike.basis.z * lerpf(5.0, 40.0, i / float(CRASHES - 1))
		rig.bike.angular_velocity = Vector3(random.randf_range(-6, 6), random.randf_range(-6, 6), random.randf_range(-6, 6))
		rig.figure.update_pose(0.0)
		rigs.append(rig)
	await physics_steps(1)
	var thrown: Array[Vector3] = []
	for rig: Rig in rigs:
		thrown.append(rig.bike.linear_velocity)
		rig.figure.on_crash()
		# The bikes stay frozen where they are, as obstacles.
		check_near(_mass(rig.figure.ragdoll), 75.0, 1.0, "rider mass")

	var first: RiderRagdoll = (rigs[25] as Rig).figure.ragdoll
	var start: Vector3 = first.pelvis_position()
	await physics_steps(6)
	var moved: Vector3 = first.pelvis_position() - start
	check(moved.dot(thrown[25].normalized()) > thrown[25].length() * 0.03, "rider keeps the bike's speed: moved %s" % moved)

	var fastest: float = 0.0
	var worst_gap_ever: float = 0.0
	# Ten seconds: the slowest rider settles after 6.5 here, later on processors that round differently.
	# How many looks in a row (24 a second) each rider has lain still, now and at best. A propped arm may
	# still drop seconds later, so one moment says little; a rider who twitches on never gets a full second.
	var still: PackedInt32Array = []
	var stillest: PackedInt32Array = []
	still.resize(rigs.size())
	stillest.resize(rigs.size())
	for look: int in 240:
		await physics_steps(5)
		for i: int in rigs.size():
			var ragdoll: RiderRagdoll = (rigs[i] as Rig).figure.ragdoll
			var quickest: float = 0.0
			for body: RigidBody3D in ragdoll.bodies:
				quickest = maxf(quickest, body.linear_velocity.length())
				check(body.global_position.is_finite(), "finite position")
			fastest = maxf(fastest, quickest)
			still[i] = still[i] + 1 if quickest < AT_REST else 0
			stillest[i] = maxi(stillest[i], still[i])
			worst_gap_ever = maxf(worst_gap_ever, _gap(ragdoll))
	check_between(fastest, 0.0, 48.0, "no body is ever flung faster than the throw")

	var gap: float = 0.0
	var beyond: float = -10.0
	var sunk: float = 0.0
	var speed: float = 0.0
	var bone: float = 0.0
	for i: int in rigs.size():
		var rig: Rig = rigs[i]
		var ragdoll: RiderRagdoll = rig.figure.ragdoll
		gap = maxf(gap, _gap(ragdoll))
		var over: float = _past_limits(ragdoll)
		beyond = maxf(beyond, over)
		speed = maxf(speed, ragdoll.bodies[RiderRagdoll.PELVIS].linear_velocity.length())
		check(stillest[i] >= 24, "rider %d lies still for a whole second within 10 s: %.1f s" % [i, stillest[i] / 24.0])
		for body: RigidBody3D in ragdoll.bodies:
			for shape: Array in body.get_meta(&"shapes"):
				for end: int in 2:
					var point: Vector3 = body.global_transform * ((shape[end] as Vector3) - _centre(body, rig.figure))
					sunk = maxf(sunk, HEIGHT - (point.y - float(shape[2])))
		rig.figure.update_pose(0.016)
		bone = maxf(bone, rig.bone("Head").origin.distance_to(ragdoll.bodies[RiderRagdoll.HEAD].global_position))
		check(rig.figure.get_ragdoll_position().is_finite(), "camera target")
	print("  settled: gap %.1f mm (worst in flight %.0f mm), past limits %.2f rad, sunk %.0f mm, body speed %.2f m/s, top %.1f m/s"
			% [gap * 1000.0, worst_gap_ever * 1000.0, beyond, sunk * 1000.0, speed, fastest])
	print("  the most restless rider lay still for %.1f s" % (Array(stillest).min() / 24.0))
	check_between(gap, 0.0, 0.05, "joint gap once settled")
	check_between(beyond, -10.0, TOLERANCE, "joint angle past its limit")
	check_between(sunk, 0.0, 0.03, "below the ground")
	check_between(speed, 0.0, AT_REST, "body at rest after 8 s")
	check_between(bone, 0.0, 0.15, "skeleton follows the ragdoll")
	for rig: Rig in rigs:
		rig.free_all()
	await physics_steps(2)
	check(tree.root.get_child_count() == nodes_before, "nothing left behind")
	ground.free()


func test_respawn_restores_the_pose_and_leaks_nothing() -> void:
	var ground: StaticBody3D = _floor()
	var rig: Rig = Rig.new(self, &"savanna_450", Vector3(0.0, HEIGHT, 0.0))
	# Otherwise drawn by chance, and with it how far two steps of riding move the rider.
	rig.figure.temperament = 7
	rig.figure.on_respawn()
	var before: Array[Transform3D] = _bones(rig)
	var nodes: int = rig.figure.find_children("*", "", true, false).size()
	var count: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for i: int in 4:
		rig.bike.linear_velocity = Vector3(0.0, 0.0, -15.0)
		rig.figure.update_pose(0.02)
		rig.figure.on_crash()
		rig.figure.on_crash() # a second signal must not throw a second rider
		await physics_steps(30)
		check(rig.figure.find_children("*", "RigidBody3D", true, false).size() == RiderRagdoll.PARTS, "one ragdoll")
		check(_torso_off(rig.bike), "the bike's torso capsule is off while thrown")
		rig.bike.linear_velocity = Vector3.ZERO
		rig.figure.on_respawn()
		await physics_steps(2)
		check(not _torso_off(rig.bike), "and back on after")
	var after: Array[Transform3D] = _bones(rig)
	var worst: float = 0.0
	for i: int in before.size():
		worst = maxf(worst, before[i].origin.distance_to(after[i].origin))
		worst = maxf(worst, before[i].basis.get_rotation_quaternion().angle_to(after[i].basis.get_rotation_quaternion()))
	check_between(worst, 0.0, 0.001, "respawn gives the same pose")
	check(rig.figure.find_children("*", "", true, false).size() == nodes, "no nodes left on the figure")
	check(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == count, "no nodes leak")
	rig.free_all()
	ground.free()


func _bones(rig: Rig) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for i: int in rig.figure.pose.skeleton.get_bone_count():
		result.append(rig.figure.pose.skeleton.get_bone_global_pose(i))
	return result


func _torso_off(bike: Bike) -> bool:
	for child: Node in bike.get_children():
		var shape := child as CollisionShape3D
		if shape != null and shape.shape is CapsuleShape3D:
			return shape.disabled
	return false


func _mass(ragdoll: RiderRagdoll) -> float:
	var total: float = 0.0
	for body: RigidBody3D in ragdoll.bodies:
		total += body.mass
	return total


func _centre(body: RigidBody3D, figure: RiderFigure) -> Vector3:
	var centre: Vector3 = body.get_meta(&"centre")
	# The pelvis keeps its centre measured from the hip bone.
	return centre + figure.pose.rest[RiderPose.HIPS] if body == figure.ragdoll.bodies[0] else centre


func _gap(ragdoll: RiderRagdoll) -> float:
	var worst: float = 0.0
	for joint: Dictionary in ragdoll.joints:
		var a: Vector3 = ragdoll.bodies[joint["parent"]].global_transform * (joint["in_parent"] as Vector3)
		var b: Vector3 = ragdoll.bodies[joint["child"]].global_transform * (joint["in_child"] as Vector3)
		worst = maxf(worst, a.distance_to(b))
	return worst


## How far the worst joint axis is past its range: swing and twist about the joint's own axes.
func _past_limits(ragdoll: RiderRagdoll) -> float:
	var worst: float = -10.0
	for joint: Dictionary in ragdoll.joints:
		var parent: Basis = ragdoll.bodies[joint["parent"]].global_basis.orthonormalized()
		var child: Basis = ragdoll.bodies[joint["child"]].global_basis.orthonormalized()
		var now: Basis = parent.transposed() * child
		var axes: Basis = joint["axes"]
		var turned: Quaternion = (axes.transposed() * now * (joint["middle"] as Basis).transposed() * axes) \
				.orthonormalized().get_rotation_quaternion()
		if turned.w < 0.0:
			turned = -turned
		var twist := Quaternion(turned.x, 0.0, 0.0, turned.w).normalized()
		var swing: Quaternion = turned * twist.inverse()
		var angles := Vector3(2.0 * atan2(twist.x, twist.w), 2.0 * asin(clampf(swing.y, -1.0, 1.0)),
				2.0 * asin(clampf(swing.z, -1.0, 1.0)))
		var limits: Vector3 = joint["limits"]
		for axis: int in 3:
			worst = maxf(worst, absf(angles[axis]) - limits[axis])
	return worst
