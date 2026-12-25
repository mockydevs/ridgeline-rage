extends TestCase
## Partial reactions while still riding: blows move the body, limbs let go and come back, and no
## stretch of riding repeats itself.

const Rig = preload("res://tests/unit/rider_rig.gd")


func _riding(speed: float) -> Rig:
	var rig: Rig = Rig.new(self, &"savanna_450")
	rig.bike.linear_velocity = Vector3(0.0, 0.0, -speed)
	rig.bike.front_wheel.contact = true
	rig.bike.rear_wheel.contact = true
	rig.figure.on_respawn()
	return rig


func _run(rig: Rig, seconds: float) -> void:
	for i: int in int(seconds * 60.0):
		rig.figure.update_pose(1.0 / 60.0)


func _head(rig: Rig) -> Vector3:
	return rig.figure.global_transform.affine_inverse() * rig.bone("Head").origin


func test_a_side_hit_throws_the_upper_body_and_it_recovers() -> void:
	var rig: Rig = _riding(12.0)
	var quiet: Rig = _riding(12.0)
	_run(rig, 0.5)
	_run(quiet, 0.5)
	# A kick from the left at chest height.
	var at: Vector3 = rig.figure.global_transform * Vector3(-0.3, 1.4, 0.0)
	rig.figure.apply_hit(at, rig.figure.global_basis * Vector3(90.0, 0.0, 0.0))
	var pushed: float = 0.0
	var opened: float = 0.0
	for i: int in 30:
		_run(rig, 1.0 / 60.0)
		_run(quiet, 1.0 / 60.0)
		pushed = maxf(pushed, _head(rig).x - _head(quiet).x)
		opened = maxf(opened, rig.figure.intent.hand_free.x)
	check_between(pushed, 0.08, 0.5, "head driven away from the kick")
	check(opened > 0.8, "the near hand is torn off the grip: %.2f" % opened)
	_run(rig, 2.0)
	_run(quiet, 2.0)
	check_between(_head(rig).distance_to(_head(quiet)), 0.0, 0.06, "back in position")
	check_between(rig.hand_error(), 0.0, 0.015, "both hands back on")
	rig.free_all()
	quiet.free_all()


func test_a_hard_landing_nods_the_head() -> void:
	var rig: Rig = _riding(12.0)
	rig.bike.air_time = 1.0
	_run(rig, 0.5)
	rig.bike.linear_velocity = Vector3(0.0, -6.0, -12.0)
	_run(rig, 0.1)
	rig.bike.air_time = 0.0
	rig.bike.linear_velocity = Vector3(0.0, 0.0, -12.0)
	var nod: float = 0.0
	for i: int in 30:
		_run(rig, 1.0 / 60.0)
		nod = maxf(nod, rig.figure.intent.nod.x)
	check_between(nod, 0.05, 0.6, "head snaps forward")
	rig.free_all()


func test_a_foot_dabs_when_nearly_falling_slowly() -> void:
	var rig: Rig = _riding(1.0)
	rig.bike.basis = Basis(Vector3.BACK, -0.45) # leaning right
	rig.visual.global_transform = rig.bike.global_transform
	rig.figure.on_respawn()
	_run(rig, 1.0)
	var boot: Vector3 = rig.figure.pose.sole_point(1)
	var peg: Vector3 = rig.visual.peg_transform(true).origin
	check(boot.distance_to(peg) > 0.15, "right boot leaves the peg")
	var world: Vector3 = rig.figure.global_transform * boot
	var origin: Vector3 = rig.figure.global_position
	check_between(world.y - origin.y, -0.1, 0.3, "and reaches down to the ground")
	check_between(rig.figure.pose.sole_point(0).distance_to(rig.visual.peg_transform(false).origin), 0.0, 0.02, "left stays")
	rig.free_all()


func test_no_two_seconds_are_the_same() -> void:
	var rig: Rig = _riding(10.0)
	var seconds: Array[PackedVector3Array] = []
	for second: int in 12:
		var track := PackedVector3Array()
		for i: int in 10:
			_run(rig, 0.1)
			track.append(_head(rig))
			track.append(rig.figure.global_transform.affine_inverse() * rig.bone("LeftLowerArm").origin)
		seconds.append(track)
	var closest: float = INF
	for a: int in seconds.size():
		for b: int in range(a + 1, seconds.size()):
			var apart: float = 0.0
			for i: int in seconds[a].size():
				apart = maxf(apart, seconds[a][i].distance_to(seconds[b][i]))
			closest = minf(closest, apart)
	check(closest > 0.001, "every second differs: closest pair %.4f m" % closest)
	check_between(rig.hand_error(), 0.0, 0.015, "without losing the grips")
	check_between(rig.foot_error(), 0.0, 0.015, "or the pegs")
	rig.free_all()


