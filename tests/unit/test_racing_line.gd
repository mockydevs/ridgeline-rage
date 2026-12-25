extends TestCase


## Flat ground, or a shape along -Z given by a function, with one surface.
class Ground:
	var height: Callable = func(_z: float) -> float: return 0.0
	var surface: StringName = &"hardpack"

	func height_at(at: Vector3) -> float:
		return height.call(at.z)

	func normal_at(_at: Vector3) -> Vector3:
		return Vector3.UP

	func surface_at(_at: Vector3) -> SurfaceSpec:
		return Surfaces.get_surface(surface)


## A straight of 150 m towards -Z, a half circle to one side, and the same straight back.
func _hairpin(radius: float, side: float, ground: Ground) -> RacingLine:
	var curve := Curve3D.new()
	for i: int in 151:
		curve.add_point(Vector3(0.0, 0.0, -i))
	var steps: int = ceili(PI * radius)
	for i: int in range(1, steps + 1):
		var a: float = PI * i / steps
		curve.add_point(Vector3(side * radius * (1.0 - cos(a)), 0.0, -150.0 - radius * sin(a)))
	for i: int in range(1, 151):
		curve.add_point(Vector3(side * radius * 2.0, 0.0, -150.0 + i))
	return RacingLine.new(curve, ground)


func _straight(length: int, ground: Ground) -> RacingLine:
	var curve := Curve3D.new()
	for i: int in length + 1:
		curve.add_point(Vector3(0.0, 0.0, -i))
	return RacingLine.new(curve, ground)


func test_route_notes() -> void:
	for side in [1.0, -1.0]:
		var line := _hairpin(14.0, side, Ground.new())
		check(RaceHud.route_note(line, 5, line.length, false) == "", "clear straight")
		var expected := "Right bend" if side > 0 else "Left bend"
		check(RaceHud.route_note(line, 120, line.length, false).begins_with(expected), expected)
		check(RaceHud.route_note(line, 120, 150, true) == "Rejoin trail", "end of branch")
		check(RaceHud.route_note(line, 120, 150, false) == "Finish ahead", "finish")


func test_shape() -> void:
	for side: float in [1.0, -1.0]:
		var line: RacingLine = _hairpin(10.0, side, Ground.new())
		var middle: float = 150.0 + PI * 5.0
		check_near(line.length, 300.0 + PI * 10.0, 1.0, "length")
		check_near(line.curvature_at(middle), side * 0.1, 0.012, "curvature, right positive")
		check_near(line.curvature_at(60.0), 0.0, 0.001, "curvature of the straight")
		check_near(line.offset_at(Vector3(2.0, 0.0, -60.0), 60.0), 2.0, 0.05, "offset, right positive")
		check_near(line.nearest(Vector3(1.0, 0.0, -60.4)), 60.4, 0.1, "nearest progress")
		check(line.direction_at(10.0).distance_to(Vector3.FORWARD) < 0.01, "direction")


func test_hairpin_legs_never_swap() -> void:
	# Legs 8 m apart, and a rider who drifts to 5 m from their own: the other leg is nearer.
	var line: RacingLine = _hairpin(4.0, 1.0, Ground.new())
	var progress: float = line.nearest(Vector3(0.0, 0.0, -10.0))
	var back: int = 0
	for i: int in range(10, 140):
		var next: float = line.nearest(Vector3(minf((i - 10) * 0.2, 5.0), 0.0, -i), progress)
		if next < progress - 0.5:
			back += 1
		progress = next
	check(back == 0 and progress < 141.0, "jumped to the other leg: at %.0f" % progress)
	check(line.nearest(Vector3(5.0, 0.0, -100.0)) > 160.0, "without a hint the other leg is nearest")


func _limits() -> RacingLine.Limits:
	return RacingLine.Limits.new()


