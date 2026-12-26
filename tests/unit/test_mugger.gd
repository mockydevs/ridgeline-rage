extends "res://tests/test_case.gd"
## Somebody is after the player's money: pays, runs, calls the bluff, fights.

const STEP: float = 1.0 / 60.0


## The robber, the player, the ways, the ground.
func _place(temper: float) -> Array:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	tree.root.add_child(ground)
	var player := Walker.new()
	tree.root.add_child(player)
	player.set_physics_process(false)
	var person := Person.new()
	tree.root.add_child(person)
	person.setup_as("man4")
	person.global_position = Vector3(0.0, 0.0, 7.0)
	var one := Reaction.new(person, 4)
	one.temper = temper
	one.steady = 2.0
	var ways := TownWays.new()
	ways.begin(Vector3.ZERO)
	await physics_steps(2)
	while not ways.is_ready():
		ways.step(person.get_world_3d().direct_space_state)
	return [one, player, ways, ground]


func _free(place: Array) -> void:
	(place[0] as Reaction).person.free()
	place[1].free()
	place[3].free()
	for child: Node in tree.root.get_children():
		if child is Panga.Fallen or child is BloodMarks:
			child.free()


## Until `each` says so, or `most` seconds. How long it took.
func _run(mugger: Mugger, most: float, each: Callable = Callable()) -> float:
	var time: float = 0.0
	while time < most and not mugger.over:
		mugger.step(STEP)
		mugger.one.step(STEP, mugger.wish(), null, mugger.face())
		time += STEP
		if each.is_valid() and each.call():
			break
		if int(time / STEP) % 3 == 0:
			await tree.physics_frame
	return time


func test_comes_and_asks_and_goes_when_paid() -> void:
	var place: Array = await _place(0.8)
	var mugger := Mugger.begin(place[0], place[1], place[2], 1)
	var words: Array[String] = []
	mugger.shouts.connect(func(said: String) -> void: words.append(said))
	check(not mugger.pay(100), "takes money before asking for it")
	await _run(mugger, 25.0, mugger.is_asking)
	check(mugger.is_asking() and words.size() == 1, "never asks: %s" % [words])
	var far: float = (place[0] as Reaction).person.global_position.distance_to(place[1].global_position)
	check_between(far, 0.9, 2.1, "m between them")
	check(mugger.pay(140) and mugger.loot == 140, "does not take it")
	await _run(mugger, 35.0)
	check(mugger.over and Errand.flat((place[0] as Reaction).person.global_position, Vector3.ZERO) > 20.0, "does not go away")
	_free(place)


func test_some_only_talk_and_some_mean_it() -> void:
	for bold: bool in [false, true]:
		var place: Array = await _place(0.95 if bold else 0.56)
		var mugger := Mugger.begin(place[0], place[1], place[2], 2)
		var harm: Array[float] = [0.0]
		mugger.hits.connect(func(much: float, _from: Vector3) -> void: harm[0] += much)
		await _run(mugger, 25.0, mugger.is_asking)
		await _run(mugger, 16.0, func() -> bool: return harm[0] > 0.0 or mugger.does == Mugger.Does.LEAVES)
		check((harm[0] > 0.0) == bold, "bold %s, harm %.0f" % [bold, harm[0]])
		mugger.stop()
		await tree.create_timer(0.5).timeout
		_free(place)


func test_beaten_down_they_lose_the_money() -> void:
	var place: Array = await _place(0.8)
	var one: Reaction = place[0]
	Panga.give(one.person, true)
	var mugger := Mugger.begin(one, place[1], place[2], 3)
	var back: Array[int] = [0]
	mugger.gives_back.connect(func(much: int) -> void: back[0] += much)
	await _run(mugger, 25.0, mugger.is_asking)
	check(mugger.is_caught_at_it(), "asking for money, and nobody would blame them")
	mugger.pay(90)
	await _run(mugger, 2.4)
	one.struck(place[1].global_position, 120.0)
	await _run(mugger, 1.0)
	check(back[0] == 90 and mugger.loot == 0, "%d came back" % back[0])
	mugger.stop()
	await tree.create_timer(0.5).timeout
	_free(place)


