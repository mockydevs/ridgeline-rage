extends TestCase
## What blows do to upright bikes on flat hardpack at 12 m/s, from the lightest to the heaviest.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
const BIKES: Array[StringName] = [&"ndama_125", &"mbuzi_300", &"savanna_450", &"nyati_650", &"tsavo_1000"]


## Every target beside its own savanna_450, all blows at once. Per target: off line in 1.5 s,
## whether it fell and whether its attacker did.
func _all(kind: RiderInput.Attack) -> Array[Array]:
	var rig: RefCounted = Rig.new(self)
	for i: int in BIKES.size():
		rig.add(&"savanna_450", i * 40.0, 0.0, 12.0)
		rig.add(BIKES[i], i * 40.0 + 1.15, 0.0, 12.0)
	await rig.step(60)
	var hits: Array[Array] = rig.record()
	var paths: Array = []
	for i: int in BIKES.size():
		paths.append(Rig.Path.new(rig.bikes[2 * i + 1]))
		rig.attack(2 * i, kind, 1)
	var most: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0]
	for n: int in 480:
		await rig.step(1)
		if n < 180:
			for i: int in BIKES.size():
				most[i] = maxf(most[i], paths[i].off(rig.bikes[2 * i + 1]))
	var results: Array[Array] = []
	for i: int in BIKES.size():
		results.append([most[i], rig.bikes[2 * i + 1].is_crashed, rig.bikes[2 * i].is_crashed])
	check(hits.size() == BIKES.size(), "every blow landed once: %d" % hits.size())
	await rig.free_all()
	return results


func test_a_punch_nudges_and_never_drops() -> void:
	var results: Array[Array] = await _all(RiderInput.Attack.PUNCH)
	for i: int in BIKES.size():
		print("  punch %-11s %.2f m" % [BIKES[i], results[i][0]])
		check_between(results[i][0], 0.02, 0.4, "%s off line" % BIKES[i])
		check(not results[i][1] and not results[i][2], "%s: everyone stays up" % BIKES[i])


func test_a_kick_shoves_aside_heavier_bikes_less() -> void:
	var results: Array[Array] = await _all(RiderInput.Attack.KICK)
	for i: int in BIKES.size():
		print("  kick %-11s %.2f m" % [BIKES[i], results[i][0]])
		check_between(results[i][0], 0.5, 1.5, "%s off line" % BIKES[i])
		check(not results[i][1] and not results[i][2], "%s: everyone stays up" % BIKES[i])
	check(results[0][0] > results[2][0] and results[2][0] > results[4][0] + 0.1,
			"the heavier the bike the less it moves: %s" % [results.map(func(r: Array) -> float: return r[0])])


func test_the_attacker_feels_it_too() -> void:
	var rig: RefCounted = Rig.new(self)
	rig.add(&"savanna_450", 0.0, 0.0, 12.0)
	rig.add(&"savanna_450", 1.15, 0.0, 12.0)
	await rig.step(60)
	var hits: Array[Array] = rig.record()
	rig.attack(0, RiderInput.Attack.KICK, 1)
	var before: float = 0.0
	for i: int in 60:
		before = rig.bikes[0].linear_velocity.x
		await rig.step(1)
		if not hits.is_empty():
			break
	await rig.step(4)
	# 35% of 130 N s on a 185 kg bike is 0.25 m/s; the tyres have had a few steps to take some back.
	check_between(before - rig.bikes[0].linear_velocity.x, 0.1, 0.3, "pushed back the other way, m/s")
	await rig.free_all()
