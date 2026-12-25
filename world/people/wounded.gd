class_name Wounded
extends PressHands
## What a cut does to somebody: they press a hand on it, go bent and slower, and get weaker with what
## they lose. Wound shows and counts the blood; this is the person. Whoever runs the place asks
## pace() and is_spent().

const WEAK: float = 0.30 ## lost at which nobody stays on their feet
const DEADLY: float = 0.62 ## lost at which they die
const SLOWEST: float = 0.42 ## what is left of their pace just before they fall
const MENDS: float = 0.006 ## per s, of what was lost, once it is bound
const REACHES: float = 0.22 ## s until the hand has found it
const KEEPS: float = 5.0 ## s that the hand stays there once it is bound

var wound: Wound
var hand_free: bool = true ## false while the hands have something else to do

var _hold: float = 0.0
var _side: int = 0 ## the hand that presses
var _bound: float = 0.0
var _seen: int = -1
var _sways: float = 0.0
var _at := Vector3.INF


## Somebody is cut by a blade. damage: that of the blow.
static func cut(who: Person, at: Vector3, way: Vector3, damage: float) -> Wounded:
	var one: Wounded = of(who)
	if one == null:
		one = Wounded.new()
		one.name = "Wounded"
		one.setup(who)
	one.wound = Wound.cut(who, _near_side(who, at, way), way, clampf(damage / 40.0, 0.25, 1.0))
	one._bound = 0.0
	one._choose()
	return one


## The edge has often gone on through by then: the cut is on the side the blow came from.
static func _near_side(who: Person, at: Vector3, way: Vector3) -> Vector3:
	var flat := Vector3(way.x, 0.0, way.z)
	if flat.length() < 0.05:
		return at
	flat = flat.normalized()
	var middle: Vector3 = who.global_transform * Geometry3D.get_closest_point_to_segment(who.global_transform.affine_inverse() * at, who.joint("Hips"), who.joint("Head"))
	return at - flat * maxf((at - middle).dot(flat) * 2.0, 0.0)


static func of(who: Person) -> Wounded:
	return who.get_node_or_null(^"Wounded") as Wounded


## Whole again.
static func clear(who: Person) -> void:
	var one: Wounded = of(who)
	if one != null:
		who.remove_child(one)
		one.queue_free()
		who.motion.hands.forget()
	Wound.clear(who)


## 0 well to 1 about to fall.
func weak() -> float:
	return clampf(wound.lost / WEAK, 0.0, 1.0)


## What is left of their pace. A cut leg limps from the start.
func pace() -> float:
	return lerpf(0.72 if wound.limb.ends_with("Leg") else 0.94, SLOWEST, weak())


func is_spent() -> bool:
	return wound.lost >= WEAK


func is_deadly() -> bool:
	return wound.lost >= DEADLY


func bleeds() -> bool:
	return wound.bleeds > 0.03 and not wound.bound


func bind() -> void:
	wound.bind()


## The hand of the other side, unless both can get there; none reaches a shin.
func _choose() -> void:
	var limb: String = wound.limb
	if limb.begins_with("Left"):
		_side = 0 if limb.ends_with("Leg") else 1
	elif limb.begins_with("Right"):
		_side = 1 if limb.ends_with("Leg") else 0
	else:
		_side = 0 if (person.global_transform.affine_inverse() * wound.place()).x < 0.0 else 1
	_at = Vector3.INF


func _can() -> bool:
	return hand_free and not wound.limb.ends_with("LowerLeg") and not person.swimming and not person.taken \
			and person.motion.fight.weight < 0.3 and person.gait < 3.4


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_sways += delta
	if wound.bound:
		wound.lost = maxf(wound.lost - MENDS * delta, 0.0)
	if wound.bound or wound.bleeds <= 0.03:
		_bound += delta
	var holds: bool = _can() and _bound < KEEPS
	_hold = move_toward(_hold, float(holds), delta / REACHES)
	if wound.pressed != (_hold > 0.7):
		wound.press(_hold > 0.7)
	person.motion.life.effort = maxf(person.motion.life.effort, weak() * 0.8)
	if person.posed == _seen or person.taken or person.swimming:
		return
	_seen = person.posed
	_whole.clear()
	_read()
	# Bent over it, and unsteady when much is lost.
	var bent: float = (0.10 + 0.16 * weak()) * maxf(_hold, weak())
	if bent > 0.005:
		_incline(bent, 0.05 * sin(_sways * 1.1) * weak())
	if _hold <= 0.0:
		if _curled[_side] >= 0.0:
			_curled[_side] = -1.0
			person.motion.hands.forget()
		return
	_press(delta)


func _press(delta: float) -> void:
	var weight: float = smoothstep(0.0, 1.0, _hold)
	var to: Vector3 = person.global_transform.affine_inverse() * wound.place()
	_at = to if _at == Vector3.INF else _at.lerp(to, 1.0 - exp(-24.0 * delta))
	var middle: Vector3 = _middle()
	var skin: Vector3 = _at - middle
	skin = skin.normalized() if skin.length() > 0.02 else Vector3(0.0, 0.0, -1.0)
	lay_on(_side, _at, skin, weight)


## Which way the skin faces there, in the world.
func skin_faces() -> Vector3:
	if _at == Vector3.INF:
		_at = person.global_transform.affine_inverse() * wound.place()
	var skin: Vector3 = _at - _middle()
	return person.global_basis * (skin.normalized() if skin.length() > 0.02 else Vector3.FORWARD)


## The middle of the part that is cut, beside the wound.
func _middle() -> Vector3:
	var bone: String = wound.limb
	var a: Vector3 = person.joint(bone)
	var next: String = {"Head": "", "Neck": "Head", "Chest": "Neck", "Hips": "Chest", "LeftUpperArm": "LeftLowerArm", "LeftLowerArm": "LeftHand",
			"RightUpperArm": "RightLowerArm", "RightLowerArm": "RightHand", "LeftUpperLeg": "LeftLowerLeg", "RightUpperLeg": "RightLowerLeg"}.get(bone, "")
	if next == "":
		return a + Vector3(0.0, 0.08, 0.0) if bone == "Head" else a
	return Geometry3D.get_closest_point_to_segment(_at, a, person.joint(next))
