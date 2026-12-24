extends TestCase
## Hell's Gate as a player meets it: rivals who race down it, and a car put on its trail.


func test_rivals_race_from_the_rim_into_the_gorge() -> void:
	var session := RideSession.new()
	session.start_map = MapCatalog.HELLS_GATE
	session.start_mode = &"race"
	tree.root.add_child(session)
	var race: RivalRace = session.race
	check(race != null and race.rivals.size() == 3, "three rivals")
	check_between(race.line.length, 4500.0, 6000.0, "length of the race")
	await physics_steps(int((RivalRace.COUNT_SECONDS + 25.0) * 120.0))
	for i: int in race.rivals.size():
		var rival: Rival = race.rivals[i]
		print("     rival %d: %.0f m, %d crashes, put back %d times" % [i, race.rival_progress(i), rival.crashes, rival.placed_back])
		check(race.rival_progress(i) > 170.0, "rival %d only came %.0f m" % [i, race.rival_progress(i)])
		check(rival.crashes <= 2 and rival.placed_back <= 1, "rival %d: %d crashes, put back %d times" % [i, rival.crashes, rival.placed_back])
		check(rival.bike.global_position.y > session.map.height_at(rival.bike.global_position) - 0.5, "rival %d is in the ground" % i)
	session.free()
	await physics_steps(2)


func test_a_car_stands_drives_and_is_put_back() -> void:
	var drive := DriveSession.new()
	drive.start_map = MapCatalog.HELLS_GATE
	tree.root.add_child(drive)
	check(drive.traffic == null, "no traffic on a track")
	await physics_steps(240)
	var car: Car = drive.car
	check(car.wheels_on_ground() == 4 and car.global_basis.y.y > 0.9, "stands on its wheels")
	var from: Vector3 = car.global_position
	Input.action_press(&"drive_throttle", 0.6)
	await physics_steps(480)
	Input.action_release(&"drive_throttle")
	check(from.distance_to(car.global_position) > 10.0, "drives off")
	# Far from the trail, where the ground is made last.
	var far := Vector3(1500.0, 0.0, 1500.0)
	drive._place(drive.ground_pose(far, Vector3.FORWARD))
	await physics_steps(120)
	check(car.global_position.y > drive.map.height_at(car.global_position) - 0.3, "ground everywhere from the start")
	drive.respawn()
	await physics_steps(120)
	check(car.global_basis.y.y > 0.9 and drive.map.inside(car.global_position, DriveSession.EDGE), "put back upright on the map")
	drive.free()
	await physics_steps(2)
