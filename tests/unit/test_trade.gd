extends TestCase

## Buying at the stalls: manners, prices, health, clothes, and the whole way through in the game.


func _which(trade: Trade, starts: String) -> int:
	var all: PackedStringArray = trade.answers()
	for n: int in all.size():
		if all[n].begins_with(starts):
			return n + 1
	return 0


func test_who_greets_pays_less() -> void:
	var polite := Trade.new(MarketStall.FRUIT)
	polite.pick(_which(polite, "Greet"), 200)
	check(_which(polite, "Greet") == 0, "one greets once")
	polite.pick(_which(polite, "Ask"), 200)
	polite.pick(_which(polite, "Buy a big mango"), 200)
	check(polite.price == 25 and polite.health == 14.0, "a mango for 25: %d" % polite.price)
	var rude := Trade.new(MarketStall.FRUIT)
	rude.pick(_which(rude, "Ask"), 200)
	check(not rude.cheaper and rude.line == &"bei", "haggling rejected before greeting")
	rude.pick(_which(rude, "Buy a big mango"), 200)
	check(rude.price == 30, "and for 30 without a greeting: %d" % rude.price)
	check(_which(rude, "Ask") == 0, "one asks once")


func test_invalid_kind_and_index_are_guarded() -> void:
	var low := Trade.new(-1, -5)
	check(low.kind == 0 and low.bought == 0, "low kind and bought clamped")
	check(not low.answers().is_empty(), "low kind still offers answers")
	check(low.cost(-1) == 0 and low.cost(99) == 0, "invalid item cost is 0")
	low._sell(-1, 500)
	low._sell(99, 500)
	check(low.price == 0 and low.bought == 0, "invalid item sell is ignored")
	var high := Trade.new(99)
	check(high.kind == Trade.SELLERS.size() - 1, "high kind clamped")
	check(not high.answers().is_empty(), "high kind still offers answers")


func test_nyongeza_threshold() -> void:
	var almost := Trade.new(MarketStall.TOMATOES, Trade.REGULAR - 1)
	almost.pick(_which(almost, "Buy a ripe"), 100)
	check(almost.bought == Trade.REGULAR, "reaches regular count")
	check(is_equal_approx(almost.health, 5.0), "no nyongeza yet at regular count: %.1f" % almost.health)
	check(not almost.later.contains("nyongeza"), "no nyongeza line yet")
	almost.pick(_which(almost, "Buy a ripe"), 100)
	check(almost.bought == Trade.REGULAR + 1, "passes regular count")
	check(is_equal_approx(almost.health, 7.5), "nyongeza adds half on top: %.1f" % almost.health)
	check(almost.later.contains("nyongeza"), "nyongeza line spoken")
	var clothes := Trade.new(MarketStall.CLOTHES, Trade.REGULAR + 2)
	clothes.pick(_which(clothes, "Buy a fresh"), 300)
	check(clothes.dresses and is_equal_approx(clothes.health, 0.0), "clothes never get nyongeza")


func test_no_money_nothing_bought() -> void:
	var trade := Trade.new(MarketStall.FISH)
	trade.pick(_which(trade, "Buy a whole"), 100)
	check(trade.price == 0 and trade.health == 0.0 and trade.bought == 0, "nothing without money")
	trade.pick(_which(trade, "Buy a paper"), 30)
	check(trade.price == 30, "the last shillings are enough")
	trade.pick(9, 1000)
	check(trade.price == 0, "an answer that is not there")
	trade.pick(_which(trade, "Say"), 0)
	check(trade.over, "goodbye")


func test_regulars_get_more() -> void:
	var trade := Trade.new(MarketStall.TOMATOES, Trade.REGULAR)
	trade.pick(_which(trade, "Ask"), 100)
	check(trade.cheaper, "a regular may ask at once")
	trade.pick(_which(trade, "Buy a ripe"), 100)
	check(trade.health > 5.0, "a little on top")
	for kind: int in MarketStall.KINDS:
		check(Trade.new(kind).answers().size() <= 5, "keys 1 to 5 are enough")


