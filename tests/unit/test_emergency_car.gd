extends TestCase
## The pickup of the police finds its way through a town and stops where it was called to.


func test_it_comes_and_stops_and_goes() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	var traffic: Traffic = Traffic.for_map(RideMap.new(&"kisumu", map))
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	traffic.spawning = false
	var came: int = 0
	var spots: Array[Vector3] = [Vector3(57.0, 0.0, 196.0), Vector3(13.0, 0.0, 106.0), Vector3(-150.0, 0.0, 60.0)]
	for n: int in spots.size():
		var car: EmergencyCar = EmergencyCar.send(traffic, spots[n], [&"police", &"ambulance", &"fire"][n], n)
		check(car != null, "no police comes to %s" % spots[n])
		if car == null:
			continue
		car.set_physics_process(false)
		var from: float = car.vehicle.position.distance_to(spots[n])
		check(from > 100.0, "it appears %.0f m away" % from)
		var heard: Array = []
		car.arrived.connect(func(doors: Array[Vector3]) -> void: heard.append(doors))
		var most: float = 0.0
		for k: int in 1800:
			traffic.step(1.0 / 30.0)
			car._physics_process(1.0 / 30.0)
			most = maxf(most, car.vehicle.speed)
			if car.there:
				break
		check(car.there and heard.size() == 1, "it has not come to %s after a minute, but is %.0f m off" % [spots[n], car.vehicle.position.distance_to(spots[n])])
		check(car.vehicle.position.distance_to(spots[n]) < EmergencyCar.REACH[1] + 12.0, "it stops %.0f m from %s" % [car.vehicle.position.distance_to(spots[n]), spots[n]])
		check(most > 9.0, "it creeps at %.1f m/s" % most)
		came += int(car.there)
		# It stays while they are out, then drives on.
		var stood: Vector3 = car.vehicle.position
		for k: int in 90:
			traffic.step(1.0 / 30.0)
		check(car.vehicle.position.distance_to(stood) < 1.0, "it rolls away by %.1f m" % car.vehicle.position.distance_to(stood))
		car.leave()
		for k: int in 1200: # it may have to wait at a crossing
			traffic.step(1.0 / 30.0)
			if car.vehicle.position.distance_to(stood) > 16.0:
				break
		check(car.vehicle.position.distance_to(stood) > 15.0, "it does not leave %s: %.1f m/s, on lane %d, halt %.1f, gap %.1f" % [spots[n], car.vehicle.speed, car.vehicle.route[0], car.vehicle.halt, car.vehicle.gap])
		traffic.remove(car.vehicle)
		car.free()
	check(came == spots.size(), "%d of %d came" % [came, spots.size()])
	check(EmergencyCar.send(traffic, Landings.ALL[&"kisumu"]["stand"]) == null, "it comes to the pier, where no road goes")
	check(EmergencyCar.send(traffic, Vector3(0.0, 0.0, 99999.0)) == null, "it comes to where there is no road")
	traffic.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


func test_it_brings_the_police_and_takes_them_home() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var traffic: Traffic = Traffic.for_map(RideMap.new(&"kisumu", map))
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	traffic.spawning = false
	var player := Walker.new()
	tree.root.add_child(player)
	player.set_physics_process(false)
	var at := Vector3(57.0, 0.0, 196.0)
	at.y = map.height_at(at)
	player.global_position = at
	var police := Police.new()
	map.add_child(police)
	police.set_process(false)
	police.player = player
	police.active = false
	police.ways.height = map.height_at
	police.streets = func() -> Traffic: return traffic
	await physics_steps(3)
	police.last_seen = at
	police.alarm.raise(0, 2)
	var came: bool = false
	var most: int = 0
	var beside: float = INF
	for k: int in 2700:
		traffic.step(1.0 / 30.0)
		if police.patrol != null and not police.patrol.there:
			police.patrol._physics_process(1.0 / 30.0)
		var before: Array = police.officers.filter(func(one: Police.Officer) -> bool: return one.out)
		police._process(1.0 / 30.0)
		if police.patrol != null and police.patrol.there:
			came = true
			for one: Police.Officer in police.officers:
				if one.out and one not in before:
					beside = minf(beside, one.person.global_position.distance_to(police.patrol.vehicle.position))
		most = maxi(most, police._out())
		if k % 4 == 0:
			await tree.physics_frame
		if came and most >= Police.COMING[2]:
			break
	check(came, "no car comes")
	check(most == Police.COMING[2], "%d of %d are there" % [most, Police.COMING[2]])
	check(beside < 3.0, "nobody gets out at the car, but %.0f m off" % beside)
	# It is over: they get in, and it drives off.
	var car: EmergencyCar = police.patrol
	police.alarm.clear()
	for k: int in 1500:
		traffic.step(1.0 / 30.0)
		police._process(1.0 / 30.0)
		if k % 4 == 0:
			await tree.physics_frame
		if police._out() == 0 and police.patrol == null:
			break
	check(police._out() == 0 and police.patrol == null, "%d still stand about" % police._out())
	check(is_instance_valid(car) and not car._on, "the lights are still on")
	traffic.free()
	player.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()
