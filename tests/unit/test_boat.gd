extends TestCase
## An open boat on flat water, on waves, and on Kisumu's shore.


func _boat(rough: float = 0.0, at := Transform3D.IDENTITY) -> Boat:
	var waves := LakeWaves.new()
	waves.rough = rough
	var boat := Boat.new()
	var clock: Array[float] = [0.0]
	boat.water = func(p: Vector3) -> float:
		return waves.height_at(p.x, p.z, Engine.get_physics_frames() / 120.0 + clock[0])
	tree.root.add_child(boat)
	boat.place(at)
	return boat


func test_floats_level_with_dry_sides() -> void:
	var boat: Boat = _boat()
	await physics_steps(600)
	check(boat.global_basis.y.y > 0.995, "level: %.3f" % boat.global_basis.y.y)
	check_between(-boat.global_position.y, 0.05, 0.35, "draught")
	check(boat.linear_velocity.length() < 0.05, "at rest: %.3f m/s" % boat.linear_velocity.length())
	check(boat.engine_wet, "the propeller is in the water")
	boat.free()


func test_rights_itself_from_a_heavy_heel() -> void:
	var boat: Boat = _boat(0.0, Transform3D(Basis(Vector3.BACK, 0.6), Vector3.ZERO))
	await physics_steps(720)
	check(boat.global_basis.y.y > 0.99, "upright again: %.3f" % boat.global_basis.y.y)
	boat.free()


func test_drives_turns_and_stops() -> void:
	var boat: Boat = _boat()
	await physics_steps(120)
	boat.throttle = 1.0
	await physics_steps(1800)
	var top: float = boat.forward_speed()
	check_between(top, 6.5, 11.5, "top speed, m/s")
	check(boat.global_basis.y.y > 0.96, "does not stand on its stern: %.3f" % boat.global_basis.y.y)
	var bow: Vector3 = -boat.global_basis.z
	boat.steer = 1.0
	await physics_steps(240)
	var after: Vector3 = -boat.global_basis.z
	check(bow.cross(after).y < -0.3, "steering right turns right: %.2f" % bow.cross(after).y)
	check(boat.global_basis.y.y > 0.85, "stays upright in the turn: %.2f" % boat.global_basis.y.y)
	boat.steer = 0.0
	boat.throttle = 0.0
	await physics_steps(2400)
	check(boat.forward_speed() < top * 0.25, "runs out: %.1f m/s" % boat.forward_speed())
	boat.throttle = -1.0
	await physics_steps(900)
	check(boat.forward_speed() < -0.8, "goes astern: %.1f m/s" % boat.forward_speed())
	boat.free()


func test_rides_waves_without_filling_or_flying() -> void:
	var boat: Boat = _boat(0.3)
	boat.throttle = 0.8
	var worst: float = 1.0
	var highest: float = -INF
	for n: int in 30:
		await physics_steps(60)
		worst = minf(worst, boat.global_basis.y.y)
		highest = maxf(highest, boat.global_position.y)
	check(worst > 0.8, "keeps upright: %.2f" % worst)
	check(highest < 1.0, "stays on the water: %.2f m" % highest)
	boat.free()


func test_runs_aground_at_kisumu() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	var boat := Boat.new()
	boat.water = func(p: Vector3) -> float: return 0.0 if map.water_depth(p) > 0.0 else -INF
	tree.root.add_child(boat)
	# Off the shore west of the town, bow to the land.
	var from := Vector3(-620.0, 0.0, -330.0)
	check(map.water_depth(from) > 1.0, "starts afloat: %.1f m" % map.water_depth(from))
	boat.place(Transform3D(Basis(Vector3.UP, -PI * 0.5), from))
	boat.throttle = 1.0
	var steps: int = 0
	while map.water_depth(boat.global_position) > 0.2 and steps < 80:
		await physics_steps(60)
		steps += 1
	check(steps < 80, "reaches the shore")
	await physics_steps(600)
	check(boat.global_position.y < 3.0 and boat.global_basis.y.y > 0.7, "lies on the beach, %.1f m up" % boat.global_position.y)
	check(boat.linear_velocity.length() < 1.0, "stuck there: %.1f m/s" % boat.linear_velocity.length())
	boat.free()
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


func test_cost() -> void:
	var boat: Boat = _boat(0.1)
	await physics_steps(30)
	var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(boat.get_rid())
	var best: int = 1 << 30
	for n: int in 20:
		var start: int = Time.get_ticks_usec()
		for k: int in 10:
			boat._integrate_forces(state)
		best = mini(best, Time.get_ticks_usec() - start)
	check(best / 10.0 < 250.0, "%.0f usec a step" % (best / 10.0))
	print("     boat: %.0f usec a step" % (best / 10.0))
	boat.free()


func test_boat_load_and_beast_freed_prey_safe() -> void:
	var boat := Boat.new()
	boat.set_load(-9999.0)
	check(boat.mass == 850.0 and boat.center_of_mass.is_finite(), "negative load clamped")
	boat.set_load(NAN)
	check(boat.mass == 850.0 and boat.center_of_mass.is_finite(), "NaN load clamped")
	boat.free()

	var beast := Beast.new()
	beast.kind = &"hippo"
	var dummy := Node3D.new()
	beast.swimmer = dummy
	dummy.free()
	check(beast._prey() == null and beast.swimmer == null, "freed swimmer cleared safely")
	beast.free()
