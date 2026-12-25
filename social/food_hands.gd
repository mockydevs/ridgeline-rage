class_name FoodHands
extends Poser

## Hands that hold something to eat, on top of the person's own movement: that goes on, and only
## the trunk and the arms are led, after it has posed. See Snack and Handing.

const GRIP: float = 0.088 ## m from the wrist to the middle of the fingers
const TIPS: float = 0.122 ## m from the wrist to where small things are held
const NOTE: float = 0.150 ## m from the wrist to the lower end of a banknote
const NOTE_FACES := Vector3(0.87, 0.0, 0.50) ## to the right and behind, where the camera is
const END: float = 0.055 ## m from the middle of a long thing to the hand
const PLATE: float = 0.030 ## m from the palm to the foot of a dish
const GIVES: float = 1.35 ## s from the start of a handing over until the other one has it
const LEANS: float = 0.88 ## rad, at most
const TWISTS: float = 0.55 ## rad the shoulder comes forward with it, at most
const DEEP: float = 0.44 ## m the hips go down at most
const ARMS: Array[Array] = [["LeftUpperArm", "LeftLowerArm", "LeftHand"], ["RightUpperArm", "RightLowerArm", "RightHand"]]

var what: StringName
var time: float = 0.0

var _most: float = LEANS ## rad it bends forwards at most, at one time
var _food: MeshInstance3D
var _dish: MeshInstance3D
var _heap: MeshInstance3D
var _picks: bool = false ## the right hand takes pieces out of a dish


func _lay_out() -> void:
	_food = _show(Food.morsel(what) if Food.is_served(what) else Food.whole(what, 0))
	if Food.is_served(what):
		_dish = _show(Food.dish(what))
		_heap = _show(Food.heap(what, 0))


func _show(mesh: Mesh) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = Food.paint()
	shown.visible = false
	person.add_child(shown)
	return shown


func _put_away() -> void:
	for shown: MeshInstance3D in [_food, _dish, _heap]:
		if is_instance_valid(shown):
			shown.queue_free()
	person.motion.hands.forget()
	set_process(false)
	queue_free()


## Where the person's own movement has the trunk now.
func _read() -> void:
	_whole.clear()
	person.motion.pastime.pause(1.5) # one thing at a time
	for bone: String in ["Head", "LeftShoulder", "RightShoulder"]:
		_whole[bone] = skeleton.get_bone_global_pose(_rest[bone][0]).orthonormalized()


func _set_dish(place: Transform3D) -> void:
	_dish.transform = place
	_heap.transform = place * Food.lies(what)


## Bends the trunk forwards until the arm gets to `to`; the head stays up. k: how far into it.
func _lean(side: int, to: Vector3, k: float) -> void:
	var from: Vector3 = (_whole[["LeftShoulder", "RightShoulder"][side]] as Transform3D) * (_rest[ARMS[side][0]][4] as Vector3)
	var arm: float = length(ARMS[side][0], ARMS[side][1]) + length(ARMS[side][1], ARMS[side][2]) + GRIP
	arm -= 0.03 # no arm is quite straight
	var gap: float = Vector2(to.x - from.x, to.z - from.z).length() - sqrt(maxf(arm * arm - (to.y - from.y) * (to.y - from.y), 0.0)) * 0.95
	var by: float = clampf(gap / 0.32, 0.0, _most) * k
	var twist: float = clampf(gap / 0.35, 0.0, 1.0) * TWISTS * k * (side * 2.0 - 1.0)
	_incline(by, twist)


## The trunk forwards by `by` and round by `twist`, rad; the head stays up.
func _incline(by: float, twist: float) -> void:
	if by < 0.005:
		return
	for part: Array in [["Spine", 0.4], ["Chest", 0.35], ["UpperChest", 0.25], ["Neck", -0.45], ["Head", -0.25]]:
		_swing(part[0], Basis(Vector3.RIGHT, -by * float(part[1])) * Basis(Vector3.UP, twist * float(part[1])))
	_read()


## Turns one bone, and all that hangs on it, in the person's space.
func _swing(called: String, by: Basis) -> void:
	var bone: int = _rest[called][0]
	var above: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.orthonormalized()
	var now: Basis = skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (above.inverse() * by * now).get_rotation_quaternion())


