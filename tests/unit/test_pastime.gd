extends TestCase
## People who stand about do what people do who wait, and stop at once when something happens.


func _person() -> Person:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup_as("man3")
	person.motion.starts(4.0)
	person.set_process(false)
	return person


func test_the_hand_goes_to_the_face_and_the_feet_stay() -> void:
	var person: Person = _person()
	person.pose(1.0 / 60.0)
	var left: Vector3 = person.joint("LeftFoot")
	person.motion.pastime.allowed = true
	person.motion.pastime._begin(&"wait_watch")
	var highest: float = -INF
	var rate: float = 0.0
	var slid: float = 0.0
	var was: Vector3 = person.joint("LeftHand")
	for i: int in 420:
		person.pose(1.0 / 60.0)
		var hand: Vector3 = person.joint("LeftHand")
		highest = maxf(highest, hand.y)
		rate = maxf(rate, hand.distance_to(was) * 60.0)
		was = hand
		if person.motion.stands_on(0):
			slid = maxf(slid, Vector2(person.joint("LeftFoot").x - left.x, person.joint("LeftFoot").z - left.z).length())
	print("  the watch comes up to %.2f m, at %.1f m/s at most, foot moved %.0f mm" % [highest, rate, slid * 1000.0])
	check(highest > 1.05, "the wrist with the watch is lifted")
	check(rate < 3.5, "calmly")
	check(slid < 0.2, "the feet only take their own small steps")
	check(person.motion.pastime.playing == &"", "and then it is over")
	check(was.y < 0.95, "the arm hangs again")
	person.free()


func test_everybody_does_something_now_and_then() -> void:
	var seen: Dictionary = {}
	var busy: float = 0.0
	for n: int in 6:
		var one := Pastime.new()
		one.starts(n)
		one.allowed = true
		for i: int in 1800: # three minutes
			one.step(0.1, true)
			if one.playing != &"":
				seen[one.playing] = true
				busy += 1.0 / 10800.0
	print("  busy %.0f %% of the time with %d kinds" % [busy * 100.0, seen.size()])
	check(seen.size() == Pastime.ALL.size(), "all of them are seen")
	check_between(busy, 0.3, 0.75, "not all the time")


func test_who_is_startled_or_walks_off_drops_it() -> void:
	var person: Person = _person()
	person.motion.pastime.allowed = true
	person.motion.pastime._begin(&"wait_road")
	for i: int in 240:
		person.pose(1.0 / 60.0)
	check_near(person.motion.pastime.weight, 1.0, 0.01, "in the middle of it")
	person.motion.watch = Vector3(5.0, 1.0, -5.0)
	for i: int in 24:
		person.pose(1.0 / 60.0)
	check_near(person.motion.pastime.weight, 0.0, 0.01, "the hands are free within half a second")
	person.motion.watch = Vector3.INF
	person.motion.pastime._begin(&"wait_road")
	for i: int in 120:
		person.pose(1.0 / 60.0)
	person.gait = 1.4
	for i: int in 30:
		person.pose(1.0 / 60.0)
	check_near(person.motion.pastime.weight, 0.0, 0.01, "nobody walks with a hand on the head")
	person.free()


func test_whoever_talks_keeps_the_hands_down() -> void:
	var person: Person = _person()
	person.motion.pastime.allowed = true
	person.motion.pastime._begin(&"wait_scratch")
	for i: int in 120:
		person.pose(1.0 / 60.0)
	FaceLife.of(person).say("Karibu")
	for i: int in 30:
		person.pose(1.0 / 60.0)
	check(person.motion.pastime.playing == &"", "the gesture ends")
	for i: int in 60:
		person.pose(1.0 / 60.0)
	check(person.motion.pastime.playing == &"", "and no new one begins")
	person.free()


func test_who_eats_does_not_scratch_the_head() -> void:
	var person: Person = _person()
	person.motion.pastime.allowed = true
	person.motion.pastime._begin(&"wait_scratch")
	for i: int in 90:
		person.pose(1.0 / 60.0)
	var snack: Snack = Snack.eat(person, &"orange")
	for i: int in 60:
		person.pose(1.0 / 60.0)
		snack._process(1.0 / 60.0)
	check(person.motion.pastime.playing == &"", "the gesture ends for the food")
	Snack.stop(person)
	person.free()


func test_no_arms_are_thrown_out_in_a_queue() -> void:
	var one := Pastime.new()
	one.cramped = true
	for n: int in 300:
		one._before = one._choose()
		check(one._before != &"wait_stretch", "no stretching among others")


func test_nobody_stands_in_a_wall() -> void:
	var town := LakeSession.new()
	town.sampling = false
	town.place = &"homa_bay"
	tree.root.add_child(town)
	await physics_steps(4)
	check(town.folk.people.size() >= 4, "people are about")
	var least: float = INF
	for person: Person in town.folk.people:
		var at := Vector2(person.global_position.x, person.global_position.z)
		for building: Dictionary in town.map.buildings():
			var ring: Array = building["shape"]
			for n: int in ring.size():
				var a := Vector2(ring[n][0], ring[n][1])
				var b := Vector2(ring[(n + 1) % ring.size()][0], ring[(n + 1) % ring.size()][1])
				least = minf(least, Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at))
	print("  nearest wall %.1f m" % least)
	check(least > 1.1, "with room for the arms")
	var space: PhysicsDirectSpaceState3D = town.map.get_world_3d().direct_space_state
	for person: Person in town.folk.people + town.town.people:
		if not person.visible:
			continue # a spare one, of a place with fewer to do
		var at: Vector3 = person.global_position
		var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 2.0, 1))
		check(not hit.is_empty() and absf(hit["position"].y - at.y) < 0.06, "%s at %s stands on the ground, not in it: %s" % [person.name, at, [] if hit.is_empty() else [hit["position"].y, hit["collider"].name]])
	town.free()
