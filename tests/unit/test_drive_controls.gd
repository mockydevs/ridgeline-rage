extends TestCase
## A drive's controls, lamps, views and readout.

const DT: float = 1.0 / 120.0


func test_reverse_sensor_clips_to_bumper_width() -> void:
	var half := Vector2(1, 2)
	var pose := Transform3D(Basis.IDENTITY, Vector3(0, 0, 7))
	check_near(DriveSession.rear_gap(pose, half, half), 3.0, 0.001, "bumper gap")
	pose.origin.x = 2.5
	check(is_inf(DriveSession.rear_gap(pose, half, half)), "beside our lane")
	pose.basis = Basis(Vector3.UP, PI / 2)
	check_near(DriveSession.rear_gap(pose, half, half), 4.0, 0.001, "cross traffic")
	pose.origin = Vector3(0, 0, 2.5)
	check(DriveSession.rear_gap(pose, half, half) == 0.0, "touching")
	pose.origin.z = -5
	check(is_inf(DriveSession.rear_gap(pose, half, half)), "in front")
	pose.origin = Vector3(0, 5, 6)
	check(is_inf(DriveSession.rear_gap(pose, half, half)), "overpass")


func _drive(id: StringName = &"saloon", traffic: float = 0.0) -> DriveSession:
	var drive := DriveSession.new()
	drive.car_id = id
	drive.traffic_share = traffic
	tree.root.add_child(drive)
	await physics_steps(60)
	return drive


func _done(drive: DriveSession) -> void:
	for action: StringName in [&"drive_throttle", &"drive_brake", &"drive_left", &"drive_right", &"drive_handbrake"]:
		Input.action_release(action)
	drive.free()
	await physics_steps(2)


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_steps(3)
	Input.action_release(action)
	await physics_steps(3)


## The road lane under the car that runs its way, or an empty one.
func _lane_here(drive: DriveSession) -> Dictionary:
	var forward: Vector3 = -drive.car.global_basis.z
	for found: Dictionary in drive.traffic.net.near(drive.car.global_position, 3.0):
		var lane: RoadNet.Lane = drive.traffic.net.lanes[found["lane"]]
		if lane.node < 0 and lane.heading(found["s"]).dot(forward) > 0.9:
			return found
	return {}


func _check_on_the_left(drive: DriveSession, what: String) -> void:
	var found: Dictionary = _lane_here(drive)
	check(not found.is_empty() and absf(found["lateral"]) < 0.4, "%s: not in a lane going its way, %s" % [what, found])
	if found.is_empty():
		return
	# The lane the other way is to the right: traffic keeps left.
	var lane: RoadNet.Lane = drive.traffic.net.lanes[found["lane"]]
	var other: Dictionary = drive.traffic.net.project(lane.twin, drive.car.global_position)
	var to: Vector3 = drive.traffic.net.lanes[lane.twin].point(other["s"]) - drive.car.global_position
	check(to.dot(drive.car.global_basis.x) > 2.0, "%s: the other lane is not on the right" % what)
	check(drive.map.surface_at(drive.car.global_position).id == &"tarmac", what + ": not on tarmac")
	check(drive.car.global_basis.y.y > 0.95, what + ": not upright")


func test_pedals_reverse_and_steering_through_the_actions() -> void:
	var drive: DriveSession = await _drive()
	var car: Car = drive.car
	var from: Vector3 = car.global_position
	var forward: Vector3 = -car.global_basis.z
	Input.action_press(&"drive_throttle")
	await physics_steps(360)
	check((car.global_position - from).dot(forward) > 8.0, "the throttle drives it forwards")
	Input.action_release(&"drive_throttle")
	Input.action_press(&"drive_brake")
	await physics_steps(480)
	check(car.linear_velocity.length() < 0.5 and car.drivetrain.gear > 0, "held, the brake stops it and holds it")
	Input.action_release(&"drive_brake")
	await physics_steps(30)
	Input.action_press(&"drive_brake")
	await physics_steps(240)
	check(car.drivetrain.gear < 0 and car.forward_speed() < -1.0, "pressed again it reverses: %.1f" % car.forward_speed())
	check(drive.view_car.reversing, "reversing lamps lit")
	var parked := TrafficVehicle.new()
	parked.size = Vector3(2, 1.5, 4)
	parked.basis = car.global_basis
	parked.position = car.global_transform * Vector3(0, 0, car.spec.length * 0.5 + 2.4)
	drive.traffic.parked.append(parked)
	drive._update_rear(0.2)
	check(drive._rear.visible and drive._rear.text.contains("STOP"), "parked car at the bumper")
	drive.traffic.parked.erase(parked)
	drive._update_rear(0.2)
	check(not drive._rear.visible, "alert clears when the path opens")
	var camera: Camera3D = drive.get_viewport().get_camera_3d()
	await physics_steps(240)
	await tree.process_frame
	await tree.process_frame
	check((-camera.global_basis.z).dot(car.global_basis.z) > 0.7, "the view looks back while reversing")
	await _done(drive)

	drive = await _drive()
	car = drive.car
	Input.action_press(&"drive_right")
	await physics_steps(60)
	check(car.steer_angle > 0.1, "D steers right: %.2f" % car.steer_angle)
	Input.action_release(&"drive_right")
	Input.action_press(&"drive_left")
	await physics_steps(120)
	check(car.steer_angle < -0.1, "A steers left: %.2f" % car.steer_angle)
	Input.action_release(&"drive_left")
	await _done(drive)


