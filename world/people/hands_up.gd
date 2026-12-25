class_name HandsUp
extends PressHands
## Somebody who is threatened: both hands come up beside the shoulders, open, palms to whoever threatens,
## and tremble a little. The face is afraid. let_go() brings them down again.

const RISES: float = 0.55 ## s
const HELD := Vector3(0.27, 0.10, -0.27) ## from the shoulder, outwards, up, and to the front

var _up: float = 0.0
var _ends: bool = false
var _seen: int = -1


static func of(who: Person) -> HandsUp:
	return who.get_node_or_null(^"HandsUp") as HandsUp


static func raise(who: Person) -> HandsUp:
	var one: HandsUp = of(who)
	if one == null:
		one = HandsUp.new()
		one.name = "HandsUp"
		one.setup(who)
	one._ends = false
	return one


func let_go() -> void:
	_ends = true


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	time += delta
	_up = move_toward(_up, float(not _ends), delta / (RISES if not _ends else 0.35))
	FaceLife.of(person).fright = 0.8 * float(not _ends)
	if _ends and _up <= 0.0:
		person.motion.hands.forget()
		person.remove_child(self)
		queue_free()
		return
	if person.posed == _seen or person.taken or person.swimming:
		return
	_seen = person.posed
	_whole.clear()
	_read()
	_incline(-0.05 * _up, 0.0)
	for side: int in 2:
		var out: float = side * 2.0 - 1.0
		var limb: Array = ARMS[side]
		var from: Vector3 = (_whole[["LeftShoulder", "RightShoulder"][side]] as Transform3D) * (_rest[limb[0]][4] as Vector3)
		# One hand is up a little before the other, and neither is quite still.
		var weight: float = smoothstep(0.0, 1.0, clampf(_up * 1.25 - 0.25 * side, 0.0, 1.0))
		var shakes := Vector3(sin(time * 9.1 + side * 2.0), sin(time * 11.3 + side), sin(time * 7.7 + side * 4.0)) * 0.003 + Vector3(0.0, sin(time * 1.9 + side) * 0.008, 0.0)
		var own: Array[Quaternion] = []
		for bone: String in limb:
			own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
		reach(limb, from + Vector3(HELD.x * out, HELD.y + 0.03 * side, HELD.z) + shakes, Vector3(0.55 * out, -1.0, 0.15))
		hand(side, Vector3(0.16 * out, 0.97, 0.10).normalized(), Vector3(-0.12 * out, 0.0, -1.0).normalized())
		share_twist(side)
		for n: int in 3:
			var bone: int = _rest[limb[n]][0]
			skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
		_curled[side] = -1.0
		curl(side, lerpf(HandLife.HANGS, 0.16, weight))
