class_name Trade
extends RefCounted
## Buying at a market stall, in words. Whoever greets first may ask for a better price; whoever comes
## back often gets a little on top. It only counts and speaks: the session pays, eats and dresses.

const REGULAR: int = 3 ## purchases after which one is known
const LESS: float = 0.8 ## of the price, once it is agreed
## By MarketStall kind: who sells, and [what, shillings, health it gives back, its Food].
const SELLERS: Array[String] = ["Tomato seller", "Fruit seller", "Greens seller", "Fish seller", "Clothes seller"]
const GOODS: Array[Array] = [
	[["a ripe tomato with salt", 10, 5.0, &"tomato"], ["a cup of kachumbari", 40, 15.0, &"kachumbari"]],
	[["an orange", 20, 8.0, &"orange"], ["a big mango", 30, 14.0, &"mango"]],
	[["a roasted maize cob", 20, 8.0, &"maize"], ["sukuma wiki with ugali", 60, 25.0, &"ugali"]],
	[["a paper of fried omena", 30, 12.0, &"omena"], ["a whole fried tilapia", 150, 45.0, &"tilapia"]],
	[["a fresh set of clothes", 150, 0.0, &"clothes"]],
]
const SNATCHED: PackedInt32Array = [0, 1, 0, 1, 0] ## what a thief takes from each kind of stall
const PRAISE: Array[String] = ["Picked this morning.", "Sweet as sugar, you will see.", "From my own shamba.", "Out of the lake at dawn.", "It looks as if made for you."]

var kind: int
var name: String
var words: String
var line: StringName ## how the mouth says it, one of Spoken.LINES, or ""
var over: bool = false
var bought: int = 0 ## how often, at this stall, ever
var price: int = 0 ## to pay for what was just picked, 0 for nothing
var health: float = 0.0 ## what was just bought gives back
var dresses: bool = false ## it was clothes
var later: String = "" ## what they say once it is handed over
var food: StringName = &"" ## what is handed over now, see Food
var greeted: bool = false
var cheaper: bool = false

var _asked: bool = false
var _answers: Array[StringName] = []


func _init(p_kind: int, p_bought: int = 0) -> void:
	# Guard callers against out-of-range stall kinds or negative purchase counts.
	kind = clampi(p_kind, 0, SELLERS.size() - 1)
	bought = maxi(p_bought, 0)
	name = SELLERS[kind]
	words = "Karibu! Have a look, looking is free." if bought < REGULAR else "My customer! Karibu tena. The usual?"
	line = &"karibu" if bought < REGULAR else &"karibu_tena"
	_offer()


func answers() -> PackedStringArray:
	var result: PackedStringArray = []
	for answer: StringName in _answers:
		match answer:
			&"greet":
				result.append("Greet: habari ya leo?")
			&"less":
				result.append("Ask for a better price")
			&"bye":
				result.append("Say goodbye")
			_:
				var n: int = int(String(answer))
				result.append("Buy %s, %d shillings" % [GOODS[kind][n][0], cost(n)])
	return result


func cost(n: int) -> int:
	if n < 0 or n >= GOODS[kind].size():
		return 0
	var full: int = GOODS[kind][n][1]
	return maxi(roundi(full * LESS / 5.0) * 5, 5) if cheaper else full


## which: from 1. money: what the player has. Read price, health and dresses afterwards.
func pick(which: int, money: int) -> void:
	price = 0
	health = 0.0
	dresses = false
	food = &""
	if over or which < 1 or which > _answers.size():
		return
	var said: StringName = _answers[which - 1]
	match said:
		&"greet":
			greeted = true
			words = "Nzuri sana, asante! And yours? %s" % PRAISE[kind]
			line = &"nzuri"
		&"less":
			_asked = true
			if greeted or bought >= REGULAR:
				cheaper = true
				words = "Ai, you will finish me! All right, for you, a little less."
				line = &"ai"
			else:
				words = "Not even a good day, and already a discount? The price is the price."
				line = &"bei"
		&"bye":
			words = "Asante, karibu tena!" if greeted or bought > 0 else "Haya."
			line = &"asante_tena" if greeted or bought > 0 else &"haya"
			over = true
			return
		_:
			_sell(int(String(said)), money)
	_offer()


func _sell(n: int, money: int) -> void:
	if n < 0 or n >= GOODS[kind].size():
		return
	if money < cost(n):
		words = "That is %d shillings, my friend, and you have %d. Come back, I am here all day." % [cost(n), money]
		line = &"bei"
		return
	price = cost(n)
	health = GOODS[kind][n][2]
	dresses = kind == MarketStall.CLOTHES
	food = GOODS[kind][n][3]
	bought += 1
	words = "Asante! One moment, I pick you a good one." if not dresses else "Asante! Let me fold them for you."
	line = &"asante"
	later = "There you are. Eat it while it is good." if not dresses else "Look at you! Now they will turn their heads."
	if bought > REGULAR and not dresses:
		health *= 1.5
		later = "There, and a little on top, nyongeza, because you always come to me."


func _offer() -> void:
	_answers = []
	if not greeted:
		_answers.append(&"greet")
	for n: int in GOODS[kind].size():
		_answers.append(StringName(str(n)))
	if not _asked:
		_answers.append(&"less")
	_answers.append(&"bye")
