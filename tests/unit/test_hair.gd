extends TestCase
## Braids, ponytails and long hair hang by themselves and lie on the back.

const STEP: float = 1.0 / 60.0


func _somebody(called: String) -> Person:
	var one := Person.new()
	tree.root.add_child(one)
	one.setup_as(called)
	one.set_process(false)
	return one


func _swing(one: Person) -> HairSwing:
	return one.find_children("*", "HairSwing", true, false)[0] as HairSwing


func test_who_has_hanging_hair() -> void:
	for called: String in Person.NAMES:
		var one: Person = _somebody(called)
		var hair: String = (Person.WEARS[called.trim_suffix("_b")] as Dictionary).get("Hair", "")
		check(one.find_children("*", "HairSwing", true, false).size() == (1 if HairSwing.can(hair) else 0), "%s: %s" % [called, hair])
		one.free()


func test_hair_swings_and_never_enters_the_back() -> void:
	for called: String in ["woman", "woman2", "woman3"]:
		var one: Person = _somebody(called)
		var hair: HairSwing = _swing(one)
		hair.set_process(false)
		var part: MeshInstance3D = one.find_child("Hair", true, false)
		var most: float = 0.0
		var deepest: float = 0.0
		var stretched: float = 0.0
		var rests: float = 0.0
		for i: int in 420:
			# Stands, runs, stops at once, stands.
			one.gait = 3.4 if i > 60 and i < 200 else 0.0
			one.position.z -= one.gait * STEP
			one.pose(STEP)
			hair._process(STEP)
			var off: Vector3 = part.get_instance_shader_parameter(&"end_off")
			if i > 60 and i < 260:
				most = maxf(most, off.length())
			if i > 400:
				rests = maxf(rests, off.length())
			var chest: Transform3D = one._skeleton.global_transform * one._skeleton.get_bone_global_pose(hair._chest) * Transform3D(hair._flat, Vector3.ZERO)
			var seen: Vector3 = hair._at[1] - chest.origin
			var side: float = seen.dot(chest.basis.x) / HairSwing.BACK
			deepest = maxf(deepest, hair._off[1] * sqrt(maxf(1.0 - side * side, 0.1)) - seen.dot(chest.basis.z))
			stretched = maxf(stretched, absf(hair._at[0].distance_to(hair._root) - hair._own[0].distance_to(hair._own[1])))
		check(most > 0.03, "%s: it swings, %.3f m" % [called, most])
		check(most < 0.6, "%s: it does not fly off, %.3f m" % [called, most])
		check(deepest < 0.01, "%s: it stays behind the back, %.3f m inside" % [called, deepest])
		check(stretched < 0.05, "%s: it keeps its length, %.3f m" % [called, stretched])
		check(rests < 0.14, "%s: it comes to rest near its own shape, %.3f m" % [called, rests])
		one.free()


func test_in_a_fast_boat_it_does_not_stand_out() -> void:
	# How they hold themselves changes it by a third: from 0.24 to 0.39 m over 24 of them. Always the same few.
	for start: float in [0.0, 5.1, 11.9, 20.4, 34.0]:
		var one: Person = _somebody("woman3")
		one.motion.starts(start)
		var hair: HairSwing = _swing(one)
		hair.set_process(false)
		one.sitting = true
		# Dropping onto the seat throws the hair about as well: that is not the wind.
		for i: int in 90:
			one.pose(STEP)
			hair._process(STEP)
		var most: float = 0.0
		for i: int in 240:
			one.position.z -= minf(i * 0.1, 14.0) * STEP
			one.pose(STEP)
			hair._process(STEP)
			most = maxf(most, (one.find_child("Hair", true, false) as MeshInstance3D).get_instance_shader_parameter(&"end_off").length())
		check(most < 0.4, "blown back %.2f m" % most)
		one.free()


func test_put_elsewhere_it_goes_along() -> void:
	var one: Person = _somebody("woman2")
	var hair: HairSwing = _swing(one)
	hair.set_process(false)
	one.pose(STEP)
	hair._process(STEP)
	one.position = Vector3(300.0, 5.0, -80.0)
	one.pose(STEP)
	hair._process(STEP)
	check(hair._at[1].distance_to(hair._root) < 0.6, "the end is with the head")
	one.free()


func test_what_it_costs() -> void:
	var one: Person = _somebody("woman3")
	var hair: HairSwing = _swing(one)
	hair.set_process(false)
	one.pose(STEP)
	hair._process(STEP)
	var best: float = INF
	for round_: int in 8:
		var from: int = Time.get_ticks_usec()
		for i: int in 50:
			hair._process(STEP)
		best = minf(best, (Time.get_ticks_usec() - from) / 50.0)
	print("     hair of one person: %.0f us a frame" % best)
	check(best < 250.0, "hair is cheap, %.0f us" % best)
	one.free()
