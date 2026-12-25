extends TestCase
## Getting up again: from many resting poses, on the flat and on a slope, the rider stands, walks
## back without skating, and ends seated.

const Rig = preload("res://tests/unit/rider_rig.gd")
const FALLS: int = 20
const HEIGHT: float = 500.0
const SLOPE: float = 0.2618 ## 15 degrees


func _ground(z: float, slope: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(400.0, 4.0, 60.0)
	shape.position.y = -2.0
	body.add_child(shape)
	body.position = Vector3(0.0, HEIGHT, z)
	body.rotation.x = slope
	tree.root.add_child(body)
	return body


func _height(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 8.0, 1)
	var hit: Dictionary = tree.root.world_3d.direct_space_state.intersect_ray(ray)
	return (hit["position"] as Vector3).y if not hit.is_empty() else INF


func test_gets_up_from_twenty_falls() -> void:
	var grounds: Array[StaticBody3D] = [_ground(0.0, 0.0), _ground(200.0, SLOPE)]
	await physics_steps(2)
	var random := RandomNumberGenerator.new()
	random.seed = 5
	var rigs: Array = []
	for i: int in FALLS:
		var on_slope: int = i % 2
		var at := Vector3((i / 2) * 16.0 - 72.0, HEIGHT, 200.0 * on_slope)
		at.y = _height(at) + random.randf_range(0.0, 0.5)
		var rig: Rig = Rig.new(self, &"savanna_450", at)
		rig.bike.basis = Basis(Vector3.UP, random.randf_range(-PI, PI)) * Basis(Vector3.BACK, random.randf_range(-1.2, 1.2))
		rig.visual.global_transform = rig.bike.global_transform
		rig.bike.linear_velocity = -rig.bike.basis.z * random.randf_range(1.0, 9.0) + Vector3.UP * random.randf_range(0.0, 2.0)
		rig.bike.angular_velocity = Vector3(random.randf_range(-4, 4), random.randf_range(-4, 4), random.randf_range(-4, 4))
		rig.figure.update_pose(0.0)
		rigs.append(rig)
	await physics_steps(1)
	for rig: Rig in rigs:
		rig.figure.on_crash()
	await physics_steps(600)

	# Each bike stands upright a few metres from its rider.
	var done: Array[bool] = []
	done.resize(FALLS)
	var clips: Dictionary = {}
	for i: int in FALLS:
		var rig: Rig = rigs[i]
		var at: Vector3 = rig.figure.get_ragdoll_position() + Vector3(random.randf_range(2.0, 4.0), 0.0, random.randf_range(-3.0, 3.0))
		at.y = _height(at)
		rig.bike.global_transform = Transform3D(Basis.IDENTITY, at)
		rig.visual.global_transform = rig.bike.global_transform
		rig.bike.linear_velocity = Vector3.ZERO
		rig.bike.angular_velocity = Vector3.ZERO
		rig.figure.recovered.connect(func() -> void: done[i] = true)
	await physics_steps(2)
	for rig: Rig in rigs:
		rig.figure.recover_to_bike(rig.bike.global_transform)
		if rig.figure.recovery is RiderMotionRecovery:
			clips[(rig.figure.recovery as RiderMotionRecovery).clip_name] = true

	var took: PackedInt32Array = []
	took.resize(FALLS)
	var tallest: PackedFloat32Array = []
	tallest.resize(FALLS)
	var sunk: float = 0.0
	var jump: float = 0.0
	var slide: float = 0.0
	var planted: Dictionary = {}
	var last: Dictionary = {}
	for step: int in 1500:
		for i: int in FALLS:
			var rig: Rig = rigs[i]
			if done[i]:
				continue
			took[i] = step + 1
			rig.figure.update_pose(1.0 / 60.0)
			if done[i]:
				continue
			var hips: Vector3 = rig.figure.get_ragdoll_position()
			if last.has(i):
				jump = maxf(jump, hips.distance_to(last[i]))
			last[i] = hips
			var head: Vector3 = rig.bone("Head").origin
			tallest[i] = maxf(tallest[i], head.y - _height(head))
			var motion: RiderMotionRecovery = rig.figure.recovery as RiderMotionRecovery
			# The first moments blend out of the ragdoll's pose, which may lie a little into the ground.
			if step > 30:
				for bone: String in ["Head", "Hips", "LeftHand", "RightHand", "LeftToes", "RightToes"]:
					var p: Vector3 = rig.bone(bone).origin
					sunk = maxf(sunk, _height(p) - p.y)
			if motion != null and motion.stage <= RiderMotionRecovery.Stage.RUN:
				for side: int in 2:
					var key: int = i * 2 + side
					var clip: Resource = motion.clip
					var frame: int = int(motion.clip_time * 60.0)
					var count: int = clip.get("frame_count")
					frame = posmod(frame, count) if clip.get("loop") else mini(frame, count - 1)
					var toes: Vector3 = rig.bone(("Left" if side == 0 else "Right") + "Toes").origin
					var settled: bool = motion._time > 0.4 or motion.stage == RiderMotionRecovery.Stage.GET_UP and step > 30
					if settled and clip.call(&"planted", frame, side) and toes.y - _height(toes) < 0.12:
						if not planted.has(key) or planted[key][0] != motion.stage:
							planted[key] = [motion.stage, toes]
						var from: Vector3 = planted[key][1]
						slide = maxf(slide, Vector2(toes.x - from.x, toes.z - from.z).length())
					else:
						planted.erase(key)

	var longest: int = 0
	for i: int in FALLS:
		longest = maxi(longest, took[i])
	print("  slowest recovery %.1f s" % (longest / 60.0))
	var finished: int = 0
	var lowest_head: float = INF
	var worst_hand: float = 0.0
	for i: int in FALLS:
		finished += int(done[i])
		lowest_head = minf(lowest_head, tallest[i])
		worst_hand = maxf(worst_hand, (rigs[i] as Rig).hand_error())
	print("  %d of %d recovered with %s; head reached at least %.2f m, sunk %.0f mm, biggest step %.2f m, planted feet slid %.0f mm"
			% [finished, FALLS, clips.keys(), lowest_head, sunk * 1000.0, jump, slide * 1000.0])
	check(finished == FALLS, "all recovered within 25 s: %d" % finished)
	check(lowest_head > 1.3, "every rider stood up")
	check_between(jump, 0.0, 0.25, "no teleporting")
	check_between(worst_hand, 0.0, 0.015, "seated with hands on the bars")
	if RiderMotionRecovery.available():
		check_between(sunk, 0.0, 0.03, "nothing sinks through the ground")
		check_between(slide, 0.0, 0.01, "planted feet stay put")
		check_between(longest / 60.0, 3.0, 6.0, "seconds from lying still to riding")
	for rig: Rig in rigs:
		rig.free_all()
	for ground: StaticBody3D in grounds:
		ground.free()


func test_detached_recovery_and_ragdoll_guards() -> void:
	var plain := RiderRecovery.new()
	check_near(plain.ground(Vector3(1.0, 2.5, 3.0)), 2.5, 0.001, "detached ground returns point y")
	check(plain.ground_normal(Vector3.ZERO).is_equal_approx(Vector3.UP), "detached normal returns up")

	var motion := RiderMotionRecovery.new()
	check(motion.hips_position().is_equal_approx(Vector3.ZERO), "hips_position before begin returns zero")

	var ragdoll := RiderRagdoll.new()
	check(ragdoll.pelvis_position().is_equal_approx(Vector3.ZERO), "empty ragdoll pelvis returns origin")
	ragdoll.drive(null, Transform3D.IDENTITY)
	ragdoll.free()

	var leant: Transform3D = BikeBoarding.leant(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), 1.0, 0.0)
	check(leant.basis.is_finite(), "BikeBoarding.leant stays finite when bike faces X")
