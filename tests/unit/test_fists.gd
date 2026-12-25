extends "res://tests/test_case.gd"
## Blows on foot: how they look, what they do to people, and who answers how in a town.

const STEP: float = 1.0 / 120.0


func _pair() -> Array[Reaction]:
	var both: Array[Reaction] = []
	for n: int in 2:
		var person := Person.new()
		tree.root.add_child(person)
		person.setup_as(["man5", "man4"][n])
		person.motion.starts(1.0)
		person.global_position = Vector3(0.0, 0.0, 0.0 if n == 0 else -0.8)
		person.rotation.y = 0.0 if n == 0 else PI
		both.append(Reaction.new(person, n))
		both[n].steady = 1.0
	await tree.process_frame
	return both


func _free(both: Array[Reaction]) -> void:
	for one: Reaction in both:
		one.person.free()


func test_the_fist_gets_there_and_no_foot_jumps() -> void:
	var both: Array[Reaction] = await _pair()
	both[1].person.global_position.z = -1.05
	var melee := Melee.new()
	var fists: Fists = Fists.give(both[0].person, melee)
	var moves: FightMoves = both[0].person.motion.fight
	fists.guard = true
	melee.folk = func(_a: Vector3, _b: Vector3, _c: float, _d: float) -> bool:
		fists.meets()
		return true
	for n: int in 60:
		await tree.process_frame
	var seen: Dictionary = {}
	var stood: Array = [both[0].person.joint("LeftToes"), both[0].person.joint("RightToes")]
	var fastest: float = 0.0
	for blow: int in 8:
		var head: Vector3 = both[1].person.global_transform * both[1].person.joint("Head")
		fists.target = head + Vector3(0.0, 0.0, 0.09)
		var least: float = INF
		melee.strike()
		for n: int in 80:
			melee.step(STEP, both[0].person)
			await tree.process_frame
			if melee.part != Melee.Part.READY:
				var to: Vector3 = fists.target - Vector3.UP * (Fists.LOWER if fists.is_low() else 0.0)
				least = minf(least, fists.knuckles().distance_to(to))
				seen[moves._before] = true
			for side: int in 2:
				var at: Vector3 = both[0].person.joint(["LeftToes", "RightToes"][side])
				fastest = maxf(fastest, Vector2(at.x - stood[side].x, at.z - stood[side].z).length() / STEP)
				stood[side] = at
		check(least < 0.13, "%s comes to %.3f m, went in %.2f" % [moves._before, least, moves.far])
		check(melee.part == Melee.Part.READY, "and is over")
	check(seen.size() >= 4, "not always the same: %s" % [seen.keys()])
	check(fastest < 5.0, "no foot jumps: %.1f m/s at most" % fastest)
	_free(both)


func test_one_sees_it_come_and_a_blow_in_the_body_folds() -> void:
	var both: Array[Reaction] = await _pair()
	var one: Reaction = both[1]
	var moves: FightMoves = one.person.motion.fight
	check(not moves.slip(), "nobody slips a blow with the hands down")
	moves.up = true
	for n: int in 60:
		one.step(STEP, Vector3.ZERO, null, PI)
		await tree.process_frame
	check(moves.weight >= 1.0 and one.person.joint("LeftHand").y > 1.2, "the guard is up")
	var high: float = one.person.joint("Head").y
	check(moves.slip() and moves.is_slipping(), "out of the way")
	var lowest: float = INF
	for n: int in 140:
		one.step(STEP, Vector3.ZERO, null, PI)
		await tree.process_frame
		lowest = minf(lowest, one.person.joint("Head").y)
	check(lowest < high - 0.06, "the head goes down %.2f m" % (high - lowest))
	check(not moves.is_slipping(), "and comes up")
	moves.up = false
	for n: int in 60:
		one.step(STEP, Vector3.ZERO, null, PI)
		await tree.process_frame
	high = one.person.joint("Head").y
	one.struck(Vector3.ZERO, 12.0, 0.0, true)
	lowest = INF
	for n: int in 60:
		one.step(STEP, Vector3.ZERO, null, PI)
		await tree.process_frame
		lowest = minf(lowest, one.person.joint("Head").y)
	check(lowest < high - 0.12, "bent over it by %.2f m" % (high - lowest))
	_free(both)


