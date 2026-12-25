extends "res://tests/test_case.gd"
## Somebody with a panga: it is shown before it is used, can be got away from, and can be lost.

const STEP: float = 1.0 / 120.0


func _two(apart: float = 1.8) -> Array[Reaction]:
	var both: Array[Reaction] = []
	for n: int in 2:
		var person := Person.new()
		tree.root.add_child(person)
		person.setup_as(["man5", "man4"][n])
		person.global_position = Vector3(0.0, 0.0, 0.0 if n == 0 else -apart)
		person.rotation.y = 0.0 if n == 0 else PI
		both.append(Reaction.new(person, n + 2))
		both[n].temper = 0.8
	Panga.give(both[0].person)
	return both


func _free(both: Array[Reaction]) -> void:
	for one: Reaction in both:
		one.person.free()
	for child: Node in tree.root.get_children():
		if child is Panga.Fallen or child is BloodMarks:
			child.free()


func test_it_is_shown_first_and_the_edge_comes_to_the_head() -> void:
	var both: Array[Reaction] = _two()
	var brawl := Brawler.begin(both[0], both[1].person, 3)
	brawl.enough = -1.0
	var time: Array[float] = [0.0]
	var shown: Array[float] = [-1.0]
	var first: Array[float] = [-1.0]
	var harm: Array[float] = []
	brawl.draws.connect(func() -> void: shown[0] = time[0])
	brawl.hits.connect(func(damage: float, _from: Vector3) -> void: harm.append(damage))
	check(Panga.of(both[0].person).visible and not Panga.of(both[0].person).drawn, "in the belt at first, for all to see")
	var worst: float = 0.0
	while time[0] < 14.0 and harm.size() < 3:
		var before: int = harm.size()
		brawl.step(STEP)
		both[0].step(STEP, brawl.wish(), null, brawl.face())
		await tree.process_frame
		if harm.size() > before:
			if first[0] < 0.0:
				first[0] = time[0]
			var head: Vector3 = both[1].person.global_transform * both[1].person.joint("Head")
			worst = maxf(worst, Panga.of(both[0].person).cuts().distance_to(head))
		time[0] += STEP
	check(shown[0] > 0.0 and shown[0] < 1.0, "it is out after %.2f s" % shown[0])
	check(first[0] - shown[0] > 1.6, "and held up %.2f s before the first cut" % (first[0] - shown[0]))
	check(harm.size() == 3 and harm[0] > 20.0, "it does much more harm than a fist")
	check(worst < 0.25, "the edge comes to the head, %.2f m" % worst)
	brawl.stop()
	for n: int in 80:
		await tree.process_frame
	check(Panga.of(both[0].person) != null and not Panga.of(both[0].person).drawn, "and goes back into the belt")
	_free(both)


func test_who_steps_back_in_time_is_not_hit() -> void:
	var both: Array[Reaction] = _two()
	var brawl := Brawler.begin(both[0], both[1].person, 3)
	brawl.enough = -1.0
	var hits: Array[int] = [0]
	var swings: int = 0
	var was: Melee.Part = Melee.Part.READY
	brawl.hits.connect(func(_damage: float, _from: Vector3) -> void: hits[0] += 1)
	var time: float = 0.0
	while time < 14.0 and swings < 3:
		brawl.step(STEP)
		both[0].step(STEP, brawl.wish(), null, brawl.face())
		var part: Melee.Part = brawl.melee.part
		if part in [Melee.Part.WIND, Melee.Part.STRIKE]:
			both[1].person.global_position.z -= 2.6 * STEP # backwards, at a fast walk
		swings += int(part == Melee.Part.RECOVER and was != part)
		was = part
		await tree.process_frame
		time += STEP
	check(swings == 3 and hits[0] == 0, "%d swings, %d hits" % [swings, hits[0]])
	brawl.stop()
	_free(both)


func test_a_blow_can_knock_it_away_and_a_fall_does() -> void:
	var both: Array[Reaction] = _two()
	var brawl := Brawler.begin(both[0], both[1].person, 3)
	brawl.enough = -1.0
	for n: int in 120:
		brawl.step(STEP)
		await tree.process_frame
	check(Panga.of(both[0].person).drawn, "in the hand")
	var blows: int = 0
	while brawl.panga != null and blows < 60:
		brawl.hurt()
		blows += 1
	await tree.process_frame
	check(brawl.panga == null and brawl.melee.weapon == &"fists", "gone after %d blows, and on with the fists" % blows)
	var fallen: Array[Node] = tree.root.get_children().filter(func(child: Node) -> bool: return child is Panga.Fallen)
	check(fallen.size() == 1, "it lies there")
	for n: int in 300:
		brawl.step(STEP)
		both[0].step(STEP, brawl.wish(), null, brawl.face())
		await tree.process_frame
	check_between((fallen[0] as Node3D).global_position.y, 0.0, 0.04, "on the ground")
	check(absf((fallen[0] as Node3D).global_basis.x.y) > 0.95, "flat")
	brawl.stop()
	Panga.give(both[1].person).draw()
	both[1].knock(Vector3(0.0, 0.6, -2.0), Vector3.ZERO)
	await tree.process_frame
	check(Panga.of(both[1].person) == null, "whoever falls loses it")
	_free(both)
