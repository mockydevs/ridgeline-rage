extends TestCase
## The same inputs give the same fight, a fighter that is left alone changes nothing, and what it
## costs to have one.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")


## Four riders abreast through a scripted brawl, or merely riding. Returns every bike's path.
func _ride(armed: bool, brawl: bool) -> Array[Vector3]:
	# Always start from inside a physics frame: coming from an idle frame, the first step would be
	# counted before the bikes had moved, and the whole path would be one step late.
	await physics_steps(1)
	var rig: RefCounted = Rig.new(self)
	for i: int in 4:
		rig.add([&"savanna_450", &"mbuzi_300", &"nyati_650", &"savanna_450"][i], i * 1.15, 0.0, 12.0,
				&"hardpack", armed)
	var hits: Array[Array] = []
	if armed:
		hits = rig.record()
	var path: Array[Vector3] = []
	for n: int in 420:
		rig.inputs[0].steer = 0.12 * sin(n * 0.02)
		if brawl:
			if n == 60:
				rig.attack(0, RiderInput.Attack.KICK, 1)
			if n == 90:
				rig.attack(3, RiderInput.Attack.PUNCH, -1)
			if n == 120:
				rig.attack(2, RiderInput.Attack.PUNCH, -1)
			rig.inputs[1].block = n > 100 and n < 200
		await rig.step(1)
		for bike: Bike in rig.bikes:
			path.append(bike.global_position)
	if brawl:
		check(hits.size() >= 2, "there was a fight: %d blows" % hits.size())
	await rig.free_all()
	return path


## The physics engine itself varies by a fraction of a millimetre between identical runs (without
## any fighter too), according to which body numbers it hands out.
func _most_apart(a: Array[Vector3], b: Array[Vector3]) -> float:
	var most: float = 0.0 if a.size() == b.size() else INF
	for i: int in mini(a.size(), b.size()):
		most = maxf(most, a[i].distance_to(b[i]))
	return most


func test_the_same_inputs_give_the_same_fight() -> void:
	var first: Array[Vector3] = await _ride(true, true)
	var second: Array[Vector3] = await _ride(true, true)
	var apart: float = _most_apart(first, second)
	check(apart < 0.002, "the same to the millimetre: %.6f m apart" % apart)


func test_fighters_nobody_uses_change_nothing() -> void:
	var without: Array[Vector3] = await _ride(false, false)
	var with: Array[Vector3] = await _ride(true, false)
	var apart: float = _most_apart(without, with)
	check(apart < 0.001, "identical paths: %.6f m apart" % apart)


func test_cost_of_an_idle_fighter() -> void:
	var rig: RefCounted = Rig.new(self)
	for i: int in 4:
		rig.add(&"savanna_450", i * 2.0, 0.0, 10.0)
	await rig.step(30)
	var steps: int = 3000
	var started: int = Time.get_ticks_usec()
	for n: int in steps:
		for i: int in 4:
			rig.fighters[i].step(rig.inputs[i], Rig.DT)
	var each: float = float(Time.get_ticks_usec() - started) / (steps * 4)
	print("  idle fighter: %.2f us a step" % each)
	check(each < 30.0, "%.1f us per fighter per step" % each)
	check(rig.fighters[0].state == Fighter.State.IDLE, "still idle")
	await rig.free_all()
