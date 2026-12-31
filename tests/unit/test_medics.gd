extends TestCase
## An ambulance comes for whoever is badly hurt, its two medics help and drive off again.


## Medics of a street with only these people in it.
class Street extends Medics:
	var folk: Array[Reaction] = []

	func _everybody() -> Array[Reaction]:
		return folk

	func gone(one: Reaction) -> void:
		super(one)
		folk.erase(one)
		one.person.visible = false


var map: CityMap
var traffic: Traffic
var player: Walker
var medics: Street
var at := Vector3(57.0, 0.0, 196.0)


func _begin() -> void:
	map = CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	traffic = Traffic.for_map(RideMap.new(&"kisumu", map))
	tree.root.add_child(traffic)
	traffic.spawning = false
	player = Walker.new()
	tree.root.add_child(player)
	player.setup("man4")
	player.set_physics_process(false)
	at.y = map.height_at(at)
	player.global_position = at
	medics = Street.new()
	map.add_child(medics)
	medics.player = player
	medics.ways.height = map.height_at
	medics.streets = func() -> Traffic: return traffic
	await physics_steps(3)


func _end() -> void:
	traffic.free()
	player.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


func _somebody(number: int, off: Vector3) -> Reaction:
	var person := Person.new()
	map.add_child(person)
	person.setup(number)
	var here: Vector3 = at + off
	here.y = map.height_at(here)
	person.global_position = here
	var one := Reaction.new(person, number)
	one.height = map.height_at
	medics.folk.append(one)
	return one


func test_they_bind_the_wound_and_take_them_away_on_a_stretcher() -> void:
	await _begin()
	var hurt: Reaction = _somebody(1, Vector3(2.0, 0.0, 3.0))
	hurt.wounded = Wounded.cut(hurt.person, hurt.person.global_transform * hurt.person.joint("Chest"), Vector3(1.0, 0.0, 0.0), 40.0)
	hurt.wounded.wound.lost = Wounded.WEAK + 0.02
	check(medics.needs(hurt), "nobody minds a bleeding wound")
	var called: Array = []
	medics.called.connect(func() -> void: called.append(1))
	var came: bool = false
	var most: int = 0
	var worked: bool = false
	var car: EmergencyCar = null
	var close: float = INF
	var stages: Dictionary = {}
	var off: float = 0.0
	var rides: float = 0.0
	var shut: int = 0
	var over: Dictionary = {}
	var climbs: bool = false
	var through: int = 0
	var time: float = 0.0
	while time < 150.0:
		await tree.process_frame
		time += 1.0 / 120.0
		if hurt in medics.folk:
			hurt.step(1.0 / 120.0, Vector3.ZERO, null)
		if medics.rescue != null:
			stages[medics.rescue.stage] = true
			for name_: String in _under(medics.rescue):
				over[name_] = int(over.get(name_, 0)) + 1
			if medics.rescue.stage in [Rescue.Stage.OUT, Rescue.Stage.IN, Rescue.Stage.CLIMBS] and medics.car._opened != [1.0, 1.0]:
				shut += 1
			if medics.rescue.stage == Rescue.Stage.CLIMBS and medics.rescue.kneels.person.global_position.y > at.y + 0.5:
				climbs = true
			if medics.rescue.aboard:
				off = maxf(off, hurt.person.global_transform.origin.distance_to(medics.rescue.stretcher.bed().origin))
				rides = maxf(rides, Errand.flat(hurt.person.global_position, at))
		if medics.car != null and medics.car.there:
			for one: Medics.Medic in medics.crew:
				if one.out and medics.car.is_inside(one.person.global_position) and not (medics.rescue != null and medics.rescue.stage >= Rescue.Stage.CLIMBS and one == medics.rescue.kneels):
					through += 1
		if medics.car != null:
			car = medics.car
			came = came or car.there
		most = maxi(most, medics.crew.filter(func(one: Medics.Medic) -> bool: return one.out).size())
		worked = worked or medics.rescue != null or medics.crew.any(func(one: Medics.Medic) -> bool: return one.helps != null or one.binds != null)
		if medics.crew.size() == 2 and medics.crew[0].out and medics.crew[1].out:
			close = minf(close, Errand.flat(medics.crew[0].person.global_position, medics.crew[1].person.global_position))
		if came and medics.car == null:
			break
	check(close > 0.45, "one medic stands in the other, %.2f m" % close)
	if medics.rescue != null:
		print("  stuck at %d, %.1f s" % [medics.rescue.stage, medics.rescue._time])
	print("  all of it in %.0f s, lost %.2f" % [time, hurt.wounded.wound.lost])
	check(called.size() == 1 and came, "no ambulance: called %d, came %s" % [called.size(), came])
	check(most == 2, "%d medics got out" % most)
	check(worked and not hurt.dead and not hurt.wounded.bleeds(), "worked %s, dead %s, still bleeds %s" % [worked, hurt.dead, hurt.wounded.bleeds()])
	print("  steps %s" % [stages.keys()])
	check(stages.has(Rescue.Stage.LIFTS) and stages.has(Rescue.Stage.IN) and stages.has(Rescue.Stage.CLOSES), "not all of it: %s" % [stages.keys()])
	check(hurt not in medics.folk and not hurt.person.visible, "still lies in the street")
	check(off < 0.35 and rides > 3.0, "%.2f m from the stretcher, taken %.1f m" % [off, rides])
	print("  under the stretcher: %s" % over)
	# Whoever has lifted needs a moment to straighten up.
	check(over.values().all(func(frames: int) -> bool: return frames <= 6), "the stretcher goes over somebody: %s" % over)
	check(shut == 0, "through shut doors, in %d frames" % shut)
	check(climbs, "nobody goes with them")
	check(through == 0, "walks through the ambulance in %d frames" % through)
	check(medics.car == null and medics.crew.all(func(one: Medics.Medic) -> bool: return not one.out), "they do not go home")
	check(is_instance_valid(car) and not car._on, "the lights are still on")
	_end()
	await physics_steps(2)


