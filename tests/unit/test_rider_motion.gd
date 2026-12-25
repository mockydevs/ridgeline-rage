extends TestCase
## The finished clips played on stand-in skeletons of different builds.

const Rigs: GDScript = preload("res://tests/unit/rider_motion_rig.gd")
const Converter: GDScript = preload("res://rider/motion/convert_bvh.gd")
const STEP: float = 1.0 / 60.0

var player: RiderMotionPlayer = RiderMotionPlayer.new()


func _builds() -> Array[Skeleton3D]:
	return [Rigs.make(0.85, 0.40, 0.43, 0.08), Rigs.make(1.18, 0.46, 0.37, 0.12)]


func _names() -> Array[StringName]:
	var names: Array[StringName] = []
	for spec: Dictionary in Converter.clips():
		names.append(spec["name"])
	return names


## Bone transforms in the world the rider travels through.
func _world(motion: RiderMotion, time: float, skeleton: Skeleton3D) -> Dictionary:
	var bones: Dictionary = Rigs.globals_of(skeleton, player.sample(motion, time, skeleton))
	var root: Transform3D = player.root_transform(motion, time, skeleton)
	for name: StringName in bones:
		bones[name] = root * bones[name]
	return bones


func test_planted_feet_do_not_slide() -> void:
	for skeleton: Skeleton3D in _builds():
		var runs: Dictionary = {}
		var worst: float = 0.0
		var worst_clip: StringName = &""
		var highest: float = 0.0
		var rest_height: float = skeleton.get_bone_global_rest(skeleton.find_bone("LeftToes")).origin.y
		for name: StringName in _names():
			var motion: RiderMotion = RiderMotionPlayer.load_motion(name)
			for side: int in 2:
				var bone: StringName = &"LeftToes" if side == 0 else &"RightToes"
				var held: bool = false
				var first: Vector3 = Vector3.ZERO
				# Half frames too, over two cycles of a loop.
				var frames: int = motion.frame_count * (4 if motion.loop else 2) - 1
				for i: int in frames:
					var frame: int = (i / 2) % motion.frame_count
					var down: bool = motion.planted(frame, side) and (i % 2 == 0 or motion.planted((frame + 1) % motion.frame_count, side))
					if not down:
						held = false
						continue
					var toe: Vector3 = _world(motion, i * STEP * 0.5, skeleton)[bone].origin
					if not held:
						first = toe
						held = true
						runs[name] = int(runs.get(name, 0)) + 1
					var slid: float = Vector2(toe.x - first.x, toe.z - first.z).length()
					if slid > worst:
						worst = slid
						worst_clip = name
					highest = maxf(highest, absf(toe.y - rest_height))
		check(worst < 0.02, "a planted foot slid %.3f m in %s" % [worst, worst_clip])
		check(highest < 0.02, "a planted foot left the floor by %.3f m" % highest)
		for name: StringName in [&"walk", &"run_loop_a", &"run_loop_b", &"stand_idle", &"run_stop_a", &"getup_front_a"]:
			check(int(runs.get(name, 0)) >= 1, "%s has no planted feet" % name)
		skeleton.free()


func test_knees_and_elbows_never_bend_backwards() -> void:
	for skeleton: Skeleton3D in _builds():
		for name: StringName in _names():
			var motion: RiderMotion = RiderMotionPlayer.load_motion(name)
			var worst: float = 0.0
			for i: int in range(0, motion.frame_count, 3):
				var bones: Dictionary = Rigs.globals_of(skeleton, player.sample(motion, i * STEP, skeleton))
				for side: String in ["Left", "Right"]:
					var thigh: Transform3D = bones[StringName(side + "UpperLeg")]
					var shin: Vector3 = bones[StringName(side + "Foot")].origin - bones[StringName(side + "LowerLeg")].origin
					worst = maxf(worst, -(thigh.basis.inverse() * shin).normalized().z)
					var upper: Transform3D = bones[StringName(side + "UpperArm")]
					var forearm: Vector3 = bones[StringName(side + "Hand")].origin - bones[StringName(side + "LowerArm")].origin
					worst = maxf(worst, (upper.basis.inverse() * forearm).normalized().z)
			check(worst < 0.17, "%s bends a joint backwards (%.2f)" % [name, worst])
		skeleton.free()


