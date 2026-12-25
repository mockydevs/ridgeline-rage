class_name Fists
extends FoodHands
## The fists of somebody who boxes. FightMoves has the whole body from recordings; this closes the hands,
## and leads the last bit of a blow so that the knuckles come to what is hit.

const KNUCKLES: float = 0.095 ## m from the wrist
const FACE: float = 1.52 ## m over the ground that a blow goes to if nobody says where
const FAR: float = 0.80 ## m before one that it goes to then
const LOWER: float = 0.42 ## m under the face, for a blow to the body
const MOST: float = 0.55 ## m that the fist is led away from the recording

var melee: Melee
var guard: bool = false ## fists up though no blow is under way
var target := Vector3.INF ## in the world, where the blow goes; INF, straight ahead

var _moves: FightMoves
var _ends: bool = false
var _seen: int = -1
var _knuckles := Vector3.ZERO


static func give(who: Person, blows: Melee) -> Fists:
	var one := Fists.new()
	one.name = "Fists"
	one.melee = blows
	one.setup(who)
	one._moves = who.motion.fight
	one._moves.melee = blows
	return one


func _process(_delta: float) -> void:
	_moves.up = guard
	var way: Vector3 = target - person.global_position if target != Vector3.INF else Vector3.ZERO
	_moves.far = Vector2(way.x, way.z).length()
	if not _moves.goes_on():
		if _seen >= 0:
			_seen = -1
			person.motion.hands.forget()
		if _ends:
			if _moves.melee == melee:
				_moves.melee = null
			set_process(false)
			queue_free()
		return
	if person.posed == _seen:
		return
	_seen = person.posed
	_whole.clear()
	_read()
	var there: float = _moves.reaches()
	for side: int in 2:
		_shape(side, there if side == melee.hand else 0.0)


## The blow has reached somebody.
func meets() -> void:
	_moves.meets()
	person.motion.life.effort = minf(person.motion.life.effort + 0.05, 1.0)


func is_low() -> bool:
	return _moves.low


func slips() -> bool:
	return _moves.slip()


## Lets the arms sink and is gone.
func let_go() -> void:
	guard = false
	_ends = true


## The fist closed and in line with the forearm, and led to what it hits. there: how much of that.
func _shape(side: int, there: float) -> void:
	var weight: float = smoothstep(0.0, 1.0, _moves.weight)
	var out: float = side * 2.0 - 1.0
	var limb: Array = ARMS[side]
	var places: Array[Vector3] = []
	var own: Array[Quaternion] = []
	for bone: String in limb:
		places.append(skeleton.get_bone_global_pose(_rest[bone][0]).origin)
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	var wrist: Vector3 = places[2]
	var fingers: Vector3 = (wrist - places[1]).normalized()
	if there > 0.0:
		var hits: Vector3 = _hits(out)
		fingers = fingers.slerp((hits - places[0]).normalized(), there * 0.7)
		var shift: Vector3 = (hits - fingers * KNUCKLES - wrist).limit_length(MOST) * there
		if side == melee.hand:
			# What the arm lacks the trunk gives.
			var arm: float = length(limb[0], limb[1]) + length(limb[1], limb[2]) - 0.02
			var lacks: float = (wrist + shift).distance_to(places[0]) - arm
			if lacks > 0.0:
				_incline(clampf(lacks / 0.40, 0.0, 0.40), clampf(lacks / 0.5, 0.0, 0.3) * -out)
		wrist += shift
	var from: Vector3 = (_whole[["LeftShoulder", "RightShoulder"][side]] as Transform3D) * (_rest[limb[0]][4] as Vector3)
	var pole: Vector3 = places[1] - (places[0] + places[2]) * 0.5
	reach(limb, wrist, pole if pole.length() > 0.03 else Vector3(0.6 * out, -1.0, 0.1))
	fingers = (at(limb[2]) - at(limb[1])).normalized()
	# Before the chin the palms face each other; stretched out the back of the hand is on top.
	var far: float = smoothstep(0.38, 0.56, from.distance_to(wrist))
	var palm: Vector3 = Vector3(-0.95 * out, 0.0, 0.30).lerp(Vector3(-0.30 * out, -0.95, 0.0), far)
	hand(side, fingers, (palm - fingers * palm.dot(fingers)).normalized())
	share_twist(side)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
	_curled[side] = -1.0
	curl(side, lerpf(HandLife.HANGS, 1.0, weight))
	if side == melee.hand:
		_knuckles = at(limb[2]) + fingers * KNUCKLES


## Where the blow goes, in the person's space.
func _hits(out: float) -> Vector3:
	var to: Vector3 = person.global_transform.affine_inverse() * target if target != Vector3.INF else Vector3(-0.03 * out, FACE, -FAR)
	return to - Vector3.UP * (LOWER if _moves.low else 0.0)


## The knuckles of the fist that strikes, in the world.
func knuckles() -> Vector3:
	return person.global_transform * _knuckles
