extends TestCase
## Two kicks in quick succession.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
const KICK: RiderInput.Attack = RiderInput.Attack.KICK


## Kicked from the left, then kicked back from the right `later` seconds afterwards.
func _twice(ids: Array[StringName], later: float) -> int:
	var rig: RefCounted = Rig.new(self)
	for i: int in ids.size():
		var x: float = i * 40.0
		rig.add(&"savanna_450", x - 1.35, 0.0, 12.0)
		rig.add(ids[i], x, 0.0, 12.0)
		rig.add(&"savanna_450", x + 20.0, 0.0, 12.0)
	await rig.step(60)
	var hits: Array[Array] = rig.record()
	for i: int in ids.size():
		rig.attack(3 * i, KICK, 1)
	var wait: int = roundi(later / Rig.DT)
	await rig.step(wait)
	for i: int in ids.size():
		rig.alongside(3 * i + 2, 3 * i + 1, 1.3)
	await rig.step(1)
	for i: int in ids.size():
		rig.attack(3 * i + 2, KICK, -1)
	await rig.step(420)
	var down: int = 0
	for i: int in ids.size():
		down += 1 if rig.bikes[3 * i + 1].is_crashed else 0
	check(hits.size() == 2 * ids.size(), "both kicks landed on each: %d of %d" % [hits.size(), 2 * ids.size()])
	await rig.free_all()
	return down


func test_two_kicks_in_a_second_usually_drop_and_two_far_apart_do_not() -> void:
	var ids: Array[StringName] = [&"ndama_125", &"mbuzi_300", &"kongoni_240", &"savanna_450",
			&"chalbi_450", &"nyati_650", &"marsabit_900", &"tsavo_1000"]
	var total: int = 0
	var down: int = 0
	for later: float in [0.4, 0.7, 0.95]:
		var fell: int = await _twice(ids, later)
		print("  second kick %.2f s later: %d of %d down" % [later, fell, ids.size()])
		down += fell
		total += ids.size()
	check_between(float(down) / total, 0.5, 0.9, "share knocked down by two quick kicks")
	check(await _twice(ids, 2.5) == 0, "given time to recover, nobody falls")
