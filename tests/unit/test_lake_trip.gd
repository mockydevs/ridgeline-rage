extends TestCase
## Kisumu's pier, the boats there and the way over the lake, played through LakeSession's own wishes.

static var lake: LakeSession


func _lake() -> LakeSession:
	if not is_instance_valid(lake):
		lake = LakeSession.new()
		lake.sampling = false
		tree.root.add_child(lake)
		share(lake)
		await physics_steps(10)
	return lake


func _until(done: Callable, seconds: float) -> bool:
	for n: int in int(seconds * 4.0):
		if done.call():
			return true
		await physics_steps(30)
	return done.call()


func test_people_stand_on_the_ground_and_sit_on_the_bench() -> void:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup(3)
	for gait: float in [0.0, 1.9, 5.2]:
		person.gait = gait
		for n: int in 20:
			person.pose(0.05)
			var low: float = minf(person.joint("LeftFoot").y, person.joint("RightFoot").y)
			check_near(low, person.ankle, 0.005, "a foot on the ground at %.1f m/s" % gait)
	check(person.joint("LeftHand").y < person.joint("Chest").y, "arms hang down")
	person.gait = 0.0
	person.sitting = true
	person.seat = 0.4
	person.pose(0.1)
	check_near(person.joint("Hips").y, 0.5, 0.02, "sits on the bench")
	check(person.joint("LeftLowerLeg").z < -0.25, "knees to the front")
	person.free()


func test_walks_on_the_pier_and_not_through_it() -> void:
	var l: LakeSession = await _lake()
	var from: Vector3 = l.walker.global_position
	check_near(from.y, CityMap.DECK, 0.05, "stands on the pier")
	l.wish.move = Vector2(0.0, 1.0)
	await physics_steps(360)
	l.wish.move = Vector2.ZERO
	check_between(l.walker.global_position.distance_to(from), 4.0, 7.0, "walked, m")
	check_near(l.walker.global_position.y, CityMap.DECK, 0.05, "still on it")
	check(not l.walker.person.sitting, "on foot")


func test_falls_in_swims_and_climbs_out() -> void:
	var l: LakeSession = await _lake()
	l.life.process_mode = Node.PROCESS_MODE_DISABLED
	l.walker.place(Vector3(-866.0, 0.8, 434.0), Vector3.FORWARD)
	await physics_steps(240)
	check(l.walker.swimming, "swims")
	check_near(l.walker.global_position.y, Walker.FLOAT, 0.1, "at the surface")
	l._yaw = PI
	l.wish.move = Vector2(0.0, 1.0)
	check(await _until(func() -> bool: return not l.offer().is_empty() and l.offer()[0] == &"climb", 14.0), "can climb out, at %s" % l.walker.global_position)
	l.wish.move = Vector2.ZERO
	l.wish.act = true
	await physics_steps(60)
	check_near(l.walker.global_position.y, CityMap.DECK, 0.08, "stands on the pier")
	l.life.process_mode = Node.PROCESS_MODE_INHERIT


func test_crocodile_bites_and_lets_go_when_hit() -> void:
	var l: LakeSession = await _lake()
	var crocodile: Beast = l.life.beasts.filter(func(b: Beast) -> bool: return b.kind == &"crocodile")[0]
	l.vitals.restore()
	l.walker.place(crocodile.home + Vector3(6.0, Walker.FLOAT, 0.0), Vector3.FORWARD)
	check(await _until(func() -> bool: return l.holder != null, 25.0), "is caught when it stays")
	check(l.vitals.health < 100.0 and l.walker.held, "is hurt and held: %.0f" % l.vitals.health)
	for n: int in LakeSession.BLOWS:
		l.wish.hit = true
		await physics_steps(3)
	check(l.holder == null and not l.walker.held, "is let go after %d blows" % LakeSession.BLOWS)
	l._stand_on_pier()
	await physics_steps(30)
	check(not l.in_the_water(), "back on the pier")


