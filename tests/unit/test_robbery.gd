extends "res://tests/test_case.gd"
## A stall is robbed: what the owner does, how a fight ends, and what the thief keeps.

const STEP: float = 1.0 / 60.0


func _place() -> Array:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	tree.root.add_child(ground)
	var thief := Walker.new()
	tree.root.add_child(thief)
	thief.set_physics_process(false)
	thief.global_position = Vector3(0.0, 0.0, -2.4)
	var person := Person.new()
	tree.root.add_child(person)
	person.setup_as("man3")
	var one := Reaction.new(person, 4)
	var ways := TownWays.new()
	ways.begin(Vector3.ZERO)
	await physics_steps(2)
	while not ways.is_ready():
		ways.step(person.get_world_3d().direct_space_state)
	return [one, thief, ways, ground]


func _free(place: Array) -> void:
	(place[0] as Reaction).person.free()
	place[1].free()
	place[3].free()


func _run(keeper: Keeper, most: float, each: Callable = Callable()) -> void:
	var time: float = 0.0
	while time < most and not keeper.over:
		keeper.step(STEP)
		keeper.one.step(STEP, keeper.wish(), null, keeper.face())
		if each.is_valid() and each.call():
			return
		time += STEP
		if int(time / STEP) % 3 == 0:
			await tree.physics_frame


func test_temper_and_strength_decide() -> void:
	check(Keeper.will(0.9, 1.4) == Keeper.Does.CHASES, "bold and strong: after the thief")
	check(Keeper.will(0.1, 0.7) == Keeper.Does.FETCHES, "shy and weak: for help")
	check(Keeper.will(0.45, 1.0) == Keeper.Does.PHONES, "in between: phones")
	check(Keeper.will(0.45, 1.5) == Keeper.Does.CHASES, "strength gives courage")


func test_hurt_without_brawl_and_knockdown_during_starts() -> void:
	var place: Array = await _place()
	var one: Reaction = place[0]
	one.temper = 0.9
	one.might = 1.2
	var keeper := Keeper.begin(one, place[1], Vector3.ZERO, place[2], 3)
	keeper.does = Keeper.Does.FIGHTS
	keeper.brawl = null
	keeper.hurt()
	check(keeper.brawl != null and keeper.does == Keeper.Does.FIGHTS, "bold keeper recovers brawl instead of crashing")
	keeper.stop()

	one.temper = 0.1
	one.might = 0.7
	var shy := Keeper.begin(one, place[1], Vector3.ZERO, place[2], 4)
	shy.does = Keeper.Does.FIGHTS
	shy.brawl = null
	shy.hurt()
	check(shy.does == Keeper.Does.FETCHES, "shy keeper without brawl flees for help")
	shy.stop()

	var startled := Keeper.begin(one, place[1], Vector3.ZERO, place[2], 5)
	var before: float = startled._time
	check(before >= Keeper.STARTLED.x, "starts with startled delay")
	one.mood = Reaction.Mood.DOWN
	startled.step(STEP)
	check(startled.does == Keeper.Does.STARTS, "stays in STARTS while down")
	check(is_equal_approx(startled._time, before), "knockdown during STARTS keeps startled delay: %.3f vs %.3f" % [startled._time, before])
	startled.stop()
	_free(place)


func test_the_strong_one_overpowers_a_thief_who_stands() -> void:
	var place: Array = await _place()
	var one: Reaction = place[0]
	one.temper = 0.95
	one.might = 1.6
	var harm: Array[float] = [0.0]
	var keeper := Keeper.begin(one, place[1], Vector3.ZERO, place[2], 3)
	keeper.hits.connect(func(damage: float, _from: Vector3) -> void: harm[0] += damage)
	await _run(keeper, 30.0, func() -> bool: return harm[0] >= Vitals.FULL)
	check(harm[0] >= Vitals.FULL, "the thief is beaten, %.0f" % harm[0])
	keeper.stop()
	_free(place)


