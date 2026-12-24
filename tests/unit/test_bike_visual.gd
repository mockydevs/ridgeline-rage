extends TestCase
## Where the generated bike's wheels, fork, bars and seat end up. Built at medium detail for speed.

const WHEEL_FRONT: String = "Steering/ForkLowers/FrontWheel"
const WHEEL_REAR: String = "Swingarm/RearWheel"


func _spec(wheelbase: float, front_radius: float, rear_radius: float) -> BikeSpec:
	var spec := BikeSpec.new()
	spec.wheelbase = wheelbase
	spec.front_radius = front_radius
	spec.rear_radius = rear_radius
	return spec


func _bike(spec: BikeSpec, look: BikeLook) -> BikeVisual:
	var bike := BikeVisual.new()
	bike.set_detail(1)
	bike.build(spec, look)
	return bike


## Transform of a part relative to the bike, without needing the scene tree.
func _placed(bike: BikeVisual, path: String) -> Transform3D:
	var node: Node3D = bike.get_node(path)
	var out := Transform3D.IDENTITY
	while node != bike:
		out = node.transform * out
		node = node.get_parent()
	return out


## Bounds, in bike space, of the surfaces whose material has this kind.
func _bounds(bike: BikeVisual, path: String, kind: int) -> AABB:
	var mesh: Mesh = (bike.get_node(path) as MeshInstance3D).mesh
	var placed: Transform3D = _placed(bike, path)
	var box := AABB()
	var first: bool = true
	for s: int in mesh.get_surface_count():
		var mat: ShaderMaterial = mesh.surface_get_material(s) as ShaderMaterial
		if mat == null or BikeLamps.is_lamp(mat) or int(mat.get_shader_parameter(&"kind")) != kind:
			continue
		for v: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = placed * v
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box


func test_wheels_touch_the_ground_and_match_the_spec() -> void:
	for spec: BikeSpec in [_spec(1.48, 0.34, 0.33), _spec(1.30, 0.29, 0.27)]:
		var bike: BikeVisual = _bike(spec, BikeLook.new())
		var front: Vector3 = _placed(bike, WHEEL_FRONT).origin
		var rear: Vector3 = _placed(bike, WHEEL_REAR).origin
		check_near(rear.z - front.z, spec.wheelbase, 0.001, "axle spacing")
		check_near(front.z + rear.z, 0.0, 0.001, "origin is midway between the wheels")
		for wheel: Array in [[WHEEL_FRONT, spec.front_radius, front], [WHEEL_REAR, spec.rear_radius, rear]]:
			var tyre: AABB = _bounds(bike, wheel[0], BikeMaterials.Kind.TYRE)
			check_near(tyre.position.y, 0.0, 0.004, "tyre bottom on the ground")
			check_near(tyre.size.y, 2.0 * wheel[1], 0.008, "tyre diameter")
			check_near(wheel[2].y, wheel[1], 0.001, "axle height")
		bike.free()


func test_tyre_widths_follow_the_look() -> void:
	var look := BikeLook.new()
	look.front_tyre_width = 0.07
	look.rear_tyre_width = 0.16
	var bike: BikeVisual = _bike(BikeSpec.new(), look)
	check_near(_bounds(bike, WHEEL_FRONT, BikeMaterials.Kind.TYRE).size.x, 0.07, 0.008, "front width")
	check_near(_bounds(bike, WHEEL_REAR, BikeMaterials.Kind.TYRE).size.x, 0.16, 0.016, "rear width")
	bike.free()


func test_fork_slides_along_the_rake() -> void:
	for rake: float in [23.0, 30.0]:
		var look := BikeLook.new()
		look.rake_deg = rake
		var bike: BikeVisual = _bike(BikeSpec.new(), look)
		var before: Vector3 = _placed(bike, WHEEL_FRONT).origin
		bike.pose(0.0, 0.2, 0.0, 0.0, 0.0)
		var moved: Vector3 = _placed(bike, WHEEL_FRONT).origin - before
		check_near(moved.y, 0.2, 0.001, "vertical rise")
		check_near(rad_to_deg(atan2(moved.z, moved.y)), rake, 0.1, "slides back along the steering angle")
		check_near(moved.x, 0.0, 0.001, "no sideways movement")
		bike.free()


