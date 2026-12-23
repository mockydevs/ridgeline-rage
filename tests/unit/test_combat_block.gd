extends TestCase
## Blocking: what it takes off a blow, which side it covers, and that it cannot be held for ever.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
const PUNCH: RiderInput.Attack = RiderInput.Attack.PUNCH
const KICK: RiderInput.Attack = RiderInput.Attack.KICK


## Impulse in N s that gets through, and how far the target is pushed in 1.5 s.
func _blow(kind: RiderInput.Attack, blocking: bool, apart: float, steer: float) -> Array:
	var rig: RefCounted = Rig.new(self)
	rig.add(&"savanna_450", 0.0, 0.0, 12.0)
	rig.add(&"savanna_450", apart, 0.0, 12.0)
	await rig.step(60)
	var hits: Array[Array] = rig.record()
	rig.inputs[1].block = blocking
	rig.inputs[0].steer = steer
	await rig.step(2)
	var path = Rig.Path.new(rig.bikes[1])
	rig.attack(0, kind, 1)
	var most: float = 0.0
	for i: int in 180:
		if i == 40:
			rig.inputs[0].steer = 0.0
		await rig.step(1)
		most = maxf(most, path.off(rig.bikes[1]))
	var result: Array = [(hits[0][2] as Vector3).length() if hits.size() == 1 else -1.0, most,
			hits[0][3] if hits.size() == 1 else false]
	await rig.free_all()
	return result


func test_a_block_takes_off_what_it_should_and_a_kick_beats_it() -> void:
	for case_: Array in [[PUNCH, 0.25, 1.15, 0.0], [KICK, 0.8, 1.15, 0.0], [PUNCH, 0.5, 1.05, 0.3]]:
		var open: Array = await _blow(case_[0], false, case_[2], case_[3])
		var guarded: Array = await _blow(case_[0], true, case_[2], case_[3])
		var label: String = "shove" if case_[3] != 0.0 else ("kick" if case_[0] == KICK else "punch")
		check(guarded[2] and not open[2], "%s: reported as blocked" % label)
		check_near(guarded[0] / open[0], case_[1], 0.05, "%s: share through a block" % label)
		if case_[0] == KICK:
			check(guarded[1] > 0.25,
					"a kick still shifts a guarded rider: %.2f m of %.2f" % [guarded[1], open[1]])
		print("  %s: %.0f N s open, %.0f guarded; off line %.2f / %.2f m" % [label, open[0], guarded[0], open[1], guarded[1]])


func test_the_guard_covers_the_side_of_the_nearest_rider() -> void:
	var rig: RefCounted = Rig.new(self)
	rig.add(&"savanna_450", 0.0, 0.0, 8.0)
	rig.add(&"savanna_450", -1.05, 0.0, 8.0)
	rig.add(&"savanna_450", 1.15, 0.0, 8.0)
	await rig.step(30)
	var hits: Array[Array] = rig.record()
	rig.inputs[0].block = true
	await rig.step(20)
	check(rig.fighters[0].side == -1, "guards the nearer side")
	# The far rider's punch comes from the unguarded side.
	rig.attack(2, PUNCH, -1)
	await rig.step(40)
	rig.attack(1, PUNCH, 1)
	await rig.step(40)
	check(hits.size() == 2 and hits[0][0] == 0 and not hits[0][3], "open side gets through: %s" % [hits])
	check(hits.size() == 2 and hits[1][3], "guarded side is blocked")
	await rig.free_all()


func test_a_block_gives_out_after_a_while_and_comes_back_after_a_rest() -> void:
	var rig: RefCounted = Rig.new(self)
	rig.add(&"savanna_450", 0.0, 0.0, 8.0)
	await rig.step(30)
	var fighter: Fighter = rig.fighters[0]
	rig.inputs[0].block = true
	var up: PackedInt32Array = []
	for i: int in 540:
		await rig.step(1)
		up.append(1 if fighter.state == Fighter.State.BLOCKING else 0)
	var first_down: int = up.find(0)
	check_near(first_down * Rig.DT, 1.5, 0.05, "held for at most")
	var again: int = up.find(1, first_down)
	check_near((again - first_down) * Rig.DT, 1.0, 0.05, "rest before it can go up again")
	check(again > 0 and up.find(0, again) - again > 170, "a full block again after the rest")
	rig.inputs[0].block = false
	await rig.step(2)
	check(fighter.state == Fighter.State.IDLE, "let go, arm down")
	await rig.free_all()


func test_no_attack_from_behind_a_guard() -> void:
	var rig: RefCounted = Rig.new(self)
	rig.add(&"savanna_450", 0.0, 0.0, 8.0)
	await rig.step(30)
	rig.inputs[0].block = true
	await rig.step(5)
	rig.attack(0, PUNCH, 1)
	await rig.step(5)
	check(rig.fighters[0].state == Fighter.State.BLOCKING, "still guarding")
	await rig.free_all()
