class_name NewsHands
extends FoodHands
## The hands of a reporter with a microphone, or of whoever carries the camera on the shoulder.

const RAISES: float = 0.6 ## s
const STATION: String = "ZIWA NEWS" ## no real one

var works: bool = false
var camera: bool = false

var _raised: float = 0.0
var _time: float = 0.0


static func give_to(who: Person, with_camera: bool) -> NewsHands:
	var hands := NewsHands.new()
	hands.name = "NewsHands"
	hands.camera = with_camera
	hands.setup(who)
	if with_camera:
		hands._build_camera()
	else:
		hands._build_microphone()
	return hands


func _on(bone: String) -> BoneAttachment3D:
	var holds := BoneAttachment3D.new()
	holds.bone_name = bone
	skeleton.add_child(holds)
	return holds


func _build_microphone() -> void:
	# In the fist, the head of it past the thumb.
	var holds: BoneAttachment3D = _on("RightHand")
	var hand_: Transform3D = skeleton.get_bone_global_rest(skeleton.find_bone("RightHand"))
	var middle: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone("RightMiddleProximal")).origin
	var thumb: Vector3 = Vector3.FORWARD # at rest in the T-pose the thumbs point ahead
	var at: Vector3 = middle.lerp(hand_.origin, 0.15) + Vector3.DOWN * 0.032
	var kit := KitShapes.new()
	kit.cylinder(at - thumb * 0.09, at + thumb * 0.07, 0.013, Color(0.03, 0.03, 0.035))
	kit.soft(Vector3(0.052, 0.052, 0.05), at + thumb * 0.082, Color(0.10, 0.28, 0.55), 0.006)
	kit.soft(Vector3(0.05, 0.05, 0.062), at + thumb * 0.135, Color(0.02, 0.02, 0.022), 0.024, 4)
	var shown: MeshInstance3D = kit.part(KitShapes.look(0.7))
	shown.transform = hand_.affine_inverse() * shown.transform
	holds.add_child(shown)


func _build_camera() -> void:
	var holds: BoneAttachment3D = _on("UpperChest")
	var chest: Transform3D = skeleton.get_bone_global_rest(skeleton.find_bone("UpperChest"))
	var head: Vector3 = skeleton.get_bone_global_rest(skeleton.find_bone("Head")).origin
	var at := Vector3(0.155, head.y + 0.035, -0.02)
	var black := Color(0.028, 0.028, 0.032)
	var kit := KitShapes.new()
	kit.soft(Vector3(0.10, 0.155, 0.30), at, black, 0.012, 2)
	kit.soft(Vector3(0.085, 0.13, 0.09), at + Vector3(0.0, -0.005, 0.19), Color(0.07, 0.07, 0.075), 0.01)
	kit.cylinder(at + Vector3(0.0, 0.005, -0.15), at + Vector3(0.0, 0.005, -0.29), 0.042, black, 20)
	kit.cylinder(at + Vector3(0.0, 0.005, -0.29), at + Vector3(0.0, 0.005, -0.33), 0.054, Color(0.02, 0.02, 0.022), 20)
	kit.tube(PackedVector3Array([at + Vector3(0.0, 0.08, 0.10), at + Vector3(0.0, 0.135, 0.07), at + Vector3(0.0, 0.135, -0.09), at + Vector3(0.0, 0.08, -0.12)]), 0.011, black)
	kit.tube(PackedVector3Array([at + Vector3(-0.05, 0.03, -0.12), at + Vector3(-0.10, 0.035, -0.12), at + Vector3(-0.115, 0.035, -0.09)]), 0.014, black)
	kit.soft(Vector3(0.06, 0.035, 0.03), at + Vector3(0.0, 0.165, -0.13), Color(0.9, 0.9, 0.85), 0.006)
	var back: Transform3D = chest.affine_inverse()
	var shown: MeshInstance3D = kit.part(KitShapes.look(0.5))
	shown.transform = back * shown.transform
	holds.add_child(shown)
	for side: float in [1.0, -1.0]:
		var label := Label3D.new()
		label.text = STATION
		label.font_size = 64
		label.outline_size = 0
		label.pixel_size = 0.034 / 64.0
		label.modulate = Color(0.95, 0.80, 0.15)
		label.double_sided = false
		label.transform = back * Transform3D(Basis(Vector3.UP, PI * 0.5 * side), at + Vector3(0.0515 * side, 0.02, 0.0))
		holds.add_child(label)


func _process(delta: float) -> void:
	# The camera stays up while they walk; the microphone hangs in the hand.
	_raised = move_toward(_raised, float(works or camera), delta / RAISES)
	if _raised <= 0.0 or not person.visible:
		return
	_time += delta
	person.motion.pastime.pause(1.5)
	_read()
	var limb: Array = ARMS[1]
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var head: Vector3 = (_whole["Head"] as Transform3D).origin
	if camera:
		reach(limb, head + Vector3(0.20, -0.03, -0.22), Vector3(0.7, -1.0, -0.1))
		hand(1, Vector3(-0.35, 0.45, -0.85), Vector3(-0.9, 0.1, -0.1))
	else:
		reach(limb, head + Vector3(0.055 + sin(_time * 1.3) * 0.008, -0.13 + sin(_time * 0.9) * 0.01, -0.20), Vector3(0.7, -1.0, 0.05))
		hand(1, Vector3(-0.75, 0.25, 0.15), Vector3(-0.15, 0.25, 0.95))
	share_twist(1)
	var k: float = smoothstep(0.0, 1.0, _raised)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), k))
	_curled[1] = -1.0
	curl(1, lerpf(HandLife.HANGS, 0.72, k))
