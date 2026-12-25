extends TestCase
## What a cut does to somebody: the hand on it, weaker and slower, down, and tied up by another.

const STEP: float = 1.0 / 120.0

var made: Array[Person] = []


func _somebody(number: int, at: Vector3) -> Reaction:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup(number)
	person.set_process(false)
	person.global_position = at
	person.motion.starts(1.0)
	person.pose(STEP)
	made.append(person)
	return Reaction.new(person, number)


func _floor() -> StaticBody3D:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	tree.root.add_child(ground)
	return ground


func _clear(ground: Node) -> void:
	for person: Person in made:
		person.free()
	made.clear()
	ground.free()
	for child: Node in tree.root.get_children():
		if child is BloodMarks:
			child.free()


## Steps them all as the town does.
func _pass(time: float, all: Array[Reaction]) -> void:
	var gone: float = 0.0
	while gone < time:
		await tree.process_frame
		gone += STEP
		for one: Reaction in all:
			one.step(STEP, Vector3.ZERO, null)
			one.person.pose(STEP)


func _cut(one: Reaction, bone: String, damage: float) -> void:
	var from: Vector3 = one.person.global_position - one.person.global_basis.z
	var at: Vector3 = one.person.global_transform * one.person.joint(bone)
	one.struck(from, damage, 0.0, false, at + one.person.global_basis.z * 0.1)


func test_the_cut_is_on_the_side_the_blow_came_from() -> void:
	var ground: StaticBody3D = _floor()
	var one: Reaction = _somebody(1, Vector3.ZERO)
	await physics_steps(2)
	_cut(one, "Chest", 20.0)
	check(one.wounded != null and one.wounded.bleeds(), "a cut that does not bleed")
	var at: Vector3 = one.person.global_transform.affine_inverse() * one.wounded.wound.place()
	check(at.z < one.person.joint("Chest").z, "cut from the front, but at the back")
	_clear(ground)


func test_a_hand_goes_to_the_wound() -> void:
	var ground: StaticBody3D = _floor()
	var one: Reaction = _somebody(2, Vector3.ZERO)
	one.temper = 1.0
	one.steady = 3.0
	await physics_steps(2)
	Wounded.cut(one.person, one.person.global_transform * (one.person.joint("LeftUpperArm") + Vector3(0.0, -0.05, -0.06)), Vector3.DOWN, 20.0)
	var time: float = 0.0
	while time < 1.0:
		await tree.process_frame
		time += STEP
		one.person.pose(STEP)
	await tree.process_frame
	var hurt: Wounded = Wounded.of(one.person)
	check(hurt.wound.pressed, "nothing presses on it")
	var hand: Vector3 = one.person.global_transform * one.person.joint("RightMiddleProximal")
	check(hand.distance_to(hurt.wound.place()) < 0.14, "the hand is %.2f m from the wound" % hand.distance_to(hurt.wound.place()))
	_clear(ground)


func test_whoever_loses_much_falls_and_is_tied_up() -> void:
	var ground: StaticBody3D = _floor()
	var one: Reaction = _somebody(3, Vector3.ZERO)
	one.steady = 3.0
	await physics_steps(2)
	_cut(one, "Chest", 20.0)
	var fresh: float = one.wounded.pace()
	await _pass(0.5, [one])
	var before: float = one.vitals.health
	one.vitals.step(60.0)
	check(one.vitals.health <= before, "heals while it bleeds")
	one.wounded.wound.lost = Wounded.WEAK * 0.8
	check(one.wounded.pace() < fresh - 0.2, "as quick as before")
	one.wounded.wound.lost = Wounded.WEAK + 0.02
	await _pass(6.0, [one])
	check(one.mood == Reaction.Mood.DOWN and not one.dead, "still on their feet")
	one.wounded.bind()
	await _pass(12.0, [one])
	check(one.mood != Reaction.Mood.DOWN, "stays down although it is tied up")
	one.begin_anew()
	check(Wounded.of(one.person) == null and Wound.of(one.person) == null, "somebody new has the old wound")
	_clear(ground)


func test_too_much_is_the_end() -> void:
	var ground: StaticBody3D = _floor()
	var one: Reaction = _somebody(4, Vector3.ZERO)
	await physics_steps(2)
	var told: Array[int] = [0]
	one.bled.connect(func() -> void: told[0] += 1)
	_cut(one, "Chest", 20.0)
	one.wounded.wound.lost = Wounded.DEADLY + 0.01
	await _pass(3.0, [one])
	check(one.dead and told[0] == 1, "dead %s, told %d times" % [one.dead, told[0]])
	_clear(ground)


func test_somebody_ties_it_up() -> void:
	var ground: StaticBody3D = _floor()
	var one: Reaction = _somebody(5, Vector3.ZERO)
	var other: Reaction = _somebody(6, Vector3(0.0, 0.0, -2.0))
	other.person.rotation.y = PI
	await physics_steps(2)
	var hurt: Wounded = Wounded.cut(one.person, one.person.global_transform * (one.person.joint("Chest") + Vector3(0.0, 0.0, -0.14)), Vector3.DOWN, 20.0)
	var help: Binding = Binding.begin(other, hurt)
	var time: float = 0.0
	var least: float = INF
	while time < 14.0 and not help.over:
		await tree.process_frame
		time += STEP
		# Before the next pose is laid out.
		least = minf(least, (other.person.global_transform * other.person.joint("RightMiddleProximal")).distance_to(hurt.wound.place()))
		one.person.pose(STEP)
		other.step(STEP, help.wish(), null, help.face())
		other.person.pose(STEP)
	check(help.over and hurt.wound.bound and not hurt.bleeds(), "not tied up after %.1f s" % time)
	check(least < 0.16, "the hands come no nearer than %.2f m" % least)
	_clear(ground)


func test_a_fallen_panga_can_be_found() -> void:
	var ground: StaticBody3D = _floor()
	var one: Reaction = _somebody(7, Vector3.ZERO)
	Panga.give(one.person)
	check(Panga.near(Vector3.ZERO, tree) == null, "one that is held is not on the ground")
	Panga.of(one.person).drop(Vector3.FORWARD, func(_at: Vector3) -> float: return 0.0)
	await physics_steps(2)
	var fallen: Node3D = Panga.near(one.person.global_position, tree)
	check(fallen != null, "it is not found")
	if fallen != null:
		fallen.free()
	_clear(ground)