func test_who_does_not_fight_is_fished_out() -> void:
	var l: LakeSession = await _lake()
	l.vitals.restore()
	l.money = 500
	var beast: Beast = l.life.beasts[0]
	for other: Beast in l.life.beasts:
		other.repel()
	beast.state = Beast.State.HUNT
	beast._left = 20.0
	l.walker.place(beast.global_position + Vector3(5.0, 0.0, 0.0) + Vector3.UP * Walker.FLOAT, Vector3.FORWARD)
	check(await _until(func() -> bool: return l.money == 500 - LakeSession.CARE, 30.0), "health runs out; now %.0f" % l.vitals.health)
	check(await _until(func() -> bool: return l.mode == LakeSession.Mode.WALK, 10.0), "wakes up")
	check(l.vitals.health == 100.0 and l.walker.global_position.y > 0.9, "whole again, on the pier")


func test_hippo_throws_the_driver_out() -> void:
	var l: LakeSession = await _lake()
	var hippo: Beast = l.life.beasts[0]
	l._board_hire()
	l.hire.place(Transform3D(Basis.IDENTITY, Vector3(hippo.global_position.x + 5.0, -0.16, hippo.global_position.z)))
	check(await _until(func() -> bool: return l._rams >= 1, 25.0), "the boat is rammed")
	# The blow pushes the boat out of its reach; whoever comes back is hit again.
	await physics_steps(120 * 16)
	l.hire.place(Transform3D(Basis.IDENTITY, Vector3(hippo.global_position.x + 5.0, -0.16, hippo.global_position.z)))
	check(await _until(func() -> bool: return l.mode == LakeSession.Mode.WALK, 25.0), "and at the second time the driver falls out")
	check(l.in_the_water(), "into the lake")
	l._moor(l.hire, "hire")
	l._stand_on_pier()
	l.aboard = false
	l._gather_fares()


func test_piers_have_deep_water_and_no_earth_on_them() -> void:
	for id: StringName in Landings.ids():
		var map: CityMap = (await _lake()).map if id == &"kisumu" else CityMap.new(id)
		if id != &"kisumu":
			tree.root.add_child(map)
			map.position = Vector3(5000.0, 0.0, 0.0)
		var by: Vector3 = map.global_position
		for berth: String in ["hire", "taxi"]:
			var at: Transform3D = Landings.berth(id, berth)
			for along: float in [-3.6, 0.0, 3.6]:
				check(map.water_depth(by + at * Vector3(0.0, 0.0, along)) > 1.0, "%s: deep at the %s berth" % [id, berth])
		for spot: String in ["stand", "waiting"]:
			var at: Vector3 = Landings.ALL[id][spot]
			check_near(map.height_at(by + at), CityMap.DECK, 0.02, "%s: %s is on the pier" % [id, spot])
			check(map._land(at.x, at.z) < CityMap.DECK - 0.1, "%s: no earth through the pier at %s" % [id, spot])
		for ground: Array in LakeLife.GROUNDS[id]:
			check(map.water_depth(by + ground[1]) > 1.0, "%s: %s lives in water" % [id, ground[0]])
			for berth: String in ["hire", "taxi"]:
				check((Landings.berth(id, berth).origin - ground[1]).length() > float(ground[2]) + 11.0, "%s: %s keeps off the berth" % [id, ground[0]])
		var way: PackedVector3Array = Landings.route(id)
		for i: int in range(1, way.size()):
			for part: int in 20:
				var at: Vector3 = way[i - 1].lerp(way[i], part / 20.0)
				check(map.water_depth(by + at) > 1.0, "%s: the way out is water at %s" % [id, at])
		if id != &"kisumu":
			map.free()


