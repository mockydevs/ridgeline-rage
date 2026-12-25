extends TestCase
## The people on the pavements of a town.


func test_they_keep_to_the_pavements_and_come_alive_close_by() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var passers := Passers.new()
	map.add_child(passers)
	passers.setup(map, map.get_node(^"Yards") as TownYards)
	passers.around = Commotion.new()
	passers.dress(true)
	check(passers.ways.size() > 100, "only %d ways" % passers.ways.size())
	var camera := Camera3D.new()
	tree.root.add_child(camera)
	camera.global_position = Vector3(57.0, map.height_at(Vector3(57.0, 0.0, 196.0)) + 1.7, 196.0)
	camera.make_current()
	passers.gather(camera.global_position, true)
	check(passers.walkers.size() > 60, "only %d people" % passers.walkers.size())
	# A minute and a half, with the viewer beside one of them for a while.
	var real: int = 0
	var furthest: float = 0.0
	for n: int in 1800:
		if n % 300 == 100:
			var beside: Passers.Passer = passers.walkers[n % passers.walkers.size()]
			camera.global_position = map.to_global(beside.at) + Vector3(3.0, 1.7, 3.0)
		var before: Dictionary = {}
		for walker: Passers.Passer in passers.walkers:
			before[walker] = walker.at
		passers.around.begin(0.05)
		passers._process(0.05)
		var now: int = 0
		for walker: Passers.Passer in passers.walkers:
			now += int(walker.real >= 0)
			if n % 40 == 0:
				check(map.road_clearance(walker.at) > -0.3, "somebody in the road at %s" % walker.at)
		for walker: Passers.Passer in passers.walkers:
			if before.has(walker):
				furthest = maxf(furthest, (before[walker] as Vector3).distance_to(walker.at))
		real = maxi(real, now)
	check(real > 0, "nobody ever becomes real")
	check(furthest < 1.2, "somebody jumps %.2f m" % furthest)
	check(passers.walkers.size() <= Passers.MOST, "%d people" % passers.walkers.size())
	camera.free()
	map.free()


func test_a_picture_of_a_walk_is_like_the_walk() -> void:
	for called: String in Passers.LOOKS:
		var shape: WalkShape = WalkShape.of(called)
		check(shape != null and shape.colours.has(called) and shape.pictures.has(called), "%s has no walk: run bake_walks.gd" % called)
		check(shape.stride > 1.0 and shape.stride < 1.8, "%s steps %.2f m" % [called, shape.stride])
		var person := Person.new()
		tree.root.add_child(person)
		person.setup_as(called)
		var tall: float = 0.0
		var picture: Image = shape.places.get_image()
		for column: int in picture.get_width():
			tall = maxf(tall, picture.get_pixel(column, 0).g)
		var head: float = person.joint("Head").y
		# In the middle of a step everybody is a few centimetres lower.
		check(tall > head + 0.05 and tall < head + 0.34, "%s is %.2f m, the head at %.2f: run bake_walks.gd again" % [called, tall, head])
		person.free()
