extends TestCase
## The crashing rider reacts like a person: hands go out to meet the ground, and muscles only move
## the body against itself, never lifting or throwing it.

const Rig = preload("res://tests/unit/rider_rig.gd")
const FALLS: int = 50
const HEIGHT: float = 500.0


## Fifty seeded falls, run twice side by side: with muscles and limp.
func test_hands_reach_for_the_ground() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(1200.0, 4.0, 1200.0)
	ground.add_child(shape)
	ground.position = Vector3(0.0, HEIGHT - 2.0, 0.0)
	tree.root.add_child(ground)
	var models: Array[BikeModel] = BikeCatalog.bikes()
	var alive: Array = []
	var limp: Array = []
	for group: int in 2:
		var random := RandomNumberGenerator.new()
		random.seed = 11
		for i: int in FALLS:
			var at := Vector3((i % 10) * 14.0 - 63.0, HEIGHT + random.randf_range(0.3, 1.2), (i / 10) * 30.0 + group * 200.0)
			var rig: Rig = Rig.new(self, models[i % models.size()].id, at)
			# Going over the front or off to a side.
			rig.bike.basis = Basis(Vector3.BACK, random.randf_range(-1.1, 1.1)) * Basis(Vector3.RIGHT, random.randf_range(-0.8, 0.2))
			rig.visual.global_transform = rig.bike.global_transform
			rig.bike.linear_velocity = Vector3(random.randf_range(-2, 2), random.randf_range(-1, 2), -random.randf_range(4, 12))
			rig.bike.angular_velocity = Vector3(random.randf_range(-3, 0), random.randf_range(-1, 1), random.randf_range(-2, 2))
			rig.figure.update_pose(0.0)
			(alive if group == 0 else limp).append(rig)
	await physics_steps(1)
	for group: Array in [alive, limp]:
		for rig: Rig in group:
			rig.figure.on_crash()
			rig.bike.collision_layer = 0 # the bike would be gone, not left in mid air
			rig.figure.ragdoll.muscles = group == alive
	var start_energy: Array[float] = []
	for rig: Rig in alive + limp:
		start_energy.append(_energy(rig.figure.ragdoll))

	var before: Array = []
	for rig: Rig in alive + limp:
		before.append(_hands_in_chest(rig.figure.ragdoll))
	var toward: Array[int] = [0, 0]
	var counted: Array[bool] = []
	counted.resize(FALLS * 2)
	var most_gained: float = -INF
	var highest_over_limp: float = 0.0
	for step: int in 480:
		await physics_steps(1)
		var everyone: Array = alive + limp
		for i: int in everyone.size():
			var ragdoll: RiderRagdoll = (everyone[i] as Rig).figure.ragdoll
			if step % 6 == 0:
				most_gained = maxf(most_gained, _energy(ragdoll) - start_energy[i]) if i < FALLS else most_gained
			# Judge the hands as the body meets the ground.
			var low: float = minf(ragdoll.bodies[RiderRagdoll.CHEST].global_position.y,
					ragdoll.bodies[RiderRagdoll.PELVIS].global_position.y) - HEIGHT
			if not counted[i] and (step >= 90 or (step > 24 and low < 0.55)):
				counted[i] = true
				toward[0 if i < FALLS else 1] += _hands_moved_to_ground(ragdoll, before[i])
	var share: float = toward[0] / (FALLS * 2.0)
	print("  hands on the fall side: %.0f%% with muscles, %.0f%% limp; most energy gained %.0f J" %
			[share * 100.0, toward[1] / (FALLS * 2.0) * 100.0, most_gained])
	check(share > 0.6, "hands move towards the ground side: %.2f" % share)
	check(share > toward[1] / (FALLS * 2.0) + 0.15, "and it is the muscles that take them there")
	# 75 kg lifted 20 cm is 150 J.
	check_between(most_gained, -INF, 150.0, "muscles never add the energy to fly")
	for rig: Rig in alive + limp:
		rig.free_all()
	await physics_steps(2)
	ground.free()


## A rider already lying still must not jump about when the muscles work.
func test_muscles_cannot_launch_a_lying_rider() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(100.0, 4.0, 100.0)
	ground.add_child(shape)
	ground.position = Vector3(0.0, HEIGHT - 2.0, 0.0)
	tree.root.add_child(ground)
	var rig: Rig = Rig.new(self, &"savanna_450", Vector3(0.0, HEIGHT, 0.0))
	rig.bike.collision_layer = 0
	rig.figure.update_pose(0.0)
	rig.figure.on_crash()
	await physics_steps(600)
	var ragdoll: RiderRagdoll = rig.figure.ragdoll
	var highest: float = 0.0
	var fastest: float = 0.0
	for mode: int in [RiderReflexes.Mode.TUCK, RiderReflexes.Mode.LAND, RiderReflexes.Mode.REACH, RiderReflexes.Mode.FLAIL]:
		ragdoll.reflexes.forced_mode = mode
		for step: int in 180:
			await physics_steps(1)
			for body: RigidBody3D in ragdoll.bodies:
				body.sleeping = false
			highest = maxf(highest, ragdoll.pelvis_position().y - HEIGHT)
			fastest = maxf(fastest, ragdoll.bodies[RiderRagdoll.PELVIS].linear_velocity.y)
	print("  writhing on the ground: hips up to %.2f m, rising at most %.2f m/s" % [highest, fastest])
	check_between(highest, 0.0, 0.7, "hips stay near the ground")
	check_between(fastest, -1.0, 1.8, "nothing springs off the floor")
	rig.free_all()
	ground.free()