func test_slows_for_a_hairpin() -> void:
	var line: RacingLine = _hairpin(8.0, 1.0, Ground.new())
	var speeds: PackedFloat32Array = line.speed_profile(_limits())
	var apex: float = line.speed_at(speeds, 150.0 + PI * 4.0)
	# 0.85 grip, 0.6 of it used, 8 m: about 6.3 m/s.
	check_between(apex, 5.5, 7.0, "speed in the hairpin")
	check(line.speed_at(speeds, 60.0) > 20.0, "slow on the straight")
	var hardest: float = 0.0
	for i: int in range(5, 150):
		var drop: float = line.speed_at(speeds, i) ** 2 - line.speed_at(speeds, i + 1) ** 2
		hardest = maxf(hardest, drop * 0.5)
	check_between(hardest, 2.0, 0.85 * 0.55 * 9.8 + 0.2, "braking the profile asks for")
	var loose := Ground.new()
	loose.surface = &"gravel"
	var slow: RacingLine = _hairpin(8.0, 1.0, loose)
	check(slow.speed_at(slow.speed_profile(_limits()), 150.0 + PI * 4.0) < apex * 0.9, "gravel is not slower")


## Where braking from 25 m/s-and-more down to a mark has to start.
func _braking_starts(ground: Ground) -> float:
	var line: RacingLine = _straight(300, ground)
	line.set_speed_mark(250.0, 300.0, 6.0)
	var speeds: PackedFloat32Array = line.speed_profile(_limits())
	check_near(line.speed_at(speeds, 260.0), 6.0, 0.01, "speed mark")
	for i: int in range(0, 250):
		if line.speed_at(speeds, i) < 20.0:
			return i
	return 250.0


func test_brakes_earlier_downhill_and_on_gravel() -> void:
	var flat: float = _braking_starts(Ground.new())
	var down := Ground.new()
	down.height = func(z: float) -> float: return 0.2 * z
	var gravel := Ground.new()
	gravel.surface = &"gravel"
	var on_slope: float = _braking_starts(down)
	var on_gravel: float = _braking_starts(gravel)
	print("  braking from 20 m/s starts at %.0f flat, %.0f downhill, %.0f gravel" % [flat, on_slope, on_gravel])
	check(on_slope < flat - 15.0, "downhill braking no earlier")
	check(on_gravel < flat - 8.0, "gravel braking no earlier")


func test_jump_speed_lands_gently() -> void:
	# A take-off of 1.2 m in 10 m, and flat ground after a 7 m table and a 14 m landing.
	var jump := Ground.new()
	jump.height = func(z: float) -> float:
		var x: float = -z - 100.0
		if x < 0.0:
			return 0.0
		if x < 10.0:
			return 1.2 * pow(x / 10.0, 2.0)
		return 1.2 if x < 17.0 else 1.2 * (1.0 - smoothstep(0.0, 14.0, x - 17.0))
	var line: RacingLine = _straight(250, jump)
	check(line.lips().size() == 1, "lips %s" % line.lips())
	var speeds: PackedFloat32Array = line.speed_profile(_limits())
	var lip: float = line.lips()[0] * line.spacing
	check_near(lip, 110.0, 1.5, "where the lip is")
	var speed: float = line.speed_at(speeds, lip)
	# Fly it independently of the line's own sum.
	var at := Vector2(lip, jump.height_at(Vector3(0.0, 0.0, -lip)))
	var velocity: Vector2 = Vector2(1.0, 0.24).normalized() * speed
	while at.y >= jump.height_at(Vector3(0.0, 0.0, -at.x)) - 0.01 and at.x < 200.0:
		velocity.y -= 9.8 * 0.002
		at += velocity * 0.002
	var slope: float = (jump.height_at(Vector3(0.0, 0.0, -at.x - 0.5)) - jump.height_at(Vector3(0.0, 0.0, -at.x + 0.5)))
	var impact: float = -velocity.dot(Vector2(-slope, 1.0).normalized())
	print("  jump at %.1f m/s: lands %.1f m out at %.1f m/s into the ground" % [speed, at.x - lip, impact])
	check_between(speed, 9.0, 24.0, "speed at the lip")
	check(impact < 4.2, "lands hard: %.1f m/s" % impact)


func test_rival_driver_torque_curve_edge_cases() -> void:
	var empty := BikeSpec.new()
	empty.torque_curve = PackedVector2Array()
	check(RivalDriver._torque(empty, 5000.0) == 0.0, "empty torque curve safe")
	var one := BikeSpec.new()
	one.torque_curve = PackedVector2Array([Vector2(4000, 42)])
	check(RivalDriver._torque(one, 6000.0) == 42.0, "single-point torque curve safe")
	var dup := BikeSpec.new()
	dup.torque_curve = PackedVector2Array([Vector2(3000, 30), Vector2(3000, 50)])
	check(is_finite(RivalDriver._torque(dup, 3000.0)), "duplicate rpm safe")
