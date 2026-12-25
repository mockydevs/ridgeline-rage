extends TestCase


func _fan() -> Acquaintance:
	var who := Acquaintance.new(3)
	who.liking = 40.0
	return who


func test_a_dance_is_asked_for() -> void:
	var talk := Conversation.new(_fan(), "Akinyi", &"man", true)
	check(talk.answers()[1] == "Ask for a dance", "offered in the club")
	talk.pick(2)
	check(talk.dancing and talk.over, "and danced")
	var shy := Acquaintance.new(3)
	shy.dances_at = 28.0
	talk = Conversation.new(shy, "Akinyi", &"man", true)
	var before: float = shy.liking
	talk.pick(2)
	check(not talk.dancing and not talk.over and shy.liking == before, "a no costs nothing")
	check(not "Ask for a dance" in talk.answers(), "and is not asked again")
	talk = Conversation.new(_fan(), "Akinyi", &"man")
	check(not "Ask for a dance" in talk.answers(), "not on the pier")


func test_steps_on_the_beat() -> void:
	var good := Dance.new(0)
	check(not good.press(0.0, 1), "not before it begins")
	for step: int in range(good.first, good.first + Dance.STEPS):
		check(good.press(0.05, step), "on the beat")
	check(good.score() == 1.0 and good.over(good.first + Dance.STEPS), "all of them")
	var wild := Dance.new(0)
	for n: int in 40:
		wild.press(0.3, wild.first + n % Dance.STEPS)
	check(wild.score() == 0.0, "hammering the key is not dancing")
	wild.press(0.0, wild.first)
	check(not wild.press(0.0, wild.first), "one step counts once")


func test_friends_dance_close_together() -> void:
	for rings: Array[Vector3] in [Club.CIRCLES, BeachClub.RINGS]:
		var places: Array[Vector4] = Club.in_rings(rings)
		check(places.size() == (Club.DANCING if rings == Club.CIRCLES else BeachClub.DANCERS), "as many as are said to dance: %d" % places.size())
		for one: Vector4 in places:
			var nearest: float = INF
			for other: Vector4 in places:
				if other != one:
					nearest = minf(nearest, Vector2(one.x - other.x, one.y - other.y).length())
			check(nearest > 0.45 and nearest < 0.9, "%.2f m to the next one" % nearest)


func test_in_and_out_of_the_club() -> void:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	l.place = &"kisumu"
	tree.root.add_child(l)
	await tree.physics_frame
	var door: Transform3D = LakeSession.club_door()
	l.walker.place(door * Vector3(0.0, 0.1, -1.6), door.basis.z)
	await _press(l, func() -> void: pass)
	l.nightlife = false
	check(l.offer()[0] == &"closed", "closed when nightlife is switched off")
	var plain := Conversation.new(_fan(), "A", &"man", false, true)
	check(not ("Ask them out" in plain.answers() or "Ask for the phone number" in plain.answers() or "Invite them for a boat ride" in plain.answers()), "and people are only talked to: %s" % plain.answers())
	l.nightlife = true
	check(l.offer()[0] == &"enter", "at the door")
	await _press(l, func() -> void: l.wish.act = true)
	await _until(l, func() -> bool: return l.club != null and l.mode == LakeSession.Mode.WALK)
	check(l.club != null and not l.map.visible and l.folk == l.club.folk, "inside")
	for n: int in 60:
		await tree.physics_frame
	check(absf(l.walker.global_position.y - LakeSession.CLUB_HIGH) < 0.1, "stands on the floor")
	l.walker.place(l.club.global_transform * (Club.BAR + Vector3(0.1, 0.05, 0.0)), Vector3.LEFT)
	await _press(l, func() -> void: l.wish.act = true)
	check(l.money == 200 - LakeSession.SODA, "a soda")
	# A dance with every step on the beat.
	l.known[l.folk.number(0)] = _fan()
	# From outside the ring of friends.
	var out: Vector3 = l.folk.people[0].global_position - l.club.global_transform * Vector3(Club.CIRCLES[0].x, 0.0, Club.CIRCLES[0].y)
	l.walker.place(l.folk.people[0].global_position + out.normalized() * 0.6 + Vector3.UP * 0.05, -out)
	await _press(l, func() -> void: l.wish.act = true)
	check(l.talk != null and not l.club.dancers[0].on, "stops to talk")
	await _press(l, func() -> void: l.wish.pick = 2)
	await _press(l, func() -> void: l.wish.act = true)
	check(l.mode == LakeSession.Mode.DANCE and l.walker.held, "dancing")
	var last: int = -1
	var frames: int = 0
	while l.mode == LakeSession.Mode.DANCE and frames < 4000:
		var now: Vector2 = l.club.off_step()
		if absf(now.x) < 0.05 and int(now.y) != last:
			last = int(now.y)
			l.wish.act = true
		await tree.physics_frame
		await tree.process_frame
		frames += 1
	check(l.mode == LakeSession.Mode.WALK and not l.walker.held and l.dance == null, "free again")
	check(l._acquaintance(0).liking > 50.0, "they liked it")
	check(l.club.dancers[0].on and l.club.dancers[0].with == null, "dances on alone")
	l.walker.place(l.club.global_transform * (Club.DOOR + Vector3(0.0, 0.05, -0.5)), Vector3.BACK)
	await _press(l, func() -> void: l.wish.act = true)
	await _until(l, func() -> bool: return l.club == null and l.mode == LakeSession.Mode.WALK)
	check(l.club == null and l.map.visible and l.hire.visible, "out again")
	for n: int in 60:
		await tree.physics_frame
	check(absf(l.walker.global_position.y - door.origin.y) < 0.6, "in the street")
	check(l.folk.people[0].is_inside_tree(), "with the people of the pier")
	l.free()


func _press(l: LakeSession, what: Callable) -> void:
	what.call()
	for n: int in 4:
		await tree.physics_frame
	l.wish.act = false


func _until(_l: LakeSession, done: Callable) -> void:
	var waited: int = 0
	while not done.call() and waited < 900:
		await tree.physics_frame
		waited += 1
