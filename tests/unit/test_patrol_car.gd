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
		var car: PatrolCar = PatrolCar.send(traffic, spots[n], n)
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
		check(car.vehicle.position.distance_to(spots[n]) < PatrolCar.REACH[1] + 12.0, "it stops %.0f m from %s" % [car.vehicle.position.distance_to(spots[n]), spots[n]])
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
	check(PatrolCar.send(traffic, Landings.ALL[&"kisumu"]["stand"]) == null, "it comes to the pier, where no road goes")
	check(PatrolCar.send(traffic, Vector3(0.0, 0.0, 99999.0)) == null, "it comes to where there is no road")
	traffic.free()
	map.free()
