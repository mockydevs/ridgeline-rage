extends TestCase


func test_harm_and_healing() -> void:
	var vitals := Vitals.new()
	var seen: Array = []
	vitals.hurt.connect(func(amount: float, _from: Node3D) -> void: seen.append(amount))
	vitals.hit(20.0)
	vitals.hit(-5.0)
	check(vitals.health == 80.0 and seen == [20.0], "harm is taken and told once")
	for n: int in 50:
		vitals.step(0.1)
	check(vitals.health == 80.0, "no healing within 6 s")
	for n: int in 35:
		vitals.step(0.1)
	check_between(vitals.health, 88.0, 92.0, "then 4 a second")
	for n: int in 200:
		vitals.step(0.1)
	check(vitals.health == Vitals.FULL, "never more than whole")


func test_down_is_told_once() -> void:
	var vitals := Vitals.new()
	var times: Array = []
	vitals.down.connect(func() -> void: times.append(1))
	vitals.hit(70.0)
	vitals.hit(70.0)
	vitals.hit(70.0)
	vitals.step(100.0)
	check(vitals.is_down() and vitals.health == 0.0 and times.size() == 1, "down once, and does not heal")
	vitals.restore()
	check(vitals.health == Vitals.FULL, "whole again when restored")


func test_nan_damage_and_delta_ignored() -> void:
	var vitals := Vitals.new()
	vitals.hit(25.0)
	vitals.hit(NAN)
	vitals.step(NAN)
	check(is_finite(vitals.health) and vitals.health == 75.0, "NaN corrupted health: %s" % vitals.health)
