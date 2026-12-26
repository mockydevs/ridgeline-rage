extends TestCase
## Getting out of the car, walking about, and getting in again.


func _session(place: StringName, share: float = 0.0) -> DriveSession:
	var session := DriveSession.new()
	session.start_map = place
	session.traffic_share = share
	tree.root.add_child(session)
	session.foot.sampling = false
	await physics_steps(90)
	return session


func _close(session: DriveSession) -> void:
	session.free()
	await tree.process_frame


func test_out_a_walk_and_in_again() -> void:
	var session: DriveSession = await _session(MapCatalog.TEST_PARK)
	var car: Car = session.car
	var stood: Vector3 = car.global_position
	check(session.get_out(), "gets out of a car that stands")
	var walker: Walker = session.foot.walker
	check(walker.visible and session.foot.active, "is there to be seen")
	check(car.to_local(walker.global_position).x > car.spec.width * 0.5, "by the driver's door, on the right")
	await physics_steps(30)
	check(walker.is_on_floor(), "stands on the ground")
	check(not session._hud.visible and not session.audio.running, "no dials and no engine on foot")
	session.foot.input.move = Vector2(0.0, 1.0)
	var from: Vector3 = walker.global_position
	await physics_steps(240)
	var walked: float = from.distance_to(walker.global_position)
	check_between(walked, 2.6, 3.4, "two seconds of walking")
	session.foot.input.run = true
	from = walker.global_position
	await physics_steps(240)
	check_between(from.distance_to(walker.global_position), 7.2, 9.6, "two seconds of running")
	check(stood.distance_to(car.global_position) < 0.1, "the car stays where it was left")
	session.foot.input.act = true
	await physics_steps(2)
	check(session.foot.active, "nobody gets in from ten metres away")
	session.foot.input.act = false
	session.foot.input.run = false
	session.foot.input.move = Vector2.ZERO
	session.foot.input.reset = true
	await physics_steps(2)
	session.foot.input.reset = false
	await physics_steps(4)
	check(session._from_car(walker.global_position) < DriveSession.REACH, "brought back to the car")
	session.foot.input.act = true
	await physics_steps(1)
	session.foot.input.act = false
	for i: int in 1200:
		await physics_steps(1)
		if not session.foot.active:
			break
	check(not session.foot.active and not walker.visible, "and in")
	check(session._hud.visible and session.audio.running, "dials and engine are back")
	await _close(session)


func test_nobody_leaves_a_moving_car_or_walks_through_it() -> void:
	var session: DriveSession = await _session(MapCatalog.TEST_PARK)
	session.car.linear_velocity = -session.car.global_basis.z * 8.0
	check(not session.get_out(), "not at 29 km/h")
	session.car.linear_velocity = Vector3.ZERO
	await physics_steps(60)
	check(session.get_out(), "but when it stands")
	# Straight at the car's side.
	var walker: Walker = session.foot.walker
	var into: Vector3 = -session.car.global_basis.x
	session.foot._yaw = atan2(-into.x, -into.z)
	session.foot.input.move = Vector2(0.0, 1.0)
	await physics_steps(180)
	var local: Vector3 = session.car.to_local(walker.global_position)
	check(local.x > session.car.spec.width * 0.5 - 0.1 or absf(local.z) > session.car.spec.length * 0.5 - 0.1, "stopped by its door, at %s" % local)
	await _close(session)


func test_two_hundred_times_in_kisumu() -> void:
	var session: DriveSession = await _session(MapCatalog.KISUMU)
	var city: CityMap = session.map.node as CityMap
	var net := RoadNet.new()
	net.build(city.roads(), city.height_at)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var refused: int = 0
	var lost: int = 0
	var worst: int = 0
	var nodes: int = 0
	for turn: int in 200:
		var lane: RoadNet.Lane = net.lanes[rng.randi_range(0, net.lanes.size() - 1)]
		var s: float = rng.randf_range(0.0, lane.length)
		if not session.map.inside(lane.point(s), 40.0):
			continue
		session._place(session.ground_pose(lane.point(s), lane.heading(s)))
		await physics_steps(12)
		session.car.linear_velocity = Vector3.ZERO
		var began: int = Time.get_ticks_usec()
		var out: bool = session.get_out()
		worst = maxi(worst, Time.get_ticks_usec() - began)
		if not out:
			refused += 1
			continue
		session.foot.input.move = Vector2.from_angle(rng.randf_range(0.0, TAU))
		await physics_steps(10)
		var at: Vector3 = session.foot.walker.global_position
		if absf(at.y - session.map.height_at(at)) > 0.4:
			lost += 1
		session.foot.input.move = Vector2.ZERO
		began = Time.get_ticks_usec()
		session.get_in()
		worst = maxi(worst, Time.get_ticks_usec() - began)
		if turn == 20:
			nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print("     %d refused, %d off the ground, longest change %.1f ms" % [refused, lost, worst / 1000.0])
	check(refused <= 4, "%d times no room to get out" % refused)
	check(lost == 0, "%d times off the ground" % lost)
	check(worst < 50000, "a change took %.1f ms" % (worst / 1000.0))
	check(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) <= nodes, "nothing is left behind")
	await _close(session)