func test_loops_are_seamless() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var found: int = 0
	for name: StringName in _names():
		var motion: RiderMotion = RiderMotionPlayer.load_motion(name)
		if not motion.loop:
			continue
		found += 1
		var usual: float = 0.0
		var seam: float = 0.0
		var before: Dictionary = _world(motion, 0.0, skeleton)
		for i: int in range(1, motion.frame_count + 2):
			var after: Dictionary = _world(motion, i * STEP, skeleton)
			var moved: float = 0.0
			for bone: StringName in before:
				moved = maxf(moved, before[bone].origin.distance_to(after[bone].origin))
			if i >= motion.frame_count:
				seam = maxf(seam, moved)
			else:
				usual = maxf(usual, moved)
			before = after
		check(seam <= usual * 1.25 + 0.005, "%s jumps %.3f m at the seam, %.3f m elsewhere" % [name, seam, usual])
	check(found >= 6, "only %d loops" % found)
	skeleton.free()


func test_getups_start_still_on_the_floor_and_end_standing() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var standing: float = skeleton.get_bone_global_rest(0).origin.y
	for name: StringName in RiderMotionPlayer.GETUPS:
		var motion: RiderMotion = RiderMotionPlayer.load_motion(name)
		var first: Dictionary = _world(motion, 0.0, skeleton)
		var soon: Dictionary = _world(motion, 0.1, skeleton)
		var last: Dictionary = _world(motion, motion.duration(), skeleton)
		var nearly: Dictionary = _world(motion, motion.duration() - 0.1, skeleton)
		check(first[&"Hips"].origin.y < standing * 0.35, "%s does not start on the floor" % name)
		check(first[&"Head"].origin.y < standing * 0.5, "%s starts with the head up" % name)
		check(first[&"Hips"].origin.distance_to(soon[&"Hips"].origin) < 0.03, "%s does not start still" % name)
		check(last[&"Hips"].origin.y > standing * 0.85, "%s does not end standing" % name)
		check((last[&"Head"].origin - last[&"Hips"].origin).normalized().y > 0.85, "%s ends bent over" % name)
		check(last[&"Hips"].origin.distance_to(nearly[&"Hips"].origin) < 0.06, "%s ends moving" % name)
	skeleton.free()


func test_nothing_sinks_through_the_floor() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	for name: StringName in _names():
		var motion: RiderMotion = RiderMotionPlayer.load_motion(name)
		var lowest: float = 1.0
		for i: int in range(0, motion.frame_count, 4):
			var bones: Dictionary = _world(motion, i * STEP, skeleton)
			for bone: StringName in [&"Hips", &"Chest", &"Head", &"LeftLowerLeg", &"RightLowerLeg", &"LeftFoot", &"RightFoot"]:
				lowest = minf(lowest, bones[bone].origin.y)
		check(lowest > 0.0, "%s puts a joint %.3f m under the floor" % [name, -lowest])
	skeleton.free()


func test_root_motion_and_speed_matching() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	for name: StringName in [&"walk", &"run_loop_a", &"run_loop_b"]:
		var motion: RiderMotion = RiderMotionPlayer.load_motion(name)
		var moved: Vector3 = player.root_delta(motion, 0.0, 3.0, skeleton).origin
		check(moved.z < -2.0 and absf(moved.x) < 0.05, "%s should go straight forward, went %s" % [name, moved])
		var rate: float = player.playback_rate(motion, 5.0, skeleton)
		var covered: float = -player.root_delta(motion, 0.0, 4.0 * rate, skeleton).origin.z / 4.0
		check_near(covered, 5.0, 0.3, "%s played to match 5 m/s" % name)
	var run: RiderMotion = RiderMotionPlayer.load_motion(&"run_loop_a")
	check_between(-player.root_delta(run, 0.0, 1.0, skeleton).origin.z, 2.5, 5.0, "running speed")
	skeleton.free()


func test_planted_feet_follow_uneven_ground() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var height: Callable = func(x: float, _z: float) -> float: return 0.12 if x < 0.0 else -0.05
	var motion: RiderMotion = RiderMotionPlayer.load_motion(&"stand_idle")
	player.ground = height
	var bones: Dictionary = Rigs.globals_of(skeleton, player.sample(motion, 1.0, skeleton))
	player.ground = Callable()
	var rest: float = skeleton.get_bone_global_rest(skeleton.find_bone("LeftToes")).origin.y
	check_near(bones[&"LeftToes"].origin.y, rest + 0.12, 0.02, "left foot on the step")
	check_near(bones[&"RightToes"].origin.y, rest - 0.05, 0.02, "right foot in the dip")
	skeleton.free()


