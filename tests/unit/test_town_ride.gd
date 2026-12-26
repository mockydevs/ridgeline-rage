extends "res://tests/test_case.gd"
## Riding and driving inside Kisumu, from the pier into the streets and back on foot.


func _lake(vehicle: StringName) -> LakeSession:
	var profile := PlayerProfile.new()
	profile.vehicle = vehicle
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	lake.park(ParkedRide.of(profile))
	for n: int in 20:
		await tree.physics_frame
	return lake


func _until(done: Callable, seconds: float, what: String) -> bool:
	for n: int in int(seconds * 120.0):
		if done.call():
			return true
		await tree.physics_frame
	check(false, "waited too long: " + what)
	return false


## Walks up and gets on by F.
func _get_on(lake: LakeSession, what: String) -> bool:
	var parked: ParkedRide = lake.parked
	var side: Vector3 = parked.body().global_basis.x * (1.2 if parked.called() == "motorbike" else 1.9)
	lake.walker.place(parked.body().global_position + side + Vector3.UP * 0.3, -parked.body().global_basis.z)
	for n: int in 30:
		await tree.physics_frame
	var offered: Array = lake.offer()
	check(not offered.is_empty() and offered[0] == &"ride_on", "%s: F gets on, offered %s" % [what, offered])
	if offered.is_empty() or offered[0] != &"ride_on":
		return false
	lake.act()
	check(lake.mode == LakeSession.Mode.ROAD and not lake.walker.visible, what + ": the ride has taken over")
	return await _until(func() -> bool: return parked.riding and not (_off(parked)), 14.0, what + ": sits")


func _off(parked: ParkedRide) -> bool:
	return (parked.session as RideSession).off.active if parked.session is RideSession else (parked.session as DriveSession).foot.active


func _asleep(lake: LakeSession, what: String) -> void:
	var parked: ParkedRide = lake.parked
	check(not parked.riding and not parked.session.can_process(), what + ": the ride sleeps")
	check(parked.body().freeze, what + ": the vehicle stands still")
	for layer: Node in parked.session.get_children():
		if layer is CanvasLayer:
			check(not (layer as CanvasLayer).visible, "%s: %s is not shown" % [what, layer.name])
	check(not parked._foot().walker.visible, what + ": one player, not two")
	check(parked.traffic() != null and parked.traffic().can_process(), what + ": the streets live on")
	check(tree.root.get_camera_3d() == lake._camera, what + ": seen from the walker again")


func _there_and_back(vehicle: StringName) -> void:
	var lake: LakeSession = await _lake(vehicle)
	var parked: ParkedRide = lake.parked
	var what: String = String(vehicle)
	check(parked.session != null and parked.body().global_position.y > 0.2, what + " stands on dry land")
	_asleep(lake, what + " at first")
	for turn: int in 2:
		if not await _get_on(lake, "%s %d" % [what, turn]):
			break
		check(tree.root.get_camera_3d() == parked._camera(), what + ": seen as on any ride")
		var from: Vector3 = parked.body().global_position
		var gas: StringName = &"ride_throttle" if parked.called() == "motorbike" else &"drive_throttle"
		var brake: StringName = &"ride_brake" if parked.called() == "motorbike" else &"drive_brake"
		Input.action_press(gas, 0.5)
		for n: int in 200:
			await tree.physics_frame
		Input.action_release(gas)
		check(parked.body().global_position.distance_to(from) > 1.5, "%s %d: it moves, %.1f m" % [what, turn, parked.body().global_position.distance_to(from)])
		Input.action_press(brake, 0.5)
		await _until(func() -> bool: return parked.body().linear_velocity.length() < 0.3, 8.0, what + ": stops")
		Input.action_release(brake)
		for n: int in 60:
			await tree.physics_frame
		# Somewhere with room round it.
		var leave: StringName = &"ride_block" if parked.called() == "motorbike" else &"drive_leave"
		Input.action_press(leave)
		for n: int in 4:
			await tree.physics_frame
		Input.action_release(leave)
		await _until(func() -> bool: return lake.mode == LakeSession.Mode.WALK, 12.0, what + ": off again")
		check(lake.walker.visible and lake.walker.global_position.distance_to(parked.body().global_position) < 4.0, what + ": beside it")
		_asleep(lake, "%s after %d" % [what, turn])
		var stood: Vector3 = parked.body().global_position
		for n: int in 60:
			await tree.physics_frame
		check(parked.body().global_position.distance_to(stood) < 0.02, what + ": stays where it was left")
	lake.free()


func test_motorbike_there_and_back() -> void:
	await _there_and_back(PlayerProfile.MOTORBIKE)


func test_car_there_and_back() -> void:
	await _there_and_back(&"saloon")


func test_out_of_the_lake() -> void:
	var lake: LakeSession = await _lake(&"saloon")
	var road: Array[Vector3] = Journeys.arrival(lake.parked.map, &"kisumu_road")
	lake.ride_in(road[0], road[1])
	check(lake.map.surface_at(road[0]).id == &"tarmac", "comes in on the road")
	for n: int in 240:
		await tree.physics_frame
	var car: Car = lake.parked.body() as Car
	check(LakeSession._flat(car.global_position, road[0]) < 3.0 and lake.parked.riding, "and stands there: %.1f m off, riding %s, mode %d" % [LakeSession._flat(car.global_position, road[0]), lake.parked.riding, lake.mode])
	check(not lake._dry.is_empty(), "a dry place is known")
	var dry: Vector3 = lake._dry[0]
	car.global_position = Vector3(-900.0, -1.0, 440.0)
	for n: int in 5:
		await tree.physics_frame
	check(car.global_position.distance_to(dry) < 3.0, "out of the lake: %s" % car.global_position)
	lake.free()


