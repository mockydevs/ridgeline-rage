extends TestCase
## The person at the wheel of the player's car.

const CARS: Array[StringName] = [&"saloon", &"pickup"]


func _drive(id: StringName) -> DriveSession:
	var drive := DriveSession.new()
	drive.car_id = id
	drive.start_map = MapCatalog.TEST_PARK
	drive.traffic_share = 0.0
	tree.root.add_child(drive)
	await physics_steps(60)
	return drive


func _done(drive: DriveSession) -> void:
	for action: StringName in [&"drive_throttle", &"drive_brake", &"drive_left", &"drive_right"]:
		Input.action_release(action)
	drive.free()
	await physics_steps(2)


func _hold(drive: DriveSession, action: StringName, seconds: float) -> Array[float]:
	Input.action_press(action)
	var most: Array[float] = [0.0, 0.0, 0.0] # leaning to either side, forwards, the fastest hand against the car
	var driver: CarDriver = drive.view_car.driver
	var was := Vector3.INF
	for i: int in roundi(seconds * 60.0):
		await physics_steps(2)
		driver._pose_now(1.0 / 60.0)
		most[0] = most[0] if absf(most[0]) > absf(driver.lean.x) else driver.lean.x
		most[1] = most[1] if absf(most[1]) > absf(driver.lean.y) else driver.lean.y
		var hand: Vector3 = driver.person.joint("RightHand")
		if was != Vector3.INF:
			most[2] = maxf(most[2], hand.distance_to(was) * 60.0)
		was = hand
	Input.action_release(action)
	return most


func test_sits_with_the_hands_on_the_wheel() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		var driver: CarDriver = drive.view_car.driver
		check(driver != null, "somebody sits there")
		var dummy := drive.view_car.find_child("Body_Driver", true, false) as MeshInstance3D
		check(dummy == null or not dummy.visible, "and not the flat one too")
		driver._pose_now(1.0 / 60.0)
		var info: Dictionary = CarCabin.info_of(drive.car.spec.model)
		var wheel := Vector3(info["wheel"]["at"][0], info["wheel"]["at"][1], info["wheel"]["at"][2])
		for side: String in ["Left", "Right"]:
			var palm: Vector3 = (driver.person.joint(side + "Hand") + driver.person.joint(side + "MiddleProximal")) * 0.5
			check_between(palm.distance_to(wheel), 0.12, 0.26, "%s: %s hand from the wheel's middle" % [id, side])
			var arm: float = driver.person.joint(side + "UpperArm").distance_to(driver.person.joint(side + "Hand"))
			var whole: float = driver.length(side + "UpperArm", side + "LowerArm") + driver.length(side + "LowerArm", side + "Hand")
			check_between(arm / whole, 0.6, 0.96, "%s: %s arm is bent" % [id, side])
		var head: Vector3 = driver.person.joint("Head")
		check(head.y + 0.2 < drive.car.spec.height, "%s: the head is under the roof" % id)
		check(absf(head.x - wheel.x) < 0.06, "%s: behind the wheel" % id)
		await _done(drive)


func test_the_car_moves_the_body() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	var driver: CarDriver = drive.view_car.driver
	var off: Array[float] = await _hold(drive, &"drive_throttle", 4.0)
	Input.action_press(&"drive_throttle")
	var left: Array[float] = await _hold(drive, &"drive_left", 1.6)
	await _hold(drive, &"drive_throttle", 0.8)
	var stop: Array[float] = await _hold(drive, &"drive_brake", 1.6)
	print("     setting off %.3f rad, in a left bend %.3f to the right, braking %.3f forwards; hands up to %.1f m/s" % [off[1], left[0], stop[1], left[2]])
	check(off[1] < -0.01, "pressed into the seat when setting off")
	check(left[0] > 0.02, "pushed to the outside of the bend")
	check(stop[1] > 0.03, "forwards when braking")
	check(maxf(left[2], maxf(off[2], stop[2])) < 4.0, "no hand jumps")
	check(driver.lean.length() < 0.3, "and never folds in two")
	await _done(drive)


func test_costs_little() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	var driver: CarDriver = drive.view_car.driver
	var least: float = INF
	var yard_: float = INF
	# Short batches: one of them runs without other work in between.
	for round_: int in 40:
		var from: int = Time.get_ticks_usec()
		for i: int in 20:
			driver._pose_now(1.0 / 60.0)
		least = minf(least, (Time.get_ticks_usec() - from) / 20.0)
		yard_ = minf(yard_, yard())
	print("     %.0f us a frame" % least)
	check(least < 400.0 * slower(yard_), "cheap: %.0f us" % least)
	await _done(drive)
