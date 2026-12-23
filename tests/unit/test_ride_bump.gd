extends TestCase
## Player and rival touching must not throw either of them into the air or off at a great speed.


class Stand extends PlayerInput:
	var command: RiderInput = RiderInput.new()

	func sample(_dt: float) -> RiderInput:
		return command


static var session: RideSession


func _ride() -> RideSession:
	if not is_instance_valid(session):
		session = RideSession.new()
		session.start_map = MapCatalog.MAI_MAHIU
		session.start_mode = &"race"
		tree.root.add_child(session)
		var stand := Stand.new()
		session.add_child(stand)
		session.player_input.queue_free()
		session.player_input = stand
		await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 4)
	return session


## Puts both on the trail with a speed, then lets them meet.
func _meet(player_at: float, player_side: float, player_velocity: Vector2, rival_at: float, rival_speed: float,
		what: String) -> void:
	await _ride()
	var race: RivalRace = session.race
	var line: RacingLine = race.line
	race.restart()
	await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 4)
	var bikes: Array[Bike] = [session.bike, race.rival.bike]
	var ahead: Vector3 = line.direction_at(player_at)
	var right := Vector3(-ahead.z, 0.0, ahead.x)
	var at: Vector3 = line.point_at(player_at) + right * player_side
	session.call(&"_place", session.call(&"_ground_pose", at, ahead))
	race.tracker.reset(player_at)
	race.rival.place(rival_at)
	var velocities: Array[Vector3] = [ahead * player_velocity.x + right * player_velocity.y,
			line.direction_at(rival_at) * rival_speed]
	for i: int in 2:
		var state: BikeState = bikes[i].get_state()
		state.linear_velocity = velocities[i]
		bikes[i].apply_state(state)
	var fastest: float = maxf(player_velocity.length(), rival_speed)
	var high: float = 0.0
	var up: float = 0.0
	var quick: float = 0.0
	var spin: float = 0.0
	var closest: float = INF
	for step: int in 240:
		await tree.physics_frame
		closest = minf(closest, bikes[0].global_position.distance_to(bikes[1].global_position))
		for bike: Bike in bikes:
			# The centre of mass: a bike's origin is under its wheels and swings up when it rolls over.
			var centre: Vector3 = bike.global_position + bike.global_basis.y * bike.spec.com_height
			high = maxf(high, centre.y - session.map.height_at(centre))
			up = maxf(up, bike.linear_velocity.y)
			quick = maxf(quick, bike.linear_velocity.length())
			spin = maxf(spin, bike.angular_velocity.length())
	print("  %-28s closest %.2f m, centre %.2f m up, rising %.1f m/s, top %.1f m/s, spin %.1f rad/s, fell: player %s rival %s" % [what,
			closest, high, up, quick, spin, session.bike.is_crashed, race.rival.crashes > 0])
	check(closest < 1.9, what + ": they never touched")
	check(high < 1.4, "%s: a bike rose to %.2f m" % [what, high])
	check(up < 2.5, "%s: thrown up at %.1f m/s" % [what, up])
	check(quick < fastest + 4.0, "%s: thrown off at %.1f m/s" % [what, quick])
	check(spin < 15.0, "%s: span at %.1f rad/s" % [what, spin])


func test_shoulder_to_shoulder() -> void:
	await _meet(60.0, -1.0, Vector2(9.0, 2.5), 60.0, 9.0, "leaning on the rival")


func test_from_behind() -> void:
	await _meet(55.0, 0.0, Vector2(14.0, 0.0), 59.0, 6.0, "into the back of the rival")


func test_rival_into_a_standing_player() -> void:
	await _meet(66.0, 0.6, Vector2.ZERO, 60.0, 12.0, "rival into a parked bike")


func test_a_rider_stood_up_on_top_of_another() -> void:
	await _ride()
	var race: RivalRace = session.race
	race.restart()
	await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 4)
	var line: RacingLine = race.line
	race.rival.place(80.0)
	# A respawn lands the player exactly where the rival is.
	session.call(&"_place", session.call(&"_ground_pose", line.point_at(80.0), line.direction_at(80.0)))
	var fastest: float = 0.0
	var high: float = 0.0
	for step: int in 60:
		await tree.physics_frame
		for bike: Bike in [session.bike, race.rival.bike]:
			fastest = maxf(fastest, bike.linear_velocity.length())
			high = maxf(high, bike.global_position.y - session.map.height_at(bike.global_position))
	check(fastest < 3.0 and high < 0.5, "nothing flies: %.1f m/s, %.2f m" % [fastest, high])
	session.free()
	await physics_steps(2)