func test_any_rest_pose_gives_the_same_movement() -> void:
	var plain: Skeleton3D = Rigs.make()
	var odd: Skeleton3D = Rigs.make(1.0, 0.43, 0.40, 0.095, true, true)
	var motion: RiderMotion = RiderMotionPlayer.load_motion(&"punch_a")
	for time: float in [0.0, 1.0, 2.0]:
		var a: Dictionary = Rigs.globals_of(plain, player.sample(motion, time, plain))
		var b: Dictionary = Rigs.globals_of(odd, player.sample(motion, time, odd))
		for bone: StringName in [&"LeftHand", &"RightHand", &"Head", &"LeftFoot", &"RightFoot"]:
			check(a[bone].origin.distance_to(b[bone].origin) < 0.02, "%s differs on an A-posed rig at %.1f s" % [bone, time])
	plain.free()
	odd.free()


func test_hands_close_for_the_handlebars() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var i: int = skeleton.find_bone("LeftIndexProximal")
	var sit: Array[Transform3D] = player.sample(RiderMotionPlayer.load_motion(&"moto_sit"), 0.0, skeleton)
	check_between(sit[i].basis.get_rotation_quaternion().get_angle(), 0.6, 1.4, "finger curl on the grips")
	skeleton.free()


func test_best_getup_recognises_how_the_body_lies() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var turn: int = 0
	for base: StringName in RiderMotionPlayer.GETUPS:
		for name: StringName in [base, StringName(String(base) + "_mirror")]:
			var motion: RiderMotion = RiderMotionPlayer.load_motion(name)
			var pose: Array[Transform3D] = player.sample(motion, 0.0, skeleton)
			# Lay the same pose down facing any way.
			turn += 1
			pose[0] = Transform3D(Basis(Vector3.UP, turn * 1.3), Vector3.ZERO) * pose[0]
			player.apply(skeleton, pose)
			var chosen: StringName = player.best_getup(skeleton, Vector3.UP)
			check(chosen == name, "%s was taken for %s" % [name, chosen])
			var place: Transform3D = player.getup_root(motion, skeleton, Vector3.UP)
			var expected: Vector3 = Rigs.globals_of(skeleton, RiderMotionPlayer.capture_pose(skeleton))[&"Head"].origin
			var head: Vector3 = place * Rigs.globals_of(skeleton, player.sample(motion, 0.0, skeleton))[&"Head"].origin
			check(Vector2(head.x - expected.x, head.z - expected.z).length() < 0.05, "%s is placed off the body" % name)
	skeleton.free()


func test_blending_leads_from_any_pose_into_a_clip() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var motion: RiderMotion = RiderMotionPlayer.load_motion(&"walk")
	var from: Array[Transform3D] = player.sample(RiderMotionPlayer.load_motion(&"fall_forward"), 2.5, skeleton)
	var to: Array[Transform3D] = player.sample(motion, 0.3, skeleton)
	var start: Array[Transform3D] = RiderMotionPlayer.blend_poses(from, to, 0.0)
	var end: Array[Transform3D] = RiderMotionPlayer.blend_poses(from, to, 1.0)
	var half: Array[Transform3D] = RiderMotionPlayer.blend_poses(from, to, 0.5)
	check(start[0].origin.is_equal_approx(from[0].origin) and end[0].origin.is_equal_approx(to[0].origin), "blend ends")
	check(half[0].origin.y > from[0].origin.y + 0.2 and half[0].origin.y < to[0].origin.y - 0.2, "half way is between")
	skeleton.free()


func test_sampling_is_cheap() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var motion: RiderMotion = RiderMotionPlayer.load_motion(&"run_loop_a")
	# Warm up first and keep the best batch, so a busy machine does not decide the result.
	for i: int in 400:
		player.sample(motion, i * 0.013, skeleton)
	var best: float = INF
	for batch: int in 40:
		var start: int = Time.get_ticks_usec()
		for i: int in 50:
			player.sample(motion, i * 0.013, skeleton)
		best = minf(best, (Time.get_ticks_usec() - start) / 50.0)
	print("     sample: %.1f us" % best)
	check(best < 50.0, "one sample takes %.1f us" % best)
	skeleton.free()


func test_empty_motion_is_safe() -> void:
	var skeleton: Skeleton3D = Rigs.make()
	var empty := RiderMotion.new()
	var sampled: Array[Transform3D] = player.sample(empty, 0.5, skeleton)
	check(sampled.size() == skeleton.get_bone_count(), "empty clip returns rest pose")
	var root: Transform3D = player.root_transform(empty, 0.5, skeleton)
	check(root.is_equal_approx(Transform3D.IDENTITY), "empty clip returns identity root")
	skeleton.free()
