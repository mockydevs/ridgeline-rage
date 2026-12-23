extends RaceFixture
## Four riders into the first hairpin together: no heap, whatever their luck.


func test_no_pile_up_in_the_first_hairpin() -> void:
	for seed_: int in [2, 7, 19]:
		var player: Stand = await _go(200.0)
		var race: RivalRace = _race()
		_drive(player, seed_)
		for i: int in race.rivals.size():
			race.rivals[i].driver.set_seed(seed_ * 31 + i)
		var steps: int = 0
		var closest: float = INF
		var falls: int = 0
		var was_down: bool = false
		var through: bool = false
		while steps < 120 * 25 and not through:
			await tree.physics_frame
			steps += 1
			if session.bike.is_crashed and not was_down:
				falls += 1
			was_down = session.bike.is_crashed
			through = race.tracker.progress > 270.0 and race.rivals.all(func(one: Rival) -> bool: return one.main_progress() > 270.0)
			var bikes: Array[Vector3] = [session.bike.global_position]
			for one: Rival in race.rivals:
				bikes.append(one.bike.global_position)
			for i: int in bikes.size():
				for j: int in i:
					closest = minf(closest, bikes[i].distance_to(bikes[j]))
		print("  seed %d: all through after %.1f s, closest %.2f m" % [seed_, steps / 120.0, closest])
		check(through, "seed %d: not all through" % seed_)
		check(falls == 0, "seed %d: the player's bike fell" % seed_)
		for one: Rival in race.rivals:
			check(one.crashes == 0 and one.placed_back == 0, "seed %d: %s fell %d, put back %d" % [seed_, one.name, one.crashes, one.placed_back])
		check(closest > 0.75, "seed %d: bikes into one another, %.2f m" % [seed_, closest])
	await _leave()
