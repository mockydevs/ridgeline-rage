extends TestCase

const DT: float = 1.0 / 120.0
const G: float = 9.81


## Drops a mass standing on one unit and returns the deepest and final compression and speed.
func _settle(mass: float, height: float, seconds: float) -> Dictionary:
	var spec := BikeSpec.new()
	var x: float = 0.0
	var v: float = sqrt(2.0 * G * height)
	var deepest: float = 0.0
	var lowest_force: float = 0.0
	var airborne_height: float = 0.0
	for i: int in int(seconds / DT):
		var f: float = Suspension.force(spec, false, x, v)
		lowest_force = minf(lowest_force, f)
		v += (G - f / mass) * DT
		x += v * DT
		deepest = maxf(deepest, x)
		airborne_height = maxf(airborne_height, -x)
	return {"deepest": deepest, "x": x, "v": v, "lowest_force": lowest_force, "bounce": airborne_height}


func test_static_sag_settles_near_ten_centimetres() -> void:
	var result: Dictionary = _settle(92.5, 0.0, 5.0)
	check_between(result["x"], 0.09, 0.11, "sag carrying half of bike and rider")
	check_near(result["v"], 0.0, 0.001, "comes to rest")


func test_three_metre_drop_is_stopped() -> void:
	var result: Dictionary = _settle(85.0, 3.0, 6.0)
	check_between(result["deepest"], 0.31, 0.50, "uses all travel but does not run away")
	check(result["lowest_force"] >= 0.0, "force never pulls")
	check(result["bounce"] < 0.5, "does not spring back near the drop height: %.2f m" % result["bounce"])
	check_between(result["x"], 0.07, 0.11, "settles back to sag")


func test_no_force_when_extended() -> void:
	var spec := BikeSpec.new()
	check_near(Suspension.force(spec, true, 0.0, 3.0), 0.0, 0.0, "fully extended")
	check_near(Suspension.force(spec, true, -0.05, 3.0), 0.0, 0.0, "hanging")


func test_fast_rebound_never_pulls() -> void:
	var spec := BikeSpec.new()
	check_near(Suspension.force(spec, true, 0.02, -5.0), 0.0, 0.0, "clamped")


func test_damping_removes_energy_over_a_cycle() -> void:
	var spec := BikeSpec.new()
	var work: float = 0.0
	var steps: int = 1000
	var period: float = 0.5
	var dt: float = period / steps
	for i: int in steps:
		var phase: float = TAU * (i + 0.5) / steps
		var x: float = 0.15 + 0.05 * sin(phase)
		var v: float = 0.05 * TAU / period * cos(phase)
		work += Suspension.force(spec, false, x, v) * v * dt
	check(work > 1.0, "net energy absorbed, got %.3f J" % work)


func test_rebound_is_stiffer_than_compression() -> void:
	var spec := BikeSpec.new()
	var still: float = Suspension.force(spec, false, 0.15, 0.0)
	var closing: float = Suspension.force(spec, false, 0.15, 0.5) - still
	var opening: float = still - Suspension.force(spec, false, 0.15, -0.5)
	check(closing > 0.0, "compression damping resists closing")
	check(opening > closing, "rebound damps harder")


func test_bump_stop_is_progressive_without_a_jump() -> void:
	var spec := BikeSpec.new()
	var step: float = 0.001
	var last_force: float = 0.0
	var last_gain: float = 0.0
	var largest_jump: float = 0.0
	for i: int in range(1, 450):
		var f: float = Suspension.force(spec, true, i * step, 0.0)
		var gain: float = f - last_force
		check(gain > 0.0 and gain >= last_gain - 0.01, "stiffness never drops at %.3f m" % (i * step))
		largest_jump = maxf(largest_jump, gain - last_gain if i > 1 else 0.0)
		last_force = f
		last_gain = gain
	check(largest_jump < 5.0, "no step in force or stiffness: %.2f N" % largest_jump)
	var near_top: float = Suspension.force(spec, true, 0.30, 0.0) - Suspension.force(spec, true, 0.29, 0.0)
	var mid: float = Suspension.force(spec, true, 0.11, 0.0) - Suspension.force(spec, true, 0.10, 0.0)
	check(near_top > 5.0 * mid, "much stiffer near full travel")
