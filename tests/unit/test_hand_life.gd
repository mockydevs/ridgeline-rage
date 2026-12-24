extends TestCase
## Hands that hang, close when somebody runs and follow the arm a moment late.

const STEP: float = 1.0 / 60.0


func _person(called: String) -> Person:
	var person := Person.new()
	tree.root.add_child(person)
	person.setup_as(called)
	person.motion.life.setup(3)
	person.motion.hands.starts(3)
	person.set_process(false)
	return person


func _run(person: Person, speed: float, steps: int) -> void:
	person.gait = speed
	for i: int in steps:
		person.position.z -= speed * STEP
		person._process(STEP)


## m from a fingertip to the wrist, against its length when straight.
func _open(person: Person, side: String, finger: String) -> float:
	var hand: Vector3 = person.joint(side + "Hand")
	var knuckle: Vector3 = person.joint(side + finger + "Proximal")
	var middle: Vector3 = person.joint(side + finger + "Intermediate")
	var tip: Vector3 = person.joint(side + finger + "Distal")
	return hand.distance_to(tip) / (hand.distance_to(knuckle) + knuckle.distance_to(middle) + middle.distance_to(tip))


func test_fists_for_running_flat_for_swimming() -> void:
	for called: String in ["man", "woman4", "man3"]:
		var person: Person = _person(called)
		_run(person, 0.0, 60)
		var hangs: float = _open(person, "Left", "Middle")
		_run(person, 3.5, 120)
		var runs: float = _open(person, "Left", "Middle")
		person.swimming = true
		_run(person, 0.9, 120)
		var swims: float = _open(person, "Left", "Middle")
		print("     %s: the middle finger is %.2f open standing, %.2f running, %.2f swimming" % [called, hangs, runs, swims])
		check(runs < hangs - 0.08, "closes for running")
		check(swims > hangs, "flat in the water")
		person.free()


func test_fingers_lie_side_by_side() -> void:
	var person: Person = _person("man")
	_run(person, 0.0, 30)
	for side: String in ["Left", "Right"]:
		var last: Vector3 = person.joint(side + "IndexDistal")
		for finger: String in ["Middle", "Ring", "Little"]:
			var tip: Vector3 = person.joint(side + finger + "Distal")
			check_between(tip.distance_to(last), 0.010, 0.036, "%s %s beside its neighbour" % [side, finger])
			last = tip
	person.free()


func test_wrist_is_late_and_nothing_jumps() -> void:
	var person: Person = _person("man")
	_run(person, 1.4, 90)
	var fastest: float = 0.0
	var bent: float = 0.0
	var before: Dictionary = {}
	for i: int in 420:
		var was: float = person.gait
		person.gait = move_toward(was, 1.4 if i < 60 else (5.5 if i < 280 else 0.0), 9.0 * STEP)
		person.push = (person.gait - was) / STEP
		person.position.z -= person.gait * STEP
		person._process(STEP)
		for side: String in ["Left", "Right"]:
			var way: Vector3 = (person.joint(side + "MiddleProximal") - person.joint(side + "Hand")).normalized()
			var arm: Vector3 = (person.joint(side + "Hand") - person.joint(side + "LowerArm")).normalized()
			bent = maxf(bent, way.angle_to(arm))
			var wrist: Quaternion = person._skeleton.get_bone_pose_rotation(person._skeleton.find_bone(side + "Hand"))
			if before.has(side):
				fastest = maxf(fastest, wrist.angle_to(before[side]) / STEP)
			before[side] = wrist
	print("     walking, sprinting and stopping: the wrist bends %.0f degrees at most, and turns at %.1f rad/s" % [rad_to_deg(bent), fastest])
	check(bent < 1.1, "no broken wrists: %.2f rad" % bent)
	check(fastest < 8.5, "nothing jumps: %.1f rad/s" % fastest)
	person.free()


func test_plays_with_the_fingers_now_and_then() -> void:
	var person: Person = _person("woman")
	person.gait = 0.0
	var least: float = 1.0
	var most: float = 0.0
	for i: int in 60 * 25:
		person._process(STEP)
		for side: int in 2:
			least = minf(least, person.motion.hands.curls[side][1])
			most = maxf(most, person.motion.hands.curls[side][1])
	check(most - least > 0.1, "in 25 s a hand moves by itself: %.2f to %.2f" % [least, most])
	person.free()


func test_hands_come_back_after_something_else_posed_them() -> void:
	var person: Person = _person("man")
	_run(person, 0.0, 30)
	var hangs: float = _open(person, "Left", "Middle")
	var climber := Climber.new()
	climber.setup(person)
	climber.on = true
	climber.curl(0, 1.0)
	check(_open(person, "Left", "Middle") < hangs - 0.1, "a fist")
	climber.on = false
	_run(person, 0.0, 5)
	check_near(_open(person, "Left", "Middle"), hangs, 0.05, "and hanging again")
	person.free()


func test_costs_little() -> void:
	var person: Person = _person("man")
	_run(person, 3.0, 60)
	var arms: Array[Transform3D] = [Transform3D(Basis(), Vector3(-0.3, 1.2, 0)), Transform3D(Basis(), Vector3(0.3, 1.2, 0))]
	var quickest: float = INF
	for i: int in 200:
		var ends: Array[Transform3D] = [Transform3D(Basis(), Vector3(-0.3, 0.95, 0.1 * sin(i * 0.2))), Transform3D(Basis(), Vector3(0.3, 0.95, -0.1 * sin(i * 0.2)))]
		var from: int = Time.get_ticks_usec()
		person.motion.hands.step(STEP, 0.5 + 0.5 * sin(i * 0.1), 0.0, false, arms, ends)
		quickest = minf(quickest, float(Time.get_ticks_usec() - from))
	print("     both hands take %.0f us" % quickest)
	check(quickest < 90.0 * slower(yard()), "both hands: %.0f us" % quickest)
	person.free()