func test_vehicles_stop_for_somebody_in_the_road() -> void:
	var net_roads: Array = [{"kind": "tertiary", "points": [[-300, 0], [300, 0]]}]
	var traffic := Traffic.new()
	traffic.drawing = false
	traffic.spawning = false
	tree.root.add_child(traffic)
	traffic.setup(net_roads, TrafficRig.flat)
	var lane: RoadNet.Lane = traffic.net.lanes.filter(func(each: RoadNet.Lane) -> bool: return each.node < 0)[0]
	var struck: Array[float] = []
	traffic.struck_walker.connect(func(_who: CharacterBody3D, speed: float, _way: Vector3) -> void: struck.append(speed))
	var walker := Walker.new()
	tree.root.add_child(walker)
	walker.process_mode = Node.PROCESS_MODE_DISABLED
	traffic.track(walker)
	for kind: StringName in [&"saloon_new", &"boda", &"matatu", &"lorry"]:
		struck.clear()
		walker.global_position = lane.point(260.0)
		var v: TrafficVehicle = traffic.spawn(kind, lane.id, 120.0)
		check(v != null, "%s is on the road" % kind)
		for i: int in 120 * 14:
			traffic.step(1.0 / 120.0)
			if i % 240 == 0:
				await tree.process_frame
		var gap: float = v.position.distance_to(walker.global_position) - v.size.z * 0.5
		print("     %s: %.1f m from the walker, %.1f m/s" % [kind, gap, v.speed])
		# A boda may ride round; whoever stays behind stands.
		check(struck.is_empty(), "%s ran into somebody standing in the road" % kind)
		traffic.clear()
	# Out from behind a bush, 4 m in front of a car at 50 km/h: nobody could stop.
	walker.global_position = Vector3(0.0, 0.0, 60.0)
	var late: TrafficVehicle = traffic.spawn(&"saloon_new", lane.id, 200.0, 14.0)
	walker.global_position = late.position + late.forward() * (late.size.z * 0.5 + 4.0)
	for i: int in 240:
		traffic.step(1.0 / 120.0)
	check(struck.size() == 1 and struck[0] > 5.0, "hit once: %s" % [struck])
	check(late.speed < 0.5, "and the driver has stopped")
	walker.free()
	traffic.free()


## A ray from the shoulder misses a lorry that is just about to pass; its front would sweep over the
## camera. The way back to the camera ends before the lorry's side instead.
func test_the_camera_keeps_out_of_a_lorrys_way() -> void:
	var size := Vector3(2.5, 3.8, 6.0)
	var lorry := Transform3D(Basis.IDENTITY, Vector3(4.0, 0.0, 12.0)) # drives along -z, past x = 4
	var from := Vector3(0.0, 1.5, 0.0)
	var to := Vector3(3.0, 1.7, 0.0)
	check_near(FootMode.free_share(from, to, lorry, size, -3.0, 3.0), 1.0, 0.001, "far off it leaves the camera alone")
	var share: float = FootMode.free_share(from, to, lorry, size, -3.0 - 20.0 * FootMode.FORESEES, 3.0)
	check_near(share * 3.0, 4.0 - 1.25 - FootMode.MIRRORS, 0.02, "at 72 km/h it makes room beforehand")
	check_near(FootMode.free_share(from, Vector3(-3.0, 1.7, 0.0), lorry, size, -20.0, 3.0), 1.0, 0.001, "not on the far side")
	check_near(FootMode.free_share(Vector3(4.0, 1.5, 0.0), to, lorry, size, -20.0, 3.0), 1.0, 0.001,
			"nor for somebody standing in its lane")
