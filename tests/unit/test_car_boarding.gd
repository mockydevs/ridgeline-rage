extends TestCase
## Getting out of the car and into it by the driver's door.

const CARS: Array[StringName] = [&"saloon", &"pickup"]


func _drive(id: StringName) -> DriveSession:
	var drive := DriveSession.new()
	drive.car_id = id
	drive.start_map = MapCatalog.TEST_PARK
	drive.traffic_share = 0.0
	tree.root.add_child(drive)
	await physics_steps(60)
	drive.foot.sampling = false
	return drive


func _done(drive: DriveSession) -> void:
	drive.free()
	await physics_steps(2)


func _place(person: Person, bone: String) -> Vector3:
	return person.global_transform * person.joint(bone)


## Runs until it is over. Returns the fastest any bone moved (m/s), where, and how long it took.
func _watch(drive: DriveSession) -> Array:
	var person: Person = drive.view_car.driver.person
	var was: Dictionary = {}
	var fastest: float = 0.0
	var where: String = ""
	var lowest: float = INF
	var steps: int = 0
	while drive.boarding != null and steps < 1000:
		await physics_steps(2)
		steps += 2
		if drive.boarding == null:
			break
		var at_time: float = drive.boarding.time
		drive.view_car.driver._pose_now(1.0 / 60.0)
		for bone: String in ["Head", "Hips", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]:
			var at: Vector3 = _place(person, bone)
			if was.has(bone) and (at - was[bone]).length() * 60.0 > fastest:
				fastest = (at - was[bone]).length() * 60.0
				where = "%s at %.2f" % [bone, at_time]
			was[bone] = at
			if bone.ends_with("Foot"):
				lowest = minf(lowest, at.y - drive.map.height_at(at))
	return [fastest, where, steps / 120.0, lowest]


func test_out_and_in_again() -> void:
	for id: StringName in CARS:
		var drive: DriveSession = await _drive(id)
		check(drive.step_out(), "%s: gets out" % id)
		check(not drive.foot.walker.visible and drive.view_car.driver.person.visible, "one figure, not two")
		var seen: Array = await _watch(drive)
		print("     %s: out in %.1f s, fastest %.1f m/s (%s), feet down to %.2f m" % [id, seen[2], seen[0], seen[1], seen[3]])
		check_between(seen[2], 1.8, 3.4, "takes as long as it takes people")
		check(seen[0] < 6.0, "nothing jumps: %.1f m/s (%s)" % [seen[0], seen[1]])
		check(seen[3] > 0.02, "no foot in the ground: %.2f m" % seen[3])
		check(drive.foot.walker.visible and not drive.view_car.driver.person.visible, "then somebody on foot")
		check(drive.view_car.door_open == 0.0, "the door is shut")
		# In again, from behind the car on the other side.
		drive.foot.walker.place(drive.car.global_transform * Vector3(-drive.car.spec.width * 0.5 - 0.7, 0.05, 1.0), -drive.car.global_basis.z)
		await physics_steps(20)
		drive.foot.input.act = true
		await physics_steps(1)
		drive.foot.input.act = false
		var walked: int = 0
		while drive.boarding == null and drive.foot.active and walked < 1000:
			await physics_steps(1)
			walked += 1
		check(drive.boarding != null, "%s: walks round to the door by themself (%.1f s)" % [id, walked / 120.0])
		seen = await _watch(drive)
		print("     %s: round the car in %.1f s, in after %.1f s, fastest %.1f m/s (%s)" % [id, walked / 120.0, seen[2], seen[0], seen[1]])
		check(seen[0] < 6.0, "nothing jumps: %.1f m/s (%s)" % [seen[0], seen[1]])
		check(not drive.foot.active and drive.view_car.people, "sits and drives")
		check(drive.view_car.door_open == 0.0, "with the door shut")
		await _done(drive)


func test_hands_are_where_they_work() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	var driver: CarDriver = drive.view_car.driver
	drive.step_out()
	var path: CarBoarding = drive.boarding
	path.standing = null
	path.time = 0.6
	path.step(0.0)
	driver._pose_now(0.0)
	var far: float = (driver.person.joint("RightHand")).distance_to(drive.view_car.door_handle())
	check(far < 0.16, "the hand is at the handle: %.2f m" % far)
	path.time = 2.5
	path.step(0.0)
	driver._pose_now(0.0)
	far = driver.person.joint("RightHand").distance_to(drive.view_car.door_pull())
	check(far < 0.22, "and at the pull inside: %.2f m" % far)
	path.time = 1.85
	path.step(0.0)
	driver._pose_now(0.0)
	check(driver.person.joint("Head").y + 0.17 < drive.view_car.roof(), "the head goes in under the roof")
	await _done(drive)


func test_no_room_no_door() -> void:
	var drive: DriveSession = await _drive(&"saloon")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.3, 3.0, 8.0)
	wall.add_child(shape)
	drive.add_child(wall)
	wall.global_transform = drive.car.global_transform * Transform3D(Basis.IDENTITY, Vector3(1.6, 1.0, 0.0))
	await physics_steps(3)
	check(not drive.step_out(), "no door opens into a wall")
	check(drive.get_out(), "but there is another way out")
	await _done(drive)