func test_a_runner_is_let_go_in_the_end() -> void:
	var place: Array = await _place(0.8)
	var mugger := Mugger.begin(place[0], place[1], place[2], 4)
	var player: Walker = place[1]
	await _run(mugger, 25.0, mugger.is_asking)
	player.velocity = Vector3(0.0, 0.0, -Walker.RUN)
	await _run(mugger, 40.0, func() -> bool:
		player.global_position.z -= Walker.RUN * STEP
		return mugger.does == Mugger.Does.LEAVES)
	check(mugger.does == Mugger.Does.LEAVES, "runs after the player for ever")
	check(player.global_position.z < -20.0, "gave up after %.0f m" % -player.global_position.z)
	mugger.stop()
	await tree.create_timer(0.5).timeout
	_free(place)


func test_nobody_threatens_thin_air() -> void:
	var place: Array = await _place(0.8)
	var mugger := Mugger.begin(place[0], place[1], place[2], 5)
	await _run(mugger, 25.0, mugger.is_asking)
	(place[1] as Walker).visible = false
	await _run(mugger, 0.1)
	check(mugger.over and not mugger.is_asking(), "goes on asking when the player has driven off")
	await tree.create_timer(0.5).timeout
	_free(place)


func test_the_whole_robbery_in_the_town() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(60)
	var town: TownLife = lake.town
	var n: int = -1
	for i: int in town.people.size():
		if town._at[i] >= 0 and town.stall_of(i) < 0:
			n = i
	town.reactions[n].temper = 0.8
	town.reactions[n].steady = 3.0
	var there: Vector3 = town.people[n].global_position + town.people[n].global_basis.z * 2.5
	there.y = lake.map.height_at(there) + 0.1
	lake.walker.place(there, Vector3.FORWARD)
	lake.money = 200
	town.mug(n)
	town.mugger._until = 100.0
	lake.money = 20
	for i: int in 4:
		await tree.process_frame
	check(town.mugger == null, "follows somebody who has nothing")
	lake.money = 200
	await tree.process_frame
	town.mug(n)
	town.mugger._until = 0.5
	for i: int in 60 * 20:
		await tree.process_frame
		if town.asking() != null:
			break
	check(town.asking() != null and lake.offer()[0] == &"pay", "nobody asks for the money")
	await physics_steps(150)
	check(HandsUp.of(lake.walker.person) != null and HandsUp.of(lake.walker.person)._up > 0.9, "the hands stay down")
	var who: Person = lake.walker.person
	check(who.joint("LeftHand").y > who.joint("Chest").y and who.joint("RightHand").y > who.joint("Chest").y, "the hands are not up")
	lake.wish.act = true
	await physics_steps(4)
	check(lake.money == 60, "%d shillings left" % lake.money)
	check(lake.police.alarm.level == 0, "the player is wanted for having been robbed")
	town.settle()
	check(town.mugger == null and town._robs == -1, "it goes on after it has ended")
	lake.free()


## What he does in his own step can end the robbery: the police come, or the player goes down. And while
## a mission holds the town off, nobody starts or goes on.
func test_gone_within_his_own_step_and_held_off_by_a_mission() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(60)
	var town: TownLife = lake.town
	var n: int = -1
	for i: int in town.people.size():
		if town._at[i] >= 0 and town.stall_of(i) < 0:
			n = i
	town.reactions[n].temper = 0.8
	var there: Vector3 = town.people[n].global_position + town.people[n].global_basis.z * 2.5
	there.y = lake.map.height_at(there) + 0.1
	lake.walker.place(there, Vector3.FORWARD)
	lake.money = 200
	town.mug(n)
	town.mugger._until = 0.2
	town.mugger.shouts.connect(func(_words: String) -> void: town.settle())
	for i: int in 60 * 20:
		await tree.process_frame
		if town.mugger == null:
			break
	check(town.mugger == null and town._robs == -1, "he is still there")
	town.mug(n)
	town.story_holds = true
	for i: int in 4:
		town._live(n, 1.0 / 60.0, there)
	check(town.mugger == null, "comes all the same")
	town.risk = 1000.0
	town._calm_for = 0.0
	town._tempt(1.0)
	check(town._robs == -1, "a new one begins")
	lake.free()
