extends TestCase
## Ziwa Moto, the open-air club on Kisumu's shore: one drives there, walks in and out, and the evening comes.


func after_each() -> void:
	TimeOfDay.current = TimeOfDay.DAY


func _lake() -> LakeSession:
	var lake := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	lake.sampling = false
	lake.place = &"kisumu"
	tree.root.add_child(lake)
	await tree.physics_frame
	return lake


func _frames(count: int) -> void:
	for n: int in count:
		await tree.physics_frame


func _until(lake: LakeSession, done: Callable) -> bool:
	for n: int in 1500:
		if done.call():
			return true
		await tree.physics_frame
		await tree.process_frame
	return false


func _press(lake: LakeSession) -> void:
	lake.wish.act = true
	await _frames(2)


func _walk(lake: LakeSession, to: Vector3) -> void:
	for n: int in 120 * 12:
		var way: Vector3 = (to - lake.walker.global_position) * Vector3(1.0, 0.0, 1.0)
		if way.length() < 0.5:
			break
		lake._yaw = atan2(-way.x, -way.z)
		lake.wish.move = Vector2(0.0, 1.0)
		await tree.physics_frame
	lake.wish.move = Vector2.ZERO


func test_down_the_steps_and_up_again() -> void:
	var lake: LakeSession = await _lake()
	var at: Transform3D = BeachClub.at()
	var pier: Townsfolk = lake.folk
	# Between the posts of the gate.
	lake.walker.place(at * Vector3(0.65, BeachClub.RISE + 0.1, 13.0), at.basis * Vector3.FORWARD)
	await _frames(10)
	check(lake.club == null, "not in it yet")
	await _walk(lake, at * Vector3(0.65, 0.0, 9.0))
	await _walk(lake, at * Vector3(0.0, 0.0, -2.0))
	check(lake.club is BeachClub and lake.folk == lake.club.folk, "a guest, at %s" % [at.affine_inverse() * lake.walker.global_position])
	check(absf(lake.walker.global_position.y - at.origin.y) < 0.15, "stands on the terrace")
	check(not lake.walker.swimming and lake.map.visible, "with the town still there")
	await _walk(lake, at * Vector3(0.0, 0.0, 6.5))
	check(lake.club == null and lake.folk == pier, "has left, at %s" % [at.affine_inverse() * lake.walker.global_position])
	lake.free()


func test_soda_dance_and_evening() -> void:
	var lake: LakeSession = await _lake()
	var at: Transform3D = BeachClub.at()
	lake.walker.place(at * (BeachClub.ROUND_BAR + Vector3(0.4, 0.1, -3.5)), Vector3.RIGHT)
	await _frames(5)
	check(not lake.offer().is_empty() and lake.offer()[0] == &"soda", "at the bar: %s" % [lake.offer()])
	var had: int = lake.money
	var guest: Vector3 = lake.folk.people[BeachClub.PLACES.size() - 1].global_position
	await _press(lake)
	check(lake.money == had - LakeSession.SODA, "a soda")
	# Whoever sits there can still be talked to, from close by.
	lake.walker.place(guest + (guest - at * BeachClub.ROUND_BAR).normalized() * 0.8 + Vector3.UP * 0.1, Vector3.RIGHT)
	await _frames(2)
	check(not lake.offer().is_empty() and lake.offer()[0] == &"talk", "beside a guest at the bar: %s" % [lake.offer()])
	# A dance.
	var who: Acquaintance = lake.known[lake.folk.number(0)]
	who.liking = 60.0
	lake._spoken_to = 0
	lake._start_dancing(0)
	await _frames(20)
	check(lake.mode == LakeSession.Mode.DANCE and lake.club.global_position.distance_to(lake.walker.global_position) < 20.0, "dancing on the shore")
	lake.wish.skip = true
	check(await _until(lake, func() -> bool: return lake.mode == LakeSession.Mode.WALK), "and stops")
	# Dusk, night, and the next morning.
	var sofa: Vector3 = at * Vector3(-13.8, 0.1, -3.7)
	for hour: StringName in [TimeOfDay.DUSK, TimeOfDay.NIGHT, TimeOfDay.DAY]:
		lake.walker.place(sofa, Vector3.RIGHT)
		await _frames(5)
		check(not lake.offer().is_empty() and lake.offer()[0] == &"later", "%s can be waited for: %s" % [hour, lake.offer()])
		await _press(lake)
		check(await _until(lake, func() -> bool: return lake.mode == LakeSession.Mode.WALK), "%s has come" % hour)
		check(TimeOfDay.current == hour, "it is %s" % hour)
		check((lake._beach._lamps[0] as Light3D).visible == (hour != TimeOfDay.DAY), "lamps at %s" % hour)
	await _frames(5)
	check(lake.club == lake._beach, "still a guest in the morning")
	lake.free()


