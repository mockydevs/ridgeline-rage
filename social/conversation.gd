class_name Conversation
extends RefCounted
## One talk with an Acquaintance, in words: what they say and what the player can answer. Their first
## words hint at what they like, so listening is what helps.

const HINTS: Dictionary = {
	&"racing": "I could hear engines from up the hill all morning. I loved it.",
	&"music": "Sorry, I was humming. That song has been in my head since yesterday.",
	&"food": "Can you smell that? Somebody is frying fish and I have not eaten.",
	&"football": "I must not be late, the match starts this evening.",
	&"travel": "I like to watch the boats and guess where they are going.",
	&"work": "At last a break. We have been busy since six.",
}
const SAYS: Dictionary = { ## what the player says
	&"racing": ["Tell them about your last race", "Ask if they have ever been on a race bike"],
	&"music": ["Ask what they listen to", "Ask where the best band plays"],
	&"food": ["Ask who fries the best fish here", "Talk about nyama choma"],
	&"football": ["Ask which team they support", "Talk about Sunday's match"],
	&"travel": ["Ask how far they have travelled", "Talk about the islands"],
	&"work": ["Ask about their work", "Ask how business is"],
}
const WARM: Dictionary = {
	&"racing": ["You race? Then tell me everything, and do not leave out the crash.", "Once, on the back. I screamed the whole way and wanted more."],
	&"music": ["Benga, always. My father played the guitar. Do you dance?", "By the beach on Saturdays. You cannot stand still there."],
	&"food": ["The last stall, the one with the blue roof. I will fight anybody who says otherwise.", "Now you are talking. With kachumbari, and no hurry."],
	&"football": ["Careful, your answer decides if we stay friends!", "I play on the left. You should come and watch."],
	&"travel": ["To the coast and back, on buses alone. I would leave again tomorrow.", "The islands in the evening light. There is nothing like it."],
	&"work": ["I repair boat engines. People are surprised, then they bring me theirs.", "Growing! Next year I want a second shop."],
}
const POLITE: Array[String] = ["Is that so? Interesting.", "I do not know much about that, but go on.", "Hm, my brother would like you."]
const COLD: Array[String] = ["Can we talk about something else?", "You said that already.", "Mm. If you say so."]
const PRAISED: Array[String] = ["Thank you. You are kind.", "Ha! You are good at this."]
const TOO_SOON: Array[String] = ["You do not even know me.", "Do you say that to everybody?"]
const NO_NUMBER: String = "No, not today. We have only just met."
const NO_DATE: Dictionary = {
	Acquaintance.Heart.TAKEN: "That is sweet, but there is somebody already. Friends?",
	Acquaintance.Heart.FRIENDS_ONLY: "I like talking to you. But as friends, all right?",
	Acquaintance.Heart.OPEN: "Not yet. Ask me another day, perhaps.",
}
const LEAVES: String = "I said no. Good day."
const TIRED: String = "I must go now. It was good to talk."

var who: Acquaintance
var name: String
var plays: StringName ## "man" or "woman", the player
var words: String ## what they said last
var over: bool = false
var going_out: bool = false ## they come along for a boat ride
var dancing: bool = false ## they come along to the dance floor
var just_talk: bool = false ## nightlife is switched off: no number, no going out
var at_club: bool ## where one asks for a dance, and nobody has a boat

var _topics: Array[StringName] = []
var _answers: Array[StringName] = []
var _turns: int = 0


func _init(with: Acquaintance, called: String, player: StringName, p_at_club: bool = false, p_just_talk: bool = false) -> void:
	just_talk = p_just_talk
	at_club = p_at_club
	who = with
	name = called
	plays = player
	who.meet()
	who.greet()
	_topics = Acquaintance.TOPICS.duplicate()
	_topics.shuffle()
	var liked: StringName = who.likes[randi() % who.likes.size()]
	var hint: String = HINTS[liked]
	# What they hint at is among the first things to talk about.
	_topics.erase(liked)
	_topics.insert(randi() % 2, liked)
	match who.stage:
		Acquaintance.Stage.STRANGER:
			words = "Habari? " + hint
		Acquaintance.Stage.KNOWN:
			words = "Oh, it is you again. " + hint
		Acquaintance.Stage.FRIEND:
			words = "My friend! How are you? " + hint
		_:
			words = "There you are. I was hoping you would come."
	_offer()


## What the player can say now.
func answers() -> PackedStringArray:
	var result: PackedStringArray = []
	for answer: StringName in _answers:
		match answer:
			&"compliment":
				result.append("Say something nice")
			&"number":
				result.append("Ask for the phone number")
			&"outing":
				result.append("Invite them for a boat ride")
			&"dance":
				result.append("Ask for a dance")
			&"date":
				result.append("Ask them out")
			&"bye":
				result.append("Say goodbye")
			_:
				result.append(SAYS[answer][_turns % 2])
	return result


## which: from 1. Anything that is not offered is ignored.
func pick(which: int) -> void:
	if over or which < 1 or which > _answers.size():
		return
	var said: StringName = _answers[which - 1]
	var answer: Acquaintance.Answer
	match said:
		&"bye":
			who.say_goodbye()
			words = "Go well. See you around." if who.liking >= 10.0 else "Bye."
			over = true
			return
		&"outing":
			words = "On the water, now? Yes! You drive."
			going_out = true
			over = true
			return
		&"dance":
			answer = who.ask_dance()
			if answer == Acquaintance.Answer.YES:
				words = "This song? Yes! Come."
				dancing = true
				over = true
				return
			words = "Not now, I am only watching tonight."
		&"compliment":
			answer = who.compliment()
			words = _any(PRAISED if answer == Acquaintance.Answer.WARM else TOO_SOON)
		&"number":
			answer = who.ask_number()
			words = "Give me your phone. There. Do not lose it." if answer == Acquaintance.Answer.YES else NO_NUMBER
		&"date":
			answer = who.ask_out(plays)
			words = "I thought you would never ask. Yes." if answer == Acquaintance.Answer.YES else String(NO_DATE[who.heart if not who.fancies(plays) else Acquaintance.Heart.OPEN])
			if answer == Acquaintance.Answer.NO and who.heart == Acquaintance.Heart.OPEN and not who.fancies(plays):
				words = NO_DATE[Acquaintance.Heart.FRIENDS_ONLY]
		_:
			answer = who.talk(said)
			words = WARM[said][_turns % 2] if answer == Acquaintance.Answer.WARM else _any(POLITE if answer == Acquaintance.Answer.POLITE else COLD)
			_topics.erase(said)
			_topics.append(said)
	_turns += 1
	if answer == Acquaintance.Answer.LEFT:
		words = LEAVES if who.was_pressed() else TIRED
		over = true
		return
	_offer()


func _offer() -> void:
	if just_talk:
		_answers = [_topics[0], _topics[1], &"compliment", &"bye"]
		return
	_answers = [_topics[0], _topics[1], &"compliment", _step_closer(), &"bye"]
	if at_club and not who.sits_out():
		_answers[1] = &"dance"


func _step_closer() -> StringName:
	if who.stage == Acquaintance.Stage.DATING:
		return &"outing" if not at_club else _topics[2]
	return &"date" if who.number_given else &"number"


static func _any(lines: Array[String]) -> String:
	return lines[randi() % lines.size()]