func _hands_in_chest(ragdoll: RiderRagdoll) -> Array[Vector3]:
	var into: Transform3D = ragdoll.bodies[RiderRagdoll.CHEST].global_transform.affine_inverse()
	return [into * ragdoll.bodies[RiderRagdoll.L_FOREARM].global_position,
			into * ragdoll.bodies[RiderRagdoll.R_FOREARM].global_position]


## Counts hands that have travelled, relative to the chest, towards where the body is falling.
## A limp body in free fall moves them only by chance.
func _hands_moved_to_ground(ragdoll: RiderRagdoll, before: Array[Vector3]) -> int:
	var chest: RigidBody3D = ragdoll.bodies[RiderRagdoll.CHEST]
	var travel := Vector3(chest.linear_velocity.x, 0.0, chest.linear_velocity.z)
	var fall: Vector3 = (Vector3.DOWN + travel.limit_length(4.0) * 0.2).normalized()
	var now: Array[Vector3] = _hands_in_chest(ragdoll)
	var count: int = 0
	for side: int in 2:
		if (chest.global_basis * (now[side] - before[side])).dot(fall) > 0.03:
			count += 1
	return count


func _energy(ragdoll: RiderRagdoll) -> float:
	var total: float = 0.0
	for body: RigidBody3D in ragdoll.bodies:
		total += body.mass * (0.5 * body.linear_velocity.length_squared() + 9.8 * body.global_position.y)
	return total


func test_a_hard_hit_dazes_and_wears_off() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(200.0, 4.0, 200.0)
	ground.add_child(shape)
	ground.position = Vector3(0.0, HEIGHT - 2.0, 0.0)
	tree.root.add_child(ground)
	var rig: Rig = Rig.new(self, &"savanna_450", Vector3(0.0, HEIGHT + 2.5, 0.0))
	rig.bike.collision_layer = 0
	rig.figure.update_pose(0.0)
	rig.figure.on_crash()
	var worst: float = 0.0
	var weakest: float = 1.0
	for step: int in 240:
		await physics_steps(1)
		var reflexes: RiderReflexes = rig.figure.ragdoll.reflexes
		worst = maxf(worst, reflexes.daze)
		if reflexes.mode != RiderReflexes.Mode.REST:
			weakest = minf(weakest, reflexes.effort[RiderReflexes.NECK])
	check_between(worst, 0.3, 1.0, "the landing stuns")
	check(weakest < 0.7, "and weakens: %.2f" % weakest)
	await physics_steps(240)
	check_near(rig.figure.ragdoll.reflexes.daze, 0.0, 0.01, "strength returns")
	rig.free_all()
	ground.free()


## Whether a fall stuns must depend on how hard it is, not on which bike or which physics step.
func test_only_hard_falls_daze_on_any_bike() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(400.0, 4.0, 200.0)
	ground.add_child(shape)
	ground.position = Vector3(0.0, HEIGHT - 2.0, 0.0)
	tree.root.add_child(ground)
	var models: Array[BikeModel] = BikeCatalog.bikes()
	var rigs: Array = []
	var worst: Array[float] = []
	for drop: float in [0.3, 4.0]:
		for i: int in models.size():
			var rig: Rig = Rig.new(self, models[i].id, Vector3(i * 14.0 - 77.0, HEIGHT + drop, 40.0 if drop > 1.0 else -40.0))
			rig.bike.collision_layer = 0
			rig.figure.update_pose(0.0)
			rig.figure.on_crash()
			rigs.append(rig)
			worst.append(0.0)
	for step: int in 200:
		await physics_steps(1)
		for i: int in rigs.size():
			worst[i] = maxf(worst[i], (rigs[i] as Rig).figure.ragdoll.reflexes.daze)
	for i: int in models.size():
		check(worst[i] < 0.01, "%s: a tumble from standstill does not stun: %.2f" % [models[i].id, worst[i]])
		check(worst[i + models.size()] > 0.3, "%s: a 4 m fall stuns: %.2f" % [models[i].id, worst[i + models.size()]])
	for rig: Rig in rigs:
		rig.free_all()
	await physics_steps(2)
	ground.free()
