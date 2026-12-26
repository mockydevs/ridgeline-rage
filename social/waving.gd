class_name Waving
extends FoodHands
## Lifts the right hand and waves it for a moment, over whatever else somebody does.

const LASTS: float = 2.4 ## s


static func wave(who: Person) -> void:
	if who.get_node_or_null(^"Waving") == null:
		var waving := Waving.new()
		waving.name = "Waving"
		waving.setup(who)


var _seen: int = -1


func _process(delta: float) -> void:
	time += delta
	if time >= LASTS:
		person.motion.hands.forget()
		queue_free()
		return
	if person.posed == _seen:
		return
	_seen = person.posed
	_read()
	var weight: float = smoothstep(0.0, 0.4, time) * (1.0 - smoothstep(LASTS - 0.45, LASTS, time))
	var limb: Array = ARMS[1]
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var shoulder: Vector3 = (_whole["RightShoulder"] as Transform3D) * (_rest[limb[0]][4] as Vector3)
	var to: Vector3 = shoulder + Vector3(0.24 + 0.13 * sin(time * 8.0), 0.27, -0.14)
	reach(limb, to, Vector3(1.0, -0.8, 0.2))
	hand(1, Vector3(0.25 * sin(time * 8.0), 1.0, 0.0), Vector3(0.0, 0.0, -1.0))
	share_twist(1)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