func test_in_the_game() -> void:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	l.place = &"mbita"
	tree.root.add_child(l)
	await tree.physics_frame
	for want: int in [MarketStall.FRUIT, MarketStall.CLOTHES]:
		var yards: TownYards = l.map.get_node("Yards")
		var seller: int = -1
		for n: int in yards.stalls.size():
			if MarketStall.sells(n) != want:
				continue
			var front: Vector3 = yards.stalls[n] * Vector3(-0.3, 0.0, -1.1)
			front.y = l.map.height_at(front) + 0.05
			l.walker.place(front, yards.stalls[n].basis.z)
			l.town.gather(front, true)
			l.town.gather(front + Vector3(4000.0, 0.0, 0.0))
			l.town.gather(front, true)
			seller = l.town.seller_near(front)
			break
		check(seller >= 0, "somebody sells")
		if seller < 0:
			continue
		check(l.offer()[0] == &"trade", "F greets: %s" % str(l.offer()))
		l.vitals.health = 50.0
		l.money = 400
		l.act()
		check(l.mode == LakeSession.Mode.TALK and l.trade != null, "they talk")
		var before: Person = l.walker.person
		l.wish.pick = _which(l.trade, "Buy")
		l._go_on_trading(0.01)
		if want == MarketStall.FRUIT:
			check(l.money == 380 and absf(l.vitals.health - 58.0) < 0.01, "an orange: %d left, health %.0f" % [l.money, l.vitals.health])
			l.wish.pick = 0
			for n: int in 2400:
				await tree.physics_frame
				l._go_on_trading(0.0)
				if Snack.of(l.walker.person) != null:
					break
			check(Snack.of(l.walker.person) != null, "it is handed over")
			var gap: Vector3 = l.walker.global_position - l._counter
			check(Vector2(gap.x, gap.z).length() < 0.3, "at the table: %.2f m off" % Vector2(gap.x, gap.z).length())
			for n: int in 1200:
				await tree.physics_frame
				if Snack.of(l.walker.person) == null or Snack.of(l.walker.person).time > 0.1:
					break
			check(Snack.of(l.walker.person) != null and Snack.of(l.walker.person)._food.visible, "and it is in the hand")
		else:
			check(l.money == 250 and l.outfit == "_b", "other clothes are paid")
			l.wish.pick = 0
			for n: int in 2400:
				await tree.physics_frame
				l._go_on_trading(0.0)
				if l.walker.person != before:
					break
			check(l.walker.person != before, "and worn, once handed over")
		l.wish.pick = _which(l.trade, "Say")
		l._go_on_trading(0.01)
		l.wish.pick = 0
		l._go_on_trading(3.0)
		check(l.mode == LakeSession.Mode.WALK and l.trade == null and l.town.busy == -1, "and goes on")
	l.free()


func test_the_market_is_remembered() -> void:
	var file: String = "user://test_market_memory.json"
	var l := LakeSession.new()
	l.memory = file
	l.outfit = "_b"
	l._customer = {"mbita 3": 4}
	l.nightlife = false
	Wound.shown = false
	l._keep_market()
	Wound.shown = true
	var again := LakeSession.new()
	again.memory = file
	again._recall_market()
	check(again.outfit == "_b" and again._customer.get("mbita 3") == 4, "clothes and custom: %s %s" % [again.outfit, again._customer])
	check(not again.nightlife, "nightlife stays switched off")
	check(not Wound.shown, "blood stays switched off")
	Wound.shown = true
	DirAccess.remove_absolute(l._market_file())
	l.free()
	again.free()


func test_one_walks_round_the_other_customer() -> void:
	var l := (load("res://scenes/lake.tscn") as PackedScene).instantiate() as LakeSession
	l.sampling = false
	l.place = &"mbita"
	tree.root.add_child(l)
	await tree.physics_frame
	var yards: TownYards = l.map.get_node("Yards")
	var done: bool = false
	for post: Dictionary in yards.posts:
		if done or not post.has("buys"):
			continue
		var stall: Transform3D = yards.stalls[post["buys"]]
		# From beyond the other customer, so that they stand in the way.
		var from: Vector3 = stall * (MarketStall.BUYER + Vector3(0.75, 0.0, -0.1))
		l.walker.place(Vector3(from.x, l.map.height_at(from) + 0.05, from.z), stall.basis.z)
		l.town.gather(from, true)
		var other: int = -1
		for n: int in l.town.people.size():
			if l.town.people[n].visible and l.town.people[n].global_position.distance_to(post["at"]) < 0.3:
				other = n
		var seller: int = l.town.seller_near(l.walker.global_position)
		if other < 0 or seller < 0 or l.town.stall_of(seller) != post["buys"]:
			continue
		done = true
		l.act()
		var least: float = INF
		for n: int in 600:
			await tree.physics_frame
			var off: Vector3 = l.town.people[other].global_position - l.walker.global_position
			least = minf(least, Vector2(off.x, off.z).length())
		var gap: Vector3 = l.walker.global_position - l._counter
		check(least > 0.42, "past the other customer: %.2f m" % least)
		check(Vector2(gap.x, gap.z).length() < 0.35, "and at the table: %.2f m off" % Vector2(gap.x, gap.z).length())
	check(done, "a stall with another customer")
	l.free()


func test_every_answer_moves_the_mouth_and_none_is_heard() -> void:
	for file: String in ResourceLoader.list_directory("res://assets/audio"):
		check(not file.begins_with("voice_"), "no voice before it has been agreed to: %s" % file)
	for kind: int in MarketStall.KINDS:
		for before: int in [0, Trade.REGULAR]:
			for first: String in ["Greet", "Ask", "Buy", "Say"]:
				var trade := Trade.new(kind, before)
				check(Spoken.LINES.has(trade.line), "a greeting for the mouth")
				trade.pick(_which(trade, first), 20)
				check(Spoken.LINES.has(trade.line), "%s: an answer for the mouth" % first)


func test_mouth_follows_the_words() -> void:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup_as("man4")
	var life: FaceLife = FaceLife.of(person)
	life.say("", &"karibu")
	check(life.voice == null, "in silence")
	check(life.is_speaking(), "speaks")
	check(Spoken.opening(&"karibu", 0.15) > 0.6, "open for the a")
	for n: int in 200:
		await tree.process_frame
		if not life.is_speaking():
			break
	check(not life.is_speaking(), "and is done")
	person.free()