func test_recovery_ends_seated_and_respawn_skips_it() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(200.0, 4.0, 200.0)
	ground.add_child(shape)
	ground.position.y = 498.0
	tree.root.add_child(ground)
	var rig: Rig = Rig.new(self, &"savanna_450", Vector3(0.0, 500.0, 0.0))
	var done: Array[bool] = [false]
	rig.figure.recovered.connect(func() -> void: done[0] = true)
	rig.figure.on_respawn()
	var seated: Vector3 = _head(rig)
	for attempt: int in 2:
		rig.bike.linear_velocity = Vector3(0.0, 0.0, -6.0)
		rig.figure.update_pose(0.02)
		rig.figure.on_crash()
		await physics_steps(360)
		var lying: Vector3 = rig.figure.get_ragdoll_position()
		rig.bike.linear_velocity = Vector3.ZERO
		rig.figure.recover_to_bike(rig.bike.global_transform)
		rig.figure.update_pose(1.0 / 60.0)
		check(rig.figure.get_ragdoll_position().distance_to(lying) < 0.2, "gets up from where it lies")
		if attempt == 1:
			rig.figure.on_respawn()
			check(not rig.figure.is_recovering() and not done[0], "respawn cuts it short")
			check_between(_head(rig).distance_to(seated), 0.0, 0.05, "and seats the rider at once")
			break
		var steps: int = 0
		var last: Vector3 = rig.figure.get_ragdoll_position()
		var jump: float = 0.0
		while not done[0] and steps < 900:
			rig.figure.update_pose(1.0 / 60.0)
			jump = maxf(jump, rig.figure.get_ragdoll_position().distance_to(last))
			last = rig.figure.get_ragdoll_position()
			steps += 1
		check(done[0], "recovered within 15 s")
		check_between(jump, 0.0, 0.25, "no teleporting on the way")
		check_between(rig.hand_error(), 0.0, 0.015, "hands on the bars again")
		done[0] = false
	rig.free_all()
	ground.free()


## The g of a real landing grows over several pictures: the whole of it has to reach the head, not its beginning.
func test_a_hard_landing_drops_the_chin_more_than_a_soft_one() -> void:
	var chins: Array[float] = []
	for most: float in [2.4, 5.0]:
		var body := RiderReactions.new()
		var chin: float = 0.0
		for frame: int in 60:
			var part: float = clampf(frame / 5.0, 0.0, 1.0) if frame < 8 else clampf(1.0 - (frame - 8) / 6.0, 0.0, 1.0)
			body.update(1.0 / 60.0, 0.0, 12.0, Vector3.ZERO, lerpf(1.0, most, part), 0.0, true, Vector3.ZERO)
			chin = maxf(chin, body.nod.x)
		chins.append(chin)
	print("  chin %.2f rad after a soft landing, %.2f after a hard one" % [chins[0], chins[1]])
	check(chins[1] > chins[0] * 1.8, "the hard landing is felt")
	check(chins[1] < 0.4, "and stays within a neck")


func test_reactions_and_figure_guard_invalid_inputs_and_teardown() -> void:
	var reactions := RiderReactions.new()
	reactions.reset(4, 0.1)
	reactions.hit(Vector3(0.0, 1.0, 0.0), Vector3(NAN, 0.0, 0.0), Vector3.ZERO, 5.0)
	reactions.hit(Vector3(INF, 1.0, 0.0), Vector3(50.0, 0.0, 0.0), Vector3.ZERO, 5.0)
	reactions.update(-0.2, 0.3, 8.0, Vector3.ZERO, 1.0, 0.0, true, Vector3.ZERO)
	check(reactions.sway.is_finite() and reactions.nod.is_finite() and is_finite(reactions.dab), "invalid hit and negative dt stay finite")

	var rig: Rig = _riding(10.0)
	rig.bike.free()
	rig.figure.update_pose(1.0 / 60.0)
	rig.figure.apply_hit(Vector3.ZERO, Vector3(20.0, 0.0, 0.0))
	rig.figure.on_crash()
	check(rig.figure.ragdoll == null, "crash after bike freed does not spawn ragdoll")
	rig.figure.free()

	var bare := Skeleton3D.new()
	bare.add_bone("Root")
	var correctives := RiderCorrectives.new()
	bare.add_child(correctives)
	correctives.refresh()
	correctives.free()
	bare.free()

	var reflexes := RiderReflexes.new()
	var pelvis := RigidBody3D.new()
	var chest := RigidBody3D.new()
	var head := RigidBody3D.new()
	reflexes.start([Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY,
		Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY], [Vector3.LEFT, Vector3.RIGHT], Vector3.ZERO, 1)
	reflexes.update(-0.1, pelvis, chest, head)
	check(reflexes.height == INF and reflexes.time == 0.0, "detached pelvis and negative dt are safe")
	pelvis.free()
	chest.free()
	head.free()