func test_the_whole_trip() -> void:
	var l: LakeSession = await _lake()
	var had: int = l.money
	l.fares_to = &"homa_bay"
	var side: Vector3 = l.hire.global_position
	l.walker.place(Vector3(-840.0, 1.15, 464.6), Vector3.FORWARD)
	await physics_steps(5)
	check(l.offer().size() == 2 and l.offer()[0] == &"drive", "the boat is offered: %s" % [l.offer()])
	l.wish.act = true
	await physics_steps(5)
	check(l.mode == LakeSession.Mode.DRIVE and l.aboard, "drives with passengers")
	var seats: Dictionary = {}
	for node: Node in (l._models[l.hire] as Node3D).get_children():
		if node is Person:
			seats[(node as Person).position.snappedf(0.1)] = true
	check(seats.size() == 4, "everybody has a seat of their own: %s" % [seats.keys()])
	check(l.hire.global_position.distance_to(side) < 1.0, "from its berth")
	# Out by the way the taxi takes, then to the west where the open lake is.
	var way: PackedVector3Array = [Vector3(-862, 0, 482), Vector3(-905, 0, 468), Vector3(-1010, 0, 440)]
	var pilot := BoatPilot.new(way, false)
	var reached: bool = false
	for n: int in 2400:
		pilot.steer(l.hire)
		l.wish.move = Vector2(l.hire.steer, l.hire.throttle)
		await physics_steps(4)
		if not l.choices.is_empty():
			reached = true
			break
	check(reached, "reaches the open lake, now at %s" % l.hire.global_position)
	check(l.choices.has(&"homa_bay") and l.choices.has(&"mbita"), "two places are offered")
	l.wish.pick = l.choices.find(&"homa_bay") + 1
	await physics_steps(3)
	check(await _until(func() -> bool: return l.place == &"homa_bay" and l.mode == LakeSession.Mode.DRIVE, 20.0), "comes to Homa Bay")
	var home: PackedVector3Array = Landings.route(&"homa_bay")
	home.reverse()
	home.remove_at(0)
	home.append(Vector3(4.0, 0.0, -322.0))
	pilot = BoatPilot.new(home, true)
	var docked: bool = false
	for n: int in 3000:
		pilot.steer(l.hire)
		l.wish.move = Vector2(l.hire.steer, l.hire.throttle)
		await physics_steps(4)
		if not l.offer().is_empty() and l.offer()[0] == &"dock":
			docked = true
			break
	check(docked, "can tie up, at %s" % l.hire.global_position)
	l.wish.move = Vector2.ZERO
	l.wish.act = true
	await physics_steps(20)
	check(l.mode == LakeSession.Mode.WALK and not l.aboard, "is ashore")
	check(l.money == had + Landings.fare(&"kisumu", &"homa_bay") * 3, "the passengers paid: %d" % l.money)
	check_near(l.walker.global_position.y, CityMap.DECK, 0.05, "on Homa Bay's pier")


func test_the_taxi_goes_by_itself() -> void:
	var l: LakeSession = await _lake()
	l.money = 1000
	var from: StringName = l.place
	var to: StringName = &"mbita" if from != &"mbita" else &"kisumu"
	l.walker.place(Landings.ALL[from]["taxi"] + Vector3(0.0, 1.2, 0.0) + (Landings.ALL[from]["way"] as Vector3).cross(Vector3.UP) * -3.0, Vector3.FORWARD)
	await physics_steps(5)
	l.wish.act = true
	await physics_steps(3)
	check(not l.choices.is_empty(), "the boatman asks where to")
	l.wish.pick = l.choices.find(to) + 1
	await physics_steps(3)
	check(l.mode == LakeSession.Mode.RIDE, "sits in the taxi")
	check(l.money == 1000 - Landings.fare(from, to), "and has paid")
	check(await _until(func() -> bool: return l.place == to and l.mode == LakeSession.Mode.WALK, 260.0),
			"gets there without help; now %s at %s, point %d" % [l.place, l.taxi.global_position, l._pilot.next])
	check_near(l.walker.global_position.y, CityMap.DECK, 0.06, "and stands on the pier")
