class_name PangaHands
extends Fists
## Fists of which the right one holds a panga: drawn from the belt, held up as a threat, and led so that
## the edge, and not the hand, comes to what is hit.

const TAKES: float = 0.28 ## s until the hand is at the belt
const OUT: float = 0.62 ## s until it is up
const PUTS: float = 0.16 ## s until it is in the belt again
const READY := Vector3(0.13, -0.10, -0.31) ## the hand from the right shoulder, ready
const THREAT := Vector3(0.17, 0.33, -0.02) ## and held up

var panga: Panga
var threat: float = 0.0 ## 0 to 1, held up over the head

var _drawn: float = 0.0
var _up: float = 0.0
var _away: float = 0.0 # s since it goes back into the belt


static func arm(who: Person, blows: Melee) -> PangaHands:
	var one := PangaHands.new()
	one.name = "Fists"
	one.melee = blows
	one.setup(who)
	one._moves = who.motion.fight
	one._moves.melee = blows
	one.panga = Panga.give(who)
	return one


func _process(delta: float) -> void:
	if not _ends:
		_drawn += delta
		if _drawn >= TAKES and is_instance_valid(panga) and not panga.drawn:
			panga.draw()
	elif is_instance_valid(panga) and panga.drawn:
		_away += delta
		if _away > PUTS:
			panga.belt()
	_up = move_toward(_up, threat, delta * 3.2)
	super(delta)


## Whether it is out and up.
func is_ready() -> bool:
	return _drawn > OUT


func _shape(side: int, there: float) -> void:
	if side == 0 or not is_instance_valid(panga):
		super(side, there)
		return
	var weight: float = smoothstep(0.0, 1.0, _moves.weight)
	var limb: Array = ARMS[1]
	var places: Array[Vector3] = []
	var own: Array[Quaternion] = []
	for bone: String in limb:
		places.append(skeleton.get_bone_global_pose(_rest[bone][0]).origin)
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var recorded: Vector3 = (places[2] - places[1]).normalized()
	var from: Vector3 = places[0]
	# Between the blows it is held before one, or over the head.
	var blow: float = smoothstep(0.0, 1.0, _moves.blow_weight())
	var held: Vector3 = from + READY.lerp(THREAT, smoothstep(0.0, 1.0, _up)) + Vector3(0.0, 0.012, 0.008) * sin(_drawn * 2.3)
	var points: Vector3 = Vector3(-0.12, 0.34, -0.93).lerp(Vector3(-0.05, 0.98, 0.18), _up).normalized()
	var lean: float = lerpf(0.50, -0.35, _up)
	var hip: Vector3 = skeleton.get_bone_global_pose(_rest["Hips"][0]).origin + Vector3(-0.17, 0.10, -0.15)
	if _ends:
		held = held.lerp(hip, smoothstep(0.0, PUTS, _away))
		points = points.slerp(Vector3(-0.72, -0.62, 0.10).normalized(), smoothstep(0.0, PUTS, _away))
	elif _drawn < OUT:
		var back: float = smoothstep(TAKES, OUT, _drawn)
		held = places[2].lerp(hip, smoothstep(0.0, TAKES * 0.9, _drawn)).lerp(held, back)
		points = Vector3(-0.72, -0.62, 0.10).normalized().slerp(points, back)
	var flat: float = _moves.is_flat()
	var wrist: Vector3 = held.lerp(places[2], blow)
	var fingers: Vector3 = points.slerp(recorded, blow).normalized()
	var palm: Vector3 = Vector3(-0.95, 0.0, 0.25).lerp(Vector3(-0.40, 0.88, 0.0), flat * blow)
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	lean = lerpf(lean, lerpf(-0.25, 0.95, smoothstep(FightMoves.HIT - 0.16, FightMoves.HIT, _moves.blow_at())), blow)
	if there > 0.0:
		var hits: Vector3 = _hits(1.0)
		var ahead: Vector3 = (hits - from).normalized()
		fingers = fingers.slerp(ahead, there * 0.6).normalized()
		palm = (palm - fingers * palm.dot(fingers)).normalized()
		var along: Vector3 = fingers.cross(palm) * cos(lean) + fingers * sin(lean)
		var shift: Vector3 = (hits - along * Panga.EDGE - fingers * Panga.GRIP - wrist).limit_length(MOST) * there
		var arm_: float = length(limb[0], limb[1]) + length(limb[1], limb[2]) - 0.02
		var lacks: float = (wrist + shift).distance_to(from) - arm_
		if lacks > 0.0:
			_incline(clampf(lacks / 0.40, 0.0, 0.40), clampf(lacks / 0.5, 0.0, 0.3) * -1.0)
		wrist += shift
	reach(limb, wrist, Vector3(0.9, -0.9, 0.25))
	hand(1, fingers, palm)
	share_twist(1)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
	_curled[1] = -1.0
	curl(1, lerpf(HandLife.HANGS, 0.82, weight))
	if panga.drawn:
		panga.lies(lean)
		_knuckles = person.global_transform.affine_inverse() * panga.cuts()
