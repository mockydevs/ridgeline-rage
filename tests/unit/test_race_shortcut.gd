extends RaceFixture
## The bold rider takes the map's second shortcut, and is counted right on it and off it.


func test_the_bold_one_cuts_the_corner_and_is_counted_right() -> void:
	await _go()
	var race: RivalRace = _race()
	race.cast_names = CastNames.new() # by their nicknames
	var routes: Array = race.rivals.map(func(one: Rival) -> bool: return one.route.span.x >= 0.0)
	check(routes == [false, true, false], "only Radi takes it: %s" % [routes])
	var radi: Rival = race.rivals[1]
	var span: Vector2 = radi.route.span
	check(span.y - span.x > 700.0 and radi.line.length < race.line.length - 150.0, "a real cut: %s" % span)
	for i: int in [0, 2]:
		_stand_rival(i, 100.0)
		race.rivals[i].held = true
	var player: Stand = session.player_input
	player.command.rear_brake = 1.0
	# Parked on the trail part of the way round what the shortcut misses.
	_put_player(span.x + 200.0)

	radi.place(radi.route.route_at(span.x - 30.0))
	var last: float = radi.main_progress()
	var biggest: float = 0.0
	var passed: bool = false
	var steps: int = 0
	var branch: RacingLine = race.tracker.branches[1]
	while radi.route.line.nearest(radi.bike.global_position, radi.driver.progress) < radi.route.route_at(span.x - 3.0) + 90.0 \
			and steps < 120 * 20:
		await tree.physics_frame
		steps += 1
		biggest = maxf(biggest, absf(radi.main_progress() - last))
		last = radi.main_progress()
		passed = passed or race.note == "Radi passed you"
	var on_branch: float = branch.nearest(radi.bike.global_position)
	var off: float = branch.point_at(on_branch).distance_to(radi.bike.global_position)
	check(off < 3.0 and radi.route.on_shortcut(radi.driver.progress), "on the shortcut, %.1f m off it" % off)
	check_between(radi.main_progress(), span.x + 80.0, span.y - 100.0, "counted as the trail it skips")
	check(biggest < 1.0, "counted in small steps, %.2f m at most" % biggest)

	# Down to the end of it and on to the trail again, with everyone's places right.
	radi.place(radi.route.route_at(span.y - 40.0))
	var rejoined: float = radi.route.route_at(span.y - 40.0)
	await physics_steps(120 * 9)
	check(radi.driver.progress > rejoined + 60.0, "rode on: %.0f m" % (radi.driver.progress - rejoined))
	check(not radi.route.on_shortcut(radi.driver.progress), "back on the trail")
	check_near(radi.main_progress(), race.line.nearest(radi.bike.global_position), 3.0, "counted where the bike is")
	passed = passed or race.note == "Radi passed you"
	check(passed and race.standings()[0].rider == 2 and race.position_now() == 2, "ahead of the parked player")
	check(radi.crashes == 0 and radi.placed_back == 0, "without a fall")
	await _leave()