func test_nobody_comes_for_a_stumble_or_the_dead() -> void:
	await _begin()
	var well: Reaction = _somebody(2, Vector3(2.0, 0.0, 3.0))
	check(not medics.needs(well), "somebody who is well needs them")
	well.mood = Reaction.Mood.DOWN
	medics._look_round(1.0)
	check(not medics.needs(well) and medics._calls < 0.0, "they come for a stumble")
	medics._look_round(Medics.LIES + 1.0)
	check(medics.needs(well), "nobody minds who lies there")
	well.dead = true
	check(not medics.needs(well), "they come for the dead")
	_end()
	await physics_steps(2)


func test_they_see_to_the_player_who_asks() -> void:
	await _begin()
	_somebody(3, Vector3(5.0, 0.0, 5.0))
	Wounded.cut(player.person, player.person.global_transform * player.person.joint("Chest"), Vector3(1.0, 0.0, 0.0), 30.0)
	var time: float = 0.0
	var asked: bool = false
	while time < 150.0:
		await tree.process_frame
		time += 1.0 / 120.0
		if not asked:
			# However far the ambulance has to come: a shallow cut closes by itself in 45 s.
			var cut: Wound = Wounded.of(player.person).wound
			cut.bleeds = maxf(cut.bleeds, 0.2)
		if not asked and medics.free_near(player.global_position) != null:
			asked = true
			medics.treat(medics.free_near(player.global_position))
		if asked and medics.car == null:
			break
	print("  the player in %.0f s" % time)
	check(asked, "nobody comes to the player")
	check(not Wounded.of(player.person).bleeds(), "the player still bleeds")
	check(medics.car == null, "they do not go home")
	_end()
	await physics_steps(2)


## Who is where the stretcher is, though nobody lifts them on to it.
func _under(rescue: Rescue) -> PackedStringArray:
	var found := PackedStringArray()
	if not rescue.stretcher.visible or rescue.stage == Rescue.Stage.LIFTS:
		return found
	var mine: Transform3D = rescue.stretcher.global_transform.affine_inverse()
	var all: Dictionary = {"pushes": rescue.pushes.person, "kneels": rescue.kneels.person}
	if not rescue.aboard:
		all["patient"] = rescue.patient.person
	for who: String in all:
		var person: Person = all[who]
		for bone: String in ["Head", "UpperChest", "Hips", "LeftFoot", "RightFoot", "LeftLowerLeg", "RightLowerLeg"] + (["LeftHand", "RightHand"] if who == "patient" else []):
			var here: Vector3 = mine * (person.global_transform * person.joint(bone))
			var free: float = 0.08 if who == "patient" else 0.0
			if absf(here.x) < Stretcher.WIDE * 0.5 + free and absf(here.z) < Stretcher.LONG * 0.5 + free:
				found.append("%s %s %s" % [Rescue.Stage.keys()[rescue.stage], who, bone])
	return found


