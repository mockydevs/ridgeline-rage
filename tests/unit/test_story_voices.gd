extends TestCase


func _person(seed_id: int) -> Acquaintance:
	var a := Acquaintance.new(seed_id)
	a.heart = Acquaintance.Heart.OPEN
	a.taste = &"any"
	a.likes = [&"travel", &"music"]
	a.bored_by = &"work"
	a.patience = 8
	return a


func test_conversation_voices_vary_and_stay_compatible() -> void:
	for topic: StringName in Acquaintance.TOPICS:
		check(Conversation.HINTS_MORE.has(topic) and (Conversation.HINTS_MORE[topic] as Array).size() >= 3, "rich hints for %s" % topic)
		check(Conversation.WARM_MORE.has(topic) and (Conversation.WARM_MORE[topic] as Array).size() >= 3, "rich warm replies for %s" % topic)
		check(Conversation.SAYS_MORE.has(topic) and (Conversation.SAYS_MORE[topic] as Array).size() >= 3, "rich prompts for %s" % topic)
		check(BoatDate.REFLECTIONS.has(topic) and (BoatDate.REFLECTIONS[topic] as Array).size() >= 2, "boat reflections for %s" % topic)

	var seen_voices: Dictionary = {}
	var names: Array[String] = ["Achieng", "Otieno", "Wanjiku", "Kamau", "Amina", "Juma", "Nafula", "Baraka"]
	for i: int in names.size():
		var talk := Conversation.new(_person(10 + i), names[i], &"woman")
		seen_voices[talk._voice] = true
		check(talk.words.length() > 15, "substantial opening line for %s" % names[i])
	check(seen_voices.size() > 1, "different acquaintances receive distinct voices")

	var first := Conversation.new(_person(7), "Achieng", &"man")
	var second := Conversation.new(_person(7), "Achieng", &"man")
	check(first._voice == second._voice, "same acquaintance keeps a consistent voice")


func test_boat_date_reflects_returning_outings() -> void:
	var a := _person(3)
	a.number_given = true
	a.stage = Acquaintance.Stage.DATING
	a.liking = 85.0

	var first := BoatDate.new(a, "Akinyi", 3)
	first.begin()
	check(first.words in BoatDate.OPENERS_FIRST, "first outing uses first-time opener")

	a.outings = 2
	var again := BoatDate.new(a, "Akinyi", 3)
	again.begin()
	check(again.words in BoatDate.OPENERS_AGAIN, "returning outing uses returning opener")
