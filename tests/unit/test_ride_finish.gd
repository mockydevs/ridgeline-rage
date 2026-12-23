extends TestCase
## The end of a race on Mai Mahiu: the line, the result and its buttons.
## The player is ridden by a RivalDriver of the test's own.


## Holds what the test sets, or lets a computer rider work the player's bike.
class Stand extends PlayerInput:
	var command: RiderInput = RiderInput.new()
	var session: RideSession
	var driver: RivalDriver

	func sample(dt: float) -> RiderInput:
		if driver == null or session.race.holding():
			return command
		return driver.sample(session.bike, session.race.line, dt)


static var session: RideSession


func _ride() -> RideSession:
	if not is_instance_valid(session):
		session = RideSession.new()
		session.start_map = MapCatalog.MAI_MAHIU
		session.start_mode = &"race"
		tree.root.add_child(session)
		var stand := Stand.new()
		stand.session = session
		session.add_child(stand)
		session.player_input.queue_free()
		session.player_input = stand
	return session


func _hud() -> RaceHud:
	return session.get_node("RaceHud")


func _restart() -> Stand:
	var stand: Stand = session.player_input
	stand.driver = null
	stand.command = RiderInput.new()
	session.restart_race()
	return stand


func _go() -> Stand:
	var stand: Stand = _restart()
	await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 4)
	return stand


func _drive(stand: Stand) -> void:
	var race: RivalRace = session.race
	var normal: Dictionary = RivalRace.SKILLS[&"normal"]
	stand.driver = RivalDriver.new(normal["skill"], 11)
	stand.driver.tune = func(limits: RacingLine.Limits) -> void:
		limits.lateral_use = normal["lateral"]
		limits.brake_use = normal["brake"]
		limits.top_speed = minf(limits.top_speed, normal["top"])
		limits.landing_speed = normal["landing"]
	stand.driver.prepare(session.bike, race.line)
	stand.driver.reset(race.tracker.progress)


## Stands both riders on the trail that far before the finish, as if they had raced there.
func _near_finish(player_back: float, rival_back: float) -> void:
	var race: RivalRace = session.race
	var mine: float = race.finish_at - player_back
	var line: RacingLine = race.line
	session.call(&"_place", session.call(&"_ground_pose", line.point_at(mine), line.direction_at(mine)))
	race.tracker.reset(mine)
	race.rival.place(race.finish_at - rival_back)


func test_winning_shows_the_result_and_again_starts_over() -> void:
	await _ride()
	var stand: Stand = await _go()
	var race: RivalRace = session.race
	_near_finish(120.0, 200.0)
	_drive(stand)
	var steps: int = 0
	while race.player_time < 0.0 and steps < 120 * 30:
		await tree.physics_frame
		steps += 1
	check(race.player_time > 0.0 and race.state == RivalRace.State.DONE, "over the line")
	check(race.position_now() == 1 and race.rival_time < 0.0, "first")
	var held: float = race.player_time
	await tree.process_frame
	await tree.process_frame
	var hud: RaceHud = _hud()
	check(hud.result.visible and hud.result_title.text == "You won!" and hud.again_button.disabled, "result")
	check(hud.result_detail.text.contains("still riding"), hud.result_detail.text)
	stand.driver = null
	stand.command.throttle = 1.0
	await physics_steps(120 * 12)
	await tree.process_frame
	check(race.rival_time > held and race.player_time == held, "the rival comes in after: %.1f %.1f" % [held, race.rival_time])
	check_near(race.gap(), held - race.rival_time, 0.01, "final gap")
	check(session.bike.linear_velocity.length() < 1.0 and not session.bike.is_crashed, "the player's bike is stopped")
	check(not hud.again_button.disabled and hud.again_button.has_focus(), "Again is ready and focused")
	check(not race.rival.bike.is_crashed, "the rival stopped on its wheels")

	for pressed: bool in [true, false]:
		var accept := InputEventKey.new()
		accept.keycode = KEY_ENTER
		accept.pressed = pressed
		session.get_viewport().push_input(accept)
	await tree.process_frame
	await tree.process_frame
	check(race.state == RivalRace.State.COUNTDOWN and race.player_time < 0.0 and race.rival_time < 0.0, "again")
	check(not hud.result.visible and session.bike.global_position.distance_to(session.map.spawn_transform().origin) < 3.0,
			"back at the top")
	await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 240)
	check(race.rival_progress() > 12.0 and not race.rival.driver.finished, "the rival rides the second race too")


func test_losing_says_second_place() -> void:
	await _ride()
	var stand: Stand = await _go()
	var race: RivalRace = session.race
	_near_finish(100.0, 40.0)
	stand.command.rear_brake = 1.0
	await physics_steps(120 * 8)
	check(race.rival_time > 0.0 and race.player_time < 0.0 and race.position_now() == 2, "the rival is in first")
	stand.command.rear_brake = 0.0
	_drive(stand)
	var steps: int = 0
	while race.player_time < 0.0 and steps < 120 * 30:
		await tree.physics_frame
		steps += 1
	await tree.process_frame
	await tree.process_frame
	var hud: RaceHud = _hud()
	check(hud.result.visible and hud.result_title.text == "Second place", "second: %s" % hud.result_title.text)
	check(race.gap() > 5.0, "behind by %.1f s" % race.gap())
	var asked: Array[int] = []
	session.menu_requested.connect(func() -> void: asked.append(1))
	hud.menu_button.pressed.emit()
	check(asked.size() == 1, "Menu asks for the menu")
	session.free()
	await physics_steps(2)
