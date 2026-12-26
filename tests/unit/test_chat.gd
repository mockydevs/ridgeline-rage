extends TestCase
## A few who stand together really talk: one has the word, the others look at them, and it goes round.


func _three() -> Array[Reaction]:
	var all: Array[Reaction] = []
	for n: int in 3:
		var person := Person.new()
		tree.root.add_child(person)
		person.setup_as(["man3", "woman", "man6"][n])
		person.set_process(false)
		var from: Vector3 = Vector3.BACK.rotated(Vector3.UP, TAU * n / 3.0)
		person.position = from * 0.74
		person.rotation.y = atan2(from.x, from.z)
		all.append(Reaction.new(person, n + 1))
	return all


func test_the_word_goes_round_and_everybody_looks_at_who_has_it() -> void:
	var all: Array[Reaction] = _three()
	var chat := Chat.new(5)
	var spoke: Dictionary = {}
	var highest: float = 0.0
	var idle: float = 0.0
	var closest: float = INF
	var aside: float = 0.0
	var seen: int = 0
	for i: int in 2700: # 45 s
		for one: Reaction in all:
			chat.joins(one)
		chat.step(1.0 / 60.0)
		for one: Reaction in all:
			one.step(1.0 / 60.0, Vector3.ZERO, null, one.person.rotation.y)
			one.person.pose(1.0 / 60.0)
		if chat.speaker == null:
			idle += 1.0 / 60.0
			continue
		var who: Person = chat.speaker.person
		spoke[chat.speaker] = float(spoke.get(chat.speaker, 0.0)) + 1.0 / 60.0
		highest = maxf(highest, maxf(who.joint("LeftHand").y, who.joint("RightHand").y))
		for one: Reaction in all:
			if one != chat.speaker:
				check(one.person.motion.watch != Vector3.INF, "listeners look at something")
				for hand: String in ["LeftHand", "RightHand"]:
					var there: Vector3 = who.global_transform * who.joint(hand)
					closest = minf(closest, Vector2(there.x - one.person.position.x, there.z - one.person.position.z).length())
				if i % 60 == 59:
					aside += absf(angle_difference(atan2(who.position.x - one.person.position.x, who.position.z - one.person.position.z),
							atan2(one.person.motion.watch.x - one.person.position.x, one.person.motion.watch.z - one.person.position.z)))
					seen += 1
	print("  %d spoke, nobody for %.1f s of 45, hands up to %.2f m, %.2f m from the next one, eyes %.2f rad off" % [spoke.size(), idle, highest, closest, aside / seen])
	check(spoke.size() == 3, "all of them have the word once")
	check(idle < 15.0, "somebody mostly talks")
	check(highest > 1.15, "with their hands")
	check(closest > 0.2, "but not into anybody")
	check(aside / seen < 0.2, "eyes on the speaker")
	for one: Reaction in all:
		one.person.free()


func test_it_is_over_when_one_is_left() -> void:
	var all: Array[Reaction] = _three()
	var chat := Chat.new(2)
	for i: int in 240:
		for one: Reaction in all:
			chat.joins(one)
		chat.step(1.0 / 60.0)
		for one: Reaction in all:
			one.person.pose(1.0 / 60.0)
	for i: int in 60:
		chat.joins(all[0])
		chat.step(1.0 / 60.0)
		for one: Reaction in all:
			one.person.pose(1.0 / 60.0)
	check(chat.speaker == null, "nobody talks to nobody")
	for one: Reaction in all:
		check(one.person.motion.pastime.weight <= 0.0, "hands down")
		check(not FaceLife.of(one.person).is_speaking(), "mouth shut")
		one.person.free()
