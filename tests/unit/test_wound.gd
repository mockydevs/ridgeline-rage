extends TestCase
## A cut of a blade: where it is painted, how it bleeds and stops, what lies on the ground.


func _someone(called: String, at: Vector3 = Vector3.ZERO) -> Person:
	var place := Node3D.new()
	tree.root.add_child(place)
	var person := Person.new()
	place.add_child(person)
	person.setup_as(called)
	person.position = at
	return person


## Until all cuts are painted.
func _paint(wound: Wound) -> void:
	var end: int = Time.get_ticks_msec() + 20000
	while (wound._task >= 0 or not wound._waiting.is_empty()) and Time.get_ticks_msec() < end:
		await tree.process_frame
	check(wound._task < 0, "the cut is never painted")


func test_a_cut_is_painted_where_the_blade_went() -> void:
	var person: Person = _someone("man4")
	var arm: Vector3 = (person.joint("LeftLowerArm") + person.joint("LeftHand")) * 0.5
	var wound: Wound = Wound.cut(person, person.global_transform * arm + Vector3(0.0, 0.0, -0.05), Vector3.DOWN, 0.7)
	check(wound.limb == "LeftLowerArm", "cut at the %s" % wound.limb)
	await _paint(wound)
	check(not wound._coats.is_empty(), "nothing to be seen")
	for part: MeshInstance3D in wound._coats:
		check(part.name == &"Skin", "a cut of the bare arm on the %s" % part.name)
	wound._spread = 1.0
	var trunk: Vector3 = person.global_transform * person.joint("Chest") + Vector3(0.0, 0.0, -0.16)
	check(Wound.cut(person, trunk, Vector3(1.0, -0.5, 0.0), 0.5) == wound and wound.cuts == 2, "a second wound beside the first")
	await _paint(wound)
	var cloth: int = 0
	for part: MeshInstance3D in wound._coats:
		cloth += int(part.name in [&"Clothes", &"Shirt"])
		if part.name == &"Skin":
			var kept: int = 0
			for n: int in range(2, wound._pictures[part].size(), 3):
				kept = maxi(kept, wound._pictures[part][n])
			check(kept > 200, "the first stain is gone after the second cut")
		check(part.material_overlay == wound._coats[part], "the stain is not on the %s" % part.name)
	check(cloth >= 1 and wound._coats.keys().any(func(p: Node) -> bool: return p.name == &"Shirt"), "no stain on the shirt: %s" % [wound._coats.keys().map(func(p: Node) -> String: return p.name)])
	Wound.shown = false
	for part: MeshInstance3D in wound._coats:
		check(part.material_overlay == null, "seen although it is switched off")
	Wound.shown = true
	Wound.clear(person)
	check(Wound.of(person) == null, "still wounded")
	for part: MeshInstance3D in Wound._parts(person):
		check(part.material_overlay == null, "a stain stays on the %s" % part.name)
	# To go while a cut is being worked out does no harm.
	Wound.cut(person, trunk, Vector3.DOWN, 1.0)._paint()
	person.get_parent().free()


func test_it_bleeds_less_under_a_hand_and_stops_when_bound() -> void:
	var lost: Array[float] = []
	for how: int in 3:
		var person: Person = _someone("woman2")
		var wound: Wound = Wound.cut(person, person.global_position + Vector3(0.0, 1.3, -0.15), Vector3.RIGHT, 0.8)
		await _paint(wound)
		wound.bleeds = 0.85
		wound.lost = 0.0
		wound.press(how == 1)
		if how == 2:
			wound.bind()
		for n: int in 300:
			wound._process(0.1)
		check(wound.bleeds <= 1.0 and wound.lost <= 1.0, "more than all")
		lost.append(wound.lost)
		person.get_parent().free()
	check(lost[0] > 0.1 and lost[0] < 0.5, "%.2f lost in half a minute" % lost[0])
	check(lost[1] < lost[0] * 0.3, "a hand does not help: %.2f" % lost[1])
	check(lost[2] < 0.01, "it bleeds through the bandage: %.2f" % lost[2])


func test_drops_behind_who_walks_and_a_pool_under_who_lies() -> void:
	var person: Person = _someone("man")
	var wound: Wound = Wound.cut(person, person.global_position + Vector3(0.0, 1.3, -0.15), Vector3.RIGHT, 1.0)
	await _paint(wound)
	var marks: BloodMarks = BloodMarks.near(person)
	for n: int in 600:
		person.position.z -= 0.12
		wound._process(0.1)
		marks._process(0.1)
		check(marks._marks.size() <= BloodMarks.MOST, "%d marks" % marks._marks.size())
	check(marks._marks.size() > 10, "only %d drops in 72 m" % marks._marks.size())
	person.rotation.x = -PI * 0.5
	for n: int in 200:
		wound._process(0.1)
		marks._process(0.1)
	var widest: float = 0.0
	for mark: Dictionary in marks._marks:
		widest = maxf(widest, mark["size"])
		check(absf((mark["at"] as Vector3).y) < 0.01 or mark.has("speed"), "a mark in the air")
	check(widest > 0.08 and widest <= BloodMarks.POOL, "the pool is %.2f m" % widest)
	person.get_parent().free()


func test_a_cloth_goes_round_the_limb_that_is_cut() -> void:
	var person: Person = _someone("man4")
	var arm: Vector3 = (person.joint("LeftLowerArm") + person.joint("LeftHand")) * 0.5
	var wound: Wound = Wound.cut(person, person.global_transform * arm + Vector3(0.0, 0.0, -0.05), Vector3.DOWN, 0.7)
	await _paint(wound)
	wound.bind()
	await _paint(wound)
	check(wound._bands.size() == 1, "a cloth on %d parts for a bare arm" % wound._bands.size())
	for part: MeshInstance3D in wound._bands:
		check(part.name == &"Skin", "tied on the %s" % part.name)
		check(wound._coats[part].get_shader_parameter(&"tied") == 1.0, "the cloth is not shown")
	# A cut anew beside it leaves the cloth where it is.
	Wound.cut(person, person.global_transform * person.joint("Chest") + Vector3(0.0, 0.0, -0.16), Vector3.DOWN, 0.4)
	await _paint(wound)
	check(wound._bands.size() == 1 and wound.bleeds > 0.0, "the new cut does not bleed")
	person.get_parent().free()
