extends TestCase
## Nairobi National Park as a visitor meets it: by car through the gate, zebra and lions beside the
## tracks, and what happens to who gets out among lions.


func _drive() -> DriveSession:
	var drive := DriveSession.new()
	drive.start_map = MapCatalog.NAIROBI_PARK
	tree.root.add_child(drive)
	drive.foot.sampling = false
	return drive


func test_a_car_comes_in_by_the_gate() -> void:
	var drive: DriveSession = _drive()
	var gate := Vector2(1944.0, -506.8)
	await physics_steps(240)
	var car: Car = drive.car
	check(drive.park != null and drive.park.life != null, "the park is dressed")
	check(car.wheels_on_ground() == 4 and car.global_basis.y.y > 0.95, "stands on its wheels")
	var from: float = Vector2(car.global_position.x, car.global_position.z).distance_to(gate)
	check_between(from, 15.0, 110.0, "before the gate")
	check((-car.global_basis.z).dot(Vector3(gate.x, car.global_position.y, gate.y) - car.global_position) > 0.0, "and facing it")
	var built: bool = false
	for group: WildGroup in drive.park.life.groups:
		built = built or (group != null and not group.animals.is_empty())
	check(built, "the first herd is there on arrival")
	drive.free()
	await physics_steps(2)


func test_getting_out_among_lions_ends_badly() -> void:
	var drive: DriveSession = _drive()
	var home: Array = (drive.map.node as RegionMap).park()["animals"][1]["at"]
	var lair := Vector3(home[0], 0.0, home[1])
	drive._place(drive.ground_pose(lair + Vector3(10.0, 0.0, 9.0), Vector3.FORWARD))
	await physics_steps(480)
	var pride: WildGroup = drive.park.life.groups[1]
	check(pride != null and pride.animals.size() == 6, "a pride of six")
	if pride == null:
		drive.free()
		return
	var calm: int = 0
	for lion: WildAnimal in pride.animals:
		calm += 1 if lion.spot.distance_to(Vector2(lair.x, lair.z)) < 14.0 else 0
	check(calm == 6, "a car beside them does not trouble them")
	var struck: Array[int] = [0]
	drive.foot.vitals.down.connect(func() -> void: struck[0] += 1)
	check(drive.get_out(), "one can get out")
	for n: int in 40:
		await physics_steps(60)
		if struck[0] > 0:
			break
	check(struck[0] == 1, "and is knocked down by a lion")
	check(drive.foot.vitals.health > 90.0, "and found again beside the car, whole")
	drive.free()
	await physics_steps(2)


func test_everything_stands_on_the_ground() -> void:
	var map := RideMap.new(MapCatalog.NAIROBI_PARK)
	tree.root.add_child(map.node)
	var dress: ParkDress = ParkDress.put_on(map)
	var region := map.node as RegionMap
	for group: Dictionary in region.park()["animals"]:
		var at := Vector3(group["at"][0], 0.0, group["at"][1])
		for pond: Dictionary in region.ponds():
			check(not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), pond["ring"]), "%s live on dry land" % group["kind"])
		var near: float = INF
		for road: Dictionary in region.roads():
			for point: Array in road["points"]:
				near = minf(near, Vector2(point[0], point[1]).distance_to(Vector2(at.x, at.z)))
		check_between(near, 8.0, 130.0, "%s can be seen from a track" % group["kind"])
	check(absf(region.height_far(2100.0, 0.0) - region.height_far(2000.0, 0.0)) < 15.0, "the country goes on beyond the edge")
	check(dress.life.groups.size() == region.park()["animals"].size(), "every group has its place")
	check(ParkDress.put_on(RideMap.new(MapCatalog.TEST_PARK)) == null, "nothing of the kind elsewhere")
	map.node.free()
	await tree.process_frame
