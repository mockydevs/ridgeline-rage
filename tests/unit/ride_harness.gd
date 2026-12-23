class_name RideHarness
extends RefCounted
## Shared rig for the ride tests: a test park, one bike and a simple autopilot.

const DT: float = 1.0 / 120.0

static var park: TestPark

var case: TestCase
var bike: Bike
var input: RiderInput = RiderInput.new()


func _init(p_case: TestCase, assist: Bike.Assist = Bike.Assist.STANDARD) -> void:
	case = p_case
	if not is_instance_valid(park):
		park = TestPark.new()
		case.tree.root.add_child(park)
		TestCase.share(park)
	bike = Bike.new()
	bike.setup((load("res://data/bikes/savanna_450.tres") as BikeModel).spec)
	bike.ground = park
	bike.input = input
	bike.assist = assist
	case.tree.root.add_child(bike)


func free_bike() -> void:
	bike.queue_free()
	await case.tree.physics_frame


## Puts the bike on the ground at x, z. Heading 0 faces -Z, positive turns right.
func place(x: float, z: float, heading: float = 0.0) -> void:
	var at := Vector3(x, 0.0, z)
	at.y = park.height_at(at)
	var up: Vector3 = park.normal_at(at)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	forward = (forward - up * forward.dot(up)).normalized()
	bike.reset_to(Transform3D(Basis(forward.cross(up), up, -forward), at))
	await step(1)


func step(count: int = 1) -> void:
	await case.physics_steps(count)


## Gives the bike a rolling start without waiting for it to accelerate.
func launch(speed: float) -> void:
	var state: BikeState = bike.get_state()
	var forward: Vector3 = -bike.global_basis.z
	state.linear_velocity = forward * speed
	state.front_wheel_speed = speed / bike.spec.front_radius
	state.rear_wheel_speed = speed / bike.spec.rear_radius
	var ratios: PackedFloat32Array = bike.spec.overall_ratios
	var gear: int = 1
	while gear < ratios.size() and state.rear_wheel_speed * ratios[gear - 1] * 60.0 / TAU > 0.85 * bike.spec.redline_rpm:
		gear += 1
	state.gear = gear
	bike.apply_state(state)


func speed() -> float:
	return Vector2(bike.linear_velocity.x, bike.linear_velocity.z).length()


## Compass heading of the nose, 0 = -Z, positive to the right.
func heading() -> float:
	var forward: Vector3 = -bike.global_basis.z
	return atan2(forward.x, -forward.z)


## Height of the lowest wheel bottom above the ground.
func clearance() -> float:
	var lowest: float = 1e9
	for wheel: WheelProbe in [bike.front_wheel, bike.rear_wheel]:
		var bottom: Vector3 = bike.global_transform * (wheel.hub - Vector3(0.0, wheel.radius, 0.0))
		lowest = minf(lowest, bottom.y - park.height_at(bottom))
	return lowest


func hold_speed(target: float) -> void:
	input.throttle = clampf((target - speed()) * 0.6 + target * target * 0.0005, 0.0, 1.0)


## Steers along the line x = line_x, riding towards -Z.
func hold_line(line_x: float) -> void:
	var off: float = bike.global_position.x - line_x
	var wanted: float = clampf(-off * 0.04, -0.15, 0.15)
	input.steer = clampf((wanted - heading()) * 1.5, -0.3, 0.3)


## Makes the whole park one surface, for manoeuvres wider than any painted strip.
func pave(id: StringName) -> void:
	var paving := Paving.new()
	paving.id = id
	bike.ground = paving


class Paving:
	var id: StringName

	func surface_at(_at: Vector3) -> SurfaceSpec:
		return Surfaces.get_surface(id)


