extends TestCase

## Eating out of the hand: the food goes with the hand, gets to the mouth, gets smaller and is gone.


func _step(who: Person, snack: Snack, seconds: float) -> void:
	for n: int in roundi(seconds * 60.0):
		who.pose(1.0 / 60.0)
		snack._process(1.0 / 60.0)


func test_every_food_is_eaten_up() -> void:
	for body: String in ["man", "woman"]:
		var who := Person.new()
		tree.root.add_child(who)
		who.setup_as(body)
		who.set_process(false)
		for goods: Array in Trade.GOODS:
			for thing: Array in goods:
				var what: StringName = thing[3]
				if what in Food.KEPT:
					continue
				check(Food.WHOLE.has(what) or what in Food.SERVED, "%s is known" % what)
				var snack: Snack = Snack.eat(who, what)
				snack.set_process(false)
				var done: Array[bool] = [false]
				snack.finished.connect(func() -> void: done[0] = true)
				_step(who, snack, 0.65)
				var low: float = snack._food.position.y
				var nearest: float = INF
				for n: int in 80:
					_step(who, snack, 1.0 / 60.0)
					var head: Transform3D = snack._whole["Head"]
					var mouth: Vector3 = head.origin + head.basis * (snack._rest["Head"][3] as Basis).inverse() * snack._mouth
					# A long thing is bitten away from its middle.
					nearest = minf(nearest, snack._food.position.distance_to(mouth))
				check(nearest < (0.12 if Food.is_long(what) else 0.06), "%s, %s: %.3f m from the mouth" % [body, what, nearest])
				check(snack._food.position.distance_to(who.joint("RightHand")) < 0.22, "%s stays in the hand" % what)
				check(low < snack._mouth.y + (snack._rest["Head"][2] as Transform3D).origin.y - 0.2, "%s is held low between bites" % what)
				check(snack.bites >= 1, "a bite")
				_step(who, snack, Snack.ROUND * Food.BITES)
				check(done[0] and snack.bites == Food.BITES, "%s, %s: eaten up" % [body, what])
				await tree.process_frame
				check(Snack.of(who) == null, "nothing is left")
		who.free()


func test_the_next_one_replaces_the_first() -> void:
	var who := Person.new()
	tree.root.add_child(who)
	who.setup_as("woman")
	var before: int = who.get_child_count()
	Snack.eat(who, &"ugali")
	Snack.eat(who, &"orange")
	await tree.process_frame
	check(Snack.of(who).what == &"orange", "the orange")
	Snack.stop(who)
	await tree.process_frame
	check(Snack.of(who) == null, "put away")
	check(who.get_child_count() <= before + 1, "no plate is left behind")
	who.free()


## Every food, every pair: both hands get to the same spot, and nothing is seen twice.
func test_hands_meet_over_the_table() -> void:
	for pair: Array in [["man", "woman2"], ["woman", "man3"]]:
		var buyer := Person.new()
		var seller := Person.new()
		for one: Array in [[buyer, pair[0], MarketStall.COUNTER, PI], [seller, pair[1], MarketStall.SELLER, 0.0]]:
			tree.root.add_child(one[0])
			(one[0] as Person).setup_as(one[1])
			(one[0] as Person).position = one[2]
			(one[0] as Person).rotation.y = one[3]
			(one[0] as Person).set_process(false)
		for what: StringName in [&"tomato", &"mango", &"maize", &"tilapia", &"ugali", &"kachumbari", &"note", &"clothes"]:
			var meets: Vector3 = Handing.between(buyer, seller)
			var gives: Handing = Handing.give(seller, what, meets)
			var takes: Snack = Snack.eat(buyer, what, meets)
			gives.set_process(false)
			takes.set_process(false)
			var parts: Array[MeshInstance3D] = [gives._dish if Food.is_served(what) else gives._food, takes._dish if Food.is_served(what) else takes._food]
			for n: int in 90:
				for one: Array in [[buyer, takes], [seller, gives]]:
					(one[0] as Person).pose(1.0 / 60.0)
					(one[1] as Node)._process(1.0 / 60.0)
				check(not (parts[0].visible and parts[1].visible), "%s is there once" % what)
				if n == 79:
					check(parts[0].visible, "%s is held out" % what)
					var gap: float = parts[0].global_position.distance_to(parts[1].global_position)
					check(gap < 0.09, "%s, %s: hands %.3f m apart" % [pair[1], what, gap])
			check(parts[1].visible, "%s is taken" % what)
			Snack.stop(buyer)
			Handing.stop(seller)
			await tree.process_frame
		buyer.free()
		seller.free()


## The person's own hands never lie still; one that holds something stays closed all the same.
func test_the_grip_holds() -> void:
	var who := Person.new()
	tree.root.add_child(who)
	who.setup_as("man")
	who.set_process(false)
	var snack: Snack = Snack.eat(who, &"mango")
	snack.set_process(false)
	_step(who, snack, 0.7)
	var bone: int = snack.skeleton.find_bone("RightMiddleProximal")
	var grip: Quaternion = snack.skeleton.get_bone_pose_rotation(bone)
	for n: int in 60 * 7:
		who.gait = 2.5 if n > 200 else 0.0
		_step(who, snack, 1.0 / 60.0)
		var off: float = grip.angle_to(snack.skeleton.get_bone_pose_rotation(bone))
		if off > 0.05:
			check(false, "the finger moved %.2f rad after %d frames" % [off, n])
			break
	Snack.stop(who)
	_step_alone(who, 1.0)
	check(grip.angle_to(snack.skeleton.get_bone_pose_rotation(bone)) > 0.02, "and lets go afterwards")
	who.free()


func _step_alone(who: Person, seconds: float) -> void:
	for n: int in roundi(seconds * 60.0):
		who.pose(1.0 / 60.0)
