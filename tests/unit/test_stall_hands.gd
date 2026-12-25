extends TestCase
## Hands of sellers and customers at a market stall.


func _somebody(who: String, sells: bool, kind: int, stall: Node3D, luck: int = 5) -> Person:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup_as(who)
	person.motion.starts(2.0)
	person.global_transform = stall.global_transform * Transform3D(Basis(Vector3.UP, 0.0 if sells else PI), MarketStall.SELLER if sells else MarketStall.BUYER)
	person.set_process(false)
	var hands: StallHands = StallHands.give_hands(person, stall.global_transform, kind, sells, luck)
	hands.set_process(false)
	return person


func _go(person: Person, seconds: float, each: Callable = Callable()) -> void:
	var hands: StallHands = StallHands.of(person)
	for n: int in int(seconds * 60.0):
		person.pose(1.0 / 60.0)
		hands._process(1.0 / 60.0)
		if each.is_valid():
			each.call()


func _stall(turned: float = 0.0) -> Node3D:
	var stall := Node3D.new()
	tree.root.add_child(stall)
	stall.global_transform = Transform3D(Basis(Vector3.UP, turned), Vector3(12.0, 1.0, -7.0))
	return stall


func test_resting_hands_lie_on_the_table_and_stay() -> void:
	var stall: Node3D = _stall(0.7)
	for who: String in ["woman2", "man4", "woman4_b", "man7_b"]:
		var person: Person = _somebody(who, true, MarketStall.FISH, stall)
		var hands: StallHands = StallHands.of(person)
		hands._start(StallHands.BOTH, 60.0)
		_go(person, 3.0)
		var least := Vector3.INF
		var most := -Vector3.INF
		for n: int in 60:
			_go(person, 0.1)
			var palm: Vector3 = stall.global_transform.affine_inverse() * (person.global_transform * person.joint("RightMiddleDistal"))
			least = least.min(palm)
			most = most.max(palm)
		check(least.y > MarketStall.TOP - 0.004 and most.y < MarketStall.TOP + 0.05, "%s: on the wood, %.3f to %.3f" % [who, least.y, most.y])
		check(most.distance_to(least) < 0.025, "%s: it does not slide, %.3f" % [who, most.distance_to(least)])
		check(most.z < 0.54, "%s: over the table" % who)
		person.free()
	stall.free()


func test_hands_reach_the_goods_without_a_jerk() -> void:
	var stall: Node3D = _stall()
	for kind: int in MarketStall.KINDS:
		for sells: bool in [true, false]:
			var person: Person = _somebody("woman2" if kind % 2 == 0 else "man5", sells, kind, stall)
			var hands: StallHands = StallHands.of(person)
			var seen: Array[float] = [0.0, INF]
			var was: Array[Vector3] = [Vector3.INF]
			var watch: Callable = func() -> void:
				var hand: Vector3 = person.joint("RightHand")
				if was[0] != Vector3.INF:
					seen[0] = maxf(seen[0], hand.distance_to(was[0]) * 60.0)
				was[0] = hand
				if hands._spots[1] >= 0 and hands._moves[1] > 0.7:
					var finger: Vector3 = person.global_transform * person.joint("RightMiddleProximal")
					seen[1] = minf(seen[1], finger.distance_to(stall.global_transform * (hands._goods[hands._spots[1]] as Vector3)))
			_go(person, 1.0, watch)
			hands._start(StallHands.TIDIES, 6.0)
			_go(person, 5.9, watch)
			hands._start(StallHands.HANGS_DOWN, 9.0)
			_go(person, 2.0, watch)
			check(seen[0] < 2.6, "kind %d sells %s: calm hands, %.2f m/s" % [kind, sells, seen[0]])
			check(seen[1] < 0.09, "kind %d sells %s: on the goods, %.3f m" % [kind, sells, seen[1]])
			check(maxf(hands.placed[0], hands.placed[1]) <= 0.0, "kind %d: and down again" % kind)
			person.free()
	stall.free()


func test_wanted_elsewhere_they_let_go() -> void:
	var stall: Node3D = _stall()
	var person: Person = _somebody("man4", true, MarketStall.FRUIT, stall)
	var hands: StallHands = StallHands.of(person)
	hands._start(StallHands.BOTH, 60.0)
	_go(person, 2.0)
	check(minf(hands.placed[0], hands.placed[1]) >= 1.0, "both on the table")
	hands.free = false
	_go(person, 0.5)
	check(maxf(hands.placed[0], hands.placed[1]) <= 0.0, "at once free for something else")
	hands.free = true
	person.global_position += Vector3(1.0, 0.0, 0.0)
	_go(person, 6.0)
	check(hands.playing == StallHands.HANGS_DOWN, "not away from the stall")
	StallHands.forget(person)
	check(not hands.is_processing(), "nor afterwards")
	person.free()
	stall.free()


func test_they_do_different_things_in_a_while() -> void:
	var stall: Node3D = _stall()
	var person: Person = _somebody("woman4", true, MarketStall.TOMATOES, stall, 11)
	var hands: StallHands = StallHands.of(person)
	var seen: Dictionary = {}
	_go(person, 90.0, func() -> void: seen[hands.playing] = seen.get(hands.playing, 0) + 1)
	print("  what a seller did in 90 s: ", seen)
	check(seen.size() >= 3, "rests, tidies and stands")
	person.free()
	stall.free()
