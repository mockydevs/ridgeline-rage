extends TestCase


func _one(heart: Acquaintance.Heart, taste: StringName = &"any") -> Acquaintance:
	var her := Acquaintance.new(7)
	her.heart = heart
	her.taste = taste
	her.likes = [&"music", &"travel"]
	her.bored_by = &"work"
	her.patience = 8
	return her


## A good evening: greets, finds what they like, asks for the number.
func _evening(somebody: Acquaintance) -> void:
	somebody.meet()
	somebody.greet()
	somebody.talk(&"music")
	somebody.talk(&"travel")
	somebody.compliment()
	somebody.ask_number()


func test_a_good_evening_leads_somewhere() -> void:
	var her := _one(Acquaintance.Heart.OPEN)
	_evening(her)
	check(her.number_given and her.stage == Acquaintance.Stage.KNOWN, "gives the number")
	check(her.ask_out(&"man") == Acquaintance.Answer.NO, "too soon for a date")
	her.say_goodbye()
	her.meet()
	her.talk(&"music")
	check(her.ask_out(&"man") == Acquaintance.Answer.YES and her.stage == Acquaintance.Stage.DATING, "yes another day")


func test_some_never_say_yes_but_can_be_friends() -> void:
	for somebody: Acquaintance in [_one(Acquaintance.Heart.TAKEN), _one(Acquaintance.Heart.FRIENDS_ONLY), _one(Acquaintance.Heart.OPEN, &"woman")]:
		for day: int in 6:
			_evening(somebody)
			check(somebody.ask_out(&"man") == Acquaintance.Answer.NO, "always no")
			somebody.say_goodbye()
		check(somebody.stage == Acquaintance.Stage.FRIEND, "a good friend all the same")


func test_pressing_on_after_a_no() -> void:
	var her := _one(Acquaintance.Heart.OPEN)
	her.meet()
	her.greet()
	check(her.ask_number() == Acquaintance.Answer.NO, "not from a stranger")
	var before: float = her.liking
	check(her.ask_number() == Acquaintance.Answer.LEFT and her.liking < before - 20.0, "asked again, the talk is over")
	check(her.talk(&"music") == Acquaintance.Answer.LEFT, "and stays over")


func test_manners() -> void:
	var her := _one(Acquaintance.Heart.OPEN)
	her.meet()
	check(her.compliment() == Acquaintance.Answer.COLD, "a compliment before a greeting")
	check(her.talk(&"work") == Acquaintance.Answer.COLD, "a dull topic")
	her.talk(&"music")
	check(her.talk(&"music") == Acquaintance.Answer.COLD, "the same again")


func test_people_differ() -> void:
	var yes: int = 0
	for who: int in 400:
		yes += int(Acquaintance.new(who).fancies(&"man"))
	check_between(yes / 400.0, 0.25, 0.42, "share who could fall for the player")
	check(Acquaintance.new(5).likes == Acquaintance.new(5).likes, "the same number, the same character")
