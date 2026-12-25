extends TestCase
## Standing still, cornering, leaning and rolling over.


func _stays_put(id: StringName, grade: float, brake: float, handbrake: bool, label: String) -> void:
	var rig := CarRig.new(tree, id, &"tarmac", grade)
	rig.input.brake = brake
	rig.input.handbrake = handbrake
	await rig.seconds(2.0)
	var from: Transform3D = rig.car.global_transform
	var moved: float = 0.0
	var turned: float = 0.0
	for n: int in 5 * CarRig.HZ:
		await tree.physics_frame
		moved = maxf(moved, rig.car.global_position.distance_to(from.origin))
		turned = maxf(turned, rad_to_deg(from.basis.get_rotation_quaternion().angle_to(
				rig.car.global_basis.get_rotation_quaternion())))
	print("     %s %s: moved %.2f mm, turned %.4f deg in 5 s" % [id, label, moved * 1000.0, turned])
	check(moved < 0.01 and turned < 0.1, "%s %s moved %.4f m and %.3f deg" % [id, label, moved, turned])
	check(rig.car.wheels_on_ground() == 4, "%s %s stands on %d wheels" % [id, label, rig.car.wheels_on_ground()])
	rig.close()


func test_at_rest_it_settles_and_stays() -> void:
	for id: StringName in CarSpec.IDS:
		await _stays_put(id, 0.0, 0.0, false, "on the level")
		await _stays_put(id, 0.2, 1.0, false, "facing up 20% on the brake")
		await _stays_put(id, -0.2, 1.0, false, "facing down 20% on the brake")
		await _stays_put(id, 0.2, 0.0, true, "facing up 20% on the handbrake")


func test_stands_at_the_height_its_model_was_drawn_for() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		await rig.seconds(3.0)
		check_near(rig.car.global_position.y, 0.0, 0.01, "%s ride height" % id)
		check_near(rig.car.global_basis.y.z, 0.0, 0.01, "%s pitch" % id)
		rig.close()


## Full lock of the keyboard's steering while the speed creeps up: the most sideways pull it holds.
func test_corners_at_0_75_to_0_9_g_without_rolling_over() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		await rig.launch(10.0)
		rig.input.steer = 1.0
		var best: float = 0.0
		var average: float = 0.0
		var least_up: float = 1.0
		for step: int in 20 * CarRig.HZ:
			rig.hold(10.0 + step * 0.9 / CarRig.HZ)
			var before: Vector3 = rig.car.linear_velocity
			await tree.physics_frame
			var pull: float = _pull(rig, before) / 9.81
			average += (pull - average) / CarRig.HZ
			best = maxf(best, average)
			least_up = minf(least_up, rig.car.global_basis.y.y)
		print("     %s steady cornering: %.2f g, most lean %.1f deg" % [id, best, rad_to_deg(acos(least_up))])
		check_between(best, 0.75, 0.9, "%s cornering, g" % id)
		check(least_up > 0.95, "%s came up to %.0f deg" % [id, rad_to_deg(acos(least_up))])
		check(rig.car.wheels_on_ground() >= 3, "%s was on %d wheels" % [id, rig.car.wheels_on_ground()])
		rig.close()


func test_body_leans_2_to_6_degrees_at_half_a_g() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		var speed: float = 18.0
		await rig.launch(speed)
		var steer: float = 0.0
		var lean: float = 0.0
		var pull: float = 0.0
		for step: int in 10 * CarRig.HZ:
			rig.hold(speed)
			var now: float = -rig.car.forward_speed() * rig.car.angular_velocity.y / 9.81
			steer = clampf(steer + (0.5 - now) * 0.6 / CarRig.HZ, 0.0, 1.0)
			rig.input.steer = steer
			await tree.physics_frame
			pull += (now - pull) / CarRig.HZ * 2.0
			lean += (rig.roll() - lean) / CarRig.HZ * 2.0
		print("     %s at %.2f g turning right leans %.1f deg" % [id, pull, -lean])
		check_near(pull, 0.5, 0.03, "%s sideways pull" % id)
		# To the right the body leans out to the left.
		check_between(-lean, 2.0, 6.0, "%s roll" % id)
		rig.close()


## Metres per second squared that the path itself bends, whatever the nose is doing.
func _pull(rig: CarRig, before: Vector3) -> float:
	var now: Vector3 = rig.car.linear_velocity
	var way := Vector3(before.x, 0.0, before.z).normalized()
	var change: Vector3 = (now - before) * CarRig.HZ
	change.y = 0.0
	return (change - way * change.dot(way)).length()


