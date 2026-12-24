extends TestCase


func _friendly() -> Acquaintance:
	var her := Acquaintance.new(3)
	her.heart = Acquaintance.Heart.OPEN
	her.taste = &"any"
	her.likes = [&"music", &"travel"]
	her.bored_by = &"work"
	her.patience = 8
	return her


func test_every_topic_has_words() -> void:
	for topic: StringName in Acquaintance.TOPICS:
		check(Conversation.HINTS.has(topic) and (Conversation.SAYS[topic] as Array).size() == 2 and (Conversation.WARM[topic] as Array).size() == 2, "words for %s" % topic)


func test_goodbye_ends_it() -> void:
	var talk := Conversation.new(_friendly(), "Achieng", &"man")
	check(talk._answers[0] in talk.who.likes or talk._answers[1] in talk.who.likes, "what they hint at can be asked about")
	check(talk.words.length() > 10 and talk.answers().size() == 5, "a greeting and five answers")
	talk.pick(9)
	check(not talk.over, "what is not offered is ignored")
	talk.pick(5)
	check(talk.over, "over after goodbye")


func test_asking_again_after_no() -> void:
	var talk := Conversation.new(_friendly(), "Achieng", &"man")
	talk.pick(4)
	check(talk.words == Conversation.NO_NUMBER and not talk.over, "no number for a stranger")
	talk.pick(4)
	check(talk.over and talk.words == Conversation.LEAVES, "and leaves when asked again")


func test_listening_wins_the_number() -> void:
	var her := _friendly()
	for day: int in 4:
		var talk := Conversation.new(her, "Achieng", &"woman")
		for turn: int in 6:
			if talk.over:
				break
			var best: int = 0
			for n: int in 2:
				if talk._answers[n] in her.likes and not her._said.has(talk._answers[n]):
					best = n + 1
			if best == 0:
				best = 4 if her.liking >= Acquaintance.ENOUGH and not her.number_given else 5
			talk.pick(best)
		if not talk.over:
			talk.pick(5)
	check(her.number_given, "the number, for one who listens")


func test_talking_at_the_landings() -> void:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	tree.root.add_child(l)
	await tree.physics_frame
	for place: StringName in Landings.ids():
		l._load_place(place)
		check(l.folk.people.size() >= 4, "%s: people about: %d" % [place, l.folk.people.size()])
		for person: Person in l.folk.people:
			check(l.map.water_depth(person.global_position) <= 0.0, "%s: on dry ground" % place)
	var them: Vector3 = l.folk.people[0].global_position
	l._start_walking()
	l.walker.place(them + Vector3(1.4, 0.05, 0.0), Vector3.LEFT)
	await tree.physics_frame
	check(l.offer()[0] == &"talk", "offers to talk")
	l.wish.act = true
	await tree.physics_frame
	await tree.physics_frame
	check(l.mode == LakeSession.Mode.TALK and l._box.visible, "talking")
	l.wish.pick = 5
	await tree.physics_frame
	await tree.physics_frame
	check(l.talk.over, "said goodbye")
	l.wish.act = true
	await tree.physics_frame
	await tree.physics_frame
	check(l.mode == LakeSession.Mode.WALK and not l._box.visible, "walks on")
	l.free()
