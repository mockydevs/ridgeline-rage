extends TestCase
## Who can hit whom, how often, and when fighting is not possible.

const Rig: GDScript = preload("res://tests/unit/combat_rig.gd")
const PUNCH: RiderInput.Attack = RiderInput.Attack.PUNCH
const KICK: RiderInput.Attack = RiderInput.Attack.KICK


## The attacker in the middle, one rider each side.
func _three(speed: float = 8.0, apart: float = 1.15) -> RefCounted:
	var rig: RefCounted = Rig.new(self)
	rig.add(&"savanna_450", 0.0, 0.0, speed)
	rig.add(&"savanna_450", -apart, 0.0, speed)
	rig.add(&"savanna_450", apart, 0.0, speed)
	return rig


func test_each_side_hits_only_that_side_and_only_once() -> void:
	for side: int in [-1, 1]:
		for kind: RiderInput.Attack in [PUNCH, KICK]:
			var rig: RefCounted = _three()
			await rig.step(30)
			var hits: Array[Array] = rig.record()
			rig.attack(0, kind, side)
			await rig.step(150)
			check(hits.size() == 1, "side %d kind %d: %d hits" % [side, kind, hits.size()])
			if hits.size() == 1:
				check(hits[0][0] == (1 if side < 0 else 2), "side %d hit rider %d" % [side, hits[0][0]])
				check(signf((hits[0][2] as Vector3).x) == side, "pushed away from the attacker")
				check(rig.fighters[hits[0][0]].last_attacker == rig.fighters[0], "knows who did it")
				check(rig.fighters[3 - hits[0][0]].last_attacker == null, "the other was left alone")
			check(rig.fighters[0].state == Fighter.State.IDLE, "back to riding")
			await rig.free_all()


func test_out_of_reach_and_nobody_there_miss() -> void:
	for place: Vector2 in [Vector2(2.4, 0.0), Vector2(1.15, -1.6), Vector2(1.15, 1.6), Vector2(1.6, 0.0)]:
		var rig: RefCounted = Rig.new(self)
		rig.add(&"savanna_450", 0.0, 0.0, 8.0)
		rig.add(&"savanna_450", place.x, place.y, 8.0)
		await rig.step(30)
		var hits: Array[Array] = rig.record()
		var attacks: Array[int] = [0]
		rig.fighters[0].attacked.connect(func(_kind: RiderInput.Attack, _side: int) -> void: attacks[0] += 1)
		rig.attack(0, KICK, 1)
		await rig.step(150)
		rig.attack(0, PUNCH, 1)
		await rig.step(100)
		check(attacks[0] == 2, "swinging at nothing is allowed")
		check(hits.is_empty(), "%s is out of reach, hit %d times" % [place, hits.size()])
		await rig.free_all()


func test_a_rider_who_is_down_cannot_be_hit() -> void:
	var rig: RefCounted = _three(8.0, 1.1)
	await rig.step(30)
	var hits: Array[Array] = rig.record()
	rig.bikes[2].is_crashed = true
	rig.attack(0, KICK, 1)
	await rig.step(150)
	check(hits.is_empty(), "no kicking people on the ground")
	await rig.free_all()


func test_no_attacking_while_crashed_or_held_for_the_start() -> void:
	for held: bool in [false, true]:
		var rig: RefCounted = _three()
		await rig.step(30)
		var attacks: Array[int] = [0]
		rig.fighters[0].attacked.connect(func(_kind: RiderInput.Attack, _side: int) -> void: attacks[0] += 1)
		if held:
			rig.bikes[0].freeze = true
		else:
			rig.bikes[0].is_crashed = true
		rig.attack(0, PUNCH, 1)
		rig.inputs[0].block = true
		await rig.step(30)
		check(attacks[0] == 0 and rig.fighters[0].state == Fighter.State.IDLE,
				"held %s: neither attacks nor blocks" % held)
		await rig.free_all()


