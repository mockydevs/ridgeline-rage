extends TestCase
## People who sit on something that moves.

const STEP: float = 1.0 / 60.0


func _boat() -> BoatModel:
	var boat := BoatModel.new()
	boat.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	tree.root.add_child(boat)
	boat.build(0)
	return boat


func _sits(boat: BoatModel, seat: int, who: int) -> Person:
	var person := Person.new()
	person.setup(who, true)
	boat.add_child(person)
	person.sitting = true
	person.seat = BoatModel.BENCH - BoatModel.BOARDS
	person.reaching_back = seat == 8
	person.position = boat.seats()[seat]
	person.set_process(false)
	person.pose(0.0)
	return person


func test_every_way_of_sitting_is_whole() -> void:
	var boat: BoatModel = _boat()
	for who: int in 10:
		var person: Person = _sits(boat, who % 8, who)
		for way: int in Sitter.Hands.size():
			person._sitter.hands = way as Sitter.Hands
			person._sitter._restless = 100.0
			for i: int in 60:
				person.pose(STEP)
			for side: String in ["Left", "Right"]:
				var foot: Vector3 = person.joint(side + "Foot")
				check_near(foot.y, person.ankle, 0.03, "%s way %d: the %s foot is on the boards" % [who, way, side])
				var wrist: Vector3 = person.joint(side + "Hand")
				var out: float = -1.0 if side == "Left" else 1.0
				check(wrist.x * out > -0.03 and wrist.y > person.seat - 0.02, "%s way %d: the %s hand is on its own side and over the seat: %s" % [who, way, side, wrist])
			check(person.joint("Head").y > person.seat + 0.55, "sits up")
			check(person.joint("Head").y < person.seat + 0.95, "and does not stand")
		person.free()
	boat.free()


func test_the_boatman_holds_the_tiller_wherever_it_is() -> void:
	var boat: BoatModel = _boat()
	var person: Person = _sits(boat, 8, 2)
	for turn: float in [-0.45, -0.2, 0.0, 0.2, 0.45]:
		boat.engine.rotation.y = turn
		person.pose(STEP)
		var grip: Vector3 = boat.engine.global_transform * BoatModel.GRIP
		var knuckles: Vector3 = person.global_transform * person.joint("LeftMiddleProximal")
		check(knuckles.distance_to(grip) < 0.11, "tiller at %.2f rad: %.2f m from the hand" % [turn, knuckles.distance_to(grip)])
	boat.free()


func test_balances_and_nothing_jumps() -> void:
	var boat: BoatModel = _boat()
	var person: Person = _sits(boat, 3, 4)
	var level: float = 0.0
	var fastest: float = 0.0
	var where: String = ""
	var was: Dictionary = {}
	var thrown: float = 0.0
	var speed: float = 0.0
	for i: int in 60 * 30:
		var t: float = i * STEP
		var push: float = 2.5 if t > 5.0 and t < 7.0 else (-2.5 if t > 12.0 and t < 14.0 else 0.0)
		speed += push * STEP
		boat.position += Vector3(0.0, 0.0, -speed * STEP)
		boat.position.y = sin(t * 2.4) * 0.06
		boat.basis = Basis(Vector3.BACK, sin(t * 1.7) * 0.16)
		person.pose(STEP)
		var spine: Vector3 = person.joint("Neck") - person.joint("Hips")
		if t < 5.0:
			var lean: float = absf(atan2((person.global_basis * spine).x, spine.y))
			level = maxf(level, lean)
		if t > 5.2 and t < 6.0:
			thrown = maxf(thrown, spine.z)
		for bone: String in ["Head", "LeftHand", "RightHand", "Hips"]:
			var at: Vector3 = person.joint(bone)
			if was.has(bone) and at.distance_to(was[bone]) / STEP > fastest:
				fastest = at.distance_to(was[bone]) / STEP
				where = "%s at %.1f s" % [bone, t]
			was[bone] = at
	print("     the boat rolls 9 degrees, the trunk %.0f; setting off throws the neck %.2f m back; fastest %.1f m/s (%s)" % [rad_to_deg(level), thrown, fastest, where])
	check(level < 0.12, "stays upright in a boat that rolls: %.2f rad" % level)
	check(thrown > 0.02, "setting off throws them back: %.3f m" % thrown)
	check(fastest < 1.6, "nothing jumps: %.1f m/s (%s)" % [fastest, where])
	check(person._sitter.hands != Sitter.Hands.BETWEEN or person._sitter._tossed < Sitter.ROUGH, "in rough water nobody lounges")
	boat.free()


func test_gets_up_whole() -> void:
	var boat: BoatModel = _boat()
	var person: Person = _sits(boat, 3, 4)
	person.pose(STEP)
	person.sitting = false
	person.pose(0.0)
	check(person.joint("Head").y > 1.4, "stands")
	person.sitting = true
	person.pose(STEP)
	check(person.joint("Head").y < person.seat + 0.95, "and sits down again")
	boat.free()


func test_costs_little() -> void:
	var boat: BoatModel = _boat()
	var person: Person = _sits(boat, 3, 4)
	var quickest: float = INF
	var quickest_yard: float = INF
	for i: int in 200:
		boat.basis = Basis(Vector3.BACK, sin(i * 0.05) * 0.1)
		var from: int = Time.get_ticks_usec()
		person.pose(STEP)
		quickest = minf(quickest, float(Time.get_ticks_usec() - from))
		quickest_yard = minf(quickest_yard, yard())
	print("     somebody seated takes %.0f us, yard %.0f us" % [quickest, quickest_yard])
	check(quickest < 260.0 * slower(quickest_yard), "somebody seated: %.0f us" % quickest)
	boat.free()