func test_swingarm_rotates_about_its_pivot() -> void:
	var bike: BikeVisual = _bike(BikeSpec.new(), BikeLook.new())
	var pivot: Vector3 = _placed(bike, "Swingarm").origin
	var before: Vector3 = _placed(bike, WHEEL_REAR).origin
	var shock: float = (bike.get_node("Shock") as Node3D).basis.get_scale().y
	bike.pose(0.0, 0.0, 0.2, 0.0, 0.0)
	var after: Vector3 = _placed(bike, WHEEL_REAR).origin
	check_near(after.y - before.y, 0.2, 0.001, "rear rise")
	check_near(after.distance_to(pivot), before.distance_to(pivot), 0.001, "arm length unchanged")
	check_near(_placed(bike, "Swingarm").origin.distance_to(pivot), 0.0, 0.001, "pivot stays put")
	check((bike.get_node("Shock") as Node3D).basis.get_scale().y < shock - 0.02, "shock shortens")
	bike.free()


func test_steering_right_turns_wheel_and_bars_right() -> void:
	var spec := BikeSpec.new()
	var bike: BikeVisual = _bike(spec, BikeLook.new())
	var nose := Vector3(0, 0, -spec.front_radius)
	var right: Vector3 = bike.grip_transform(true).origin
	var left: Vector3 = bike.grip_transform(false).origin
	var before: Vector3 = _placed(bike, WHEEL_FRONT) * nose
	bike.pose(0.4, 0.0, 0.0, 0.0, 0.0)
	var after: Vector3 = _placed(bike, WHEEL_FRONT) * nose
	check(after.x - before.x > 0.08, "front of the wheel goes right, moved %.3f" % (after.x - before.x))
	check(bike.grip_transform(true).origin.z > right.z + 0.08, "right grip comes back")
	check(bike.grip_transform(false).origin.z < left.z - 0.08, "left grip goes forward")
	check_near(bike.grip_transform(true).origin.distance_to(bike.grip_transform(false).origin),
		right.distance_to(left), 0.001, "bars stay rigid")
	bike.free()


func test_forward_spin_rolls_the_top_of_each_wheel_forward() -> void:
	var bike: BikeVisual = _bike(BikeSpec.new(), BikeLook.new())
	# Compression must not leak into the roll angle of either wheel.
	for compression: float in [0.0, 0.25]:
		bike.pose(0.0, compression, compression, 0.0, 0.0)
		var tops: Array[Vector3] = []
		for path: String in [WHEEL_FRONT, WHEEL_REAR]:
			tops.append(_placed(bike, path).basis * Vector3(0, 0.3, 0))
		bike.pose(0.0, compression, compression, 0.5, 0.5)
		for i: int in 2:
			var top: Vector3 = _placed(bike, [WHEEL_FRONT, WHEEL_REAR][i]).basis * Vector3(0, 0.3, 0)
			check_near(top.z - tops[i].z, -0.3 * sin(0.5), 0.001, "top moves forward")
	bike.free()


func test_seat_bars_and_pegs_follow_the_look() -> void:
	for size: Array in [[0.80, 0.72], [0.96, 0.86]]:
		var look := BikeLook.new()
		look.seat = "bench"
		look.seat_height = size[0]
		look.bar_width = size[1]
		var bike: BikeVisual = _bike(BikeSpec.new(), look)
		check_near(bike.seat_transform().origin.y, size[0], 0.001, "seat point height")
		check_near(_bounds(bike, "Chassis", BikeMaterials.Kind.VINYL).end.y, size[0], 0.02, "top of the seat mesh")
		var right: Vector3 = bike.grip_transform(true).origin
		var left: Vector3 = bike.grip_transform(false).origin
		check_between(right.x - left.x, size[1] - 0.16, size[1] - 0.08, "grip centres sit inside the bar ends")
		check(bike.peg_transform(true).origin.x > 0.15 and bike.peg_transform(false).origin.x < -0.15, "pegs either side")
		check(bike.peg_transform(true).origin.y < size[0] - 0.3, "pegs well below the seat")
		bike.free()
