extends TestCase
## Mama Akinyi's tables by the pier: one sits down to fish and ugali, eats with the right hand and gets up.


func test_somebody_sits_down_eats_up_and_leaves() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(4)
	var here := lake.map.get_node_or_null(^"EatingPlace") as EatingPlace
	check(here != null, "there is one in Kisumu")
	if here == null:
		lake.free()
		return
	# Level ground under all of it, and nobody else in it.
	for at: Vector3 in [EatingPlace.STOVE, EatingPlace.COOK, EatingPlace.WASH, Vector3(2.25, 0.0, 1.45), Vector3(-2.25, 0.0, -1.45), Vector3(3.9, 0.0, 0.2)]:
		var place: Vector3 = here.global_transform * at
		check(absf(lake.map.height_at(place) - here.global_position.y) < 0.12, "level at %s: %.2f" % [at, lake.map.height_at(place) - here.global_position.y])
	for person: Person in lake.folk.people:
		check(not EatingPlace.takes(&"kisumu", person.global_position, 0.3), "the folk stand elsewhere")
	var passers: Passers = lake.passers
	for way: PackedVector3Array in passers.ways:
		for at: Vector3 in way:
			check(not EatingPlace.takes(&"kisumu", lake.map.to_global(at)), "nobody's way goes through the tables: %s" % at)
	for way: Array in [[Vector2(-789.5, 467.5), Vector2(-858.0, 456.0)]]:
		for table: float in [-2.45, 0.0, 2.45, 3.9]:
			var edge: Vector3 = here.global_transform * Vector3(table, 0.0, -1.55)
			check(Geometry2D.get_closest_point_to_segment(Vector2(edge.x, edge.z), way[0], way[1]).distance_to(Vector2(edge.x, edge.z)) > 1.2, "the way to the pier head stays free")
	var drive: Array = Landings.ALL[&"kisumu"]["drive"]
	for i: int in drive.size() - 1:
		for step: int in 41:
			var middle: Vector2 = (drive[i] as Vector2).lerp(drive[i + 1], step / 40.0)
			check(not EatingPlace.takes(&"kisumu", Vector3(middle.x, 0.0, middle.y), Landings.DRIVE), "cars get by at %s" % middle)
	here.keep_free(1)
	check(here.has_seat(), "a seat is free")
	var seat: Transform3D = here.seat()
	var walker: Walker = lake.walker
	walker.place(seat.origin + seat.basis.z * 0.8 + Vector3.UP * 0.05, -seat.basis.z)
	var emptied: Array[Person] = []
	here.plate_empty.connect(func(who: Person) -> void: emptied.append(who))
	here.sit_down(walker.person, &"tilapia")
	check(walker.person.sitting and here.seat().origin.distance_to(seat.origin) > 0.3, "it is theirs now")
	var nearest: float = INF
	var deepest: float = INF
	var frames: int = 0
	var diner: Diner = Diner.of(walker.person)
	var at: Vector3 = walker.global_position
	while emptied.is_empty() and frames < 4000:
		await tree.process_frame
		frames += 1
		if diner.time > 1.0 and diner._ends < 0.0:
			var hand: Vector3 = walker.person.joint("RightHand")
			deepest = minf(deepest, hand.y)
			nearest = minf(nearest, diner.gap)
	print("  a plate takes %.1f s; the food to the mouth %.3f m, lowest %.2f m" % [diner.time, nearest, deepest])
	check(emptied == ([walker.person] as Array[Person]), "the plate is empty")
	check(absf(diner.time - EatingPlace.PLATE) < 0.8, "in the time that is promised")
	check(nearest < 0.03, "the food goes to the mouth")
	check(deepest > Diner.TABLE + 0.01, "no hand goes through the table")
	check(walker.global_position.distance_to(at) < 0.15, "they stay on the bench")
	here.get_up(walker.person)
	await physics_steps(10)
	check(here.shown() in [0, here.guests.size() + 1], "its people are counted")
	check(not walker.person.sitting and Diner.of(walker.person) == null, "up again")
	check(here.seat().origin.distance_to(seat.origin) < 0.01, "and the seat is free")
	here.keep_free(8)
	check(here.guests.is_empty() and here._whose.count(null) == 8, "guests leave when seats are wanted")
	lake._load_place(&"mbita")
	check(lake.map.get_node_or_null(^"EatingPlace") == null, "none where none belongs")
	lake.free()


func test_a_whole_fish_is_not_eaten_out_of_the_hand() -> void:
	check(Food.fried_fish().get_aabb().size.x > 0.22, "whole on the plate")
	var last: float = INF
	for gone: int in Food.MOUTHFULS + 1:
		var high: float = _above(Food.table_meal(&"tilapia", gone))
		check(high <= last + 0.0005, "less on the plate after %d mouthfuls: %.4f" % [gone, high])
		check(Food.table_meal(&"omena", gone) != null, "small fish too")
		last = high
	check(last < _above(Food.table_meal(&"tilapia", 0)) * 0.75, "the flesh comes off the bones")
	check(Food.heap(&"tilapia", 0).get_aabb().size.x < 0.17, "to take away it is in pieces")


## How high the middle of it is, on average.
func _above(mesh: Mesh) -> float:
	var sum: float = 0.0
	var count: int = 0
	for point: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		point -= Food.FISH_PLATE + Vector3(0.0, 0.006, -0.018)
		if point.x > -0.04 and point.x < 0.05 and absf(point.z) < 0.02 and point.y > 0.010:
			sum += point.y
			count += 1
	return sum / maxi(count, 1)
