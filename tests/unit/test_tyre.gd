extends TestCase

const LOAD: float = 1000.0


func _surface(grip: float, scale: float = 1.0) -> SurfaceSpec:
	var surface := SurfaceSpec.new()
	surface.grip = grip
	surface.slip_scale = scale
	return surface


func _force(surface: SurfaceSpec, ratio: float, angle_deg: float, load: float = LOAD) -> Vector2:
	return Tyre.force(BikeSpec.new(), surface, false, load, ratio, deg_to_rad(angle_deg))


func _peak_angle(surface: SurfaceSpec) -> float:
	var best: float = 0.0
	var at: float = 0.0
	for i: int in range(1, 400):
		var f: float = absf(_force(surface, 0.0, i * 0.1).x)
		if f > best:
			best = f
			at = i * 0.1
	return at


func _peak_ratio(surface: SurfaceSpec) -> float:
	var best: float = 0.0
	var at: float = 0.0
	for i: int in range(1, 500):
		var f: float = _force(surface, i * 0.002, 0.0).y
		if f > best:
			best = f
			at = i * 0.002
	return at


func test_signs() -> void:
	var s: SurfaceSpec = _surface(0.85)
	check(_force(s, 0.0, 4.0).x < 0.0, "patch moving right is pushed left")
	check(_force(s, 0.0, -4.0).x > 0.0, "patch moving left is pushed right")
	check(_force(s, 0.05, 0.0).y > 0.0, "driving pushes forward")
	check(_force(s, -0.05, 0.0).y < 0.0, "braking pushes back")


func test_zero_slip_and_zero_load() -> void:
	var s: SurfaceSpec = _surface(0.85)
	check(_force(s, 0.0, 0.0) == Vector2.ZERO, "no slip, no force and no NaN")
	check(_force(s, 0.1, 5.0, 0.0) == Vector2.ZERO, "no load")
	check(_force(s, 0.1, 5.0, -50.0) == Vector2.ZERO, "negative load")


func test_peak_is_at_the_expected_slip() -> void:
	check_near(_peak_angle(_surface(0.85)), 8.0, 0.2, "peak slip angle")
	check_near(_peak_ratio(_surface(0.85)), 0.12, 0.004, "peak slip ratio")
	check_near(_peak_angle(_surface(0.6, 1.5)), 12.0, 0.2, "loose ground peaks later")
	check_near(_peak_ratio(_surface(0.6, 1.5)), 0.18, 0.004, "loose ground peaks later")


func test_near_zero_is_linear() -> void:
	var s: SurfaceSpec = _surface(0.85)
	var one: float = absf(_force(s, 0.0, 0.4).x)
	var two: float = absf(_force(s, 0.0, 0.8).x)
	check_near(two / one, 2.0, 0.03, "twice the slip, twice the force")


func test_never_exceeds_peak_grip() -> void:
	var s: SurfaceSpec = _surface(0.85)
	var largest: float = 0.0
	for i: int in range(-30, 31):
		for j: int in range(-30, 31):
			largest = maxf(largest, _force(s, i / 30.0, j * 1.5).length())
	check_between(largest, 0.99 * 850.0, 850.001, "largest force over the slip grid")


func test_sliding_keeps_part_of_the_grip() -> void:
	var s: SurfaceSpec = _surface(0.85)
	check_near(_force(s, -1.0, 0.0).length(), 0.75 * 850.0, 10.0, "locked wheel")
	check_near(_force(s, 0.0, 80.0).length(), 0.75 * 850.0, 10.0, "sideways slide")


func test_smooth_across_the_whole_range() -> void:
	var s: SurfaceSpec = _surface(0.85)
	var last: float = 0.0
	var largest: float = 0.0
	for i: int in range(1, 4000):
		var f: float = _force(s, i * 0.0005, 0.0).y
		largest = maxf(largest, absf(f - last))
		last = f
	check(largest < 6.0, "no jumps: %.2f N" % largest)


func test_braking_uses_up_cornering_grip() -> void:
	var s: SurfaceSpec = _surface(0.85)
	var free: Vector2 = _force(s, 0.0, 6.0)
	var braking: Vector2 = _force(s, -0.12, 6.0)
	var locked: Vector2 = _force(s, -1.0, 6.0)
	check(absf(braking.x) < 0.75 * absf(free.x), "braking costs cornering force")
	check(absf(locked.x) < 0.15 * absf(free.x), "a locked wheel barely steers")
	check(braking.y < 0.0, "still brakes")


func test_gravel_grips_less_than_hardpack() -> void:
	var hard: float = absf(_force(_surface(0.85), 0.0, 8.0).x)
	var gravel: float = absf(_force(_surface(0.60), 0.0, 8.0).x)
	check_near(gravel / hard, 0.60 / 0.85, 0.01, "in proportion to surface grip")


func test_tyre_can_suit_one_surface() -> void:
	var spec := BikeSpec.new()
	spec.surface_grip = {&"mud": 1.25}
	var s: SurfaceSpec = _surface(0.4)
	s.id = &"mud"
	check_near(Tyre.force(spec, s, false, LOAD, 0.12, 0.0).y, 500.0, 0.5, "suited to mud")
	s.id = &"gravel"
	check_near(Tyre.force(spec, s, false, LOAD, 0.12, 0.0).y, 400.0, 0.5, "ordinary elsewhere")


func test_each_end_uses_its_own_grip() -> void:
	var spec := BikeSpec.new()
	spec.grip_front = 1.2
	spec.grip_rear = 0.8
	var s: SurfaceSpec = _surface(0.85)
	var front: float = Tyre.force(spec, s, true, LOAD, 0.12, 0.0).y
	var rear: float = Tyre.force(spec, s, false, LOAD, 0.12, 0.0).y
	check_near(front / rear, 1.5, 0.001, "front to rear")
