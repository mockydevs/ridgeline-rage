class_name Conversation
extends RefCounted
## One talk with an Acquaintance, in words: what they say and what the player can answer. Their first
## words hint at what they like, so listening is what helps. Each acquaintance keeps a consistent,
## human voice seeded from their name and character traits.

const HINTS: Dictionary = {
	&"racing": "I could hear engines from up the hill all morning. I loved it.",
	&"music": "Sorry, I was humming. That song has been in my head since yesterday.",
	&"food": "Can you smell that? Somebody is frying fish and I have not eaten.",
	&"football": "I must not be late, the match starts this evening.",
	&"travel": "I like to watch the boats and guess where they are going.",
	&"work": "At last a break. We have been busy since six.",
}
const HINTS_MORE: Dictionary = {
	&"racing": [
		"I could hear engines from up the hill all morning. I loved it.",
		"Somebody took the bend near the bridge way too fast. I pretended to disapprove, then cheered.",
		"My neighbour swears his chain rattles in G minor. I think the bike just wants the open road.",
		"When the dust settles at sunset, you can still trace every rider who hurried home.",
	],
	&"music": [
		"Sorry, I was humming. That song has been in my head since yesterday.",
		"Rain on a mabati roof is the best drummer in this whole town.",
		"Somebody on the morning ferry played an old guitar tune nobody else seemed to remember.",
		"If the generator keeps time, half the street forgets to go home.",
	],
	&"food": [
		"Can you smell that? Somebody is frying fish and I have not eaten.",
		"Half the arguments in this market are really just people who skipped lunch.",
		"A good tomato and cold kachumbari can fix almost any mood.",
		"My aunt still writes recipes on the backs of old bus tickets.",
	],
	&"football": [
		"I must not be late, the match starts this evening.",
		"The referee from last Sunday still owes our side an apology and two glasses of water.",
		"Every boda rider on this road thinks they could coach better from the handlebar.",
		"Even the dogs stay quiet when a penalty is about to be taken.",
	],
	&"travel": [
		"I like to watch the boats and guess where they are going.",
		"Have you seen the dented tea tin under the railing up at Mai Mahiu? People leave strange notes inside.",
		"There is a green-painted boat that crosses when the lake turns brass. Nobody admits whose it is.",
		"I keep a small map in my bag with red dots only for places where the chai was worth stopping for.",
	],
	&"work": [
		"At last a break. We have been busy since six.",
		"My cousin borrowed my best spanner in April. I think it has a new family now.",
		"Everything broke at once today, which usually means tomorrow will be suspiciously calm.",
		"Funny how a quiet morning can turn into three repairs and a wedding errand by noon.",
	],
}
const SAYS: Dictionary = { ## what the player says
	&"racing": ["Tell them about your last race", "Ask if they have ever been on a race bike"],
	&"music": ["Ask what they listen to", "Ask where the best band plays"],
	&"food": ["Ask who fries the best fish here", "Talk about nyama choma"],
	&"football": ["Ask which team they support", "Talk about Sunday's match"],
	&"travel": ["Ask how far they have travelled", "Talk about the islands"],
	&"work": ["Ask about their work", "Ask how business is"],
}
const SAYS_MORE: Dictionary = {
	&"racing": [
		"Tell them about your last race",
		"Ask if they have ever been on a race bike",
		"Joke about braking too early on the bends",
		"Ask who knows the best shortcut here",
	],
	&"music": [
		"Ask what they listen to",
		"Ask where the best band plays",
		"Ask what song always gets them moving",
		"Mention that hummed tune from earlier",
	],
	&"food": [
		"Ask who fries the best fish here",
		"Talk about nyama choma",
		"Ask what is worth stopping for on the road",
		"Trade stories about bad roadside chai",
	],
	&"football": [
		"Ask which team they support",
		"Talk about Sunday's match",
		"Ask who actually deserves to be captain",
		"Laugh about the last bad referee call",
	],
	&"travel": [
		"Ask how far they have travelled",
		"Talk about the islands",
		"Ask about the strange notes people leave at viewpoints",
		"Ask where they would go with one free weekend",
	],
	&"work": [
		"Ask about their work",
		"Ask how business is",
		"Ask what keeps them going on long days",
		"Ask what they would build if they had a spare year",
	],
}
const WARM: Dictionary = {
	&"racing": ["You race? Then tell me everything, and do not leave out the crash.", "Once, on the back. I screamed the whole way and wanted more."],
	&"music": ["Benga, always. My father played the guitar. Do you dance?", "By the beach on Saturdays. You cannot stand still there."],
	&"food": ["The last stall, the one with the blue roof. I will fight anybody who says otherwise.", "Now you are talking. With kachumbari, and no hurry."],
	&"football": ["Careful, your answer decides if we stay friends!", "I play on the left. You should come and watch."],
	&"travel": ["To the coast and back, on buses alone. I would leave again tomorrow.", "The islands in the evening light. There is nothing like it."],
	&"work": ["I repair boat engines. People are surprised, then they bring me theirs.", "Growing! Next year I want a second shop."],
}
const WARM_MORE: Dictionary = {
	&"racing": [
		"You race? Then tell me everything, and do not leave out the crash.",
		"Once, on the back. I screamed the whole way and wanted more.",
		"Smart riders make it home for supper. Heroes just buy new rims.",
		"I swear there is an echo near the gorge that answers your exhaust half a second late before it rains.",
	],
	&"music": [
		"Benga, always. My father played the guitar. Do you dance?",
		"By the beach on Saturdays. You cannot stand still there.",
		"Up in the tea hills, pickers still sing half a song about a cyclist racing the storm. Nobody remembers the end.",
		"Give me a warm speaker and a song that remembers somebody's grandmother, and I am happy.",
	],
	&"food": [
		"The last stall, the one with the blue roof. I will fight anybody who says otherwise.",
		"Now you are talking. With kachumbari, and no hurry.",
		"Once I took a bus two hours just for mandazi cooked in a clay pot. Zero regrets.",
		"My rule is simple: eat first, then decide whether the problem is actually urgent.",
	],
	&"football": [
		"Careful, your answer decides if we stay friends!",
		"I play on the left. You should come and watch.",
		"Our keeper dives like he is trying to catch a runaway matatu, and somehow it works.",
		"Even when we lose, we still walk home debating every pass like it was the World Cup.",
	],
	&"travel": [
		"To the coast and back, on buses alone. I would leave again tomorrow.",
		"The islands in the evening light. There is nothing like it.",
		"Somebody told me a green boat carries unstamped letters across the water at dusk. I want to believe them.",
		"The best journeys are the ones where you turn off the main road for ten minutes and forget the clock.",
	],
	&"work": [
		"I repair boat engines. People are surprised, then they bring me theirs.",
		"Growing! Next year I want a second shop, maybe with a roof that does not leak on my notebooks.",
		"Truth is, I keep pressed flowers in my tool roll. Keeps me calm when a bolt refuses to turn.",
		"Every quiet repair saves somebody a long walk home. I like that kind of math.",
	],
}
const POLITE: Array[String] = [
	"Is that so? Interesting.",
	"I do not know much about that, but go on.",
	"Hm, my brother would like you.",
	"Fair enough. People see the same road differently.",
	"I have heard weirder things before breakfast.",
]
const COLD: Array[String] = [
	"Can we talk about something else?",
	"You said that already.",
	"Mm. If you say so.",
	"You are losing me, my friend.",
	"Ha. Maybe try another corner of the conversation.",
]
const PRAISED: Array[String] = [
	"Thank you. You are kind.",
	"Ha! You are good at this.",
	"Say that again before my ego wears off.",
	"Careful, you will make me grin through the whole evening.",
]
const TOO_SOON: Array[String] = [
	"You do not even know me.",
	"Do you say that to everybody?",
	"Easy now. We have not even shared chai yet.",
]
const NO_NUMBER: String = "No, not today. We have only just met."
const NO_DATE: Dictionary = {
	Acquaintance.Heart.TAKEN: "That is sweet, but there is somebody already. Friends?",
	Acquaintance.Heart.FRIENDS_ONLY: "I like talking to you. But as friends, all right?",
	Acquaintance.Heart.OPEN: "Not yet. Ask me another day, perhaps.",
}
const LEAVES: String = "I said no. Good day."
const TIRED: String = "I must go now. It was good to talk."
const TIRED_MORE: Array[String] = [
	"I must go now. It was good to talk.",
	"I have to catch the light before dusk. Walk well.",
	"My tea is getting cold and my sister is calling. Next time!",
]
const GOODBYE_WARM: Array[String] = [
	"Go well. See you around.",
	"Safari njema. Stop by when you pass again.",
	"Stay out of the worst potholes. See you soon.",
]
const GOODBYE_PLAIN: Array[String] = [
	"Bye.",
	"Take care.",
	"Go well.",
]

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
var _voice: int = 0


