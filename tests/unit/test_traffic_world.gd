extends TestCase
## Where traffic is and is not, on the real map.

static var map: MaiMahiu


func _map() -> MaiMahiu:
	if not is_instance_valid(map):
		map = MaiMahiu.new()
		tree.root.add_child(map)
		share(map)
		map.finish_collision()
		await physics_steps(2)
	return map


func _traffic(seed_value: int = 5, drawing: bool = false) -> Traffic:
	var traffic: Traffic = Traffic.for_map(_ride_map(), 1.0, seed_value)
	traffic.drawing = drawing
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	return traffic


func _ride_map() -> RideMap:
	var ride := RideMap.new(MapCatalog.MAI_MAHIU)
	ride.node.free()
	ride.node = map
	return ride


func _bike(traffic: Traffic, at: Vector3) -> Node3D:
	var bike := Node3D.new()
	tree.root.add_child(bike)
	bike.global_position = at
	traffic.track(bike)
	return bike


## The long road of a kind, on the ground.
func _road(traffic: Traffic, kind: StringName, nth: int = 0) -> RoadNet.Lane:
	var found: Array[RoadNet.Lane] = []
	for lane: RoadNet.Lane in traffic.net.lanes:
		if lane.kind == kind and lane.node < 0 and lane.length > 900.0:
			found.append(lane)
	return found[nth]


## Whether the ground leaves a line of sight, measured finely.
func _sees(eye: Vector3, at: Vector3, roof: float) -> bool:
	var top: Vector3 = at + Vector3.UP * roof
	var count: int = ceili(eye.distance_to(top) / 4.0)
	for i: int in range(1, count):
		var p: Vector3 = eye.lerp(top, float(i) / count)
		if map.height_at(p) > p.y + 0.6:
			return false
	return true


## The height of a vehicle, its trailer included.
func _roof(v: TrafficVehicle) -> float:
	return v.size.y if v.trailer == null else maxf(v.size.y, v.trailer.height)


func test_a_roof_as_tall_as_a_vehicle_s_shows_over_a_crest_that_hides_a_lower_one() -> void:
	# An eye 1.6 m up, a ridge 3 m high half way, something standing 200 m off.
	var traffic := Traffic.new()
	traffic._height = func(p: Vector3) -> float: return 3.0 if absf(p.x - 100.0) < 5.0 else 0.0
	var eye := Vector3(0.0, 1.6, 0.0)
	var at := Vector3(200.0, 0.0, 0.0)
	check(traffic.hidden(eye, at, 1.5), "a car behind the ridge should be hidden")
	check(not traffic.hidden(eye, at, 3.9), "a trailer's roof clears the ridge")
	check(not traffic.hidden(eye, at), "nothing may appear where the tallest kind would show")
	check(VehicleKinds.tallest() >= 3.9, "tallest kind %.2f m" % VehicleKinds.tallest())
	traffic.free()


func test_nothing_appears_or_vanishes_in_view() -> void:
	await _map()
	var traffic: Traffic = _traffic()
	var lane: RoadNet.Lane = _road(traffic, &"trunk")
	var bike: Node3D = _bike(traffic, lane.point(100.0) + Vector3.UP)
	traffic.step(0.1)
	var last: Dictionary = {} # id -> [where, how tall it really is]
	for v: TrafficVehicle in traffic.vehicles:
		last[v.id] = [v.position, _roof(v)]
	var came: int = 0
	var went: int = 0
	var seen_coming: PackedStringArray = []
	for step: int in 1000:
		bike.global_position = lane.point(100.0 + step * 2.0) + Vector3.UP
		var eye: Vector3 = bike.global_position + Vector3.UP * 1.6
		traffic.step(0.1)
		var now: Dictionary = {}
		for v: TrafficVehicle in traffic.vehicles:
			now[v.id] = [v.position, _roof(v)]
			if not last.has(v.id):
				came += 1
				if eye.distance_to(v.position) < 345.0 and _sees(eye, v.position, _roof(v)):
					seen_coming.append("came at %.0f m" % eye.distance_to(v.position))
		for id: int in last:
			if not now.has(id):
				went += 1
				var at: Vector3 = last[id][0]
				if eye.distance_to(at) < 345.0 and _sees(eye, at, last[id][1]):
					seen_coming.append("went at %.0f m" % eye.distance_to(at))
		last = now
	check(came > 15 and went > 15, "too little happened to tell: %d came, %d went" % [came, went])
	check(seen_coming.is_empty(), "in view: %s" % [seen_coming.slice(0, 6)])
	bike.free()
	traffic.free()