func test_a_runner_gets_away_and_the_police_hear_of_it() -> void:
	var place: Array = await _place()
	var one: Reaction = place[0]
	var thief: Walker = place[1]
	one.temper = 0.9
	one.might = 0.8
	var told: Array[Vector3] = []
	var nearest: Array[float] = [INF]
	var keeper := Keeper.begin(one, thief, Vector3.ZERO, place[2], 3)
	keeper.reports.connect(func(at: Vector3) -> void: told.append(at))
	await _run(keeper, 60.0, func() -> bool:
		# From corner to corner of the ground that is known.
		if thief.global_position.z > -56.0:
			thief.global_position += Vector3(1.0, 0.0, -1.0).normalized() * Walker.RUN * STEP
		if told.is_empty():
			nearest[0] = minf(nearest[0], thief.global_position.distance_to(one.person.global_position))
		return not told.is_empty() and keeper.does == Keeper.Does.RETURNS and keeper._time > 2.0)
	check(nearest[0] > Keeper.REACHES, "never caught, %.1f m" % nearest[0])
	check(told.size() == 1, "reported once")
	check(one.person.global_position.z < -10.0, "ran after them, to z %.0f" % one.person.global_position.z)
	keeper.stop()
	_free(place)


func test_the_shy_one_runs_for_help_and_comes_back() -> void:
	var place: Array = await _place()
	var one: Reaction = place[0]
	one.temper = 0.05
	one.might = 0.7
	var told: Array[Vector3] = []
	var far: Array[float] = [0.0]
	var keeper := Keeper.begin(one, place[1], Vector3.ZERO, place[2], 3)
	keeper.reports.connect(func(at: Vector3) -> void: told.append(at))
	await _run(keeper, 90.0, func() -> bool:
		far[0] = maxf(far[0], one.person.global_position.length())
		return false)
	check(told.size() == 1 and far[0] > 14.0, "ran %.0f m and told somebody" % far[0])
	check(keeper.over and one.person.global_position.length() < 3.0, "back at the stall")
	_free(place)


func test_the_dead_stay_down() -> void:
	var place: Array = await _place()
	var one: Reaction = place[0]
	one.vitals.health = 5.0
	check(one.struck(Vector3(0.0, 0.0, -1.0), 20.0), "beaten down")
	one.die()
	for n: int in 900:
		one.step(STEP, Vector3.ZERO, null, INF)
		if n % 2 == 0:
			await tree.physics_frame
	check(one.mood == Reaction.Mood.DOWN and one.tumble.is_down(), "still down")
	check(one.person.joint("Head").y < 0.6, "lies")
	one.placed()
	one.begin_anew()
	check(not one.dead and not one.vitals.is_down(), "somebody new stands there")
	_free(place)


func test_the_whole_robbery_in_the_town() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(30)
	var town: TownLife = lake.town
	var n: int = -1
	for other: int in town.people.size():
		if town.stall_of(other) >= 0:
			n = other
	check(n >= 0, "somebody sells here")
	town.reactions[n].temper = 0.95
	town.reactions[n].might = 1.6
	var money: int = lake.money
	var stands: Transform3D = (lake.map.get_node("Yards") as TownYards).stalls[town.stall_of(n)]
	lake.walker.place(stands * Vector3(-0.1, 0.05, -0.95), stands.basis.z)
	lake.police.active = false
	lake.snatch()
	check(not lake.stolen.is_empty() and Loot.of(lake.walker.person) != null, "it is in the hand")
	check(lake.money == money, "not paid")
	lake.vitals.health = 14.0 # one blow is enough
	var fought: bool = false
	for step: int in 120 * 25:
		await tree.physics_frame
		fought = fought or town.is_hunted()
		if lake.mode == LakeSession.Mode.WALK and lake.stolen.is_empty():
			break
	check(fought, "the owner came")
	check(lake.stolen.is_empty() and lake.money < money, "it went back, and a fine: %d to %d" % [money, lake.money])
	check(lake.mode == LakeSession.Mode.WALK and lake.police.alarm.level == 0, "and that was that")
	check(town._keepers.all(func(keeper: Keeper) -> bool: return keeper == null), "the owner goes home")
	lake.free()
