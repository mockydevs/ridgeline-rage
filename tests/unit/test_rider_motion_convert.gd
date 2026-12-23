extends TestCase
## The BVH converter on a hand-written file, and the finished library on disk.

const Converter: GDScript = preload("res://rider/motion/convert_bvh.gd")
const HOLD: int = 12

# name, parent, offset. The source faces +Z with its left at +X, as the CMU files do.
const JOINTS: Array = [
	["Hips", "", Vector3(0, 0, 0)], ["LowerBack", "Hips", Vector3.ZERO], ["Spine", "LowerBack", Vector3(0, 2, 0)],
	["Spine1", "Spine", Vector3(0, 2, 0)], ["Neck1", "Spine1", Vector3(0, 2, 0)], ["Head", "Neck1", Vector3(0, 1.5, 0)],
	["LeftShoulder", "Spine1", Vector3.ZERO], ["LeftArm", "LeftShoulder", Vector3(3, 1, 0)],
	["LeftForeArm", "LeftArm", Vector3(5, 0, 0)], ["LeftHand", "LeftForeArm", Vector3(4, 0, 0)],
	["RightShoulder", "Spine1", Vector3.ZERO], ["RightArm", "RightShoulder", Vector3(-3, 1, 0)],
	["RightForeArm", "RightArm", Vector3(-5, 0, 0)], ["RightHand", "RightForeArm", Vector3(-4, 0, 0)],
	["LeftUpLeg", "Hips", Vector3(1.6, -1.8, 0)], ["LeftLeg", "LeftUpLeg", Vector3(0, -7.5, 0)],
	["LeftFoot", "LeftLeg", Vector3(0, -7.5, 0)], ["LeftToeBase", "LeftFoot", Vector3(0, -0.5, 2)],
	["RightUpLeg", "Hips", Vector3(-1.6, -1.8, 0)], ["RightLeg", "RightUpLeg", Vector3(0, -7.5, 0)],
	["RightFoot", "RightLeg", Vector3(0, -7.5, 0)], ["RightToeBase", "RightFoot", Vector3(0, -0.5, 2)],
]


## A file whose first frame is the T-pose and then holds each pose ({joint: degrees as x, y, z}).
func _bvh(poses: Array[Dictionary]) -> String:
	var text: String = "HIERARCHY\n" + _joint("Hips", true) + "MOTION\nFrames: %d\nFrame Time: .0083333\n" % (1 + poses.size() * HOLD)
	text += _frame({})
	for pose: Dictionary in poses:
		for i: int in HOLD:
			text += _frame(pose)
	return text


func _joint(name: String, root: bool) -> String:
	var offset: Vector3 = Vector3.ZERO
	for joint: Array in JOINTS:
		if joint[0] == name:
			offset = joint[2]
	var text: String = "%s %s\n{\nOFFSET %f %f %f\n" % ["ROOT" if root else "JOINT", name, offset.x, offset.y, offset.z]
	text += "CHANNELS %s Zrotation Yrotation Xrotation\n" % ("6 Xposition Yposition Zposition" if root else "3")
	for joint: Array in JOINTS:
		if joint[1] == name:
			text += _joint(joint[0], false)
	return text + "}\n"


func _frame(pose: Dictionary) -> String:
	var order: PackedStringArray = []
	_order("Hips", order)
	var values: PackedStringArray = ["0", "17", "0"]
	for name: String in order:
		var r: Vector3 = pose.get(name, Vector3.ZERO)
		values.append_array([str(r.z), str(r.y), str(r.x)])
	return " ".join(values) + "\n"


func _order(name: String, out: PackedStringArray) -> void:
	out.append(name)
	for joint: Array in JOINTS:
		if joint[1] == name:
			_order(joint[0], out)


func _converted(pose: Dictionary) -> Dictionary:
	return Converter.retarget(Converter.parse_bvh(_bvh([pose])))


func _rotation(source: Dictionary, bone: StringName) -> Quaternion:
	return source["rotations"][(HOLD / 2) * 22 + RiderMotion.BONES.find(bone)]


func _position(source: Dictionary, bone: StringName) -> Vector3:
	return source["positions"][(HOLD / 2) * 22 + RiderMotion.BONES.find(bone)]


func test_t_pose_stays_t_pose() -> void:
	var source: Dictionary = _converted({})
	for bone: StringName in RiderMotion.BONES:
		check(_rotation(source, bone).angle_to(Quaternion.IDENTITY) < 0.001, "%s turned in a T-pose" % bone)
	check(_position(source, &"LeftHand").x < -0.5, "the left hand is on the left (-X)")
	check(_position(source, &"RightHand").x > 0.5, "the right hand is on the right")
	check(_position(source, &"LeftToes").z < _position(source, &"LeftFoot").z - 0.05, "toes point forward (-Z)")


