class_name Acquaintance
extends RefCounted
## Somebody the player can get to know, and what they think of the player. Only decides: whoever
## shows the talk turns the answers into words. All of them are grown-ups with a mind of their own:
## a no is final for the evening, and pressing on only does harm.

signal grew(stage: Stage)

enum Stage { STRANGER, KNOWN, FRIEND, DATING }
enum Answer { COLD, POLITE, WARM, YES, NO, LEFT } ## LEFT: the talk is over
enum Heart { TAKEN, FRIENDS_ONLY, OPEN } ## what they are looking for

const TOPICS: Array[StringName] = [&"racing", &"music", &"food", &"football", &"travel", &"work"]
const ENOUGH: float = 40.0 ## liking at which they give their number
const CLOSE: float = 75.0 ## liking at which a kiss is welcome
const SPARK: float = 60.0 ## liking at which one who is open says yes to a date

var heart: Heart
var taste: StringName ## "man", "woman" or "any": whom they could fall for
var likes: Array[StringName] = []
var bored_by: StringName
var patience: int ## things they listen to in one talk
var dances_at: float ## liking from which they dance with somebody

var stage: Stage = Stage.STRANGER
var liking: float = 0.0 ## -100 to 100
var number_given: bool = false
var outings: int = 0 ## good ones together

var _left: int = 0
var _greeted: bool = false
var _refused: bool = false
var _pressed: bool = false
var _sits_out: bool = false ## does not want to dance this evening
var _said: Dictionary = {}


## The same number is always the same character.
func _init(who: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(who)
	heart = [Heart.TAKEN, Heart.FRIENDS_ONLY, Heart.OPEN, Heart.OPEN][rng.randi() % 4]
	taste = [&"man", &"woman", &"any"][rng.randi() % 3]
	var left: Array[StringName] = TOPICS.duplicate()
	for n: int in 2:
		likes.append(left.pop_at(rng.randi() % left.size()))
	bored_by = left[rng.randi() % left.size()]
	patience = rng.randi_range(5, 8)
	dances_at = rng.randf_range(0.0, 28.0)


## A new talk, on another occasion. good_name: -1 to 1, what people say about the player.
func meet(good_name: float = 0.0) -> void:
	_left = patience + roundi(good_name * 2.0)
	_greeted = stage != Stage.STRANGER
	_refused = false
	_pressed = false
	_sits_out = false
	_said.clear()


func greet() -> Answer:
	if _over():
		return Answer.LEFT
	if not _greeted:
		_greeted = true
		_like(6.0)
	return Answer.WARM if stage >= Stage.FRIEND else Answer.POLITE


func talk(topic: StringName) -> Answer:
	if _over():
		return Answer.LEFT
	var again: bool = _count(topic) > 1
	if topic == bored_by or again:
		_like(-4.0)
		return Answer.COLD
	_like(16.0 if topic in likes else 5.0)
	return Answer.WARM if topic in likes else Answer.POLITE


## Nice once they know the player a little; out of the blue, or over and over, it is not.
func compliment() -> Answer:
	if _over():
		return Answer.LEFT
	if not _greeted or liking < 10.0 or _count(&"compliment") > 1:
		_like(-8.0)
		return Answer.COLD
	_like(10.0)
	return Answer.WARM


func ask_number() -> Answer:
	if _over():
		return Answer.LEFT
	if number_given:
		return Answer.YES
	if _refused:
		return _pressed_on()
	if liking < ENOUGH:
		return _refuse()
	number_given = true
	_grow(Stage.KNOWN)
	return Answer.YES


## plays: "man" or "woman", whom the player plays.
func ask_out(plays: StringName) -> Answer:
	if _over():
		return Answer.LEFT
	if stage == Stage.DATING:
		return Answer.YES
	if _refused:
		return _pressed_on()
	if not fancies(plays) or not number_given or liking < SPARK:
		return _refuse()
	_grow(Stage.DATING)
	return Answer.YES


## A no to a dance is only about the dance; asking again is pressing on.
func ask_dance() -> Answer:
	if _over():
		return Answer.LEFT
	if _sits_out:
		return _pressed_on()
	if liking < dances_at:
		_sits_out = true
		return Answer.NO
	return Answer.YES


func sits_out() -> bool:
	return _sits_out


## After a dance. well: 0 to 1.
func danced(well: float) -> void:
	_like(lerpf(-3.0, 14.0, well))
	_left = 0


## Only between two who are seeing each other. A no costs nothing.
func kiss() -> Answer:
	return Answer.YES if stage == Stage.DATING and liking >= CLOSE else Answer.NO


## Back from an outing.
func went_out(well: bool) -> void:
	outings += int(well)
	_like(8.0 if well else -12.0)
	_left = 0


## Taking leave is always welcome, and after a no it is the best thing to do.
func say_goodbye() -> void:
	if _left > 0:
		_like(8.0 if _refused else 3.0)
		if number_given and liking >= ENOUGH + 10.0:
			_grow(Stage.FRIEND)
	_left = 0


## Whether it could ever become more. Never shown to the player.
func fancies(plays: StringName) -> bool:
	return heart == Heart.OPEN and (taste == &"any" or taste == plays)


## Whether they left because the player went on after a no.
func was_pressed() -> bool:
	return _pressed


## What lasts from day to day, for a file.
func to_dict() -> Dictionary:
	return {"stage": stage, "liking": liking, "number": number_given, "outings": outings}


func remember(what: Dictionary) -> void:
	stage = clampi(int(SafeFile.number(what.get("stage"))), 0, Stage.size() - 1) as Stage
	liking = clampf(SafeFile.number(what.get("liking")), -100.0, 100.0)
	number_given = what.get("number") is bool and what["number"]
	outings = maxi(int(SafeFile.number(what.get("outings"))), 0)


func _over() -> bool:
	if _left <= 0:
		return true
	_left -= 1
	return false


func _refuse() -> Answer:
	_refused = true
	return Answer.NO


## Asked again after a no.
func _pressed_on() -> Answer:
	_pressed = true
	_like(-30.0)
	_left = 0
	return Answer.LEFT


func _count(what: StringName) -> int:
	_said[what] = int(_said.get(what, 0)) + 1
	return _said[what]


func _like(more: float) -> void:
	liking = clampf(liking + more, -100.0, 100.0)


func _grow(to: Stage) -> void:
	if to > stage:
		stage = to
		grew.emit(stage)
