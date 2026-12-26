extends TestCase
## Somebody lies hurt in a street: people come to look, some film, the traffic stops, a reporter comes,
## and all of them go again.


class Street extends Medics:
	var folk: Array[Reaction] = []

	func _everybody() -> Array[Reaction]:
		return folk


func test_people_gather_film_and_go_again() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var town := TownLife.new()
	map.add_child(town)
	var passers := Passers.new()
	map.add_child(passers)
	passers.setup(map, map.get_node(^"Yards") as TownYards)
	passers.around = Commotion.new()
	passers.dress(true)
	var player := Walker.new()
	tree.root.add_child(player)
	player.set_physics_process(false)
	var at := Vector3(57.0, 0.0, 196.0)
	at.y = map.height_at(at)
	player.global_position = at + Vector3(3.0, 0.0, 6.0)
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.look_at_from_position(at + Vector3(5.0, 3.0, 9.0), at)
	camera.make_current()
	passers.gather(at, true)
	var traffic: Traffic = Traffic.for_map(RideMap.new(&"kisumu", map))
	tree.root.add_child(traffic)
	traffic.spawning = false
	var medics := Street.new()
	map.add_child(medics)
	medics.player = player
	medics.set_process(false)
	var person := Person.new()
	map.add_child(person)
	person.setup(1)
	person.global_position = at
	var hurt := Reaction.new(person, 1)
	hurt.height = map.height_at
	hurt.mood = Reaction.Mood.DOWN
	medics.folk.append(hurt)
	var scene := AccidentScene.new()
	map.add_child(scene)
	scene.town = town
	town._map = map
	scene.passers = passers
	scene.medics = medics
	scene.player = player
	scene.streets = func() -> Traffic: return traffic
	for one: Node in [scene, passers, town]:
		one.set_process(false)
	await physics_steps(3)
	var said: Array[String] = []
	scene.tells.connect(func(words: String) -> void: said.append(words))
	var films: int = 0
	var close: float = INF
	for n: int in 1400:
		passers.around.begin(0.05)
		passers._process(0.05)
		scene._process(0.05)
		if scene.news != null:
			scene.news._process(0.05)
		if n % 5 == 0:
			await tree.physics_frame
		for walker: Passers.Passer in passers.walkers:
			if walker.looks and not walker.goes and walker.real >= 0 and passers._films.has(walker.real):
				films += int((passers._films[walker.real] as FilmHands).films)
			if walker.looks and not walker.goes:
				close = minf(close, map.to_global(walker.at).distance_to(at))
	print("  %d came, %d in the road, filmed %d steps, news %s, said %s" % [passers.onlookers(), passers.onlookers_in_road().size(), films, scene.news != null, said])
	check(passers.onlookers() >= 8, "only %d came to look" % passers.onlookers())
	check(films > 0, "nobody films")
	check(close > 2.4, "somebody stands on the one who is hurt: %.1f m" % close)
	check(not traffic.standing.is_empty(), "the traffic knows nothing of it")
	check(scene.news != null and scene.news.is_filming(), "no reporter")
	check(said.size() > 0, "the reporter says nothing")
	# The way of the medics.
	passers.make_way(at + Vector3(12.0, 0.0, 0.0), at, AccidentScene.LANE)
	for n: int in 100:
		passers._process(0.05)
	var in_way: int = 0
	for walker: Passers.Passer in passers.walkers:
		var off: Vector3 = map.to_global(walker.stands) - at if walker.looks else Vector3.INF
		in_way += int(walker.looks and off.x > 0.0 and off.x < 12.0 and absf(off.z) < AccidentScene.LANE - 0.1)
	check(in_way <= 1, "%d still stand in the way" % in_way)
	# Taken away: they lose interest.
	medics.folk.clear()
	for n: int in 700:
		passers._process(0.05)
		scene._process(0.05)
	check(not scene.is_on() and passers.onlookers() == 0 and traffic.standing.is_empty(), "%d still look" % passers.onlookers())
	camera.free()
	traffic.free()
	player.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()
