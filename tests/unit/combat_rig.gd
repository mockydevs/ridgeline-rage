extends RefCounted
## Bikes with fighters on flat ground, each riding to its own speed and steering.

const DT: float = 1.0 / 120.0

var case: TestCase
var ground: StaticBody3D
var bikes: Array[Bike] = []
var fighters: Array[Fighter] = []
var inputs: Array[RiderInput] = []
var speeds: PackedFloat32Array = []


func _init(p_case: TestCase) -> void:
	case = p_case
	ground = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	case.tree.root.add_child(ground)


## Adds a bike facing -Z at x, z. `armed` false leaves it without a fighter.
func add(id: StringName, x: float, z: float, speed: float = 0.0, surface: StringName = &"hardpack",
		armed: bool = true) -> int:
	var bike := Bike.new()
	bike.setup((load("res://data/bikes/%s.tres" % id) as BikeModel).spec)
	var paving := RideHarness.Paving.new()
	paving.id = surface
	bike.ground = paving
	var input := RiderInput.new()
	bike.input = input
	case.tree.root.add_child(bike)
	bike.reset_to(Transform3D(Basis.IDENTITY, Vector3(x, 0.0, z)))
	bikes.append(bike)
	fighters.append(Fighter.attach(bike) if armed else null)
	inputs.append(input)
	speeds.append(speed)
	if speed > 0.0:
		var state: BikeState = bike.get_state()
		state.linear_velocity = -bike.global_basis.z * speed
		state.front_wheel_speed = speed / bike.spec.front_radius
		state.rear_wheel_speed = speed / bike.spec.rear_radius
		state.gear = 3
		bike.apply_state(state)
	return bikes.size() - 1


## One physics step. Attacks are cleared afterwards: they are asked for on one step only.
func step(count: int = 1) -> void:
	for n: int in count:
		for i: int in bikes.size():
			if speeds[i] > 0.0:
				var speed: float = bikes[i].linear_velocity.length()
				inputs[i].throttle = clampf((speeds[i] - speed) * 0.6 + 0.08, 0.0, 1.0)
		await case.tree.physics_frame
		for input: RiderInput in inputs:
			input.attack = RiderInput.Attack.NONE


func attack(who: int, kind: RiderInput.Attack, side: int) -> void:
	inputs[who].attack = kind
	inputs[who].attack_side = side


## Lean, right positive, degrees.
func lean(who: int) -> float:
	return rad_to_deg(bikes[who].lean_angle())


func free_all() -> void:
	for bike: Bike in bikes:
		bike.free()
	bikes.clear()
	fighters.clear()
	inputs.clear()
	speeds.clear()
	ground.free()
	await case.tree.physics_frame


## Where a bike would be had nothing happened: its path at this moment, continued.
class Path:
	var from: Vector3
	var right: Vector3
	var radius: float = 0.0 ## 0 for straight
	var side: float = 0.0

	func _init(bike: Bike) -> void:
		from = bike.global_position
		var heading := Vector3(bike.linear_velocity.x, 0.0, bike.linear_velocity.z).normalized()
		right = heading.cross(Vector3.UP)
		if absf(bike.angular_velocity.y) > 0.1:
			radius = bike.linear_velocity.length() / absf(bike.angular_velocity.y)
			side = -signf(bike.angular_velocity.y)

	## m the bike has been moved off it, to the right positive (outward positive in a turn).
	func off(bike: Bike) -> float:
		if radius == 0.0:
			return (bike.global_position - from).dot(right)
		var centre: Vector3 = from + right * side * radius
		return Vector2(bike.global_position.x - centre.x, bike.global_position.z - centre.z).length() - radius


## Alongside `target`, `beside` m to its right (negative: left), moving exactly as it does.
func alongside(who: int, target: int, beside: float) -> void:
	var state: BikeState = bikes[target].get_state()
	state.position += bikes[target].global_basis.x.slide(Vector3.UP).normalized() * beside
	bikes[who].apply_state(state)


## Impulses each fighter has taken, in the order of the hits: [who, kind, impulse, blocked].
func record() -> Array[Array]:
	var hits: Array[Array] = []
	for i: int in fighters.size():
		if fighters[i] == null:
			continue
		var who: int = i
		fighters[i].was_hit.connect(func(_by: Fighter, kind: RiderInput.Attack, impulse: Vector3, blocked: bool) -> void:
			hits.append([who, kind, impulse, blocked]))
	return hits
