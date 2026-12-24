class_name CarRig
extends RefCounted
## A car on simple ground for the car tests: one flat slab of one surface, level or tilted.

const HZ: int = 120

var tree: SceneTree
var car: Car
var slab: StaticBody3D
var input := CarInput.new()
var surface: SurfaceSpec


## grade is the rise per metre in the way the car faces (-Z); bank tilts to the right, in degrees.
func _init(p_tree: SceneTree, spec_id: StringName, surface_id: StringName = &"tarmac", grade: float = 0.0,
		bank: float = 0.0) -> void:
	tree = p_tree
	surface = Surfaces.get_surface(surface_id)
	var tilt := Basis(Vector3.RIGHT, atan(grade)) * Basis(Vector3.FORWARD, deg_to_rad(bank))
	slab = StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400.0, 2.0, 4000.0)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	slab.add_child(collider)
	slab.transform = Transform3D(tilt, tilt * Vector3(0.0, -1.0, 0.0))
	tree.root.add_child(slab)
	car = Car.new()
	car.setup(CarSpec.of(spec_id))
	car.ground = self
	car.input = input
	tree.root.add_child(car)
	car.place(Transform3D(tilt, Vector3.ZERO))


func surface_at(_at: Vector3) -> SurfaceSpec:
	return surface


func steps(count: int) -> void:
	for i: int in count:
		await tree.physics_frame


func seconds(time: float) -> void:
	await steps(roundi(time * HZ))


## Sets the car rolling at a speed, as if it had been driven up to it.
func launch(speed: float) -> void:
	await seconds(1.0)
	car.linear_velocity = -car.global_basis.z * speed
	for wheel: WheelProbe in car.wheels:
		wheel.spin = speed / car.spec.wheel_radius
	car.drivetrain.gear = car.spec.gears.size() - 1
	await steps(2)


## Speed held by the pedals.
func hold(speed: float) -> void:
	var error: float = speed - car.forward_speed()
	input.throttle = clampf(error * 0.4 + 0.15, 0.0, 1.0)
	input.brake = clampf(-error * 0.2 - 0.2, 0.0, 1.0)


## Degrees the body leans, positive to the right.
func roll() -> float:
	var b: Basis = car.global_basis
	return rad_to_deg(atan2(-b.x.y, b.y.y))


func close() -> void:
	car.free()
	slab.free()