func test_a_key_turns_the_wheel_more_gently_at_speed() -> void:
	var input := DriveInput.new()
	Input.action_press(&"drive_right")
	var slow: int = 0
	while input.sample_car(DT, 5.0).steer < 0.999 and slow < 500:
		slow += 1
	input.free()
	input = DriveInput.new()
	var fast: int = 0
	while input.sample_car(DT, 28.0).steer < 0.999 and fast < 500:
		fast += 1
	input.free()
	Input.action_release(&"drive_right")
	check_between(slow * DT, 0.1, 0.3, "full lock from a key when slow, s")
	check_between(fast * DT, 0.4, 0.8, "and at 100 km/h, s")


func test_a_stick_and_a_trigger_pass_straight_through() -> void:
	var input := DriveInput.new()
	for pair: Array in [[JOY_AXIS_TRIGGER_RIGHT, 0.56], [JOY_AXIS_LEFT_X, -0.56]]:
		var event := InputEventJoypadMotion.new()
		event.axis = pair[0]
		event.axis_value = pair[1]
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	var out: CarInput = input.sample_car(DT, 30.0)
	check_near(out.throttle, 0.5, 0.01, "half a trigger is half throttle at once, past the dead zone")
	check_near(out.steer, -0.5, 0.01, "and half a stick half a turn")
	for axis: int in [JOY_AXIS_TRIGGER_RIGHT, JOY_AXIS_LEFT_X]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis as JoyAxis
		event.axis_value = 0.08
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	out = input.sample_car(DT, 30.0)
	check(out.throttle == 0.0 and out.steer == 0.0, "a resting stick does nothing: %.2f %.2f" % [out.throttle, out.steer])
	input.free()


func test_lamps_indicators_views_and_readout() -> void:
	var drive: DriveSession = await _drive()
	var lamps: CarLamps = drive.lamps
	await _tap(&"drive_indicate_right")
	check(lamps.indicator == 1 and drive.view_car.right and not drive.view_car.left, "C flashes the right lamps")
	await _tap(&"drive_indicate_right")
	check(lamps.indicator == 0, "and again ends it")
	await _tap(&"drive_hazards")
	await tree.process_frame
	check(lamps.hazards and drive.view_car.left and drive.view_car.right, "X flashes both sides")
	await _tap(&"drive_hazards")
	check(drive.view_car.level(&"light_front") == 2 and drive.view_car.level(&"light_brake") == 1, "lamps on")
	Input.action_press(&"drive_throttle")
	await physics_steps(240)
	Input.action_release(&"drive_throttle")
	Input.action_press(&"drive_brake")
	await physics_steps(30)
	await tree.process_frame
	await tree.process_frame
	check(drive.view_car.level(&"light_brake") == 2, "brake lamps")
	await physics_steps(240)
	Input.action_release(&"drive_brake")
	Input.action_press(&"drive_lamp")
	await physics_steps(60)
	Input.action_release(&"drive_lamp")
	check(lamps.high_on(), "L held switches high beam")
	check(not lamps.spot.visible, "no beam by day")

	var camera: Camera3D = drive.get_viewport().get_camera_3d()
	var far: Array[float] = []
	for i: int in 4:
		await tree.process_frame
		await tree.process_frame
		far.append(camera.global_position.distance_to(drive.car.global_position))
		await _tap(&"drive_view")
	check(far[0] > 5.0 and far[1] > far[0] + 2.0 and far[2] < 2.0 and far[3] < 1.5, "chase, further, bonnet, inside: %s" % [far])
	check(drive.view == DriveSession.View.CHASE, "and round to the first")

	Input.action_press(&"drive_throttle", 0.6)
	await physics_steps(480)
	await tree.process_frame
	await tree.process_frame
	var readouts: int = 0
	for child: Node in drive.get_children():
		if child is DriveHud:
			var hud := child as DriveHud
			readouts += 1
			check_near(float(hud.speed_label.text.to_int()), drive.car.linear_velocity.length() * 3.6, 1.5, "speed in km/h")
			check(hud.gear_label.text == "GEAR %d" % drive.car.drivetrain.gear and drive.car.drivetrain.gear >= 1,
					"the gear: %s" % hud.gear_label.text)
			check(hud.speed_label.text.to_int() > 10, "moving: %s" % hud.speed_label.text)
	check(readouts == 1, "there is a readout")
	await _done(drive)


func test_at_night_the_lamps_light_the_road_but_not_the_car() -> void:
	var drive := DriveSession.new()
	drive.traffic_share = 0.0
	drive.start_time = TimeOfDay.NIGHT
	tree.root.add_child(drive)
	await physics_steps(10)
	var lights: Array[Node] = drive.car.find_children("*", "Light3D", true, false)
	check(lights.size() <= 2, "%d real lights on the car" % lights.size())
	var spot: SpotLight3D = drive.lamps.spot
	check(spot.visible and spot.light_energy > 10.0, "the headlamps are lit")
	# The lamp is ahead of the bodywork and throws its light forwards.
	check(spot.position.z < -drive.car.spec.length * 0.5 and (-spot.basis.z).z < -0.9, "beam ahead of the nose")
	drive.free()
	TimeOfDay.current = TimeOfDay.DAY
	await physics_steps(2)
