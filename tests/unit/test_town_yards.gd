extends TestCase

## The yards of a lake town: nothing stands in a house, on a street or in the water, the landing
## stays open, and the town is the same every time.


func test_everything_stands_where_it_may() -> void:
	for id: StringName in [&"homa_bay", &"mbita"]:
		var map := CityMap.new(id)
		tree.root.add_child(map)
		map.show_blocks()
		var yards: TownYards = map.get_node("Yards")
		var stand: Vector3 = Landings.ALL[id]["stand"]
		var count: int = 0
		var wrong: int = 0
		for kind: StringName in yards._trees:
			for at: Transform3D in yards.plants.instances(kind):
				var here := Vector2(at.origin.x, at.origin.z)
				count += 1
				if map.street_clearance(at.origin) < 0.0 or map.water_depth(at.origin) > 0.0 or here.distance_to(Vector2(stand.x, stand.z)) < 30.0:
					wrong += 1
				for index: int in yards._rings.size():
					if yards._boxes[index].has_point(here) and Geometry2D.is_point_in_polygon(here, yards._rings[index]):
						wrong += 1
		check(count > 800, "%s has %d plants" % [id, count])
		check(wrong == 0, "%s: %d of %d plants stand in the way" % [id, wrong, count])
		var again := TownYards.new()
		tree.root.add_child(again)
		again.setup(map)
		check(again.plants.instances(&"banana") == yards.plants.instances(&"banana"), "%s is the same every time" % id)
		again.free()
		map.get_parent().remove_child(map) # waits for its threads, or it is locked
		map.free()


func test_stalls_and_people_have_room() -> void:
	var map := CityMap.new(&"mbita")
	tree.root.add_child(map)
	map.show_blocks()
	var yards: TownYards = map.get_node("Yards")
	var shops: int = yards.stalls.size()
	yards.open_market(Landings.ALL[&"mbita"]["way"], PackedVector3Array())
	check(shops > 40, "stalls at the shops: %d" % shops)
	check(yards.stalls.size() - shops >= 3, "stalls at the landing: %d" % (yards.stalls.size() - shops))
	var wrong: int = 0
	for post: Dictionary in yards.posts:
		var at: Vector3 = post["at"]
		if map.water_depth(at) > 0.0 or map.street_clearance(at) < -0.1 or absf(at.y - map.height_at(at)) > 3.0:
			wrong += 1
		for index: int in yards._rings.size():
			if yards._boxes[index].has_point(Vector2(at.x, at.z)) and Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), yards._rings[index]):
				wrong += 1
	check(wrong == 0, "%d of %d people stand in the way" % [wrong, yards.posts.size()])
	var life := TownLife.new()
	map.add_child(life)
	life.setup(map, yards.posts)
	var eye: Vector3 = yards.stalls[0].origin
	life.gather(eye)
	for person: Person in life.people:
		check(not person.visible or person.global_position.distance_to(eye) > TownLife.UNSEEN, "nobody appears close by")
	life.gather(eye, true)
	var out: int = 0
	for person: Person in life.people:
		out += int(person.visible)
	check(out > 3, "people are about: %d" % out)
	life.gather(eye + Vector3(5000.0, 0.0, 0.0))
	for person: Person in life.people:
		check(not person.visible, "and gone when one is far away")
	# Whoever walks gets there and turns back, on the ground all the way.
	for index: int in yards.posts.size():
		if yards.posts[index].has("to"):
			life._take(0, index)
			break
	var start: Vector3 = life.people[0].global_position
	var far: float = 0.0
	for step: int in 60 * 6:
		life._live(0, 1.0 / 60.0, start + Vector3(500.0, 0.0, 0.0))
		far = maxf(far, life.people[0].global_position.distance_to(start))
		if step % 30 == 0:
			check_near(life.people[0].global_position.y, map.height_at(life.people[0].global_position), 0.05, "feet on the ground")
	check(far > 3.0, "walked %.1f m in 6 s" % far)
	# A seller who is frightened runs, keeps out of the lake, and comes back behind the table.
	var tried: int = 0
	for index: int in yards.posts.size():
		if not yards.posts[index].has("stall") or tried >= 4:
			continue
		tried += 1
		life._take(0, index)
		var post: Dictionary = yards.posts[index]
		check_near(post["at"].y, map.height_at(post["at"]), 0.06, "a seller stands on the ground")
		life.reactions[0].frighten(post["at"] + post["face"] * 3.0, 3.0)
		far = 0.0
		var wet: float = 0.0
		var through: int = 0
		var stands: Transform3D = yards.stalls[post["stall"]]
		for step: int in 60 * 60:
			life.around.begin(1.0 / 60.0)
			life._live(0, 1.0 / 60.0, start + Vector3(500.0, 0.0, 0.0))
			var at: Vector3 = life.people[0].global_position
			far = maxf(far, at.distance_to(post["at"]))
			wet = maxf(wet, map.water_depth(at))
			var inside: Vector3 = stands.affine_inverse() * at
			through += int(absf(inside.x) < 1.0 and absf(inside.z) < 0.4)
			if step > 600 and life.reactions[0].is_calm() and at.distance_to(post["at"]) < 0.36:
				break
		check(far > 5.0, "ran %.1f m" % far)
		check(wet < 0.3, "not into the lake: %.2f m" % wet)
		check(through == 0, "not through the table: %d steps" % through)
		check(life.people[0].global_position.distance_to(post["at"]) < 0.4, "back at the stall: %.1f m off" % life.people[0].global_position.distance_to(post["at"]))
		for step: int in 180:
			life.around.begin(1.0 / 60.0)
			life._live(0, 1.0 / 60.0, start + Vector3(500.0, 0.0, 0.0))
		check(absf(angle_difference(life.people[0].rotation.y, TownLife._heading(post["face"]))) < 0.2, "and turned to the customers")
	check(tried == 4, "stalls to try: %d" % tried)
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


func test_grass_grows_only_on_open_ground() -> void:
	var map := CityMap.new(&"homa_bay")
	tree.root.add_child(map)
	map.show_blocks()
	var grass: TownGrass = map.get_node("Grass")
	var yards: TownYards = map.get_node("Yards")
	var count: int = 0
	var wrong: int = 0
	for x: int in range(-20, 20):
		for z: int in range(-20, 20):
			for list: Array in grass.tufts_of(Vector2i(x, z)):
				for tuft: Transform3D in list:
					var at := Vector2(tuft.origin.x, tuft.origin.z)
					count += 1
					if map.street_clearance(tuft.origin) < 0.5 or map.water_depth(tuft.origin) > 0.0 or yards._in_yard(at):
						wrong += 1
	check(count > 2000, "tufts: %d" % count)
	check(wrong == 0, "%d of %d tufts stand in the way" % [wrong, count])
	check(str(grass.tufts_of(Vector2i(3, 4))) == str(grass.tufts_of(Vector2i(3, 4))), "the same every time")
	# What lies behind is cleared away.
	grass.follow(Vector3.ZERO, true)
	grass.follow(Vector3(400.0, 0.0, 0.0), true)
	for cell: Vector2i in grass._shown:
		check(Vector2(cell - Vector2i(50, 0)).length() < TownGrass.REACH + 2.0, "only near the eye")
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()
