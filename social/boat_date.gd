class_name BoatDate
extends RefCounted
## An outing on the lake with somebody the player is seeing: out from the pier, stop, talk, and home.
## Decides and words it; the session drives the boat and shows the box.

const OUT: float = 220.0 ## m from the pier at which it is quiet enough
const SLOW: float = 1.5 ## m/s under which one can stop and talk
const TALKS: int = 2 ## things to talk about before the evening is

const OPENERS_FIRST: Array[String] = [
	"Listen. No engines, no people. Only water.",
	"Wait—did you hear that? Even the town sounds gentle from out here.",
	"Okay, I admit it. You picked the right hour for this.",
]
const OPENERS_AGAIN: Array[String] = [
	"Again with the quiet water. I am getting dangerously used to this.",
	"I brought no phone reminders tonight. Just the boat and you.",
	"Count the first lantern on the island with me—you never guess right.",
]
const REFLECTIONS: Dictionary = {
	&"racing": [
		"Promise me one thing: on the water, we do not race anybody. Not even the dark.",
		"Funny how loud engines sound brave until you hear the lake being quiet.",
	],
	&"music": [
		"If we had a guitar right now, I would play the verse everybody forgets in the hills.",
		"Humming feels better out here when only the reeds are listening.",
	],
	&"food": [
		"Next time we bring fried tilapia and eat it warm while the sky turns orange.",
		"Salt breeze makes me hungry every single time. It is a conspiracy.",
	],
	&"football": [
		"Out here nobody argues about offside. It might actually be paradise.",
		"When we get back, I am still right about Sunday's match, just so you know.",
	],
	&"travel": [
		"If you had to name a boat that only carries unstamped letters, what would you call her?",
		"I wonder which lights across the water belong to people eating supper right now.",
	],
	&"work": [
		"Funny how problems that shouted all morning shrink once the shoreline gets small.",
		"Thank you for pulling me away from the bench before dusk. I needed this more than I said.",
	],
}
const END_HOME: Array[String] = [
	"Yes, let us go back. This was good.",
	"Take us in slow. I want to keep this calm a minute longer.",
]
const END_HANDS: Array[String] = [
	"Look at the colours. I will remember this.",
	"Do not rush the paddles or the clock. Right here is plenty.",
]
const END_KISS: Array[String] = [
	"Come here.",
	"I hoped you would stop being shy before we turned back.",
]
const NOT_YET: Array[String] = [
	"Not yet. But stay close.",
	"A little slower, please. I like listening to the water with you first.",
]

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
var _voice: int = 0


func _init(with: Acquaintance, called: String, number_: int) -> void:
	who = with
	name = called
	number = number_
	_voice = absi(hash("%s:%d" % [called, number_]))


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
	var pool: Array[String] = OPENERS_AGAIN if who.outings > 0 else OPENERS_FIRST
	words = pool[(_voice + who.outings) % pool.size()]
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
				var say_pool: Array = Conversation.SAYS_MORE.get(answer, Conversation.SAYS[answer])
				result.append(String(say_pool[(_voice + _turns) % say_pool.size()]))
	return result


func pick(which: int) -> void:
	if over or which < 1 or which > _answers.size():
		return
	var said: StringName = _answers[which - 1]
	match said:
		&"home":
			words = END_HOME[_voice % END_HOME.size()]
			_finish(Ending.HOME)
		&"hands":
			words = END_HANDS[_voice % END_HANDS.size()]
			_finish(Ending.HANDS)
		&"kiss":
			if who.kiss() == Acquaintance.Answer.YES:
				words = END_KISS[_voice % END_KISS.size()]
				_finish(Ending.KISS)
			else:
				# Said kindly, and not asked a second time.
				words = NOT_YET[_voice % NOT_YET.size()]
				_answers = [&"hands", &"home"]
		_:
			var warm: bool = who.talk(said) == Acquaintance.Answer.WARM
			if warm:
				var lake_lines: Array = REFLECTIONS.get(said, Conversation.WARM[said])
				words = String(lake_lines[(_voice + _turns) % lake_lines.size()])
			else:
				words = "Hm. Tell me something else—the evening is too good for small talk."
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