func test_a_hard_landing_drops_the_attack() -> void:
	var rig: RefCounted = Rig.new(self)
	rig.add(&"savanna_450", 0.0, 0.0, 10.0)
	await rig.step(30)
	var bike: Bike = rig.bikes[0]
	var state: BikeState = bike.get_state()
	state.position.y += 1.1
	bike.apply_state(state)
	var dropped: bool = false
	for i: int in 200:
		if bike.air_time > 0.3 and rig.fighters[0].state == Fighter.State.IDLE and not dropped:
			rig.attack(0, KICK, 1)
		var before: Fighter.State = rig.fighters[0].state
		var air: float = bike.air_time
		await rig.step(1)
		if air > 0.0 and bike.air_time == 0.0:
			check(before != Fighter.State.IDLE, "was mid-kick at touchdown")
			await rig.step(2)
			dropped = rig.fighters[0].state == Fighter.State.IDLE
			rig.attack(0, PUNCH, 1)
			await rig.step(2)
			check(rig.fighters[0].state == Fighter.State.IDLE, "both hands on the bars for a moment")
			break
	check(dropped, "the landing dropped it")
	await rig.step(120)
	rig.attack(0, PUNCH, 1)
	await rig.step(2)
	check(rig.fighters[0].state != Fighter.State.IDLE, "and free again afterwards")
	await rig.free_all()


func test_timings_and_a_late_press_is_remembered() -> void:
	var rig: RefCounted = _three()
	await rig.step(30)
	for timing: Array in [[PUNCH, 0.57], [KICK, 0.99]]:
		rig.attack(0, timing[0], 1)
		var steps: int = 0
		await rig.step(1)
		while rig.fighters[0].state != Fighter.State.IDLE and steps < 300:
			await rig.step(1)
			steps += 1
		check_near(steps * Rig.DT, timing[1], 0.03, "attack %d takes" % timing[0])
	var attacks: Array[int] = [0]
	rig.fighters[0].attacked.connect(func(_kind: RiderInput.Attack, _side: int) -> void: attacks[0] += 1)
	rig.attack(0, PUNCH, -1)
	await rig.step(2)
	rig.attack(0, PUNCH, -1) # far too early
	await rig.step(48)
	rig.attack(0, PUNCH, -1) # just before the arm is back
	await rig.step(100)
	check(attacks[0] == 2, "pressed three times, punched %d" % attacks[0])
	await rig.free_all()


func test_shove_needs_touching_bikes_and_steering_into_them() -> void:
	for case_: Array in [[1.05, 0.3, RiderInput.Attack.SHOVE], [1.05, 0.0, PUNCH], [1.05, -0.3, PUNCH], [1.17, 0.3, PUNCH]]:
		var rig: RefCounted = Rig.new(self)
		rig.add(&"savanna_450", 0.0, 0.0, 12.0)
		rig.add(&"savanna_450", case_[0], 0.0, 12.0)
		await rig.step(30)
		var hits: Array[Array] = rig.record()
		rig.inputs[0].steer = case_[1]
		rig.attack(0, PUNCH, 1)
		await rig.step(40)
		check(hits.size() == 1 and hits[0][1] == case_[2], "gap %.2f steer %.1f: %s" % [case_[0], case_[1], hits])
		if hits.size() == 1 and case_[2] == RiderInput.Attack.SHOVE:
			check_between((hits[0][2] as Vector3).length(), 30.0, 160.0, "shove impulse")
		await rig.free_all()


func test_a_harder_closing_shove_and_a_cap() -> void:
	var strength: PackedFloat32Array = []
	for closing: float in [0.0, 0.4, 2.5]:
		var rig: RefCounted = Rig.new(self)
		rig.add(&"savanna_450", 0.0, 0.0, 12.0)
		rig.add(&"savanna_450", 1.1, 0.0, 12.0)
		await rig.step(30)
		var hits: Array[Array] = rig.record()
		rig.inputs[0].steer = 0.3
		rig.attack(0, PUNCH, 1)
		await rig.step(8)
		rig.bikes[0].linear_velocity.x += closing
		await rig.step(30)
		strength.append((hits[0][2] as Vector3).length() if hits.size() == 1 else -1.0)
		await rig.free_all()
	check(strength[1] > strength[0] + 20.0, "closing speed counts: %s" % strength)
	check_near(strength[2], 160.0, 0.5, "and is capped")
