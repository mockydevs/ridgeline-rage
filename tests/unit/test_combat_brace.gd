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


## Sixteen riders on gravel, each shoved by one coming in from alongside at 1.5 to 2.8 m/s.
func _shoved(guarded: bool) -> int:
	var rig: RefCounted = Rig.new(self)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var closing: PackedFloat32Array = []
	for i: int in 16:
		var speed: float = (11.1 if i < 8 else 16.7) + rng.randf_range(-1.0, 1.0)
		var at := Vector2((i % 4) * 300.0 - 450.0, floorf(i / 4.0) * 300.0 - 450.0)
		closing.append(rng.randf_range(1.5, 2.8))
		rig.add(&"savanna_450", at.x + 40.0, at.y, speed, &"gravel")
		rig.add(BIKES[i % 8], at.x, at.y, speed, &"gravel")
	await rig.step(300)
	var way: PackedFloat32Array = []
	for i: int in 16:
		way.append(1.0 if i % 2 == 0 else -1.0)
		rig.alongside(2 * i, 2 * i + 1, 1.07 * way[i])
		rig.inputs[2 * i + 1].block = guarded
	await rig.step(1)
	var hits: Array[Array] = rig.record()
	for i: int in 16:
		rig.inputs[2 * i].steer = -0.3 * way[i]
		rig.attack(2 * i, RiderInput.Attack.PUNCH, -int(way[i]))
	await rig.step(8)
	for i: int in 16:
		rig.bikes[2 * i].linear_velocity -= rig.bikes[2 * i].global_basis.x.slide(Vector3.UP).normalized() \
				* way[i] * closing[i]
	await rig.step(520)
	var down: int = 0
	for i: int in 16:
		down += 1 if rig.bikes[2 * i + 1].is_crashed else 0
	var shoves: int = hits.filter(func(hit: Array) -> bool:
		return hit[0] % 2 == 1 and hit[1] == RiderInput.Attack.SHOVE).size()
	check(shoves == 16, "every one a shove: %d" % shoves)
	await rig.free_all()
	return down


func test_a_hard_shove_on_loose_ground_sometimes_drops_and_a_guard_saves() -> void:
	var open: int = await _shoved(false)
	var guarded: int = await _shoved(true)
	print("  shoved down on gravel: %d open, %d guarded of 16" % [open, guarded])
	check_between(open / 16.0, 0.12, 0.45, "share dropped by a hard shove")
	check(guarded == 0, "guarded riders down: %d" % guarded)
