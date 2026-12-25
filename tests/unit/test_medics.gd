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
	var through: int = 0
	var time: float = 0.0
	while time < 150.0:
		await tree.process_frame
		time += 1.0 / 120.0
		if hurt in medics.folk:
			hurt.step(1.0 / 120.0, Vector3.ZERO, null)
		if medics.rescue != null:
			stages[medics.rescue.stage] = true
			if medics.rescue.aboard:
				off = maxf(off, hurt.person.global_transform.origin.distance_to(medics.rescue.stretcher.bed().origin))
				rides = maxf(rides, Errand.flat(hurt.person.global_position, at))
		if medics.car != null and medics.car.there:
			for one: Medics.Medic in medics.crew:
				if one.out and medics.car.is_inside(one.person.global_position):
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
