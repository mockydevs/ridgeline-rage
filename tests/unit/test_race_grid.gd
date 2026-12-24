extends RaceFixture
## The grid of four, who the rivals are, and places, gaps and passes with riders stood by hand.


func test_the_grid_is_apart_and_on_the_trail() -> void:
	await _ride()
	var race: RivalRace = _race()
	var bikes: Array[Bike] = [session.bike]
	for one: Rival in race.rivals:
		bikes.append(one.bike)
	check(bikes.size() == 4, "four riders")
	for one: Rival in race.rivals:
		check(Fighter.of(one.bike) != null, "%s can be fought" % one.name)
	var nearest: float = INF
	for i: int in bikes.size():
		var s: float = race.line.nearest(bikes[i].global_position)
		check(absf(race.line.offset_at(bikes[i].global_position, s)) < session.map.half_width(s) - 0.3, "rider %d on the trail" % i)
		check_between(s, 2.0, 20.0, "rider %d at the top" % i)
		for j: int in i:
			nearest = minf(nearest, bikes[i].global_position.distance_to(bikes[j].global_position))
	check(nearest > 1.4, "apart: %.2f m" % nearest)
	# Room for eight, later.
	race.rivals.resize(7)
	var slots: Array[Vector2] = []
	for i: int in 8:
		var slot: Vector2 = race.grid_slot(i)
		check(slot.x >= 1.0 and absf(slot.y) < session.map.half_width(slot.x) - 0.3, "slot %d of 8 on the trail: %s" % [i, slot])
		check(slots.all(func(other: Vector2) -> bool: return other.distance_to(slot) > 1.4), "slot %d of 8 is its own" % i)
		slots.append(slot)
	race.rivals.resize(3)


func test_three_different_riders_on_bikes_to_match() -> void:
	await _ride()
	var roster: Array[RivalCharacter] = RivalCharacter.roster()
	check(roster.size() == 3, "three of them")
	var names: Dictionary = {}
	var bodies: Dictionary = {}
	for one: RivalCharacter in roster:
		names[one.shown_name] = true
		bodies[one.body] = true
		check(one.bikes.size() == 3, "%s has a bike for each sort of player's bike" % one.id)
		for model: BikeModel in BikeCatalog.bikes():
			check(RivalCharacter.weight_of(one.bike_for(model.id)) == RivalCharacter.weight_of(model.id),
					"%s against a %s rides a %s" % [one.id, model.id, one.bike_for(model.id)])
		# A player in a rival's colours is not to be taken for them.
		var build: BikeBuild = BikeBuild.stock(&"savanna_450")
		build.paint[&"primary"] = one.paint
		session.call(&"_end_race")
		session.start_build = build
		session.build = build
		session.call(&"_prepare_trail")
		for other: Rival in _race().rivals:
			var worn: Color = other.bike.get_child(other.bike.get_child_count() - 1).get("_look").primary
			check(not worn.is_equal_approx(one.paint), "%s gives way on colour" % other.name)
	check(names.size() == 3 and bodies.size() == 2, "their own names, a woman and a man")
	check(roster[1].risk > roster[2].risk and roster[2].risk > roster[0].risk, "calm, stubborn and bold differ")
	await _leave()


func test_places_gaps_and_passes_follow_where_riders_are() -> void:
	await _go()
	var race: RivalRace = _race()
	race.cast_names = CastNames.new() # by their nicknames
	_hold_all()
	_put_player(50.0)
	_stand_rival(0, 120.0)
	_stand_rival(1, 40.0)
	_stand_rival(2, 20.0)
	await physics_steps(240)
	_put_player(100.0)
	await physics_steps(2)
	_stand_rival(1, 80.0)
	await physics_steps(120)
	check(race.position_now() == 2, "second: %d" % race.position_now())
	check(race.neighbour(-1) == 1 and race.neighbour(1) == 2, "polepole ahead, radi behind")
	var order: Array = race.standings().map(func(one: RivalRace.Standing) -> int: return one.rider)
	check(order == [1, 0, 2, 3], "in order: %s" % [order])
	# Polepole was at 100 m at once; the player got there 2 s later, and a second has passed since.
	check_near(race.gap_to(1), 3.0, 0.1, "behind the leader")
	check_near(race.gap_to(2), -1.0, 0.1, "ahead of the next")
	check_near(race.gap(), 3.0, 0.1, "the gap is to the rider ahead")
	await tree.process_frame
	var text: String = (session.get_node("RaceHud") as RaceHud).status.text
	check(text.contains("Position 2/4") and text.contains("Ahead: Polepole 3.0 s") and text.contains("Behind: Radi 1.0 s"), text)

	var passes: int = race.note_count
	_put_player(130.0)
	await physics_steps(3)
	await tree.process_frame
	var note: Label = (session.get_node("RaceHud") as RaceHud).note
	check(race.note == "You passed Polepole" and race.note_count == passes + 1, "a pass: %s" % race.note)
	check(note.visible and note.text == race.note, "shown")
	_stand_rival(0, 140.0)
	await physics_steps(3)
	check(race.note == "Polepole passed you", "and back: %s" % race.note)
	_stand_rival(0, 130.5)
	await physics_steps(3)
	_stand_rival(0, 129.5)
	await physics_steps(3)
	check(race.note_count == passes + 2, "wheel to wheel is not a pass each time")
	await _leave()
