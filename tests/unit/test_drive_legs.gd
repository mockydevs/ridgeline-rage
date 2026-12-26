extends TestCase
## The driver's legs and the pedals under them.

const CARS: Array[StringName] = [&"saloon", &"pickup"]


func test_the_feet_work_the_pedals() -> void:
	for id: StringName in CARS:
		var drive := DriveSession.new()
		drive.car_id = id
		drive.start_map = MapCatalog.TEST_PARK
		drive.traffic_share = 0.0
		tree.root.add_child(drive)
		await physics_steps(30)
		while drive.view != DriveSession.View.INSIDE:
			Input.action_press(&"drive_view")
			await physics_steps(3)
			Input.action_release(&"drive_view")
			await physics_steps(3)
		await tree.process_frame
		var cabin: CarCabin = drive.view_car.cabin
		check(cabin != null, "%s: sits inside" % id)
		if cabin != null:
			drive.car.freeze = true
			_pedals(id, drive.car, cabin)
		drive.free()
		await physics_steps(2)


func _pedals(id: StringName, car: Car, cabin: CarCabin) -> void:
	var feet: Dictionary = cabin.info["feet"]
	var shoe: Node3D = cabin.part("ShoeR")
	var up: Dictionary = {}
	for state: Array in [["none", 0.0, 0.0], ["gas", 1.0, 0.0], ["brake", 0.0, 1.0]]:
		car.drivetrain.drive_pedal = state[1]
		car.drivetrain.brake_pedal = state[2]
		cabin.update(0.0)
		up[state[0]] = [cabin.part("PedalGas").rotation.x, cabin.part("PedalBrake").rotation.x]
		var want: float = feet["brake"] if state[0] == "brake" else feet["gas"]
		check_near(shoe.position.x, want, 0.03, "%s: right foot with %s" % [id, state[0]])
		for side: String in ["L", "R"]:
			var foot := cabin.part("Shoe" + side) as MeshInstance3D
			var low: float = INF
			for p: Vector3 in foot.mesh.get_faces():
				low = minf(low, (foot.transform * p).y)
			check_between(low, float(feet["floor"]) - 0.02, float(feet["floor"]) + 0.02, "%s: %s shoe on the floor with %s" % [id, side, state[0]])
			_clear_of_the_wheel(id, cabin, "Thigh" + side)
			_clear_of_the_wheel(id, cabin, "Shin" + side)
			var thigh: Node3D = cabin.part("Thigh" + side)
			check(absf(thigh.basis.z.length() - 1.0) < 0.04, "%s: %s leg stretched %.2f" % [id, side, thigh.basis.z.length()])
	check(up["gas"][0] > 0.15 and up["gas"][1] < 0.01, "%s: only the accelerator goes down, %s" % [id, up["gas"]])
	check(up["brake"][1] > 0.15 and up["brake"][0] < 0.01, "%s: only the brake goes down, %s" % [id, up["brake"]])
	# The foot takes its time across, and no pedal sinks before it is there.
	car.drivetrain.brake_pedal = 0.0
	car.drivetrain.drive_pedal = 1.0
	cabin.update(0.05)
	check(cabin.foot_over > 0.5 and cabin.pressed.x < 0.01, "%s: the foot is on its way, %.2f" % [id, cabin.foot_over])
	for i: int in 40:
		cabin.update(0.05)
	check(cabin.foot_over < 0.01 and cabin.pressed.x > 0.95, "%s: the foot is down again" % id)


func _clear_of_the_wheel(id: StringName, cabin: CarCabin, label: String) -> void:
	var leg := cabin.part(label) as MeshInstance3D
	var rim: Transform3D = cabin.part("SteeringWheel").transform
	var radius: float = cabin.info["wheel"]["radius"]
	var nearest: float = INF
	for p: Vector3 in leg.mesh.get_faces():
		var at: Vector3 = rim.affine_inverse() * (leg.transform * p)
		nearest = minf(nearest, Vector2(Vector2(at.x, at.y).length() - radius, at.z).length())
	check(nearest > 0.015, "%s: %s is %.3f m from the middle of the rim" % [id, label, nearest])
