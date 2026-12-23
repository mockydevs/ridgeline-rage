class_name RaceFixture
extends TestCase
## A race on Mai Mahiu for the tests of it, with the player held, or ridden by a computer rider of
## the test's own that keeps out of the way like the others.


class Stand extends PlayerInput:
	var command: RiderInput = RiderInput.new()
	var session: RideSession
	var driver: RivalDriver

	func sample(dt: float) -> RiderInput:
		var race: RivalRace = session.race
		if driver == null or race.holding():
			return command
		var others: Array[RaceTraffic.Thing] = []
		for one: Rival in race.rivals:
			others.append(RaceTraffic.Thing.of_bike(one.bike))
		var at: float = maxf(driver.progress, 0.0)
		var chosen: Vector2 = RaceTraffic.choose(race.line, at, session.bike.global_position,
				session.bike.linear_velocity.length(), driver.lane, session.map.half_width(at) - 0.35, 0.6, 0.0, others, dt)
		driver.lane = chosen.x
		driver.speed_limit = chosen.y
		return driver.sample(session.bike, race.line, dt)


static var session: RideSession


func _ride() -> RideSession:
	if not is_instance_valid(session):
		session = RideSession.new()
		session.start_map = MapCatalog.MAI_MAHIU
		session.start_mode = &"race"
		tree.root.add_child(session)
		share(session)
		var stand := Stand.new()
		stand.session = session
		session.add_child(stand)
		session.player_input.queue_free()
		session.player_input = stand
	return session


func _race() -> RivalRace:
	return session.race


## A fresh grid `start_at` metres down the trail, counted down.
func _go(start_at: float = RivalRace.START_AT) -> Stand:
	await _ride()
	var stand: Stand = session.player_input
	stand.driver = null
	stand.command = RiderInput.new()
	session.set_physics_process(true)
	_race().start_at = start_at
	session.restart_race()
	await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 2)
	return stand


func _drive(stand: Stand, seed_: int = 11) -> void:
	var normal: Dictionary = RivalRace.SKILLS[&"normal"]
	stand.driver = RivalDriver.new(normal["skill"], seed_)
	stand.driver.tune = RivalRace.tune_for(normal, 0.45)
	stand.driver.prepare(session.bike, _race().line)
	stand.driver.reset(_race().tracker.progress)


## Stands the player still on the trail, right of its middle by `side`.
func _put_player(at: float, side: float = 0.0) -> void:
	var line: RacingLine = _race().line
	var way: Vector3 = line.direction_at(at)
	var point: Vector3 = line.point_at(at) + Vector3(-way.z, 0.0, way.x) * side
	session.call(&"_place", session.call(&"_ground_pose", point, way))
	_race().tracker.reset(at)


## Takes every rival off the controls, to be stood where a test wants them.
func _hold_all() -> void:
	for one: Rival in _race().rivals:
		one.held = true
		one.bike.freeze = true
	session.bike.freeze = true


func _stand_rival(i: int, at: float, side: float = 0.0) -> void:
	var one: Rival = _race().rivals[i]
	var line: RacingLine = one.line
	var progress: float = one.route.route_at(at)
	var way: Vector3 = line.direction_at(progress)
	var point: Vector3 = line.point_at(progress) + Vector3(-way.z, 0.0, way.x) * side
	one.bike.reset_to(session.call(&"_ground_pose", point, way))
	one.bike.freeze = true
	one.driver.reset(progress)


func _leave() -> void:
	session.free()
	await physics_steps(2)