func test_each_injury_gets_what_it_needs() -> void:
	await _begin()
	var plan_of: Callable = func(one: Reaction) -> Array: return Care.plan(one).map(func(step_: Dictionary) -> StringName: return step_["do"])
	var one: Reaction = _somebody(1, Vector3(2.0, 0.0, 3.0))
	# A light cut in the arm: pressure and a bandage, and nothing else.
	one.wounded = Wounded.cut(one.person, one.person.global_transform * one.person.joint("LeftLowerArm"), Vector3.RIGHT, 12.0)
	one.wounded.wound.limb = "LeftLowerArm"
	check(plan_of.call(one).is_empty() and Care.dressing("LeftLowerArm")["do"] == &"bandage", "too much for a scratch: %s" % [plan_of.call(one)])
	# Much blood from a limb: a tourniquet, first of all.
	one.wounded.wound.lost = Wounded.WEAK + 0.05
	check(plan_of.call(one) == [&"tourniquet", &"oxygen"], "heavy bleeding: %s" % [plan_of.call(one)])
	for limb: String in Care.LIMBS:
		one.wounded.wound.limb = limb
		one.wounded.wound._local = Vector3.ZERO
		var place: Array = Care.tourniquet(one.person, one.wounded)
		check(place[0] == limb or place[0] == Care.PARTS[limb][0], "a tourniquet on the %s for the %s" % [place[0], limb])
		check(place[1] >= Care.JOINT, "a tourniquet on the joint of the %s" % place[0])
	# None round a chest, a belly or a neck, and no collar over a cut neck.
	for part: String in ["Chest", "Hips", "Neck"]:
		one.wounded.wound.limb = part
		check(&"tourniquet" not in plan_of.call(one), "a tourniquet round the %s" % part)
	check(Care.dressing("Chest")["do"] == &"seal" and Care.dressing("Hips")["do"] == &"pack", "the wrong dressing")
	one._break_leg(false)
	one.wounded.wound.limb = "Neck"
	check(&"collar" not in plan_of.call(one), "a collar over a cut in the neck")
	# Hit by a vehicle: bleeding, breathing, neck, bones, in this order.
	one.wounded.wound.limb = "RightUpperArm"
	check(plan_of.call(one) == [&"tourniquet", &"oxygen", &"collar", &"splint"], "in the wrong order: %s" % [plan_of.call(one)])
	for do: StringName in [&"seal", &"tourniquet", &"oxygen", &"collar", &"splint"]:
		Care.put_on(one, do)
	check(one.person._skeleton.get_children().filter(func(part: Node) -> bool: return part.has_meta(&"care")).size() == 5, "not all of it is to be seen")
	one.begin_anew()
	await tree.process_frame
	check(one.broken == "" and not one.person._skeleton.get_children().any(func(part: Node) -> bool: return part.has_meta(&"care")), "the next one still wears it")
	# A head that is hurt lies higher.
	one.wounded = Wounded.cut(one.person, one.person.global_transform * one.person.joint("Head"), Vector3.RIGHT, 12.0)
	one.wounded.wound.limb = "Head"
	check(Care.raised(one), "a hurt head lies flat")
	_end()
	await physics_steps(2)


func test_they_wait_until_it_is_safe_and_splint_a_broken_leg() -> void:
	await _begin()
	var hurt: Reaction = _somebody(4, Vector3(2.0, 0.0, 3.0))
	hurt.knock(Vector3(2.0, 0.6, 0.0), at)
	hurt._break_leg(true)
	var fights: Array = [true]
	medics.unsafe = func(_there: Vector3) -> bool: return fights[0]
	var heard: PackedStringArray = []
	medics.tells.connect(func(words: String) -> void: heard.append(words))
	var early: int = 0
	var waited: float = 0.0
	var worn: int = 0
	var time: float = 0.0
	while time < 170.0:
		await tree.process_frame
		time += 1.0 / 120.0
		if hurt in medics.folk:
			hurt.step(1.0 / 120.0, Vector3.ZERO, null)
		if medics.car != null and medics.car.there and fights[0]:
			waited += 1.0 / 120.0
			early += int(medics.crew.any(func(one: Medics.Medic) -> bool: return one.out))
			fights[0] = waited < 4.0
		if medics.rescue != null and medics.rescue.aboard:
			worn = hurt.person._skeleton.get_children().filter(func(part: Node) -> bool: return part.has_meta(&"care")).size()
		if waited > 0.0 and medics.car == null:
			break
	print("  broken leg in %.0f s, heard %d: %s" % [time, heard.size(), heard])
	check(waited > 3.0 and early == 0, "they get out while there is fighting")
	check(worn == 3, "%d of oxygen, collar and splint" % worn)
	check(heard.size() >= 5 and heard.size() < 9 and "splint" in heard[-1], "they do not say what they do: %s" % heard)
	check(hurt not in medics.folk, "left behind")
	_end()
	await physics_steps(2)


func test_rescue_stops_cleanly_when_patient_has_no_tumble() -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var m := Street.new()
	root.add_child(m)
	m.set_process(false)
	m._hire()
	m._hire()
	var person := Person.new()
	root.add_child(person)
	person.setup(1)
	var hurt := Reaction.new(person, 1)
	hurt.mood = Reaction.Mood.DOWN
	var r := Rescue.new()
	root.add_child(r)
	r.begin(m, hurt, m.crew[0], m.crew[1])
	r._take_up()
	check(r.is_over(), "rescue stops when patient has no tumble")
	root.free()
