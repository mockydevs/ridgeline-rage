class_name Together
extends Poser
## Two who sit side by side: they turn to each other, look, hold hands, and may kiss. One for each;
## both know the other.

enum Mood { TALK, HANDS, KISS }

const KISSING: float = 0.225 ## m between the joints of the two heads

var other: Together
var side: float = 1.0 ## where the other sits, in this one's space: -1 left, 1 right
var mood: Mood = Mood.TALK
var life: FaceLife

var _lean: float = 0.0
var _look := Vector2.ZERO
var _aside: float = 0.0 ## s it looks out over the water
var _next: float = 2.0
var _time: float = 0.0
var _apart: float = 1.0 ## m between the heads
var _hands: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _near: float = 0.0


static func pair(left: Person, right: Person) -> Array[Together]:
	var two: Array[Together] = [Together.new(), Together.new()]
	two[0].setup(left)
	two[1].setup(right)
	two[0].side = 1.0
	two[1].side = -1.0
	for n: int in 2:
		two[n].other = two[1 - n]
		two[n].life = FaceLife.of(two[n].person)
		two[n]._time = n * 3.7
		two[n].on = true
	return two


func head_in_world() -> Vector3:
	return person.global_transform * at("Head")


func _pose(delta: float) -> void:
	_time += delta
	var kiss: bool = mood == Mood.KISS
	_near = move_toward(_near, float(kiss), delta * 0.55)
	life.closed = _near > 0.55
	life.smile = 0.25 if kiss else (0.75 if mood == Mood.HANDS else 0.4)
	var them: Vector3 = person.global_transform.affine_inverse() * other.head_in_world()
	place_hips(Vector3(hips_at_rest().x, person.seat + 0.10, hips_at_rest().z))
	# Leaning over until the faces meet, or only a little.
	var wanted: float = 0.05 + (0.07 if mood == Mood.HANDS else 0.0)
	if kiss:
		wanted = clampf(_lean + (_apart - KISSING) * 1.2, 0.0, 0.75)
	_lean = lerpf(_lean, wanted, 1.0 - exp(-(2.6 if kiss else 1.6) * delta))
	var toward: Vector3 = Vector3(them.x, 0.0, them.z).normalized()
	var over: Vector3 = Vector3.UP.cross(toward)
	var breath: float = 0.012 * sin(_time * 1.5)
	var sway: float = 0.018 * sin(_time * 0.53) + 0.012 * sin(_time * 0.91 + 2.0)
	var bent := Basis.IDENTITY
	for bone: String in ["Spine", "Chest", "UpperChest"]:
		bent = Basis(over, (_lean + sway) / 3.0) * Basis(Vector3.RIGHT, -0.035 + breath) * Basis(Vector3.UP, atan2(-toward.x, -toward.z) * 0.10) * bent
		turn(bone, bent)
	# Eyes on the other most of the time.
	_next -= delta
	if _next < 0.0:
		_next = randf_range(3.0, 7.0)
		_aside = 0.0 if life.is_speaking() else randf_range(0.8, 2.2)
	_aside -= delta
	var way: Vector3 = them - at("UpperChest") - Vector3(0.0, 0.22, 0.0)
	var aim_ := Vector2(clampf(atan2(-way.x, -way.z), -1.25, 1.25), clampf(atan2(way.y, Vector2(way.x, way.z).length()), -0.4, 0.4))
	if mood == Mood.HANDS:
		# Out at the sun, with the heads together.
		aim_ = Vector2(side * -0.25, 0.04)
	elif _aside > 0.0 and not kiss:
		aim_ = Vector2(side * -0.15, -0.05)
	if life.is_speaking():
		aim_.y += 0.06 * sin(_time * 5.1) * sin(_time * 1.7)
	_look = _look.lerp(aim_, 1.0 - exp(-4.0 * delta))
	var tilt: float = -0.22 * _near + (side * -0.20 if mood == Mood.HANDS else 0.04 * sin(_time * 0.8))
	turn("Neck", Basis.from_euler(Vector3(_look.y * 0.4, _look.x * 0.45, tilt * 0.4)))
	turn("Head", Basis.from_euler(Vector3(_look.y, _look.x, tilt)))
	_apart = head_in_world().distance_to(other.head_in_world())
	for n: int in 2:
		_sit_leg(n)
		_arm(n, delta)


func _sit_leg(n: int) -> void:
	var out: float = n * 2.0 - 1.0
	var names: Array = Person.LIMBS[n]
	aim(names[0], names[1], Vector3(out * 0.13, -cos(1.35), -sin(1.35)))
	aim(names[1], names[2], Vector3(out * 0.03, -cos(0.20 + 0.1 * n), -sin(0.20 + 0.1 * n)))
	turn(names[2], Basis(Vector3.RIGHT, 0.0))
	turn(names[3], Basis.IDENTITY)


func _arm(n: int, delta: float) -> void:
	var out: float = n * 2.0 - 1.0
	var names: Array = Person.LIMBS[n].slice(4)
	turn_with(["LeftShoulder", "RightShoulder"][n])
	var rests: Vector3 = Vector3(out * 0.12, person.seat + 0.21, -0.34)
	if out == side:
		# The near hands lie in each other between the two.
		var mine: Vector3 = person.global_transform * Vector3(0.0, person.seat + 0.23, -0.30)
		var theirs: Vector3 = other.person.global_transform * Vector3(0.0, other.person.seat + 0.23, -0.30)
		var middle: Vector3 = (mine + theirs) * 0.5
		rests = person.global_transform.affine_inverse() * middle + Vector3(-side * 0.035, 0.012 * side, 0.09)
	elif _near > 0.0:
		var cheek: Vector3 = person.global_transform.affine_inverse() * (other.person.global_transform * (other.at("UpperChest") + Vector3(0.0, 0.10, -0.10)))
		rests = rests.lerp(cheek, smoothstep(0.1, 0.8, _near))
	if _hands[n] == Vector3.INF:
		_hands[n] = rests
	_hands[n] = _hands[n].lerp(rests, 1.0 - exp(-6.0 * delta))
	reach(names, _hands[n], Vector3(out * 0.7, -0.8, 0.5))

