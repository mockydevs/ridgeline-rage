extends TestCase


func _somebody(liking: float) -> Acquaintance:
	var who := Acquaintance.new(3)
	who.heart = Acquaintance.Heart.OPEN
	who.taste = &"any"
	who.number_given = true
	who.stage = Acquaintance.Stage.DATING
	who.liking = liking
	return who


func test_only_a_welcome_kiss() -> void:
	for liking: float in [20.0, 95.0]:
		var evening := BoatDate.new(_somebody(liking), "Akinyi", 0)
		evening.begin()
		evening.pick(1)
		evening.pick(1)
		check(evening.answers().size() == 3, "kiss, hands or home")
		evening.pick(1)
		if liking > 50.0:
			check(evening.over and evening.ending == BoatDate.Ending.KISS, "welcome")
		else:
			check(not evening.over and evening.answers().size() == 2, "not yet, and not asked again")
			evening.pick(1)
			check(evening.ending == BoatDate.Ending.HANDS, "still a good evening")
		check(evening.who.outings == 1, "counts as an outing")
	var friend := _somebody(95.0)
	friend.stage = Acquaintance.Stage.FRIEND
	check(friend.kiss() == Acquaintance.Answer.NO, "never with a friend")


func test_out_on_the_lake_and_home() -> void:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	l.place = &"homa_bay"
	tree.root.add_child(l)
	await tree.physics_frame
	var them: Vector3 = l.folk.people[0].global_position
	l.known[l.folk.number(0)] = _somebody(90.0)
	l.walker.place(them + Vector3(1.2, 0.05, 0.0), Vector3.LEFT)
	await _press(l, func() -> void: l.wish.act = true)
	check(l.talk != null and "Invite them for a boat ride" in l.talk.answers(), "can be invited")
	await _press(l, func() -> void: l.wish.pick = 4)
	await _press(l, func() -> void: l.wish.act = true)
	check(l.mode == LakeSession.Mode.DRIVE and l.date != null and not l.folk.people[0].visible, "both in the boat")
	check(not l.aboard, "no paying passengers meanwhile")
	l.hire.place(Transform3D(Basis.IDENTITY, Vector3(-80.0, -0.16, -600.0)))
	await _press(l, func() -> void: pass)
	check(l.offer()[0] == &"stop", "quiet enough to stop")
	await _press(l, func() -> void: l.wish.act = true)
	var waited: int = 0
	while l.mode != LakeSession.Mode.DATE and waited < 600:
		await tree.physics_frame
		waited += 1
	check(l._pair.size() == 2 and TimeOfDay.current == TimeOfDay.DUSK, "side by side in the evening")
	for n: int in 3:
		await _press(l, func() -> void: l.wish.pick = 1)
	check(l.date.over and l.date.ending == BoatDate.Ending.KISS, "a kiss")
	for n: int in 480:
		await tree.physics_frame
	if not l._pair.is_empty():
		check(l._pair[0]._apart < 0.30, "the faces meet: %.2f m" % l._pair[0]._apart)
	var frames: int = 0
	while l.mode != LakeSession.Mode.WALK and frames < 1500:
		await tree.physics_frame
		frames += 1
	check(l.mode == LakeSession.Mode.WALK and l.date == null and l.folk.people[0].visible, "home again")
	check(TimeOfDay.current == TimeOfDay.DAY, "another day")
	l.memory = "user://test_people_met.json"
	l._keep()
	var again := LakeSession.new()
	again.memory = l.memory
	again._recall()
	var kept: Acquaintance = again.known.get(l.folk.number(0))
	check(kept != null and kept.stage == Acquaintance.Stage.DATING and kept.outings == 1, "remembered after the game was closed")
	again.free()
	DirAccess.remove_absolute(l.memory)
	l.free()


func _press(l: LakeSession, what: Callable) -> void:
	what.call()
	for n: int in 3:
		await tree.physics_frame
	l.wish.pick = 0
