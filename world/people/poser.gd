class_name Poser
extends Node
## Poses a Person from outside, for what its own walking, sitting and swimming do not know: being
## thrown about, dancing, sitting close. While `on`, the person's own movement rests. A child class
## fills in _pose(); all turns and places are in the person's space (faces -z, soles at y = 0).

const TRUNK: Array[String] = ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]

var person: Person
var on: bool = false:
	set(value):
		if value == on:
			return
		on = value
		person.set_process(not on)
		if on:
			person.transform = Transform3D.IDENTITY if person.get_parent() is Walker else person.transform
		else:
			person._posed = false
			person.motion.placed()
			person._relax_hands()
			_curled = [-1.0, -1.0]

var skeleton: Skeleton3D
var _rest: Dictionary = {} ## bone -> [index, parent's name, rest in the person's space, its turn, own rest place]
var _whole: Dictionary = {}
var _curled: Array[float] = [-1.0, -1.0]


func setup(who: Person) -> void:
	person = who
	skeleton = who._skeleton
	_rest = who._bones
	who.add_child(self)


func _process(delta: float) -> void:
	if on:
		_whole.clear()
		_pose(minf(delta, 0.05))


func _pose(_delta: float) -> void:
	pass


func place_hips(at: Vector3, by: Basis = Basis.IDENTITY) -> void:
	var known: Array = _rest["Hips"]
	var turned: Basis = by * (known[3] as Basis)
	_whole["Hips"] = Transform3D(turned, at)
	skeleton.set_bone_pose_position(known[0], at)
	skeleton.set_bone_pose_rotation(known[0], turned.get_rotation_quaternion())


func hips_at_rest() -> Vector3:
	return (_rest["Hips"][2] as Transform3D).origin


## Gives a bone its rest turned by `by`. Parents first.
func turn(bone: String, by: Basis) -> void:
	var known: Array = _rest[bone]
	var above: Transform3D = _whole.get(known[1], _rest[known[1]][2] if known[1] != "" else Transform3D.IDENTITY)
	var now: Basis = by * (known[3] as Basis)
	_whole[bone] = Transform3D(now, above.orthonormalized() * (known[4] as Vector3))
	skeleton.set_bone_pose_rotation(known[0], (above.basis.orthonormalized().inverse() * now).get_rotation_quaternion())


## Points a bone at `way`, turned about itself by `roll`.
func aim(bone: String, next: String, way: Vector3, roll: float = 0.0) -> void:
	var lies: Vector3 = ((_rest[next][2] as Transform3D).origin - (_rest[bone][2] as Transform3D).origin).normalized()
	turn(bone, Basis(way.normalized(), roll) * Basis(Quaternion(lies, way.normalized())))


func at(bone: String) -> Vector3:
	return (_whole[bone] as Transform3D).origin if _whole.has(bone) else (_rest[bone][2] as Transform3D).origin


func length(bone: String, next: String) -> float:
	return (_rest[bone][2] as Transform3D).origin.distance_to((_rest[next][2] as Transform3D).origin)


## An arm or leg to a place; the elbow or knee points to `bends`. limb: upper, lower, end.
func reach(limb: Array, to: Vector3, bends: Vector3) -> void:
	turn_with(limb[0])
	var from: Vector3 = at(limb[0])
	var a: float = length(limb[0], limb[1])
	var b: float = length(limb[1], limb[2])
	var way: Vector3 = to - from
	var far: float = clampf(way.length(), absf(a - b) + 0.02, a + b - 0.004)
	way = way.normalized()
	var side: Vector3 = (bends - way * bends.dot(way)).normalized()
	var along: float = (a * a - b * b + far * far) / (2.0 * far)
	var joint: Vector3 = from + way * along + side * sqrt(maxf(a * a - along * along, 0.0))
	aim(limb[0], limb[1], joint - from)
	aim(limb[1], limb[2], from + way * far - joint)
	turn_with(limb[2])


## A hand by where its fingers point and where its palm faces. After reach().
func hand(side: int, fingers: Vector3, palm: Vector3) -> void:
	var out := Vector3(side * 2.0 - 1.0, 0.0, 0.0)
	var f: Vector3 = fingers.normalized()
	var p: Vector3 = (palm - f * palm.dot(f)).normalized()
	turn(["LeftHand", "RightHand"][side], Basis(f, p, f.cross(p)) * Basis(out, Vector3.DOWN, out.cross(Vector3.DOWN)).transposed())


## How far a bone is turned from its rest, in the person's space.
func turned(bone: String) -> Basis:
	return (_whole[bone] as Transform3D).basis.orthonormalized() * (_rest[bone][3] as Basis).orthonormalized().inverse()


## A hand does not turn in the wrist but with the forearm, and a little from the shoulder. After hand().
func share_twist(side: int) -> void:
	var limb: Array = Person.LIMBS[side].slice(4)
	var hand_: Basis = turned(limb[2])
	var fore: Basis = turned(limb[1])
	var upper: Basis = turned(limb[0])
	var axis: Vector3 = (at(limb[2]) - at(limb[1])).normalized()
	var between: Quaternion = (hand_ * fore.inverse()).get_rotation_quaternion()
	var twist: float = wrapf(2.0 * atan2(Vector3(between.x, between.y, between.z).dot(axis), between.w), -PI, PI)
	turn(limb[0], Basis((at(limb[1]) - at(limb[0])).normalized(), twist * 0.22) * upper)
	turn(limb[1], Basis(axis, twist * 0.62) * fore)
	turn(limb[2], hand_)


## Fingers from straight (0) to a fist (1).
## `together`: rad by which the outer fingers come in to the middle ones.
func curl(side: int, amount: float, together: float = 0.0) -> void:
	if absf(_curled[side] - amount - together * 10.0) < 0.01:
		return
	_curled[side] = amount + together * 10.0
	var out: float = side * 2.0 - 1.0
	var called: String = ["Left", "Right"][side]
	for finger: int in 4:
		for part: int in 3:
			person._bend(skeleton.find_bone(called + ["Index", "Middle", "Ring", "Little"][finger] + ["Proximal", "Intermediate", "Distal"][part]),
					Basis(Vector3.UP, out * together * [-1.0, -0.2, 0.6, 1.3][finger] * float(part == 0)) * Basis(Vector3.BACK, -out * ([1.25, 1.55, 0.95][part] * amount + 0.05 * finger)))
	person._bend(skeleton.find_bone(called + "ThumbProximal"), Basis(Vector3.UP, -out * (0.2 + 0.5 * amount)))


## As its parent is turned.
func turn_with(bone: String) -> void:
	var above: String = _rest[bone][1]
	turn(bone, (_whole[above] as Transform3D).basis.orthonormalized() * (_rest[above][3] as Basis).inverse())


## A value that follows its aim like something with weight: it lags, overshoots and settles.
class Spring extends RefCounted:
	var value := Vector3.ZERO
	var speed := Vector3.ZERO
	var stiff: float
	var damped: float

	func _init(p_stiff: float, p_damped: float) -> void:
		stiff = p_stiff
		damped = p_damped

	func step(aim_: Vector3, delta: float) -> Vector3:
		var parts: int = ceili(delta * 120.0)
		var small: float = delta / maxi(parts, 1)
		for n: int in parts:
			speed += ((aim_ - value) * stiff * stiff - speed * 2.0 * damped * stiff) * small
			value += speed * small
		return value
