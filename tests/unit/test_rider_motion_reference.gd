extends TestCase
## Sampled poses must stay what they were when the reference file was recorded, however sample() is
## written. Record again (record()) only when a change to the movement itself is intended.
##
## The reference was recorded by the version that solved every call from scratch. On a stored 60 fps
## frame the result must be the same. Between frames, sample() blends finished bone rotations instead of
## blending first and solving after, which may differ by under half a degree and a few millimetres.
## On uneven ground it starts from the stored legs, which leaves the joints in place but may twist a leg
## bone by under a degree.

const Rigs: GDScript = preload("res://tests/unit/rider_motion_rig.gd")
const FILE: String = "res://tests/unit/rider_motion_poses.bin"
# clip, time, ik, fingers, uneven ground
const CASES: Array = [
	[&"walk", 0.0, true, true, false], [&"walk", 0.5, true, true, false], [&"run_loop_a", 0.25, true, true, false],
	[&"run_loop_a", 5.0, true, false, false], [&"stand_idle", 1.0, true, true, true],
	[&"run_stop_a", 1.9, true, true, false], [&"getup_front_a", 3.3, true, true, false],
	[&"fall_forward", 1.75, true, true, false], [&"punch_a_mirror", 1.2, true, true, false],
	[&"moto_sit", 0.5, false, true, false], [&"limp_loop", 0.75, false, false, false],
	[&"walk", 0.437, true, true, false], [&"walk", 1.1149, true, true, false],
	[&"run_loop_a", 0.251, true, true, false], [&"getup_back_a", 0.02, true, true, false],
	[&"fall_forward", 1.77, true, true, false], [&"punch_a_mirror", 1.21, true, true, false],
	[&"walk", 0.437, true, true, true], [&"limp_loop", 0.73, false, false, false],
]


## A plain rig, one with other proportions, and an A-posed one with odd bone axes.
static func _rigs() -> Array[Skeleton3D]:
	return [Rigs.make(), Rigs.make(1.18, 0.46, 0.37, 0.12), Rigs.make(0.9, 0.43, 0.40, 0.095, true, true)]


static func _sample(player: RiderMotionPlayer, case: Array, skeleton: Skeleton3D) -> Array[Transform3D]:
	player.ik = case[2]
	player.fingers = case[3]
	player.ground = (func(x: float, _z: float) -> float: return 0.1 if x < 0.0 else -0.04) if case[4] else Callable()
	return player.sample(RiderMotionPlayer.load_motion(case[0]), case[1], skeleton)


static func record() -> void:
	var file: FileAccess = FileAccess.open(FILE, FileAccess.WRITE)
	var player: RiderMotionPlayer = RiderMotionPlayer.new()
	for skeleton: Skeleton3D in _rigs():
		for case: Array in CASES:
			for bone: Transform3D in _sample(player, case, skeleton):
				for v: Vector3 in [bone.basis.x, bone.basis.y, bone.basis.z, bone.origin]:
					for i: int in 3:
						file.store_float(v[i])
		skeleton.free()


func test_poses_match_the_recorded_ones() -> void:
	var file: FileAccess = FileAccess.open(FILE, FileAccess.READ)
	check(file != null, "no reference file")
	if file == null:
		return
	var player: RiderMotionPlayer = RiderMotionPlayer.new()
	# Worst difference on stored frames [0], between them [1] and on uneven ground [2].
	var turned: Array[float] = [0.0, 0.0, 0.0]
	var moved: Array[float] = [0.0, 0.0, 0.0]
	for skeleton: Skeleton3D in _rigs():
		for case: Array in CASES:
			var kind: int = 0 if is_equal_approx(case[1] * 60.0, roundf(case[1] * 60.0)) else 1
			if case[4]:
				kind = 2
			var pose: Array[Transform3D] = _sample(player, case, skeleton)
			var recorded: Array[Transform3D] = []
			for bone: Transform3D in pose:
				var v: Array[Vector3] = []
				for i: int in 4:
					v.append(Vector3(file.get_float(), file.get_float(), file.get_float()))
				recorded.append(Transform3D(Basis(v[0], v[1], v[2]), v[3]))
				for i: int in 3:
					turned[kind] = maxf(turned[kind], bone.basis[i].distance_to(v[i]))
			# Where the joints end up, which is what shows.
			var now: Dictionary = Rigs.globals_of(skeleton, pose)
			var then: Dictionary = Rigs.globals_of(skeleton, recorded)
			for name: StringName in now:
				moved[kind] = maxf(moved[kind], now[name].origin.distance_to(then[name].origin))
		skeleton.free()
	check(file.get_position() == file.get_length(), "the reference holds a different number of bones")
	check(turned[0] < 0.001, "a bone turned %.5f from the reference on a stored frame" % turned[0])
	check(moved[0] < 0.0005, "a joint moved %.5f m from the reference on a stored frame" % moved[0])
	check(turned[1] < 0.008, "a bone turned %.5f from the reference between frames" % turned[1])
	check(moved[1] < 0.005, "a joint moved %.5f m from the reference between frames" % moved[1])
	check(turned[2] < 0.015, "a bone turned %.5f from the reference on uneven ground" % turned[2])
	check(moved[2] < 0.002, "a joint moved %.5f m from the reference on uneven ground" % moved[2])
	print("     reference: stored %.5f / %.5f m, between %.5f / %.5f m, terrain %.5f / %.5f m"
		% [turned[0], moved[0], turned[1], moved[1], turned[2], moved[2]])
