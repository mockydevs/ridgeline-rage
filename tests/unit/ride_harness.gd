class_name RideHarness
extends RefCounted
## Shared rig for the ride tests: a test park, one bike and a simple autopilot.

const DT: float = 1.0 / 120.0

static var park: TestPark

var case: TestCase
var bike: Bike
var input: RiderInput = RiderInput.new()


func _init(p_case: TestCase, assist: Bike.Assist = Bike.Assist.STANDARD) -> void:
	case = p_case
	if not is_instance_valid(park):
		park = TestPark.new()
		case.tree.root.add_child(park)
	bike = Bike.new()
	bike.setup((load("res://data/bikes/savanna_450.tres") as BikeModel).spec)
	bike.ground = park
	bike.input = input
	bike.assist = assist
	case.tree.root.add_child(bike)


func free_bike() -> void:
	bike.queue_free()
	await case.tree.physics_frame


## Puts the bike on the ground at x, z. Heading 0 faces -Z, positive turns right.
func place(x: float, z: float, heading: float = 0.0) -> void:
	var at := Vector3(x, 0.0, z)
	at.y = park.height_at(at)
	var up: Vector3 = park.normal_at(at)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	forward = (forward - up * forward.dot(up)).normalized()
	bike.reset_to(Transform3D(Basis(forward.cross(up), up, -forward), at))
	await step(1)


func step(count: int = 1) -> void:
	await case.physics_steps(count)


## Gives the bike a rolling start without waiting for it to accelerate.
func launch(speed: float) -> void:
	var state: BikeState = bike.get_state()
	var forward: Vector3 = -bike.global_basis.z
	state.linear_velocity = forward * speed
	state.front_wheel_speed = speed / bike.spec.front_radius
	state.rear_wheel_speed = speed / bike.spec.rear_radius
	var ratios: PackedFloat32Array = bike.spec.overall_ratios
	var gear: int = 1
	while gear < ratios.size() and state.rear_wheel_speed * ratios[gear - 1] * 60.0 / TAU > 0.85 * bike.spec.redline_rpm:
		gear += 1
	state.gear = gear
	bike.apply_state(state)


func speed() -> float:
	return Vector2(bike.linear_velocity.x, bike.linear_velocity.z).length()


## Compass heading of the nose, 0 = -Z, positive to the right.
func heading() -> float:
	var forward: Vector3 = -bike.global_basis.z
	return atan2(forward.x, -forward.z)


## Height of the lowest wheel bottom above the ground.
func clearance() -> float:
	var lowest: float = 1e9
	for wheel: WheelProbe in [bike.front_wheel, bike.rear_wheel]:
		var bottom: Vector3 = bike.global_transform * (wheel.hub - Vector3(0.0, wheel.radius, 0.0))
		lowest = minf(lowest, bottom.y - park.height_at(bottom))
	return lowest


func hold_speed(target: float) -> void:
	input.throttle = clampf((target - speed()) * 0.6 + target * target * 0.0005, 0.0, 1.0)


## Steers along the line x = line_x, riding towards -Z.
func hold_line(line_x: float) -> void:
	var off: float = bike.global_position.x - line_x
	var wanted: float = clampf(-off * 0.04, -0.15, 0.15)
	input.steer = clampf((wanted - heading()) * 1.5, -0.3, 0.3)


## Makes the whole park one surface, for manoeuvres wider than any painted strip.
func pave(id: StringName) -> void:
	var paving := Paving.new()
	paving.id = id
	bike.ground = paving


class Paving:
	var id: StringName

	func surface_at(_at: Vector3) -> SurfaceSpec:
		return Surfaces.get_surface(id)