func test_bikes_far_apart_each_have_traffic_and_nobody_means_none() -> void:
	await _map()
	var traffic: Traffic = _traffic()
	traffic.step(0.1)
	check(traffic.vehicles.is_empty(), "%d vehicles with nobody there" % traffic.vehicles.size())
	var places: Array[Vector3] = [_road(traffic, &"trunk").point(400.0), _road(traffic, &"tertiary").point(3900.0)]
	check(places[0].distance_to(places[1]) > 2000.0, "the two riders are not far apart")
	var bikes: Array[Node3D] = []
	for at: Vector3 in places:
		bikes.append(_bike(traffic, at + Vector3(0, 1, 40)))
	for step: int in 100:
		traffic.step(0.1)
	var counts: Array[int] = [0, 0]
	for v: TrafficVehicle in traffic.vehicles:
		var near: int = -1
		for n: int in 2:
			if v.position.distance_to(places[n]) < 520.0:
				near = n
		check(near >= 0, "a %s where nobody is" % v.kind.id)
		if near >= 0:
			counts[near] += 1
	check(counts[0] >= 4 and counts[1] >= 2, "vehicles by rider: %s" % [counts])
	check(traffic.vehicles.size() <= traffic.limit, "over the limit")
	# Both ride off into the empty country: nothing is left behind.
	for n: int in 2:
		bikes[n].global_position = Vector3(-1900.0, 500.0, -500.0 - n * 50.0)
	for step: int in 20:
		traffic.step(0.1)
	check(traffic.vehicles.is_empty(), "%d vehicles with nobody near a road" % traffic.vehicles.size())
	for bike: Node3D in bikes:
		bike.free()
	traffic.step(0.1)
	check(traffic.vehicles.is_empty(), "vehicles with no bikes at all")
	traffic.free()


func test_only_vehicles_near_a_bike_have_bodies() -> void:
	await _map()
	var traffic: Traffic = _traffic()
	traffic.spawning = false
	var lane: RoadNet.Lane = _road(traffic, &"trunk")
	var bike: Node3D = _bike(traffic, lane.point(300.0) + Vector3(20, 1, 0))
	var near: TrafficVehicle = traffic.spawn(&"saloon", lane.id, 300.0, 0.0)
	var far: TrafficVehicle = traffic.spawn(&"saloon", lane.id, 500.0, 0.0)
	traffic.set_physics_process(true)
	await physics_steps(3)
	check(near.body != null and far.body == null, "bodies: near %s, far %s" % [near.body, far.body])
	bike.global_position = lane.point(700.0)
	await physics_steps(3)
	check(near.body == null, "the body stayed when the bike left")
	bike.free()
	traffic.free()


func _play(seed_value: int) -> PackedVector3Array:
	var traffic: Traffic = _traffic(seed_value)
	var lane: RoadNet.Lane = _road(traffic, &"trunk")
	var bike: Node3D = _bike(traffic, lane.point(600.0) + Vector3(25, 1, 0))
	for step: int in 250:
		traffic.step(0.1)
	var result: PackedVector3Array = []
	for v: TrafficVehicle in traffic.vehicles:
		result.append(v.position)
	bike.free()
	traffic.free()
	return result


func test_same_seed_same_traffic() -> void:
	await _map()
	var first: PackedVector3Array = _play(11)
	check(first.size() > 5, "hardly any traffic: %d" % first.size())
	check(first == _play(11), "the same seed gave other traffic")
	check(first != _play(12), "another seed gave the same traffic")


func test_amount_zero_changes_nothing() -> void:
	await _map()
	var traffic: Traffic = _traffic(5, true)
	# The boda stages are a part of the place: their shades and trodden earth stay on empty roads.
	var place: int = traffic.stages.size() + 1
	check(traffic.get_child_count() == place, "the stages: %d nodes" % traffic.get_child_count())
	traffic.amount = 0.0
	var bike: Node3D = _bike(traffic, _road(traffic, &"trunk").point(600.0))
	traffic.set_physics_process(true)
	await physics_steps(60)
	check(traffic.vehicles.is_empty() and traffic.get_child_count() == place,
			"%d vehicles, %d nodes" % [traffic.vehicles.size(), traffic.get_child_count()])
	bike.free()
	traffic.free()


func test_leaves_nothing_behind_three_times_over() -> void:
	await _map()
	var nodes: PackedInt32Array = []
	var objects: PackedInt32Array = []
	for round_number: int in 4:
		var traffic: Traffic = _traffic(5, true)
		var bike: Node3D = _bike(traffic, _road(traffic, &"trunk").point(600.0) + Vector3(20, 1, 0))
		traffic.set_physics_process(true)
		await physics_steps(60)
		check(traffic.vehicles.size() > 5, "no traffic to leave behind")
		traffic.queue_free()
		bike.queue_free()
		for k: int in 4:
			await tree.process_frame
		nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		objects.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	# The first round fills the shared meshes and sounds.
	check(nodes[3] == nodes[1], "nodes after each round: %s" % [nodes])
	check(objects[3] - objects[1] < 20, "objects after each round: %s" % [objects])