## One arm so that what it holds is at `to`. up: 0 held low, palm up, to 1 at the mouth.
func _lead(side: int, to: Vector3, up: float, weight: float, thick: float) -> void:
	if weight <= 0.0:
		return # it hangs and moves by itself
	var out: float = side * 2.0 - 1.0
	var long: bool = side == 1 and (Food.is_long(what) or _dish != null and not _picks)
	var fingers: Vector3 = Vector3(-0.50 * out, 0.20, -0.85).lerp(Vector3((-0.12 if long else -0.50) * out, 0.86, 0.18), up).normalized()
	var palm: Vector3 = Vector3(-0.25 * out, 0.95, 0.10).lerp(Vector3(-0.22 * out, 0.30, 0.92), up).normalized()
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	var limb: Array = ARMS[side]
	var own: Array[Quaternion] = []
	for bone: String in limb:
		own.append(skeleton.get_bone_pose_rotation(_rest[bone][0]))
	if Food.is_long(what) and up <= 0.0 and time <= GIVES:
		to += fingers.cross(palm) * signf(fingers.cross(palm).x) * END * _by_its_end()
	reach(limb, to - fingers * _grip(side) - palm * (0.022 + thick), Vector3(1.0 * out, -0.75, 0.25))
	hand(side, fingers, palm)
	for n: int in 3:
		var bone: int = _rest[limb[n]][0]
		skeleton.set_bone_pose_rotation(bone, own[n].slerp(skeleton.get_bone_pose_rotation(bone), weight))
	# The person's own fingers go on moving underneath: the grip is set anew every time.
	_curled[side] = -1.0
	curl(side, lerpf(HandLife.HANGS, (0.42 if side == 0 else (0.62 if long else (0.42 if _dish != null else 0.34))), weight))


## 1 while a long thing's middle, and not the hand, has to be at the given place.
func _by_its_end() -> float:
	return 1.0


func _grip(side: int) -> float:
	if what == &"note":
		return NOTE
	return GRIP if side == 0 or Food.is_long(what) or Food.is_served(what) and not _picks else TIPS


## Where the held thing is, from where the hand really is. X along the thumb, Y along the fingers
## and Z out of the palm; upright: for a dish, which is carried level.
func _in_hand(side: int, thick: float, upright: bool) -> Transform3D:
	var known: Array = _rest[ARMS[side][2]]
	var place: Transform3D = skeleton.get_bone_global_pose(known[0]).orthonormalized()
	var turned: Basis = place.basis * (known[3] as Basis).inverse()
	var fingers: Vector3 = turned * Vector3(side * 2.0 - 1.0, 0.0, 0.0)
	var palm: Vector3 = turned * Vector3.DOWN
	if upright:
		return Transform3D(Basis.IDENTITY, place.origin + fingers * GRIP + palm * 0.022)
	var along: Vector3 = fingers.cross(palm)
	if what == &"note":
		# Held by its lower end and upright, so that one sees it over the hand.
		var size: Vector3 = Food.WHOLE[what]["size"]
		return Transform3D(Basis(Vector3.UP.cross(NOTE_FACES), Vector3.UP, NOTE_FACES).orthonormalized(), place.origin + fingers * (NOTE - 0.02) + palm * 0.012 + Vector3.UP * size.y * 0.72)
	var at_: Vector3 = place.origin + fingers * _grip(side) + palm * (0.022 + thick)
	if Food.is_long(what):
		# Gripped at its right end, so that the rest is free to bite.
		at_ -= along * signf(along.x) * END
	if along.x < 0.0:
		return Transform3D(Basis(-along, -fingers, palm), at_)
	return Transform3D(Basis(along, fingers, palm), at_)


## Hips down over feet that stay where they are.
func go_down(k: float) -> void:
	if k < 0.005:
		return
	var feet: Array[Transform3D] = []
	for side: int in 2:
		feet.append(skeleton.get_bone_global_pose(_rest[Person.LIMBS[side][2]][0]).orthonormalized())
	var hips: Transform3D = skeleton.get_bone_global_pose(_rest["Hips"][0]).orthonormalized()
	var turned_: Basis = hips.basis * (_rest["Hips"][3] as Basis).orthonormalized().inverse()
	place_hips(hips.origin + Vector3(0.0, -DEEP * k, 0.13 * k), turned_)
	for side: int in 2:
		var limb: Array = Person.LIMBS[side].slice(0, 3)
		var out: float = side * 2.0 - 1.0
		reach(limb, feet[side].origin, Vector3(0.35 * out, 0.1, -1.0))
		var known: Array = _rest[limb[2]]
		turn(limb[2], feet[side].basis * (known[3] as Basis).orthonormalized().inverse())
