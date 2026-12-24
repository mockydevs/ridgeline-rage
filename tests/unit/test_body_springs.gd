extends TestCase
## Vehicles that move on their springs: dive, rock back, roll, bumps, and stillness in the end.

const STEP: float = 1.0 / 60.0


func _drive(springs: BodySprings, seconds: float, speed: float, accel: float, curve: float, rough: float, at: float = 0.0) -> Dictionary:
	var low := Vector3.INF
	var high := -Vector3.INF
	var odometer: float = at
	for i: int in int(seconds / STEP):
		speed = maxf(speed + accel * STEP, 0.0)
		odometer += speed * STEP
		springs.step(STEP, speed, accel if speed > 0.0 else 0.0, curve, odometer, rough)
		low = low.min(springs.pose)
		high = high.max(springs.pose)
	return {"low": low, "high": high, "speed": speed, "at": odometer}


func test_every_kind_brakes_rocks_and_rests() -> void:
	for id: StringName in [&"saloon", &"matatu", &"coach_new", &"lorry", &"tuktuk", &"boda", &"pickup_new"]:
		var springs := BodySprings.new(VehicleKinds.of(id), 5)
		_drive(springs, 3.0, 12.0, 0.0, 0.0, 0.0)
		var braked: Dictionary = _drive(springs, 2.4, 12.0, -5.0, 0.0, 0.0)
		check_between(braked["low"].x, -0.06, -0.022, "%s: the nose goes down" % id)
		var after: Dictionary = _drive(springs, 1.5, 0.0, 0.0, 0.0, 0.0)
		check_between(after["high"].x, 0.004, 0.04, "%s: it rocks back past level" % id)
		_drive(springs, 5.0, 0.0, 0.0, 0.0, 0.0)
		check(springs.pose.length() < 0.001, "%s: then it is still: %s" % [id, springs.pose])


func test_bends_and_roads() -> void:
	var rolls: Dictionary = {}
	for id: StringName in [&"saloon", &"coach_new", &"matatu"]:
		var springs := BodySprings.new(VehicleKinds.of(id), 5)
		rolls[id] = _drive(springs, 4.0, 14.0, 0.0, 0.015, 0.0)["low"].y
		check(rolls[id] < -0.015, "%s leans out of a bend to the left: %.3f" % [id, rolls[id]])
	check(rolls[&"coach_new"] < rolls[&"saloon"], "a coach leans more than a saloon")
	var shaken: Array[float] = []
	for rough: float in [1.0, 4.5]:
		var springs := BodySprings.new(VehicleKinds.of(&"saloon"), 5)
		var seen: Dictionary = _drive(springs, 12.0, 11.0, 0.0, 0.0, rough)
		shaken.append(seen["high"].z - seen["low"].z)
		check(seen["low"].z > -0.02 and seen["high"].z < 0.05, "never far up or down: %s" % seen)
		for up: float in springs.wheels:
			check_between(up, 0.0, 0.045, "a wheel on a bump, never in the road")
	print("     body up and down on tarmac %.1f mm, on murram %.1f mm" % [shaken[0] * 1000.0, shaken[1] * 1000.0])
	check_between(shaken[0], 0.001, 0.012, "tarmac")
	check(shaken[1] > shaken[0] * 2.5, "murram shakes much more")


func test_engines_tremble_at_rest_but_not_electric_ones() -> void:
	for id: StringName in [&"lorry", &"suv_ev"]:
		var springs := BodySprings.new(VehicleKinds.of(id), 5)
		var most: float = 0.0
		for i: int in 120:
			springs.step(STEP, 0.0, 0.0, 0.0, 0.0, 1.0)
			most = maxf(most, absf(springs.tremble.x))
		if id == &"lorry":
			check_between(most, 0.0008, 0.0035, "a lorry trembles")
		else:
			check(most == 0.0, "an electric car does not")


func test_cost() -> void:
	var springs := BodySprings.new(VehicleKinds.of(&"saloon"), 5)
	var best: float = INF
	for round_: int in 8:
		var from: int = Time.get_ticks_usec()
		for i: int in 200:
			springs.step(STEP, 10.0, 0.0, 0.0, i * 0.2, 2.0)
		best = minf(best, (Time.get_ticks_usec() - from) / 200.0)
	print("     %.1f us a vehicle" % best)
	check(best < 40.0, "springs of 40 vehicles stay under 1.6 ms: %.1f us" % best)