## Every bike in the range side by side on one surface. They pass through each other.
static func line_up(p_case: TestCase, surface: StringName, assist: Bike.Assist) -> Array[RideHarness]:
	var rigs: Array[RideHarness] = []
	for model: BikeModel in BikeCatalog.bikes():
		var rig := RideHarness.new(p_case, assist)
		rig.bike.setup(model.spec)
		rig.bike.name = String(model.id)
		rig.bike.collision_mask = 1
		rig.pave(surface)
		rigs.append(rig)
	for i: int in rigs.size():
		var at := Vector3(-25.0 + 4.5 * i, 0.0, 190.0)
		at.y = park.height_at(at)
		rigs[i].bike.reset_to(Transform3D(Basis.IDENTITY, at))
	await p_case.physics_steps(120)
	return rigs


## Peak engine power within the rev range.
static func peak_kw(spec: BikeSpec) -> float:
	var best: float = 0.0
	for point: Vector2 in spec.torque_curve:
		best = maxf(best, point.y * minf(point.x, spec.redline_rpm) * TAU / 60.0 / 1000.0)
	return best


## Slip of the driven wheel as it really is now, in multiples of the tyre's peak.
func rear_slip(surface: StringName) -> float:
	var v: float = bike.forward_speed()
	var slip: float = (bike.rear_wheel.spin * bike.spec.rear_radius - v) / maxf(absf(v), 3.0)
	return slip / (bike.spec.peak_slip_ratio * Surfaces.get_surface(surface).slip_scale)


## Full throttle for five seconds. Returns one dictionary of measurements per bike.
static func launch_all(p_case: TestCase, surface: StringName, assist: Bike.Assist) -> Array[Dictionary]:
	var rigs: Array[RideHarness] = await line_up(p_case, surface, assist)
	var results: Array[Dictionary] = []
	var lines: PackedFloat32Array = []
	var slips: Array[PackedFloat32Array] = []
	for rig: RideHarness in rigs:
		results.append({"name": String(rig.bike.name), "kw": peak_kw(rig.bike.spec), "downshifts": 0,
				"loaded": 0, "pitch": 0.0, "up": 0, "longest_up": 0, "gears": PackedInt32Array([1])})
		lines.append(rig.bike.global_position.x)
		slips.append(PackedFloat32Array())
		rig.input.throttle = 1.0
	for i: int in 600:
		for n: int in rigs.size():
			rigs[n].hold_line(lines[n])
		await p_case.physics_steps(1)
		for n: int in rigs.size():
			var rig: RideHarness = rigs[n]
			var r: Dictionary = results[n]
			var gears: PackedInt32Array = r["gears"]
			var gear: int = rig.bike.drivetrain.gear
			if gear != gears[gears.size() - 1]:
				if gear < gears[gears.size() - 1]:
					r["downshifts"] += 1
				gears.append(gear)
				r["gears"] = gears
			slips[n].append(rig.rear_slip(surface))
			r["pitch"] = maxf(r["pitch"], rad_to_deg(asin(clampf(-rig.bike.global_basis.z.y, -1.0, 1.0))))
			r["up"] = 0 if rig.bike.front_wheel.contact else r["up"] + 1
			r["longest_up"] = maxi(r["longest_up"], r["up"])
			if i >= 240 and rig.bike.front_wheel.load > 0.0:
				r["loaded"] += 1
	for n: int in rigs.size():
		var sorted: PackedFloat32Array = slips[n].duplicate()
		sorted.sort()
		var r: Dictionary = results[n]
		r["kmh"] = rigs[n].speed() * 3.6
		r["crashed"] = rigs[n].bike.is_crashed
		@warning_ignore("integer_division")
		r["median_slip"] = sorted[sorted.size() / 2]
		r["most_slip"] = sorted[sorted.size() - 1]
		r["loaded_share"] = r["loaded"] / 360.0
		print("  %-13s %-10s %4.0f kW %4.0f km/h, gears %s, slip x%.1f (max x%.1f), pitch %.1f, front loaded %.0f%%" %
				[r["name"], surface, r["kw"], r["kmh"], r["gears"], r["median_slip"], r["most_slip"], r["pitch"],
				r["loaded_share"] * 100.0])
		rigs[n].bike.queue_free()
	await p_case.physics_steps(1)
	return results