func test_raised_left_arm_is_the_left_arm() -> void:
	var source: Dictionary = _converted({"LeftArm": Vector3(0, 0, 70)})
	check((_rotation(source, &"LeftUpperArm") * Vector3.LEFT).y > 0.9, "left upper arm points up")
	check((_rotation(source, &"RightUpperArm") * Vector3.RIGHT).y < 0.01, "right arm stays level")
	check(_position(source, &"LeftHand").y > _position(source, &"RightHand").y + 0.4, "left hand is the high one")
	check(_position(source, &"LeftHand").x < 0.0, "the raised hand is on the left side")


func test_forward_bends_stay_forward() -> void:
	# Facing +Z in the file, a knee bent the natural way takes the foot towards -Z, which is behind.
	var source: Dictionary = _converted({"RightLeg": Vector3(90, 0, 0), "LeftForeArm": Vector3(0, -80, 0)})
	check(_position(source, &"RightFoot").z > _position(source, &"RightLowerLeg").z + 0.4, "right heel goes back (+Z)")
	check(_position(source, &"LeftHand").z < _position(source, &"LeftLowerArm").z - 0.2, "left elbow brings the hand forward")


func test_backward_joints_are_opened() -> void:
	var source: Dictionary = _converted({"LeftLeg": Vector3(-60, 0, 0), "RightForeArm": Vector3(0, -60, 0)})
	var shin: Vector3 = _position(source, &"LeftFoot") - _position(source, &"LeftLowerLeg")
	check(shin.normalized().z > -0.1, "knee no longer folds forward: %s" % shin)
	var forearm: Vector3 = _position(source, &"RightHand") - _position(source, &"RightLowerArm")
	check(forearm.normalized().z < 0.1, "elbow no longer folds backwards: %s" % forearm)


func test_filter_removes_spikes_and_keeps_impacts() -> void:
	var values: Array[Quaternion] = []
	for i: int in 40:
		var angle: float = 1.2 if i >= 20 else 0.0
		if i == 8:
			angle = 1.5
		values.append(Quaternion(Vector3.RIGHT, angle))
	var out: Array[Quaternion] = Converter.clean(values, 1)
	check(out[8].get_angle() < 0.05, "single-frame spike removed")
	check(out[19].get_angle() < 0.1 and out[20].get_angle() > 1.1, "a hard step is not smeared")


func test_library_is_complete_and_small() -> void:
	var total: int = 0
	var names: PackedStringArray = []
	for spec: Dictionary in Converter.clips():
		var path: String = "res://assets/rider/motions/%s.res" % spec["name"]
		var motion: RiderMotion = RiderMotionPlayer.load_motion(spec["name"])
		check(motion != null and motion.frame_count > 30, "%s is missing" % spec["name"])
		total += FileAccess.get_file_as_bytes(path).size()
		names.append(spec["name"])
	for wanted: String in ["getup_front_a", "getup_back_a", "roll_to_front", "crawl", "stand_idle", "walk",
			"run_loop_a", "run_loop_b", "run_stop_a", "stumble_a", "fall_forward", "fall_rug_pull",
			"limp_loop", "moto_sit", "punch_a", "kick_a"]:
		check(wanted in names, "no clip called " + wanted)
	check(total < 4 * 1024 * 1024, "library is %d bytes" % total)


func test_mirroring_twice_is_the_original() -> void:
	for spec: Dictionary in Converter.clips():
		var motion: RiderMotion = RiderMotionPlayer.load_motion(spec["name"])
		var once: RiderMotion = motion.mirrored()
		var twice: RiderMotion = once.mirrored()
		check(twice.rotations == motion.rotations and twice.hips == motion.hips and twice.root == motion.root
			and twice.toes == motion.toes and twice.contacts == motion.contacts and twice.weights == motion.weights,
			"%s changed after two mirrors" % spec["name"])
		check(once.rotations != motion.rotations, "%s: mirroring did nothing" % spec["name"])
	var walk: RiderMotion = RiderMotionPlayer.load_motion(&"walk")
	var mirrored: RiderMotion = RiderMotionPlayer.load_motion(&"walk_mirror")
	var left: Vector3 = walk.rotation_of(10, RiderMotion.BONES.find(&"LeftUpperArm")) * Vector3.LEFT
	var right: Vector3 = mirrored.rotation_of(10, RiderMotion.BONES.find(&"RightUpperArm")) * Vector3.RIGHT
	check(right.distance_to(Vector3(-left.x, left.y, left.z)) < 0.01, "the mirrored right arm copies the left arm")
