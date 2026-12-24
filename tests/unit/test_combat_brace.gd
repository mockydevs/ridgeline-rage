extends TestCase
## Falls, not only shifting: a guard must save riders that an open one would lose.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
const KICK: RiderInput.Attack = RiderInput.Attack.KICK
const BIKES: Array[StringName] = [&"ndama_125", &"mbuzi_300", &"kongoni_240", &"savanna_450",
		&"chalbi_450", &"nyati_650", &"marsabit_900", &"tsavo_1000"]


## Eight bikes in a hard corner, each kicked outwards from the inside. How many go down.
func _down(guarded: bool) -> int:
	var rig: RefCounted = Rig.new(self)
	for i: int in BIKES.size():
		rig.add(&"savanna_450", i * 200.0 - 700.0, 40.0, 13.0)
		rig.add(BIKES[i], i * 200.0 - 700.0, -40.0, 13.0)
		rig.inputs[2 * i].steer = 1.0
		rig.inputs[2 * i + 1].steer = 1.0
	await rig.step(300)
	for i: int in BIKES.size():
		rig.alongside(2 * i, 2 * i + 1, 1.15)
		rig.inputs[2 * i + 1].block = guarded
	await rig.step(1)
	var hits: Array[Array] = rig.record()
	for i: int in BIKES.size():
		rig.attack(2 * i, KICK, -1)
	await rig.step(360)
	var down: int = 0
	for i: int in BIKES.size():
		down += 1 if rig.bikes[2 * i + 1].is_crashed else 0
	check(hits.size() == BIKES.size(), "every kick landed: %d" % hits.size())
	await rig.free_all()
	return down


func test_a_guard_saves_riders_kicked_in_a_corner() -> void:
	var open: int = await _down(false)
	var guarded: int = await _down(true)
	print("  down: %d open, %d guarded" % [open, guarded])
	check(open >= 4 and guarded <= open / 2, "open %d, guarded %d of %d" % [open, guarded, BIKES.size()])