func test_away_over_the_lake() -> void:
	var lake: LakeSession = await _lake(PlayerProfile.MOTORBIKE)
	lake._load_place(&"homa_bay")
	check(lake.parked.session == null and lake.parked.body() == null, "no bike in Homa Bay")
	await tree.physics_frame
	lake._load_place(&"kisumu")
	check(lake.parked.session != null, "it waited in Kisumu")
	await tree.physics_frame
	_asleep(lake, "back")
	lake.free()


## By itself, at walking pace: over the pier and the causeway up to the first street of the town.
func _drives_into_town(vehicle: StringName) -> void:
	var lake: LakeSession = await _lake(vehicle)
	var parked: ParkedRide = lake.parked
	var body: RigidBody3D = parked.body()
	var at: Vector3 = body.global_position
	var heading: Vector3 = -body.global_basis.z
	lake.ride_in(at, heading)
	var keys: String = "ride_" if parked.called() == "motorbike" else "drive_"
	var goals: Array[Vector3] = [Vector3(-786.2, 0.0, 477.6), Vector3(-773.6, 0.0, 487.1), Vector3(-759.7, 0.0, 495.9), Vector3(-721.7, 0.0, 508.5), Vector3(-709.7, 0.0, 510.4)]
	var reached: int = 0
	for n: int in 120 * 40:
		var to: Vector3 = (goals[reached] - body.global_position) * Vector3(1.0, 0.0, 1.0)
		if to.length() < 5.0:
			reached += 1
			if reached == goals.size():
				break
		var ahead: Vector3 = -body.global_basis.z * Vector3(1.0, 0.0, 1.0)
		var turn: float = clampf(ahead.signed_angle_to(to, Vector3.UP) * 1.4, -1.0, 1.0)
		Input.action_release(keys + "left")
		Input.action_release(keys + "right")
		Input.action_press(keys + ("left" if turn > 0.0 else "right"), absf(turn))
		# A key is all or nothing: short pushes keep it slow.
		if body.linear_velocity.length() < 5.0:
			Input.action_press(keys + "throttle")
		else:
			Input.action_release(keys + "throttle")
		await tree.physics_frame
	for key: String in ["left", "right", "throttle"]:
		Input.action_release(keys + key)
	check(reached == goals.size(), "%s: from the pier to the town, stopped at %s before goal %d" % [vehicle, body.global_position, reached])
	lake.free()


func test_motorbike_from_the_pier_to_the_town() -> void:
	await _drives_into_town(PlayerProfile.MOTORBIKE)


func test_car_from_the_pier_to_the_town() -> void:
	await _drives_into_town(&"saloon")


func test_on_foot_from_the_pier_to_the_town() -> void:
	var lake: LakeSession = await _lake(PlayerProfile.MOTORBIKE)
	lake.walker.place(Vector3(-786.0, 1.2, 474.6), Vector3.RIGHT)
	for goal: Vector3 in [Vector3(-773.6, 0.0, 487.1), Vector3(-759.7, 0.0, 495.9), Vector3(-721.7, 0.0, 508.5)]:
		for n: int in 120 * 12:
			var to: Vector3 = (goal - lake.walker.global_position) * Vector3(1.0, 0.0, 1.0)
			if to.length() < 1.0:
				break
			lake._yaw = atan2(-to.x, -to.z)
			lake.wish.move = Vector2(0.0, 1.0)
			lake.wish.run = true
			check(not lake.walker.swimming, "dry feet")
			await tree.physics_frame
		check(LakeSession._flat(lake.walker.global_position, goal) < 1.5, "walks up to %s, is at %s" % [goal, lake.walker.global_position])
	var offered: Array = []
	lake.walker.place(LakeSession.club_door() * Vector3(0.0, 0.1, -1.6), LakeSession.CLUB_FACES)
	await tree.physics_frame
	offered = lake.offer()
	check(not offered.is_empty() and offered[0] == &"enter", "and into the club: %s" % [offered])
	lake.free()


func test_messages_do_not_cover_each_other() -> void:
	for vehicle: StringName in [PlayerProfile.MOTORBIKE, &"saloon"]:
		var lake: LakeSession = await _lake(vehicle)
		var body: RigidBody3D = lake.parked.body()
		check(lake.map.surface_at(body.global_position).id == &"tarmac", "no dust from the concrete of the pier")
		lake.ride_in(body.global_position, -body.global_basis.z)
		lake.say("Somebody is calling the police.")
		lake.parked.session.call(&"_flash", "Assist: full")
		for n: int in 3:
			await tree.process_frame
		var above: Rect2 = lake._message.get_global_rect()
		var below: Rect2 = (lake.parked.session.get(&"_title") as Label).get_global_rect()
		check(above.size.y > 10.0 and below.size.y > 10.0 and not above.intersects(below), "%s: %s and %s" % [vehicle, above, below])
		lake.free()
