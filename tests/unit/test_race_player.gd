extends RaceFixture
## The three rivals get past a player who is in their way, without falls or being put back.


## Rides until every rival is well past the player.
func _pass_by(seconds: float, what: String) -> void:
	var race: RivalRace = _race()
	var closest: float = INF
	var steps: int = 0
	var through: bool = false
	var knocks: int = 0
	while steps < int(seconds * 120.0) and not through:
		await tree.physics_frame
		steps += 1
		through = true
		if race.rivals.any(func(one: Rival) -> bool: return one.bike.body_contacts > 0):
			knocks += 1
		for one: Rival in race.rivals:
			closest = minf(closest, one.bike.global_position.distance_to(session.bike.global_position))
			through = through and one.main_progress() > race.tracker.progress + 15.0
	print("  %-14s all by after %.1f s, closest %.1f m, touching for %d steps" % [what, steps / 120.0, closest, knocks])
	check(knocks < 30, "%s: ridden into for %d steps" % [what, knocks])
	check(through, "%s: not all by: player %.0f, rivals %s" % [what, race.tracker.progress,
			race.rivals.map(func(one: Rival) -> int: return int(one.main_progress()))])
	for one: Rival in race.rivals:
		check(one.crashes == 0 and one.placed_back == 0, "%s: %s fell %d, put back %d" % [what, one.name, one.crashes, one.placed_back])


func test_round_a_parked_bike() -> void:
	await _go(330.0)
	var player: Stand = session.player_input
	player.command.rear_brake = 1.0
	_put_player(372.0)
	await _pass_by(20.0, "parked")


func test_past_a_slow_rider() -> void:
	var player: Stand = await _go(330.0)
	_put_player(352.0)
	_drive(player)
	player.driver.tune = func(limits: RacingLine.Limits) -> void: limits.top_speed = 4.0
	player.driver.prepare(session.bike, _race().line)
	await _pass_by(25.0, "slow")


func test_round_a_bike_and_rider_lying_across_the_trail() -> void:
	await _go(330.0)
	var race: RivalRace = _race()
	_put_player(372.0)
	# The session would have them up again: hold it off and lay the bike down.
	session.set_physics_process(false)
	var bike: Bike = session.bike
	var at: Transform3D = bike.global_transform
	var across: Basis = at.basis.rotated(at.basis.y, PI * 0.5)
	bike.freeze = true
	bike.global_transform = Transform3D(across.rotated(-across.z, 1.45), at.origin + Vector3.UP * 0.25)
	bike.is_crashed = true
	var way: Vector3 = race.line.direction_at(378.0)
	var rider: Vector3 = race.line.point_at(378.0) + Vector3(-way.z, 0.0, way.x) * 0.9
	race.player_foot = func() -> Variant: return rider
	await _pass_by(30.0, "lying across")
	race.player_foot = session.call.bind(&"_player_foot")
	await _leave()
