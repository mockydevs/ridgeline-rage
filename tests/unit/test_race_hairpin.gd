extends RaceFixture
## Four riders nose to tail into the first hairpin, the slowest in front: no heap, whatever their luck.


func test_no_pile_up_in_the_first_hairpin() -> void:
	for seed_: int in [2, 7, 19]:
		var player: Stand = await _go(208.0)
		var race: RivalRace = _race()
		# One file down the middle, the quick ones behind a slow one.
		_put_player(196.0)
		_drive(player, seed_)
		for i: int in race.rivals.size():
			var one: Rival = race.rivals[i]
			one.place(one.route.route_at([214.0, 208.0, 202.0][i]))
			one.driver.set_seed(seed_ * 31 + i)
		var slow: RivalDriver = race.rivals[0].driver
		var was: Callable = slow.tune
		slow.tune = func(limits: RacingLine.Limits) -> void:
			was.call(limits)
			limits.top_speed = 5.0
		slow.prepare(race.rivals[0].bike, race.rivals[0].line)
		var steps: int = 0
		var closest: float = INF
		var knocks: int = 0
		var falls: int = 0
		var was_down: bool = false
		var through: bool = false
		while steps < 120 * 25 and not through:
			await tree.physics_frame
			steps += 1
			if session.bike.is_crashed and not was_down:
				falls += 1
			was_down = session.bike.is_crashed
			through = race.tracker.progress > 262.0 and race.rivals.all(func(one: Rival) -> bool: return one.main_progress() > 262.0)
			if session.bike.body_contacts > 0 or race.rivals.any(func(one: Rival) -> bool: return one.bike.body_contacts > 0):
				knocks += 1
			var bikes: Array[Vector3] = [session.bike.global_position]
			for one: Rival in race.rivals:
				bikes.append(one.bike.global_position)
			for i: int in bikes.size():
				for j: int in i:
					closest = minf(closest, bikes[i].distance_to(bikes[j]))
		print("  seed %d: all through after %.1f s, closest %.2f m, touching for %d steps" % [seed_, steps / 120.0, closest, knocks])
		check(through, "seed %d: not all through" % seed_)
		check(falls == 0, "seed %d: the player's bike fell" % seed_)
		for one: Rival in race.rivals:
			check(one.crashes == 0 and one.placed_back == 0, "seed %d: %s fell %d, put back %d" % [seed_, one.name, one.crashes, one.placed_back])
		check(closest > 0.75, "seed %d: bikes into one another, %.2f m" % [seed_, closest])
		# Nothing but a brush: a heap, or one pushing another round the bend, is a long touch.
		check(knocks < 30, "seed %d: bikes against one another for %d steps" % [seed_, knocks])
		slow.tune = was
		slow.prepare(race.rivals[0].bike, race.rivals[0].line)
	await _leave()
