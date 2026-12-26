extends TestCase
## The pier of Kisumu is alive: people walk its whole length, talk, and carry loads that fall when they are frightened.


func test_the_pier_is_alive_and_the_story_has_room() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(4)
	var all: Passers = lake.passers
	all.dress(true)
	all.gather(lake.walker.global_position, true)
	var on: Array = all.walkers.filter(func(one: Passers.Passer) -> bool: return one.way >= all._pier_from)
	var talk: Array = on.filter(func(one: Passers.Passer) -> bool: return one.chat != null)
	var loaded: Array = on.filter(func(one: Passers.Passer) -> bool: return one.carries != null)
	var longest: int = 0
	for n: int in range(all._pier_from, all.ways.size()):
		longest = maxi(longest, all.ways[n].size() * 2)
		for point: Vector3 in all.ways[n]:
			check(lake.map.water_depth(lake.map.to_global(point)) <= 0.0, "nobody walks on the water")
	print("  %d on the pier, %d talk, %d carry, the longest lane %d m" % [on.size(), talk.size(), loaded.size(), longest])
	check(longest > 60, "along the whole pier")
	check_between(float(on.size()), 25.0, 110.0, "people, but no crush")
	check(talk.size() >= 4, "some talk")
	check(loaded.size() >= 4, "some carry")
	for one: Passers.Passer in talk:
		check(Landings.may_stand(&"kisumu", one.stands, -0.05), "nobody stands where the story needs room")
	var porter: Passers.Passer = loaded[0]
	lake.walker.place(porter.at + Vector3(2.0, 0.1, 2.0), Vector3.FORWARD)
	var camera := Camera3D.new()
	lake.add_child(camera)
	camera.make_current()
	for i: int in 200:
		camera.global_position = porter.at + Vector3(2.5, 1.6, 2.5)
		await tree.process_frame
		if porter.real >= 0:
			break
	check(porter.real >= 0, "close by the porter is somebody")
	if porter.real < 0:
		lake.free()
		return
	await tree.process_frame
	await tree.process_frame
	var who: Person = all._pool[porter.real]
	var hand: Vector3 = who.global_transform * who.joint("RightHand")
	var load_: Node3D = porter.carries
	print("  the hand is %.2f m from the load, which is %.2f m up" % [hand.distance_to(load_.global_position), load_.global_position.y - who.global_position.y])
	check(hand.distance_to(load_.global_position) < 0.55, "with a hand on it")
	check_between(load_.global_position.y - who.global_position.y, 1.3, 2.0, "on the shoulder or the head")
	all._reactions[porter.real].gunfire(who.global_position + Vector3(6.0, 0.0, 0.0))
	for i: int in 120:
		camera.global_position = porter.at + Vector3(2.5, 1.6, 2.5)
		await tree.process_frame
	check(porter.carries == null, "a shot, and it is let go")
	check(load_.global_position.y < who.global_position.y + 0.4, "it lies on the ground")
	lake.free()