func test_a_blow_tells() -> void:
	var both: Array[Reaction] = await _pair()
	var one: Reaction = both[1]
	var head: Vector3 = one.person.joint("Head")
	check(not one.struck(Vector3.ZERO, 12.0, 1.0), "one blow does not fell")
	var back: float = 0.0
	for n: int in 90:
		one.step(STEP, Vector3.ZERO, null, PI)
		await tree.process_frame
		back = maxf(back, one.person.joint("Head").z - head.z)
	check(back > 0.05 and back < 0.6, "the head goes back, %.2f m" % back)
	check(one.pain > 0.2, "it hurts")
	var blows: int = 1
	while blows < 20 and not one.struck(one.person.global_position + Vector3.BACK, 12.0):
		blows += 1
	check(blows >= 7 and blows <= 9, "%d blows fell somebody" % (blows + 1))
	check(one.mood == Reaction.Mood.DOWN, "down")
	check(not one.struck(Vector3.ZERO, 12.0), "nobody hits who lies there")
	var time: float = 0.0
	while time < 14.0 and one.mood == Reaction.Mood.DOWN:
		one.step(STEP, Vector3.ZERO, null)
		await tree.process_frame
		time += STEP
	check(one.mood != Reaction.Mood.DOWN and not one.vitals.is_down(), "up again after %.1f s" % time)
	_free(both)


func test_a_table_stops_whoever_reels() -> void:
	var both: Array[Reaction] = await _pair()
	var table := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.0, 1.0)
	shape.shape = box
	table.add_child(shape)
	tree.root.add_child(table)
	table.global_position = Vector3(0.0, 0.5, -1.9)
	await physics_steps(3)
	for blow: int in 4:
		both[1].struck(Vector3.ZERO, 14.0)
		for n: int in 60:
			both[1].step(STEP, Vector3.ZERO, null, PI)
			await tree.physics_frame
	check(both[1].person.global_position.z > -1.2, "stops at the table, z %.2f" % both[1].person.global_position.z)
	table.free()
	_free(both)


func test_some_hit_back() -> void:
	var both: Array[Reaction] = await _pair()
	var foe := Node3D.new()
	tree.root.add_child(foe)
	foe.global_position = Vector3(0.0, 0.0, 1.6)
	both[1].person.global_position = Vector3(30.0, 0.0, 0.0)
	both[0].person.rotation.y = PI
	var brawl: Brawler = Brawler.begin(both[0], foe, 3)
	var got: Array = []
	brawl.hits.connect(func(damage: float, _from: Vector3) -> void: got.append(damage))
	var near: float = INF
	for n: int in 900:
		brawl.step(STEP)
		both[0].step(STEP, brawl.wish(), null, brawl.face())
		await tree.process_frame
		near = minf(near, both[0].person.global_position.distance_to(foe.global_position))
	check(got.size() >= 3 and got.size() <= 14, "%d blows in 7.5 s" % got.size())
	check_between(near, 0.85, 1.25, "how near")
	both[0].vitals.health = 20.0
	brawl.step(STEP)
	check(brawl.over and both[0].mood == Reaction.Mood.FLEES, "has enough and runs")
	brawl.stop()
	foe.free()
	_free(both)


func test_in_the_town() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(20)
	var town: TownLife = lake.town
	var n: int = -1
	for i: int in town.people.size():
		if town._at[i] >= 0 and town._posts[town._at[i]].has("buys"):
			n = i
	check(n >= 0, "somebody buys something")
	var seen: Array = []
	town.offended.connect(func(_at: Vector3, by: int, down: bool) -> void: seen.append([by, down]))
	town.reactions[n].temper = 1.0
	var person: Person = town.people[n]
	var back: Vector3 = person.global_basis.z
	lake.walker.place(person.global_position + back * 1.1 + Vector3.UP * 0.05, -back)
	await physics_steps(30)
	lake.wish.hit = true
	await physics_steps(60)
	check(seen.size() == 1 and seen[0][0] > 0 and not seen[0][1], "one blow, and others see it: %s" % [seen])
	check(town._brawls[n] != null, "a bold one hits back")
	var health: float = lake.vitals.health
	for i: int in 960:
		await tree.physics_frame
		if lake.vitals.health < health:
			break
	check(lake.vitals.health < health, "the player feels it")
	town._brawls[n].one.vitals.health = 5.0
	var way: Vector3 = person.global_position - lake.walker.global_position
	town.take_blow(lake.walker.global_position + Vector3.UP * Melee.HEIGHT, way.normalized(), way.length() + 0.3, 12.0, 1.0)
	check(town.reactions[n].mood == Reaction.Mood.DOWN, "beaten")
	await physics_steps(4)
	check(town._brawls[n] == null, "and the fight is over")
	lake.free()
	await physics_steps(2)
