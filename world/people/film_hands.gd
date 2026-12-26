class_name FilmHands
extends FoodHands
## Somebody who films with the phone: it is held up before the face, and now and then a little higher or
## to the side.

const RAISES: float = 0.7 ## s

var films: bool = false

var _side: int = 1
var _raised: float = 0.0
var _time: float = 0.0
var _phone: Node3D


static func give(who: Person, number: int) -> FilmHands:
	var hands := FilmHands.new()
	hands.name = "FilmHands"
	hands._side = 1 if number % 5 != 0 else 0
	hands._time = number * 2.3
	hands.setup(who)
	ClubWear.phone(who, hands._side)
	hands._phone = who._skeleton.get_node_or_null(^"Phone") as Node3D
	if hands._phone != null:
		hands._phone.name = "FilmPhone"
		hands._phone.visible = false
	return hands


func _process(delta: float) -> void:
	_raised = move_toward(_raised, float(films), delta / RAISES)
	if _phone != null:
		_phone.visible = _raised > 0.25
	if _raised <= 0.0 or not person.visible:
		return
	_time += delta
	_read()
	var out: float = _side * 2.0 - 1.0
	var limb: Array = ARMS[_side]
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var head: Transform3D = _whole["Head"]
	# Slow: a hand that holds something up for minutes drifts.
	var drift := Vector3(sin(_time * 0.7) * 0.025, sin(_time * 0.43 + 1.0) * 0.03, sin(_time * 0.31) * 0.015)
	reach(limb, head.origin + Vector3(0.07 * out, -0.075, -0.39) + drift, Vector3(0.55 * out, -1.0, 0.1))
	hand(_side, Vector3(-0.22 * out, 0.95, -0.12), Vector3(-0.35 * out, 0.10, 0.9))
	share_twist(_side)
	var k: float = smoothstep(0.0, 1.0, _raised)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), k))
	_curled[_side] = -1.0
	curl(_side, lerpf(HandLife.HANGS, 0.42, k))
	if _raised >= 1.0 or films:
		person.motion.pastime.pause(1.5)