func test_guests_stand_free() -> void:
	var lake: LakeSession = await _lake()
	var space: PhysicsDirectSpaceState3D = lake.get_world_3d().direct_space_state
	await _frames(2)
	var folk: Townsfolk = lake._beach.folk
	for n: int in BeachClub.PLACES.size() - BeachClub.SITS:
		var query := PhysicsShapeQueryParameters3D.new()
		var body := CapsuleShape3D.new()
		body.radius = 0.2
		body.height = 1.5
		query.shape = body
		query.transform = Transform3D(Basis.IDENTITY, folk.people[n].global_position + Vector3.UP * 0.95)
		check(space.intersect_shape(query, 1).is_empty(), "guest %d stands in something" % n)
	# Only who stands about has something to do with the hands.
	for n: int in BeachClub.PLACES.size():
		var stands: bool = n >= BeachClub.DANCERS and n < BeachClub.PLACES.size() - BeachClub.SITS
		check(folk.people[n].motion.pastime.allowed == stands, "gestures of guest %d" % n)
	var asked: int = BeachClub.DANCERS
	var dancer: Dancer = Dancer.of(folk.people[asked], lake._beach.beat, asked)
	check(not folk.people[asked].motion.pastime.allowed, "no gestures while dancing")
	dancer.free()
	check(folk.people[asked].motion.pastime.allowed, "and again after the dance")
	for tree_: Vector2 in [Vector2(BeachClub.STANDS.x, BeachClub.STANDS.z)]:
		check(lake.map.is_levelled(tree_), "no tree grows through the terrace")
	lake.free()


func test_by_car_from_the_pier_to_the_gate() -> void:
	var lake: LakeSession = await _lake()
	var profile := PlayerProfile.new()
	profile.vehicle = &"saloon"
	lake.park(ParkedRide.of(profile))
	await _frames(3)
	var body: RigidBody3D = lake.parked.body()
	lake.ride_in(body.global_position, -body.global_basis.z)
	var goals: Array[Vector3] = [Vector3(-786.2, 0.0, 477.6), Vector3(-773.6, 0.0, 487.1), Vector3(-759.7, 0.0, 495.9), Vector3(-742.9, 0.0, 502.5), Vector3(-742.6, 0.0, 514.2), Vector3(-748.6, 0.0, 535.4), Vector3(-749.5, 0.0, 554.1), Vector3(-754.6, 0.0, 569.3)]
	var reached: int = 0
	for n: int in 120 * 60:
		var to: Vector3 = (goals[reached] - body.global_position) * Vector3(1.0, 0.0, 1.0)
		if to.length() < 4.5:
			reached += 1
			if reached == goals.size():
				break
		var turn: float = clampf((-body.global_basis.z * Vector3(1.0, 0.0, 1.0)).signed_angle_to(to, Vector3.UP) * 1.4, -1.0, 1.0)
		Input.action_release("drive_left")
		Input.action_release("drive_right")
		Input.action_press("drive_left" if turn > 0.0 else "drive_right", absf(turn))
		if body.linear_velocity.length() < 4.0:
			Input.action_press("drive_throttle")
		else:
			Input.action_release("drive_throttle")
		await tree.physics_frame
	for key: String in ["left", "right", "throttle"]:
		Input.action_release("drive_" + key)
	check(reached == goals.size(), "drives to the club, stopped at %s before goal %d" % [body.global_position, reached])
	lake.free()


func test_windows_and_unseen_guests() -> void:
	var lake: LakeSession = await _lake()
	TimeOfDay.apply(lake.map, TimeOfDay.NIGHT)
	check(float(lake.map._walls.get_shader_parameter("evening")) > 0.3, "rooms are lit at night")
	# Guests behind the camera rest, and move again once they are looked at.
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.make_current()
	var at: Transform3D = BeachClub.at()
	camera.global_position = at * Vector3(0.0, 1.7, -4.0)
	for look: float in [1.0, -1.0]:
		camera.look_at(at * Vector3(0.0, 1.7, -4.0 + look * 5.0))
		for n: int in 4:
			await tree.process_frame
		check(lake._beach.folk.people[1].can_process() == (look < 0.0), "a dancer %s" % ("seen moves" if look < 0.0 else "behind the camera rests"))
	camera.free()
	lake.free()
