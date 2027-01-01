extends TestCase
## Traffic lights: where they belong, that the two ways never have green at once, and that drivers obey them.


static func _street(kind: String, points: Array, width: float = 10.0, one: bool = false) -> Dictionary:
	return {"kind": kind, "points": points, "width": width, "one": one}


static func _crossing() -> Array:
	return [_street("secondary", [[-150, 0], [0, 0], [150, 0]]), _street("secondary", [[0, -150], [0, 0], [0, 150]])]


func _lights(roads: Array) -> TrafficLights:
	var net := RoadNet.new()
	net.build(roads, TrafficRig.flat)
	var lights := TrafficLights.new()
	lights.setup(net)
	return lights


func test_lights_stand_where_big_streets_cross() -> void:
	var lights: TrafficLights = _lights(_crossing())
	check(lights.sites.size() == 1 and lights.sites[0]["lanes"].size() == 4, "one crossing with four lanes in: %s" % str(lights.sites))
	lights.free()
	var small: Array = _crossing()
	for road: Dictionary in small:
		road["kind"] = "residential"
	lights = _lights(small)
	check(lights.sites.is_empty(), "none where small streets cross")
	lights.free()
	# A roundabout, with a street from each side.
	var ring: Array = []
	for n: int in 25:
		ring.append([roundf(cos(n * TAU / 24.0) * 2000.0) / 100.0, roundf(sin(n * TAU / 24.0) * 2000.0) / 100.0])
	ring[24] = ring[0]
	lights = _lights([_street("secondary", ring, 7.0, true), _street("secondary", [[-150, 0], ring[12]]), _street("secondary", [[150, 0], ring[0]]),
			_street("secondary", [[0, -150], ring[18]]), _street("secondary", [[0, 150], ring[6]])])
	check(lights.sites.is_empty(), "none at a roundabout")
	lights.free()


func test_the_two_ways_never_go_at_once() -> void:
	var lights: TrafficLights = _lights(_crossing())
	var went: Array[float] = [0.0, 0.0]
	for tenth: int in 840:
		lights.step(0.1)
		var shown: Array[int] = [lights.shows(0, 0), lights.shows(0, 1)]
		check(shown.has(TrafficLights.RED), "at %.1f s one way is held: %s" % [tenth * 0.1, shown])
		for way: int in 2:
			went[way] += 0.1 if shown[way] == TrafficLights.GO else 0.0
	check(absf(went[0] - went[1]) < 0.5 and went[0] > 25.0, "both get as long: %s s" % str(went))
	lights.free()


func test_drivers_wait_for_green() -> void:
	var rig := TrafficRig.new(self, _crossing())
	var traffic: Traffic = rig.traffic
	traffic.lights = TrafficLights.new()
	traffic.lights.setup(traffic.net)
	traffic.add_child(traffic.lights)
	var entry: Dictionary = rig.lane_at(-100.0, 0.0, Vector3.RIGHT)
	var lane: int = entry["lane"]
	while not traffic.lights.stops(lane):
		traffic.lights.step(0.1)
	var v: TrafficVehicle = traffic.spawn(&"saloon", lane, entry["s"], 10.0)
	var stood: float = 0.0
	var went: bool = false
	for n: int in 60 * 60:
		var red: bool = traffic.lights.stops(lane)
		traffic.step(1.0 / 60.0)
		if v.route[0] != lane:
			went = true
			break
		if red and v.speed < 0.1:
			stood += 1.0 / 60.0
			check(traffic.net.lanes[lane].length - v.s - v.front > 1.0, "it stands before the line")
			check(traffic._queues.values().all(func(queue: Array) -> bool: return queue.is_empty()), "and keeps nobody else waiting")
	check(stood > 2.0, "it stood at the red light for %.1f s" % stood)
	check(went, "and drove on at green")
	rig.close()


func test_the_lights_of_nairobi_stand_by_its_streets() -> void:
	var city := CityMap.new(&"nairobi")
	tree.root.add_child(city)
	var net := RoadNet.new()
	net.build(city.roads(), city.height_at)
	var lights := TrafficLights.new()
	lights.setup(net, city)
	tree.root.add_child(lights)
	lights.build()
	# Godot 4.8 writes the grouped meshes that it smooths from the main thread, which must not touch what the drawing thread owns.
	var groups: Array[Node] = lights.find_children("*", "MultiMeshInstance3D", true, false)
	check(groups.size() >= 4, "masts, arms, heads and lenses: %d" % groups.size())
	for group: Node in groups:
		check(group.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "%s stands still" % group.name)
	print("     %d crossings with lights" % lights.sites.size())
	check(lights.sites.size() >= 12 and lights.sites.size() <= 40, "%d crossings with lights" % lights.sites.size())
	for site: Dictionary in lights.sites:
		check(absf(site["at"].x) < city.extent().x * 0.5 and absf(site["at"].z) < city.extent().y * 0.5, "%s is in the city" % site["at"])
		for id: int in site["feet"]:
			var foot: Vector3 = site["feet"][id]
			check(city.road_clearance(city.to_local(foot)) > 0.2, "the mast at %s stands off the road" % foot)
			check(foot.distance_to(net.lanes[id].point(net.lanes[id].length)) < 20.0, "the mast at %s is by its street" % foot)
		for id: int in site["lanes"]:
			var line: Vector3 = city.to_local(net.lanes[id].point(net.lanes[id].length - lights._lines[id]))
			for zebra: Array in city.zebras():
				var to := Vector2(line.x - zebra[0], line.z - zebra[1])
				var way := Vector2(zebra[2], zebra[3])
				check(absf(to.dot(way)) > 1.5 or absf(to.cross(way)) > float(zebra[4]) * 0.5, "no line on the zebra crossing at %s" % line)
	lights.free()
	city.free()


## Bodas come past at every red light. Whoever has stood through one no longer lets those beside it go first.
func test_a_car_does_not_wait_for_ever_for_bodas() -> void:
	var rig := TrafficRig.new(self, _crossing())
	var traffic: Traffic = rig.traffic
	traffic.lights = TrafficLights.new()
	traffic.lights.setup(traffic.net)
	traffic.add_child(traffic.lights)
	var lane: int = rig.lane_at(-60.0, 0.0, Vector3.RIGHT)["lane"]
	var long: float = traffic.net.lanes[lane].length
	var car: TrafficVehicle = traffic.spawn(&"tuktuk", lane, long - 6.0, 0.0)
	var boda: TrafficVehicle = traffic.spawn(&"boda", lane, long - 4.6, 0.0)
	boda.lateral = -1.4
	car.gap = INF
	car.standing = 2.0
	check(not traffic._request(car, 1), "just come, it lets the boda ahead of it go first")
	car.standing = 25.0
	boda.standing = 3.0
	car.gap = 1.0
	check(not traffic._request(car, 1), "nor does it go while one is in its way")
	car.gap = INF
	check(traffic._request(car, 1), "after a red light it goes, with a clear road ahead")
	rig.close()
