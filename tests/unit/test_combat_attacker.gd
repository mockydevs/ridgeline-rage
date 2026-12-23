extends TestCase
## Kicking somebody in a corner does not drop the one who kicks.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
## Attacker's bike, steering, speed: corners of up to 30 degrees of lean on hardpack.
const CORNERS: Array[Array] = [
	[&"ndama_125", 0.8, 12.0], [&"mbuzi_300", 0.68, 12.0], [&"savanna_450", 0.8, 12.0],
	[&"savanna_450", -0.8, 13.0], [&"nyati_650", -0.68, 11.0], [&"tsavo_1000", 0.8, 12.0],
]


func test_the_attacker_stays_up_in_a_corner_kicking_either_way() -> void:
	for inside: int in [-1, 1]:
		var rig: RefCounted = Rig.new(self)
		for i: int in CORNERS.size():
			var c: Array = CORNERS[i]
			var at: float = i * 200.0 - 500.0
			rig.add(c[0], at, 0.0, c[2])
			rig.add(&"savanna_450", at + 40.0, 0.0, c[2])
			rig.inputs[2 * i].steer = c[1]
			rig.inputs[2 * i + 1].steer = c[1]
		await rig.step(300)
		var sides: PackedInt32Array = []
		for i: int in CORNERS.size():
			check_between(absf(rig.lean(2 * i)), 15.0, 30.5, "%s lean" % [CORNERS[i]])
			sides.append(-inside * int(signf(CORNERS[i][1])))
			rig.alongside(2 * i + 1, 2 * i, 1.15 * sides[i])
		await rig.step(1)
		var hits: Array[Array] = rig.record()
		for i: int in CORNERS.size():
			rig.attack(2 * i, RiderInput.Attack.KICK, sides[i])
		await rig.step(420)
		var taken: int = hits.filter(func(hit: Array) -> bool: return hit[0] % 2 == 1).size()
		check(taken == CORNERS.size(), "every kick landed: %d" % taken)
		for i: int in CORNERS.size():
			check(not rig.bikes[2 * i].is_crashed, "%s stays up kicking %s" % [CORNERS[i], "inward" if inside < 0 else "outward"])
		await rig.free_all()
