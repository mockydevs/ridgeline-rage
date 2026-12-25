class_name Together
extends Poser
## Two who sit side by side: they turn to each other, look, hold hands, and may kiss. One for each;
## both know the other.

enum Mood { TALK, HANDS, KISS }

const KISSING: float = 0.216 ## m between the joints of the two heads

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
	life.smile = 0.12 if kiss else (0.75 if mood == Mood.HANDS else 0.45)
	life.warm = move_toward(life.warm, 0.7 if mood != Mood.TALK else 0.25, delta)
	life.kiss = smoothstep(0.55, 1.0, _near) * (0.72 + 0.28 * sin(_time * 1.9 * side))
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
	if kiss:
		aim_.y -= 0.12 # chins down, or the noses would meet first
	_look = _look.lerp(aim_, 1.0 - exp(-4.0 * delta))
	# The eyes are there before the head is, and the head does not go all the way.
	life.look = (aim_ - _look * 0.88).limit_length(0.36)
	var tilt: float = (-0.27 + 0.035 * sin(_time * 0.9)) * _near + (side * -0.20 if mood == Mood.HANDS else 0.04 * sin(_time * 0.8))
	turn("Neck", Basis.from_euler(Vector3(_look.y * 0.4, _look.x * 0.42, tilt * 0.4)))
	turn("Head", Basis.from_euler(Vector3(_look.y, _look.x * lerpf(0.88, 1.0, _near), tilt)))
	_apart = head_in_world().distance_to(other.head_in_world())
	for n: int in 2:
		_sit_leg(n)
		_arm(n, delta)


func _sit_leg(n: int) -> void:
	var out: float = n * 2.0 - 1.0
	var names: Array = Person.LIMBS[n]
	# Knees a little to the other.
	aim(names[0], names[1], Vector3(out * 0.13 + side * 0.10, -cos(1.38), -sin(1.38)))
	aim(names[1], names[2], Vector3(out * 0.03 - side * 0.05, -cos(0.12 + 0.16 * n), -sin(0.12 + 0.16 * n)))
	turn(names[2], Basis(Vector3.UP, -side * 0.15))
	turn(names[3], Basis(Vector3.UP, -side * 0.15))


func _arm(n: int, delta: float) -> void:
	var out: float = n * 2.0 - 1.0
	var names: Array = Person.LIMBS[n].slice(4)
	# The shoulder goes along with an arm that reaches across.
	var blade: String = ["LeftShoulder", "RightShoulder"][n]
	turn_with(blade)
	turn(blade, Basis(Vector3.UP, out * (0.10 if out == side else 0.28 * smoothstep(0.05, 0.75, _near))) * (_whole[blade] as Transform3D).basis * (_rest[blade][3] as Basis).inverse())
	var mine: Transform3D = person.global_transform.affine_inverse()
	var first: bool = side > 0.0 # one is asked for some things, the other for others
	var fingers: Vector3
	var palm := Vector3.DOWN
	var touches: Vector3
	var bends := Vector3(out * 0.55, -0.8, 0.35)
	var closes: float = 0.24
	var beside: float = 0.0
	if out == side:
		# The near hands lie in each other between the two, one palm up and one down.
		var between: Vector3 = mine * ((person.global_transform * Vector3(0.0, person.seat + 0.195, -0.33) + other.person.global_transform * Vector3(0.0, other.person.seat + 0.195, -0.33)) * 0.5)
		palm = Vector3.UP if first else Vector3.DOWN
		fingers = Vector3(side * 0.62, 0.0, -0.78)
		touches = between
		closes = 0.42
	else:
		# The other hand rests on the thigh, or goes to the cheek, and to the arm that is held there.
		var free: float = smoothstep(0.05, 0.75, _near)
		var front: Vector3 = (mine.basis * other.person.global_basis * Vector3.FORWARD + Vector3.FORWARD).normalized()
		var toward: Vector3 = Vector3(side, 0.0, 0.0)
		var goal: Vector3
		var onto: Vector3 = Vector3.UP * 0.85 + toward * 0.50 - front * 0.10
		var turned: Vector3 = -front - toward * 0.25
		if first:
			goal = mine * other.person.global_transform * other.at("Head") + Vector3(0.0, -0.035, 0.0) + front * 0.086 - toward * 0.030
		else:
			var theirs: Transform3D = mine * other.person.global_transform
			var held: Array = Person.LIMBS[1 - n].slice(4)
			var elbow: Vector3 = theirs * other.at(held[1])
			var along: Vector3 = theirs * other.at(held[2]) - elbow
			goal = elbow + along * 0.42 + front * 0.046
			# Across the arm, the fingers over it.
			onto = front.cross(along).normalized()
			onto *= signf(onto.dot(toward + Vector3.UP * 0.3))
			turned = -front
		var rests := Vector3(out * 0.10 + side * 0.04, person.seat + 0.20, -0.36)
		touches = rests.lerp(goal, free) + front * 0.10 * sin(PI * free)
		fingers = Vector3(-out * 0.22, -0.10, -1.0).normalized().slerp(onto.normalized(), free)
		palm = Vector3.DOWN.slerp(turned.normalized(), free)
		bends = bends.lerp(Vector3(out * 0.45, -0.95, -0.25), free)
		closes = lerpf(0.24, 0.20 if first else 0.46, free)
		beside = (0.13 if first else 0.06) * free
	# The place given is the palm's; the wrist lies behind and over it.
	var wrist: Vector3 = touches - fingers.normalized() * 0.085 - palm.normalized() * 0.026
	if _hands[n] == Vector3.INF:
		_hands[n] = wrist
	_hands[n] = _hands[n].lerp(wrist, 1.0 - exp(-9.0 * delta))
	reach(names, _hands[n], bends)
	hand(n, fingers, palm)
	share_twist(n)
	curl(n, closes, snappedf(beside, 0.01))
