extends TestCase
## Running off the Mai Mahiu trail and riding it badly: the rider saves most of it, not all.
## Scripted riders, the same on every run. The limits are well clear of what the game did before the
## rider could catch the bike (run-offs: 2 in 3 fell; clumsy riding: about 20 falls a kilometre).

const SPEC: String = "res://data/bikes/savanna_450.tres"
const RUN_OFF_SPEED: float = 20.0 ## m/s, 72 km/h
const ORDINARY: float = 30.0 ## degrees of ground; anything steeper may win

static var shared: MaiMahiu


class Run extends RefCounted:
	var bike: Bike
	var input := RiderInput.new()
	var station: float = 0.0
	var offset: float = 0.0
	var time: float = 0.0
	var far: float = 0.0
	var steepest: float = 0.0
	var over: bool = false
	var fell: bool = false
	var falls: int = 0
	var metres: float = 0.0
	var last: Vector3
	var seen: Array = []
	var keys := Vector3.ZERO ## steer, throttle, brake as a keyboard ramps them


func _map() -> MaiMahiu:
	if not is_instance_valid(shared):
		shared = MaiMahiu.new()
		tree.root.add_child(shared)
		share(shared)
		shared.plants().process_mode = Node.PROCESS_MODE_DISABLED
		shared.finish_collision()
		await physics_steps(2)
	return shared


func _rider(map: MaiMahiu, station: float, turned: float) -> Run:
	var run := Run.new()
	run.bike = Bike.new()
	run.bike.setup((load(SPEC) as BikeModel).spec)
	run.bike.ground = map
	run.bike.input = run.input
	run.bike.collision_mask = 1
	run.bike.collision_layer = 0
	tree.root.add_child(run.bike)
	run.station = station
	run.offset = station
	_place(map, run, turned)
	return run


func _place(map: MaiMahiu, run: Run, turned: float) -> void:
	var trail: Curve3D = map.trail()
	var at: Vector3 = trail.sample_baked(run.offset)
	var ahead: Vector3 = trail.sample_baked(run.offset + 2.0) - at
	var up: Vector3 = map.normal_at(at)
	at.y = map.height_at(at)
	var forward: Vector3 = Vector3(ahead.x, 0.0, ahead.z).normalized().rotated(Vector3.UP, turned)
	forward = (forward - up * forward.dot(up)).normalized()
	run.bike.reset_to(Transform3D(Basis(forward.cross(up), up, -forward), at))
	run.last = at
	run.seen = []
	run.keys = Vector3.ZERO


## Leaves the trail at 20 degrees, then brakes and steers for it again.
func test_run_offs_at_speed() -> void:
	var map: MaiMahiu = await _map()
	var trail: Curve3D = map.trail()
	var runs: Array[Run] = []
	var station: float = 60.0
	while station < trail.get_baked_length() - 80.0:
		for side: int in [-1, 1]:
			runs.append(_rider(map, station, -side * deg_to_rad(20.0)))
		station += 220.0
	await physics_steps(1)
	for run: Run in runs:
		var state: BikeState = run.bike.get_state()
		var spec: BikeSpec = run.bike.spec
		state.linear_velocity = -run.bike.global_basis.z * RUN_OFF_SPEED
		state.front_wheel_speed = RUN_OFF_SPEED / spec.front_radius
		state.rear_wheel_speed = RUN_OFF_SPEED / spec.rear_radius
		state.gear = 4
		run.bike.apply_state(state)
	for step: int in 480:
		await physics_steps(1)
		for run: Run in runs:
			if not run.over:
				_steer_back(map, run)
	var fell: int = 0
	var ordinary: int = 0
	var ordinary_fell: int = 0
	for run: Run in runs:
		fell += int(run.fell)
		if run.steepest < ORDINARY:
			ordinary += 1
			ordinary_fell += int(run.fell)
		run.bike.free()
	print("     run-offs at 72 km/h: %d of %d fell, on ground under 30 degrees %d of %d" % [fell, runs.size(),
			ordinary_fell, ordinary])
	check(fell < runs.size() * 0.7, "%d of %d run-offs fell" % [fell, runs.size()])
	check(ordinary_fell < ordinary * 0.75, "%d of %d fell on ordinary ground" % [ordinary_fell, ordinary])
	check(fell > 0, "no run-off can end in a fall any more")


