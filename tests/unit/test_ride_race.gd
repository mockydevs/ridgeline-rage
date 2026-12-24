extends TestCase
## The race against the rival on Mai Mahiu: the start, who is ahead, passing and respawns.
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


func test_both_start_side_by_side_and_wait_for_go() -> void:
	await _ride()
	var race: RivalRace = session.race
	check(race != null and race.state == RivalRace.State.COUNTDOWN, "counting down")
	var stand: Stand = session.player_input
	var mine: Vector3 = session.bike.global_position
	var theirs: Vector3 = race.rival.bike.global_position
	var nose: Vector3 = -session.bike.global_basis.z
	check_between(mine.distance_to(theirs), 1.3, 2.0, "side by side")
	check(absf(nose.dot(theirs - mine)) < 0.4, "level with each other")
	for bike: Bike in [session.bike, race.rival.bike]:
		var s: float = race.line.nearest(bike.global_position)
		check(absf(race.line.offset_at(bike.global_position, s)) < session.map.half_width(s) - 0.3, "on the trail")
		check(s < 20.0, "at the top: %.0f m" % s)
	check(race.rivals.size() == 3 and race.get_child_count() == 3, "three rivals")
	for one: Rival in race.rivals:
		check(one.find_children("*", "BikeAudio", true, false).size() == 1
				and one.find_children("*", "BikeEffects", true, false).size() == 1, "%s: one sound, one dust" % one.name)
	var colour: Color = race.rival.bike.get_child(race.rival.bike.get_child_count() - 1).get("_look").primary
	check(not colour.is_equal_approx(session.build.effective_look().primary), "the rival is a different colour")

	stand.command.throttle = 1.0
	await physics_steps(130)
	await tree.process_frame
	check(not _hud().course.visible, "hide progress until the start")
	check(_hud().count.visible and _hud().count.text == "2", "2 after a second: %s" % _hud().count.text)
	await physics_steps(170)
	check(session.bike.global_position.distance_to(mine) < 0.05, "player held")
	check(race.rival.bike.global_position.distance_to(theirs) < 0.05, "rival held")
	await physics_steps(240)
	await tree.process_frame
	check(race.state == RivalRace.State.RACING, "go")
	check(_hud().course.visible and _hud().course.rivals.size() == 3, "show all riders during the race")
	check(session.bike.global_position.distance_to(mine) > 1.0, "player off")
	check(race.rival.bike.global_position.distance_to(theirs) > 1.0, "rival off")


func test_the_rivals_of_a_real_race_fight() -> void:
	await _ride()
	await _go()
	await physics_steps(120)
	for one: Rival in session.race.rivals:
		check(one.temper != null, "%s rides without a mind to fight" % one.name)
		check(Fighter.of(one.bike) != null, "%s cannot be fought" % one.name)
		if one.temper == null:
			continue
		one.temper.reset()
		Fighter.of(one.bike).was_hit.emit(Fighter.of(session.bike), RiderInput.Attack.PUNCH, Vector3.RIGHT, false)
		check(one.temper.grudge_against(Fighter.of(session.bike)) > 0.0, "%s does not mind being struck by the player" % one.name)
		one.temper.reset()


func test_the_gap_and_place_follow_the_race() -> void:
	await _ride()
	var stand: Stand = await _go()
	var race: RivalRace = session.race
	stand.command.rear_brake = 1.0
	await physics_steps(120 * 8)
	await tree.process_frame
	check(race.position_now() == 4, "last while standing still")
	var first: float = race.gap_to(1) # the one beside at the start
	check_between(first, 5.0, 8.5, "seconds behind after 8 s")
	await physics_steps(120 * 3)
	await tree.process_frame
	check_near(race.gap_to(1) - first, 3.0, 0.2, "and a second more each second")
	var text: String = _hud().status.text
	check(text.contains("Position 4/4") and text.contains("Ahead: ") and not text.contains("Behind: ") and text.contains("To go 4.7 km")
			and text.contains("Time 0:11."), "HUD: %s" % text)
	check(not session.bike.is_crashed and race.rivals.all(func(one: Rival) -> bool: return one.crashes == 0), "nobody fell")


func test_the_rival_goes_round_a_player_stopped_in_the_way() -> void:
	await _ride()
	var stand: Stand = await _go()
	var race: RivalRace = session.race
	stand.command.rear_brake = 1.0
	# Parked in the middle of the trail ahead of the rival.
	session.call(&"_place", session.call(&"_ground_pose", race.line.point_at(70.0), race.line.direction_at(70.0)))
	race.tracker.reset(70.0)
	var closest: float = INF
	for step: int in 120 * 16:
		await tree.physics_frame
		closest = minf(closest, race.rival.bike.global_position.distance_to(session.bike.global_position))
	print("  passed %.1f m from the parked bike, at %.0f m" % [closest, race.rival_progress()])
	check(race.rival_progress() > 100.0, "got by: %.0f m" % race.rival_progress())
	check(race.rival.crashes == 0 and race.rival.placed_back == 0 and not session.bike.is_crashed, "without trouble")


func test_respawn_in_a_race_returns_to_the_place_reached() -> void:
	await _ride()
	var stand: Stand = await _go()
	var race: RivalRace = session.race
	_drive(stand)
	await physics_steps(120 * 8)
	var reached: float = race.tracker.progress
	check(reached > 40.0, "got going: %.0f m" % reached)
	stand.driver = null
	session.teleport_zone(8)
	check(race.tracker.progress == reached and session.bike.global_position.distance_to(race.line.point_at(reached)) < 4.0,
			"no jumping ahead by zone keys")
	session.bike.is_crashed = true
	await physics_steps(10)
	session.respawn()
	check_between(race.tracker.progress, reached - 8.0, reached + 3.0, "back where the fall was")
	var s: float = race.line.nearest(session.bike.global_position)
	check(absf(race.line.offset_at(session.bike.global_position, s)) < 0.5, "on the trail")


func test_a_new_bike_from_the_garage_starts_the_race_again() -> void:
	await _ride()
	await _go()
	await physics_steps(240)
	var profile := PlayerProfile.new()
	profile.selected = &"nyati_650"
	session.resume(profile)
	var race: RivalRace = session.race
	var nyati: float = BikeCatalog.bike(&"nyati_650").spec.wheelbase
	check(race.state == RivalRace.State.COUNTDOWN and race.clock == 0.0, "counting down again")
	check(session.bike.spec.wheelbase == nyati and race.rival.bike.spec.wheelbase == nyati, "both on the new model")
	check(session.get_children().filter(func(node: Node) -> bool: return node is RivalRace).size() == 1, "one race")


func test_leave() -> void:
	await _ride()
	session.free()
	await physics_steps(2)
	check(true, "")