func test_loose_ground_holds_less_in_a_bend() -> void:
	var pulls: Dictionary = {}
	for surface: StringName in [&"tarmac", &"gravel", &"mud"]:
		var rig := CarRig.new(tree, &"saloon", surface)
		await rig.launch(16.0)
		rig.input.steer = 1.0
		var average: float = 0.0
		var best: float = 0.0
		for step: int in 8 * CarRig.HZ:
			rig.hold(16.0)
			var before: Vector3 = rig.car.linear_velocity
			await tree.physics_frame
			average += (_pull(rig, before) / 9.81 - average) / CarRig.HZ
			best = maxf(best, average)
		pulls[surface] = best
		rig.close()
	check(pulls[&"gravel"] < pulls[&"tarmac"] * 0.85 and pulls[&"mud"] < pulls[&"gravel"] * 0.85,
			"cornering g on tarmac, gravel, mud: %s" % pulls)


## The left wheels run up a bank at speed and the car goes over; place() stands it up again.
func test_rolls_over_off_a_bank_and_place_puts_it_right() -> void:
	for id: StringName in CarSpec.IDS:
		var rig := CarRig.new(tree, id)
		var bank := StaticBody3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(3.0, 1.0, 7.0)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		bank.add_child(collider)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(28.0))
		bank.transform = Transform3D(tilt, Vector3(-1.7, 0.0, -30.0) + tilt * Vector3(0.0, -0.5, 0.0) + Vector3(0.0, 1.5, 0.0))
		tree.root.add_child(bank)
		await rig.launch(18.0)
		var least_up: float = 1.0
		for step: int in 5 * CarRig.HZ:
			await tree.physics_frame
			least_up = minf(least_up, rig.car.global_basis.y.y)
		print("     %s off the bank: came to %.0f deg" % [id, rad_to_deg(acos(least_up))])
		check(least_up < 0.0 and rig.car.is_rolled_over(), "%s did not go over: %.0f deg" % [id, rad_to_deg(acos(least_up))])
		bank.free()
		rig.car.place(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -100.0)))
		await rig.seconds(2.0)
		check(not rig.car.is_rolled_over() and rig.car.wheels_on_ground() == 4, "%s not back on its wheels" % id)
		check(rig.car.linear_velocity.length() < 0.05, "%s still moving at %.2f m/s" % [id, rig.car.linear_velocity.length()])
		rig.close()


func test_steering_is_gentler_at_speed_and_returns() -> void:
	var rig := CarRig.new(tree, &"saloon")
	await rig.seconds(0.5)
	check(rig.car.steer_limit(30.0) < rig.car.steer_limit(2.0) * 0.4, "steering limit at speed")
	rig.input.steer = -1.0
	await rig.seconds(1.0)
	check(rig.car.steer_angle < -0.4, "left lock, got %.2f rad" % rig.car.steer_angle)
	# The inner wheel turns further.
	check(rig.car.wheel_angles[Car.FL] < rig.car.wheel_angles[Car.FR] - 0.03, "Ackermann: %s" % rig.car.wheel_angles)
	rig.input.steer = 0.0
	await rig.seconds(0.5)
	check_near(rig.car.steer_angle, 0.0, 0.001, "wheel back to straight")
	rig.close()


func test_car_torque_curve_and_one_wheel_airborne_anti_roll() -> void:
	var cspec := CarSpec.new()
	cspec.torque_curve = PackedVector2Array()
	var empty_dt := CarDrivetrain.new(cspec)
	check(is_finite(empty_dt.torque_at(3000.0)) and empty_dt.torque_at(3000.0) == 0.0, "empty car torque curve")
	cspec.torque_curve = PackedVector2Array([Vector2(2000, 120), Vector2(2000, 150)])
	var dup_dt := CarDrivetrain.new(cspec)
	check(is_finite(dup_dt.torque_at(2000.0)), "duplicate rpm car torque curve")

	var car := Car.new()
	car.setup(CarSpec.of(&"saloon"))
	car.wheels[Car.FL].contact = true
	car.wheels[Car.FL].compression = 0.08
	car.wheels[Car.FL].compression_velocity = 0.0
	car.wheels[Car.FR].contact = false
	car.wheels[Car.FR].compression = 0.0
	car._load_springs()
	# The other wheel hangs free: the bar is twisted all the same and holds the car up on this side.
	var held: float = (car.spec.front_spring + car.spec.front_anti_roll) * 0.08
	check_near(car._loads[Car.FL], held, 0.5, "the anti-roll bar lets go when a wheel lifts")
	check(car._loads[Car.FR] == 0.0, "a wheel in the air carries something")
	car.free()