func _steer_back(map: MaiMahiu, run: Run) -> void:
	var trail: Curve3D = map.trail()
	run.time += RideHarness.DT
	var at: Vector3 = run.bike.global_position
	run.offset = trail.get_closest_offset(at)
	var near: Vector3 = trail.sample_baked(run.offset)
	var off: float = Vector2(at.x - near.x, at.z - near.z).length()
	run.far = maxf(run.far, off)
	run.steepest = maxf(run.steepest, rad_to_deg(acos(clampf(map.normal_at(at).y, -1.0, 1.0))))
	if run.bike.is_crashed:
		run.fell = true
		run.over = true
		return
	var turning: bool = run.time > 0.9
	if turning and off < 1.5 and run.far > 3.0:
		run.over = true
		return
	var speed: float = run.bike.forward_speed()
	run.input.steer = 0.0
	run.input.throttle = 0.35 if speed < RUN_OFF_SPEED else 0.0
	if not turning:
		return
	var target: Vector3 = trail.sample_baked(minf(run.offset + clampf(speed * 1.3, 6.0, 25.0), trail.get_baked_length()))
	var nose: Vector3 = -run.bike.global_basis.z
	run.input.steer = clampf(Vector2(nose.x, nose.z).angle_to(Vector2(target.x - at.x, target.z - at.z)) * 1.6, -1.0, 1.0)
	run.input.throttle = clampf((7.0 - speed) * 0.25, 0.0, 0.7)
	var brake: float = clampf((speed - 7.0) * 0.08, 0.0, 0.45)
	run.input.front_brake = brake * 0.6
	run.input.rear_brake = brake


## A keyboard rider who sees the trail a quarter of a second late and only uses whole keys.
func test_clumsy_rider_on_the_trail() -> void:
	var map: MaiMahiu = await _map()
	var length: float = map.trail().get_baked_length()
	var runs: Array[Run] = []
	var station: float = 20.0
	while station < length - 400.0:
		runs.append(_rider(map, station, 0.0))
		station += 600.0
	await physics_steps(1)
	for step: int in 120 * 8:
		await physics_steps(1)
		for run: Run in runs:
			_ride_clumsily(map, run)
	var falls: int = 0
	var km: float = 0.0
	for run: Run in runs:
		falls += run.falls
		km += run.metres / 1000.0
		run.bike.free()
	print("     clumsy rider: %d falls in %.2f km" % [falls, km])
	check(km > 0.5, "rode only %.2f km" % km)
	check(falls < km * 8.0, "%d falls in %.2f km" % [falls, km])


func _ride_clumsily(map: MaiMahiu, run: Run) -> void:
	var trail: Curve3D = map.trail()
	var length: float = trail.get_baked_length()
	var bike: Bike = run.bike
	var at: Vector3 = bike.global_position
	if bike.is_crashed:
		run.falls += 1
		run.offset = minf(trail.get_closest_offset(at) + 3.0, length - 150.0)
		_place(map, run, 0.0)
		return
	var moved: float = Vector2(at.x - run.last.x, at.z - run.last.z).length()
	if moved < 1.0:
		run.metres += moved
	run.last = at
	run.offset = trail.get_closest_offset(at)
	var near: Vector3 = trail.sample_baked(run.offset)
	if Vector2(at.x - near.x, at.z - near.z).length() > 30.0 or run.offset > length - 40.0:
		run.offset = minf(run.offset + 5.0, length - 150.0)
		_place(map, run, 0.0)
		return
	var nose: Vector3 = -bike.global_basis.z
	run.seen.append([Vector2(at.x, at.z), Vector2(nose.x, nose.z), bike.forward_speed(), run.offset])
	if run.seen.size() > 30:
		run.seen.pop_front()
	var late: Array = run.seen[0]
	var speed: float = late[2]
	var o: float = late[3]
	var target: Vector3 = trail.sample_baked(minf(o + 5.0 + speed * 0.8, length))
	var angle: float = (late[1] as Vector2).angle_to(Vector2(target.x, target.z) - (late[0] as Vector2))
	var near_way: Vector3 = trail.sample_baked(o + 6.0) - trail.sample_baked(o + 3.0)
	var far_way: Vector3 = trail.sample_baked(o + 10.0 + speed * 2.0) - trail.sample_baked(o + 7.0 + speed * 2.0)
	var bend: float = absf(Vector2(near_way.x, near_way.z).angle_to(Vector2(far_way.x, far_way.z)))
	var wanted: float = lerpf(18.0, 7.0, clampf(bend / 1.2, 0.0, 1.0))
	run.keys.x = PlayerInput._ramp(run.keys.x, 0.0 if absf(angle) < 0.08 else signf(angle), RideHarness.DT, 0.2, 0.12)
	run.keys.y = PlayerInput._ramp(run.keys.y, 1.0 if speed < wanted else 0.0, RideHarness.DT, 0.15, 0.15)
	run.keys.z = PlayerInput._ramp(run.keys.z, 1.0 if speed > wanted + 3.0 else 0.0, RideHarness.DT, 0.15, 0.15)
	run.input.steer = run.keys.x
	run.input.throttle = run.keys.y
	run.input.front_brake = run.keys.z
	run.input.rear_brake = run.keys.z * 0.6
