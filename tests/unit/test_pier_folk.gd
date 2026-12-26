extends TestCase
## Those one can talk to on the pier have a reason to stand there, and notice who comes near.


func test_everybody_has_a_reason_to_be_there() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(4)
	var folk: Townsfolk = lake.folk
	var talk: int = 0
	var sit: int = 0
	var phones: int = 0
	for n: int in folk.people.size():
		var spot: Townsfolk.Spot = folk._spots[n]
		talk += int(spot.group >= 0)
		sit += int(spot.seat > 0.0)
		phones += int(spot.does >= 0)
		check(Landings.may_stand(&"kisumu", spot.at, -0.1), "room for the story at %s" % spot.at)
	print("  %d people: %d talk, %d sit, %d with a telephone" % [folk.people.size(), talk, sit, phones])
	check(folk.people.size() >= 9 and talk >= 5 and sit >= 1 and phones == 2, "groups, one who sits, two with telephones")
	# Nobody minds a stranger far off; close by they look, and one can talk to them.
	var one: Person = folk.people[0]
	var away: Vector3 = one.global_position + Vector3(9.0, 0.05, 0.0)
	lake.walker.place(away, Vector3.LEFT)
	for i: int in 30:
		await tree.process_frame
	check(one.motion.watch.distance_to(lake.walker.global_position) > 3.0, "nobody stares from afar")
	var beside: Vector3 = one.global_position + one.global_basis.z * 1.5
	lake.walker.place(beside + Vector3.UP * 0.05, -one.global_basis.z)
	for i: int in 10:
		await tree.process_frame
	check(one.motion.watch.distance_to(lake.walker.global_position) < 2.0, "they look at who comes near")
	check(lake.offer()[0] == &"talk", "and can be spoken to")
	folk.gunfire(one.global_position + Vector3(8.0, 0.0, 0.0))
	for n: int in folk.people.size():
		check(not folk.people[n].sitting, "nobody stays sitting when there are shots")
	lake.free()


## A vehicle comes straight at each of them: they look round, get out of its way and go back afterwards.
func test_they_step_aside_from_a_vehicle_and_come_back() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(4)
	var folk: Townsfolk = lake.folk
	folk.around = Commotion.new()
	folk.set_process(false)
	for pace: float in [2.5, 7.0]:
		for n: int in folk.people.size():
			var person: Person = folk.people[n]
			if person.sitting:
				continue
			var home: Vector3 = folk._spots[n].at
			var way: Vector3 = person.global_basis.z.rotated(Vector3.UP, 0.9 * n)
			var least: float = INF
			var looks: bool = false
			for i: int in int(34.0 / pace * 60.0) + 420:
				var at: Vector3 = home + way * (pace * i / 60.0 - 17.0)
				folk.around.begin(1.0 / 60.0)
				if at.distance_to(home) < 17.5:
					folk.around.add(1, at, way * pace, way, Vector2(0.38, 1.0))
				folk._process(1.0 / 60.0)
				var off: Vector3 = person.global_position - at
				if absf(off.dot(way)) < 1.0:
					least = minf(least, absf(off.dot(way.cross(Vector3.UP))) - 0.38)
				looks = looks or person.motion.watch.distance_to(at) < 2.0
			check(looks, "%d looks at what comes" % n)
			check(least > 0.15, "%d is out of the way at %.1f m/s: %.2f m" % [n, pace, least])
			check(person.global_position.distance_to(home) < 0.2, "%d is back: %.2f m" % [n, person.global_position.distance_to(home)])
			check(absf(angle_difference(person.rotation.y, folk._spots[n].face)) < 0.2, "%d stands as before" % n)
	lake.free()


func test_the_arms_change_and_stay_out_of_the_body() -> void:
	for called: String in ["man3_c", "man6", "woman3", "woman4_c"]:
		var who := Person.new()
		tree.root.add_child(who)
		who.setup_as(called)
		who.set_process(false)
		var arms: StandHands = StandHands.give(who, 5)
		arms.set_process(false)
		arms.stands = true
		var seen: Dictionary = {}
		var quickest: float = 0.0
		var was: Vector3 = who.joint("RightHand")
		for i: int in 3600: # two minutes
			who.pose(1.0 / 30.0)
			arms._process(1.0 / 30.0)
			var hand: Vector3 = who.joint("RightHand")
			if i > 1:
				quickest = maxf(quickest, hand.distance_to(was) * 30.0)
			was = hand
			if arms._weight[1] >= 1.0:
				seen[arms._shown] = true
				if arms._shown == StandHands.Way.CROSSED:
					check(hand.z < -arms._depth(), "the arm lies before the chest of %s" % called)
		print("  %s: %d ways, the hand at most %.1f m/s" % [called, seen.size(), quickest])
		check(seen.size() >= 2, "more than one way")
		check(quickest < 3.0, "calmly")
		arms.stands = false
		for i: int in 60:
			who.pose(1.0 / 30.0)
			arms._process(1.0 / 30.0)
		check(who.joint("RightHand").y < 1.05, "the arm hangs again")
		who.free()
