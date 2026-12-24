class_name BoatDate
extends RefCounted
## An outing on the lake with somebody the player is seeing: out from the pier, stop, talk, and home.
## Decides and words it; the session drives the boat and shows the box.

const OUT: float = 220.0 ## m from the pier at which it is quiet enough
const SLOW: float = 1.5 ## m/s under which one can stop and talk
const TALKS: int = 2 ## things to talk about before the evening is

enum Ending { NONE, HOME, HANDS, KISS }

var who: Acquaintance
var name: String
var number: int
var words: String = ""
var over: bool = false
var ending: Ending = Ending.NONE

var _topics: Array[StringName] = []
var _answers: Array[StringName] = []
var _turns: int = 0


func _init(with: Acquaintance, called: String, number_: int) -> void:
	who = with
	name = called
	number = number_


static func quiet(from_pier: float, speed: float) -> bool:
	return from_pier >= OUT and speed < SLOW


## The engine is off.
func begin() -> void:
	who.meet()
	who.greet()
	_topics = Acquaintance.TOPICS.duplicate()
	_topics.shuffle()
	var liked: StringName = who.likes[randi() % who.likes.size()]
	_topics.erase(liked)
	_topics.insert(randi() % 3, liked)
	words = "Listen. No engines, no people. Only water."
	_offer()


func answers() -> PackedStringArray:
	var result: PackedStringArray = []
	for answer: StringName in _answers:
		match answer:
			&"kiss":
				result.append("Lean in for a kiss")
			&"hands":
				result.append("Hold hands and watch the sun go down")
			&"home":
				result.append("Take them home")
			_:
				result.append(Conversation.SAYS[answer][_turns % 2])
	return result


func pick(which: int) -> void:
	if over or which < 1 or which > _answers.size():
		return
	var said: StringName = _answers[which - 1]
	match said:
		&"home":
			words = "Yes, let us go back. This was good."
			_finish(Ending.HOME)
		&"hands":
			words = "Look at the colours. I will remember this."
			_finish(Ending.HANDS)
		&"kiss":
			if who.kiss() == Acquaintance.Answer.YES:
				words = "Come here."
				_finish(Ending.KISS)
			else:
				# Said kindly, and not asked a second time.
				words = "Not yet. But stay close."
				_answers = [&"hands", &"home"]
		_:
			var warm: bool = who.talk(said) == Acquaintance.Answer.WARM
			words = Conversation.WARM[said][_turns % 2] if warm else "Hm. Tell me something else."
			_topics.erase(said)
			_turns += 1
			_offer()


func _offer() -> void:
	if _turns < TALKS:
		_answers = [_topics[0], _topics[1], _topics[2]]
	else:
		_answers = [&"kiss", &"hands", &"home"]


func _finish(how: Ending) -> void:
	ending = how
	over = true
	who.went_out(true)
