extends "res://tests/test_case.gd"
## The police on foot: who calls them, that they come, take, lose and fight back.

const STEP: float = 1.0 / 60.0


## A flat place with the player and the police of a town.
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


## Runs up to so many seconds, until the call says that it is enough.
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


func test_who_was_seen_is_reported_and_taken() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	var heard: Array[String] = []
	police.called.connect(func() -> void: heard.append("called"))
	police.arrived.connect(func() -> void: heard.append("arrived"))
	police.caught.connect(func() -> void: heard.append("caught"))
	police.report(Vector3.ZERO, 2, false)
	check(police.alarm.level == 0, "not wanted before somebody has phoned")
	var time: float = await _run(police, 60.0, func() -> bool: return "caught" in heard)
	check(heard.slice(0, 3) == ["called", "arrived", "caught"], "called, there, taken: %s" % [heard])
	check_between(time, 8.0, 45.0, "taken after s")
	check(police._out() == Police.COMING[1], "two came")
	_free(town)


func test_nobody_saw_it_and_the_one_hit_cannot_tell() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	police.report(Vector3.ZERO, 0, true)
	await _run(police, 25.0)
	check(police.alarm.level == 0 and police._out() == 0, "nobody comes")
	_free(town)


func test_whoever_gets_out_of_sight_is_forgotten() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	var player: Walker = town[1]
	var lost: Array[bool] = []
	police.lost.connect(func() -> void: lost.append(true))
	police.report(Vector3.ZERO, 1, false)
	await _run(police, 20.0, func() -> bool: return police._anybody_sees())
	check(police._anybody_sees(), "they see the player")
	player.global_position = Vector3(300.0, 0.0, 0.0)
	await _run(police, Police.FORGETS + 8.0, func() -> bool: return not lost.is_empty())
	check(not lost.is_empty() and police.alarm.level == 0, "forgotten")
	await _run(police, 3.0)
	check(police._out() == 0, "they are gone")
	_free(town)


func test_hitting_an_officer_makes_it_worse() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	var player: Walker = town[1]
	var hurt: Array[float] = []
	police.hits.connect(func(damage: float, _from: Vector3) -> void: hurt.append(damage))
	police.active = false
	police.report(Vector3.ZERO, 1, false)
	await _run(police, 45.0, func() -> bool: return police.before(player.global_position, Vector3.FORWARD, 1.6, PI) != null)
	var officer: Person = police.before(player.global_position, Vector3.FORWARD, 1.6, PI)
	check(officer != null, "one stands beside the player")
	if officer != null:
		var way: Vector3 = officer.global_position - player.global_position
		way.y = 0.0
		var level: int = police.alarm.level
		check(police.take_blow(player.global_position, way.normalized(), 1.8, 10.0, 1.0), "the blow lands")
		check(police.alarm.level > level and police.alarm.level >= 2, "wanted for more")
		await _run(police, 14.0, func() -> bool: return not hurt.is_empty())
		check(not hurt.is_empty(), "they hit back")
	_free(town)


func test_they_go_round_the_water() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	# A bay between them and the player, and one way round it.
	var bay := Rect2(-30.0, -14.0, 44.0, 6.0)
	police.ways.dry = func(at: Vector3) -> bool: return not bay.has_point(Vector2(at.x, at.z))
	police.ways.begin(Vector3.ZERO)
	while not police.ways.is_ready():
		police.ways.step(police.get_world_3d().direct_space_state)
	var from := Vector3(-6.0, 0.0, -24.0)
	var corners: PackedVector3Array = police.ways.way(from, Vector3.ZERO)
	check_between(TownWays.length(from, corners), 40.0, 60.0, "m of the way round")
	police.report(Vector3.ZERO, 1, false)
	var wet: Array[int] = [0]
	var there: Array[bool] = [false]
	police.caught.connect(func() -> void: there[0] = true)
	await _run(police, 50.0, func() -> bool:
		for officer: Police.Officer in police.officers:
			if officer.out and bay.grow(-0.4).has_point(Vector2(officer.person.global_position.x, officer.person.global_position.z)):
				wet[0] += 1
		return there[0])
	check(there[0], "they get to the player")
	check(wet[0] == 0, "nobody wades, %d" % wet[0])
	_free(town)


func test_the_arrest_costs_a_fine_and_ends_the_search() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(30)
	var money: int = lake.money
	lake.police.alarm.raise(1)
	lake._arrested()
	check(lake.mode == LakeSession.Mode.BUSY, "the player cannot walk off")
	var time: float = 0.0
	while lake.mode != LakeSession.Mode.WALK and time < 20.0:
		await tree.physics_frame
		time += 1.0 / 120.0
	check(lake.mode == LakeSession.Mode.WALK, "free again")
	check(lake.money == maxi(money - LakeSession.FINES, 0), "paid %d of %d" % [money - lake.money, money])
	check(lake.police.alarm.level == 0, "nobody looks for them")
	lake.free()


func test_standing_down_on_officer_hit_does_not_crash() -> void:
	var town: Array = await _town()
	var police: Police = town[0]
	var player: Walker = town[1]
	var stood_down: Array[bool] = []
	police.active = false
	police.alarm.raise(1)
	police.last_seen = player.global_position
	police.send(player.global_position + Vector3(0.0, 0.0, -1.2))
	var officer: Police.Officer = police.officers[0]
	officer.sees = true
	police.hits.connect(func(_damage: float, _from: Vector3) -> void:
		stood_down.append(true)
		police.stand_down())
	check(police.take_blow(player.global_position, Vector3.FORWARD, 1.8, 10.0, 1.0), "the blow lands")
	check(officer.brawl != null, "brawl started")
	await _run(police, 14.0, func() -> bool: return not stood_down.is_empty())
	check(not stood_down.is_empty(), "officer hit triggered stand_down")
	check(officer.brawl == null and not officer.out, "officer dismissed cleanly")
	_free(town)
