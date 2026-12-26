extends "res://tests/test_case.gd"
## A stolen gun: the special unit comes, shoots, can be shot, and forgets; the public does not.

const STEP: float = 1.0 / 60.0


func _town() -> Array:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	tree.root.add_child(ground)
	var player := Walker.new()
	tree.root.add_child(player)
	player.set_physics_process(false)
	var police := Police.new()
	tree.root.add_child(police)
	police.set_process(false)
	police.player = player
	await physics_steps(3)
	return [police, player, ground]


func _free(town: Array) -> void:
	for one: Node in town:
		one.free()


func _run(police: Police, most: float, enough: Callable = Callable()) -> float:
	var time: float = 0.0
	while time < most:
		police._process(STEP)
		time += STEP
		if int(time / STEP) % 4 == 0:
			await tree.physics_frame
		if enough.is_valid() and enough.call():
			break
	return time


func test_taking_a_gun_brings_the_unit_and_they_shoot() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	police.report(Vector3.ZERO, 2, false)
	await _run(police, 40.0, func() -> bool: return police._anybody_sees() and Errand.flat(police.officers[0].person.global_position, Vector3.ZERO) < 3.0)
	var first: Police.Officer = police.officers[0]
	check(police.gun_near(first.person.global_position) == null, "the gun of one who stands")
	first.one.knock(Vector3(1.0, 0.5, 0.0), Vector3.ZERO)
	check(police.gun_near(first.person.global_position) == first, "no gun on the one who lies there")
	check(police.take_gun(first) == &"service_pistol", "not a pistol")
	check(police.alarm.level == Police.HUNTS and police.hunted, "not hunted: %d" % police.alarm.level)
	check(police.gun_near(first.person.global_position) == null, "the same gun twice")
	var harm: Array[float] = [0.0]
	var taken: Array[bool] = []
	police.shot.connect(func(much: float, _from: Vector3) -> void: harm[0] += much)
	police.caught.connect(func() -> void: taken.append(true))
	var time: float = await _run(police, 60.0, func() -> bool: return harm[0] >= 100.0)
	print("  shot down after %.1f s by %d" % [time, police._out()])
	check(harm[0] >= 100.0, "they do not shoot: %.0f" % harm[0])
	check_between(time, 5.0, 60.0, "s until one who stands still is down")
	check(taken.is_empty(), "arrested instead of shot")
	check(police.officers.any(func(one: Police.Officer) -> bool: return one.special), "nobody of the special unit")
	_free(town)


func test_they_can_be_shot_and_others_come() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	police.hunt(Vector3.ZERO)
	await _run(police, 30.0, func() -> bool: return police._out() >= 2)
	var one: Police.Officer = police.officers[0]
	var from: Vector3 = one.person.global_position + Vector3(6.0, 1.4, 0.0)
	var way: Vector3 = (one.person.global_position + Vector3.UP * 1.15 - from).normalized()
	var hit: Dictionary = GunHits.first(police.in_street(), from, way, 50.0)
	check(hit.get("who") == one.person, "a bullet at the chest misses")
	check(GunHits.first(police.in_street(), from, Vector3.UP, 50.0).is_empty(), "a bullet at the sky hits")
	for n: int in 9:
		police.take_shot(one.person, from, 30.0)
	check(one.fallen, "still up after nine bullets")
	check(police.alarm.level == Alarm.MOST, "not wanted most")
	await _run(police, 12.0)
	check(one.one.mood == Reaction.Mood.DOWN, "got up again")
	check(police._out() >= 2, "nobody else came")
	_free(town)


func test_out_of_sight_is_forgotten_until_somebody_knows_the_face() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	var player: Walker = town[1]
	police.hunt(Vector3.ZERO)
	await _run(police, 25.0, func() -> bool: return police._anybody_sees() and police._out() == Police.COMING[Police.HUNTS])
	player.global_position = Vector3(400.0, 0.0, 0.0)
	await _run(police, Police.FORGETS * 4.0 + 20.0, func() -> bool: return police.alarm.level == 0)
	check(police.alarm.level == 0, "never lost: %d" % police.alarm.level)
	check(police.hunted, "forgiven")
	var someone := Person.new()
	tree.root.add_child(someone)
	someone.setup_as("man4")
	someone.global_position = Vector3(400.0, 0.0, 6.0) # looks to -z, at the player
	var known: Array[bool] = []
	police.recognised.connect(func() -> void: known.append(true))
	police.public = func() -> Array[Person]: return [someone] as Array[Person]
	await _run(police, 20.0, func() -> bool: return police.alarm.level > 0)
	check(not known.is_empty(), "nobody knows the face")
	check(police.alarm.level == Police.HUNTS, "not hunted again: %d" % police.alarm.level)
	police.stand_down()
	check(not police.hunted, "still hunted after it is over")
	someone.free()
	_free(town)


func test_people_run_lie_down_or_hide_from_shots_and_get_up_again() -> void:
	var all: Array[Reaction] = []
	for n: int in 12:
		var who := Person.new()
		tree.root.add_child(who)
		who.setup_as(["man3", "woman3", "man4", "man6"][n % 4])
		who.global_position = Vector3(n * 1.5, 0.0, 12.0)
		all.append(Reaction.new(who, n))
	for one: Reaction in all:
		one.gunfire(Vector3.ZERO)
	var ran: int = 0
	var lay: int = 0
	var crouched: int = 0
	for step: int in 120:
		for one: Reaction in all:
			one.step(STEP, Vector3.ZERO, null)
		await tree.process_frame
	for one: Reaction in all:
		ran += int(one.mood == Reaction.Mood.FLEES)
		if one.mood == Reaction.Mood.HIDES:
			lay += int(one._lies_down)
			crouched += int(not one._lies_down)
			var head: float = one.person.joint("Head").y
			check(head < (0.45 if one._lies_down else 1.0), "still up: %.2f m" % head)
	print("  %d ran, %d lay down, %d crouched" % [ran, lay, crouched])
	check(ran > 0 and lay > 0 and crouched > 0 and ran + lay + crouched == all.size(), "not all kinds")
	for step: int in 60 * 15:
		for one: Reaction in all:
			one.step(STEP, Vector3.ZERO, null)
			if one.cover != null and is_instance_valid(one.cover) and not one.cover.over:
				one.cover._process(STEP)
	for one: Reaction in all:
		check(one.mood != Reaction.Mood.HIDES and one.cover == null and one.person.is_processing(), "never got up")
		one.person.free()