func _init(with: Acquaintance, called: String, player: StringName, p_at_club: bool = false, p_just_talk: bool = false) -> void:
	just_talk = p_just_talk
	at_club = p_at_club
	who = with
	name = called
	plays = player
	_voice = absi(hash("%s:%d:%d" % [called, with.patience, roundi(with.dances_at * 10.0)]))
	who.meet()
	who.greet()
	_topics = Acquaintance.TOPICS.duplicate()
	_topics.shuffle()
	var liked: StringName = who.likes[randi() % who.likes.size()]
	var hint_pool: Array = HINTS_MORE.get(liked, [HINTS[liked]])
	var hint: String = String(hint_pool[_voice % hint_pool.size()])
	# What they hint at is among the first things to talk about.
	_topics.erase(liked)
	_topics.insert(randi() % 2, liked)
	match who.stage:
		Acquaintance.Stage.STRANGER:
			var greets: Array[String] = ["Habari? ", "Jambo. ", "Hey there. "]
			words = greets[_voice % greets.size()] + hint
		Acquaintance.Stage.KNOWN:
			var greets: Array[String] = ["Oh, it is you again. ", "Back already? ", "I remembered your face. "]
			words = greets[_voice % greets.size()] + hint
		Acquaintance.Stage.FRIEND:
			var greets: Array[String] = ["My friend! How are you? ", "Karibu! Good to see you. ", "You always show up at the right hour. "]
			words = greets[_voice % greets.size()] + hint
		_:
			var greets: Array[String] = ["There you are. I was hoping you would come. ", "I saved you a quiet corner. ", "Good timing—I was just thinking of you. "]
			words = greets[_voice % greets.size()] + hint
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
				var say_pool: Array = SAYS_MORE.get(answer, SAYS[answer])
				result.append(String(say_pool[(_voice + _turns) % say_pool.size()]))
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
			words = GOODBYE_WARM[_voice % GOODBYE_WARM.size()] if who.liking >= 10.0 else GOODBYE_PLAIN[_voice % GOODBYE_PLAIN.size()]
			over = true
			return
		&"outing":
			words = ["On the water, now? Yes! You drive.", "The engine, the sunset, no hurry? Come, let us go."][_voice % 2]
			going_out = true
			over = true
			return
		&"dance":
			answer = who.ask_dance()
			if answer == Acquaintance.Answer.YES:
				words = ["This song? Yes! Come.", "Finally! I thought this beat was going to waste."][_voice % 2]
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
			var warm_pool: Array = WARM_MORE.get(said, WARM[said])
			words = String(warm_pool[(_voice + _turns) % warm_pool.size()]) if answer == Acquaintance.Answer.WARM else _any(POLITE if answer == Acquaintance.Answer.POLITE else COLD)
			_topics.erase(said)
			_topics.append(said)
	_turns += 1
	if answer == Acquaintance.Answer.LEFT:
		words = LEAVES if who.was_pressed() else TIRED_MORE[(_voice + _turns) % TIRED_MORE.size()]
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
