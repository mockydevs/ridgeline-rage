class_name TakeCover
extends Poser
## Somebody hears shots: down flat on the ground, or low on their heels, with both hands over the head.
## let_go() gets them up again, and then it removes itself.

const DOWN: Vector2 = Vector2(0.75, 0.5) ## s to get down, flat and crouching
const UP: float = 1.3 ## s to get up

var flat: bool = false
var over: bool = false

var _down: float = 0.0
var _ends: bool = false
var _time: float = 0.0
var _from: Dictionary = {} # where hips, hands and feet were


static func begin(who: Person, lies: bool) -> TakeCover:
	var one := TakeCover.new()
	one.name = "TakeCover"
	one.flat = lies
	one.setup(who)
	for bone: String in ["Hips", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]:
		one._from[bone] = who.joint(bone)
	one._time = who.get_instance_id() % 100 * 0.1
	one.on = true
	return one


func let_go() -> void:
	_ends = true


func stop() -> void:
	if over:
		return
	over = true
	on = false
	queue_free()


func _pose(delta: float) -> void:
	_time += delta
	_down = move_toward(_down, float(not _ends), delta / (UP if _ends else (DOWN.x if flat else DOWN.y)))
	if _ends and _down <= 0.0:
		stop()
		return
	FaceLife.of(person).fright = _down
	# Down on the heels first; whoever lies down goes on forwards from there.
	var low: float = smoothstep(0.0, 0.55 if flat else 1.0, _down)
	var lies: float = smoothstep(0.35, 1.0, _down) if flat else 0.0
	var shakes: float = sin(_time * 17.0) * 0.004 * _down
	var tall: float = hips_at_rest().y
	var hips: Vector3 = (_from["Hips"] as Vector3).lerp(Vector3(shakes, tall * 0.40, 0.14), low).lerp(Vector3(shakes, 0.115, -0.05), lies)
	var lean: float = lerpf(lerpf(0.0, -0.55, low), -PI * 0.5 + 0.03, lies)
	place_hips(hips, Basis(Vector3.RIGHT, lean))
	var bow: float = lerpf(-0.20 * low, 0.015, lies)
	for n: int in range(1, 4):
		turn(TRUNK[n], Basis(Vector3.RIGHT, lean + bow * n))
	turn("Neck", Basis(Vector3.RIGHT, lean + bow * 4.0 - 0.15 * low * (1.0 - lies)))
	# Flat, the face is turned to the side.
	turn("Head", Basis(Vector3.RIGHT, lean + bow * 4.0 - lerpf(0.45 * low, 0.0, lies)) * Basis(Vector3.UP, 0.9 * lies))
	var head: Transform3D = _whole["Head"]
	var crown: Vector3 = head.origin + Basis(Vector3.RIGHT, lean + bow * 4.0) * Vector3(0.0, 0.11, 0.09)
	for side: int in 2:
		var out: float = side * 2.0 - 1.0
		var name_: String = ["Left", "Right"][side]
		turn(name_ + "Shoulder", Basis(Vector3.RIGHT, lean + bow * 3.0))
		var arm: Array = Person.LIMBS[side].slice(4)
		var holds: Vector3 = crown + Vector3(0.055 * out, 0.02, 0.0)
		reach(arm, (_from[name_ + "Hand"] as Vector3).lerp(holds, low), Vector3(1.0 * out, lerpf(-0.6, 0.05, lies), lerpf(-0.5, -0.45, lies)))
		if low > 0.4:
			hand(side, Vector3(-0.75 * out, 0.25, 0.35 - lies * 0.7), Vector3(-0.15 * out, -0.75, -0.65 + lies * 0.5))
			share_twist(side)
		curl(side, 0.3)
		var leg: Array = Person.LIMBS[side].slice(0, 4)
		var stood: Vector3 = _from[name_ + "Foot"]
		var on_ground := Vector3(0.13 * out, 0.10, 0.02 + 0.10 * side)
		var behind := Vector3(0.15 * out, 0.075, hips.z + (length(leg[0], leg[1]) + length(leg[1], leg[2])) * (0.99 - 0.05 * side))
		reach(leg, stood.lerp(on_ground, low).lerp(behind, lies), Vector3(0.30 * out, lerpf(0.0, -0.25, lies), lerpf(-1.0, -0.2, lies)))
		# On the ball of the foot, and stretched out on the instep when they lie.
		turn(leg[2], Basis(Vector3.RIGHT, lerpf(-0.45 * low * float(side), -1.25, lies)))
		if leg.size() > 3:
			turn_with(leg[3])
