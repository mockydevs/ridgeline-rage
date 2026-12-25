extends TestCase
## Roost, dust and tracks, on a frozen bike whose wheels the test sets directly, and once on a
## bike really ridden. Nothing is rendered here; the particles are counted as they are emitted.

const DT: float = 1.0 / 60.0


## Endless flat ground of one surface.
class Flat:
	var id: StringName = &"loose_dirt"

	func surface_at(_at: Vector3) -> SurfaceSpec:
		return Surfaces.get_surface(id)


func _rig(id: StringName = &"savanna_450", frozen: bool = true) -> Dictionary:
	var model: BikeModel = BikeCatalog.bike(id)
	var ground := Flat.new()
	var bike := Bike.new()
	bike.setup(model.spec)
	bike.ground = ground
	bike.freeze = frozen
	tree.root.add_child(bike)
	var fx := BikeEffects.new()
	bike.add_child(fx)
	fx.setup(bike, ground, model.look)
	fx.set_process(false)
	return {"bike": bike, "fx": fx, "ground": ground}


func _end(rig: Dictionary) -> void:
	(rig["bike"] as Bike).queue_free()


## Rolls the bike along -Z for seconds with both wheels down, slip_speed of wheelspin at the rear.
func _ride(rig: Dictionary, surface: StringName, speed: float, slip_speed: float, seconds: float) -> void:
	var bike: Bike = rig["bike"]
	(rig["ground"] as Flat).id = surface
	bike.linear_velocity = Vector3(0.0, 0.0, -speed)
	for i: int in roundi(seconds / DT):
		bike.global_position += bike.linear_velocity * DT
		for wheel: WheelProbe in [bike.front_wheel, bike.rear_wheel]:
			wheel.contact = true
			wheel.surface_id = surface
			wheel.compression = 0.08
			wheel.load = 900.0
			wheel.normal = Vector3.UP
			wheel.point = bike.global_transform * Vector3(0.0, 0.0, wheel.hub.z)
			wheel.spin = speed / wheel.radius
		bike.rear_wheel.spin += slip_speed / bike.rear_wheel.radius
		(rig["fx"] as BikeEffects).update(DT)


## Dust puffs and clods thrown in one second.
func _thrown(surface: StringName, speed: float, slip_speed: float) -> Vector2i:
	var rig: Dictionary = _rig()
	_ride(rig, surface, speed, slip_speed, 1.0)
	var fx: BikeEffects = rig["fx"]
	var result := Vector2i(fx.emitted_dust, fx.emitted_clods)
	_end(rig)
	return result


func test_roost_follows_slip_and_surface() -> void:
	check(_thrown(&"wet_rock", 15.0, 0.0) == Vector2i.ZERO, "wet rock throws something while rolling")
	check(_thrown(&"loose_dirt", 0.0, 0.0) == Vector2i.ZERO, "a standing bike throws dirt")
	var power: Vector2i = _thrown(&"loose_dirt", 8.0, 6.0)
	check(power.y > 150 and power.x > 40, "loose dirt under power: %s" % power)
	var rolling: Vector2i = _thrown(&"loose_dirt", 8.0, 0.0)
	check(rolling.y * 4 < power.y and rolling.x < power.x, "slip adds too little: %s to %s" % [rolling, power])
	for dry: StringName in [&"dry_murram", &"gravel", &"loose_dirt", &"snow"]:
		check(_thrown(dry, 12.0, 4.0).x > 30, "no dust on " + dry)
	for wet: StringName in [&"wet_murram", &"mud", &"wet_rock", &"grass"]:
		check(_thrown(wet, 12.0, 4.0).x == 0, "dust on " + wet)
	check(_thrown(&"mud", 6.0, 5.0).y > 150, "mud does not spatter")
	for surface: StringName in [&"mud", &"wet_murram", &"wet_rock", &"dry_murram"]:
		var rig: Dictionary = _rig()
		_ride(rig, surface, 12.0, 3.0, 1.0)
		var drops: int = (rig["fx"] as BikeEffects).emitted_spray
		check(drops > 50 if surface in [&"mud", &"wet_murram"] else drops == 0, "%d drops of spray on %s" % [drops, surface])
		_end(rig)
	check(_thrown(&"dry_murram", 12.0, 4.0).x > _thrown(&"hardpack", 12.0, 4.0).x * 2, "murram is not dustier")


func test_roost_needs_load_and_the_front_throws_less() -> void:
	check(BikeEffects.roost(&"loose_dirt", 6.0, 0.0, 10.0, false) == Vector2.ZERO, "airborne wheel throws")
	var rear: Vector2 = BikeEffects.roost(&"gravel", 4.0, 900.0, 10.0, false)
	var front: Vector2 = BikeEffects.roost(&"gravel", 4.0, 900.0, 10.0, true)
	check(front.x < rear.x * 0.5 and front.y < rear.y * 0.3 and front.x > 0.0, "front %s rear %s" % [front, rear])


func test_crumbs_are_small() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for surface: float in [0.018, 0.032, 0.044]:
		var small: int = 0
		var largest: float = 0.0
		for i: int in 2000:
			var size: float = BikeEffects.clod_size(surface, rng)
			check(size >= 0.002, "a crumb of %.4f m" % size)
			largest = maxf(largest, size)
			if size <= 0.014:
				small += 1
		check(largest <= 0.026 and largest >= 0.012, "largest %.3f m" % largest)
		check(small > 1800, "only %d of 2000 are small" % small)


## Dust must hang about the bike where a chase camera sees it, not only far behind.
func test_dust_under_power_is_much_stronger() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var fx: BikeEffects = rig["fx"]
	_ride(rig, &"dry_murram", 15.0, 0.0, 1.0)
	var cruising: int = fx.emitted_dust
	bike.throttle = 1.0
	_ride(rig, &"dry_murram", 15.0, 5.0, 1.0)
	var driving: int = fx.emitted_dust - cruising
	check(cruising > 40, "cruising dust %d" % cruising)
	check(driving > cruising * 2, "power and slip: %d against %d" % [driving, cruising])
	_end(rig)


func test_tracks_thin_out_at_their_end() -> void:
	var rig: Dictionary = _rig()
	var fx: BikeEffects = rig["fx"]
	_ride(rig, &"mud", 10.0, 0.0, 1.0)
	var marks: TyreMarks = fx.rear_marks
	var newest: int = marks.segment_count - 1
	_ride(rig, &"wet_rock", 10.0, 0.0, 0.2)
	# Headless rendering keeps no instance data, so ask the marks what they wrote.
	check(marks.end_strength() == 0.0 and newest > 4, "the track stops dead: %.2f" % marks.end_strength())
	_end(rig)


func test_tracks_follow_the_surface() -> void:
	var rig: Dictionary = _rig()
	var fx: BikeEffects = rig["fx"]
	_ride(rig, &"wet_rock", 10.0, 0.0, 1.0)
	check(fx.rear_marks.total_segments == 0, "tracks on wet rock while rolling")
	_ride(rig, &"dry_rock", 10.0, 6.0, 1.0)
	check(fx.rear_marks.total_segments > 20, "no skid mark on rock")
	var skid: float = fx.rear_marks.last_strength
	_ride(rig, &"mud", 10.0, 0.0, 1.0)
	var mud: float = fx.rear_marks.last_strength
	_ride(rig, &"hardpack", 10.0, 0.0, 1.0)
	check(mud > fx.rear_marks.last_strength * 3.0, "mud %.2f hardly deeper than hardpack" % mud)
	check(skid > 0.3, "faint skid")
	_end(rig)


func test_track_width_follows_tyre_and_lean() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var fx: BikeEffects = rig["fx"]
	_ride(rig, &"mud", 10.0, 0.0, 0.5)
	var upright: float = fx.rear_marks.last_width
	check(fx.front_marks.last_width < upright * 0.8, "front track as wide as the rear")
	check_between(upright, 0.08, 0.18, "rear track width")
	bike.global_basis = Basis(Vector3.BACK, -0.6)
	_ride(rig, &"mud", 10.0, 0.0, 0.5)
	check(fx.rear_marks.last_width > upright * 1.15, "lean does not widen the track")
	_end(rig)


func test_track_memory_is_fixed_over_a_long_ride() -> void:
	var rig: Dictionary = _rig()
	var fx: BikeEffects = rig["fx"]
	_ride(rig, &"mud", 25.0, 2.0, 40.0) # a kilometre
	var marks: TyreMarks = fx.rear_marks
	check(marks.total_segments > marks.capacity * 2, "the ride was too short to wrap the ring")
	check(marks.segment_count == marks.capacity, "ring not full")
	check(marks.multimesh.instance_count == marks.capacity and marks.capacity <= 1000, "ring grew")
	check(marks.multimesh.visible_instance_count <= marks.capacity, "draws past the ring")
	var nodes: int = fx.get_child_count()
	_ride(rig, &"mud", 25.0, 2.0, 5.0)
	check(fx.get_child_count() == nodes, "new nodes while riding")
	_end(rig)


func test_respawn_breaks_the_track_and_clear_empties_it() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var fx: BikeEffects = rig["fx"]
	_ride(rig, &"mud", 10.0, 0.0, 1.0)
	var before: int = fx.rear_marks.total_segments
	bike.global_position += Vector3(40.0, 0.0, 0.0)
	_ride(rig, &"mud", 10.0, 0.0, DT)
	check(fx.rear_marks.total_segments == before, "a track drawn across a teleport")
	fx.clear()
	check(fx.rear_marks.segment_count == 0 and fx.front_marks.segment_count == 0, "tracks survive clear")
	check(fx.rear_marks.multimesh.visible_instance_count == 0, "still drawn after clear")
	_end(rig)


func test_landing_and_crash_raise_bursts_once() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var fx: BikeEffects = rig["fx"]
	_ride(rig, &"dry_murram", 0.0, 0.0, 0.5)
	check(fx.emitted_dust == 0, "dust at rest")
	bike.front_wheel.contact = false
	bike.rear_wheel.contact = false
	bike.front_wheel.compression = 0.0
	bike.rear_wheel.compression = 0.0
	bike.linear_velocity = Vector3(0.0, -5.0, 0.0)
	for i: int in 40:
		fx.update(DT)
	check(fx.emitted_dust == 0, "dust in mid air")
	_ride(rig, &"dry_murram", 0.0, 0.0, DT)
	var landed: int = fx.emitted_dust
	check(landed > 20, "landing raised %d puffs" % landed)
	_ride(rig, &"dry_murram", 0.0, 0.0, 0.3)
	check(fx.emitted_dust == landed, "landing dust keeps coming")
	bike.is_crashed = true
	fx.update(DT)
	check(fx.emitted_dust - landed >= 30, "no crash burst")
	var crashed: int = fx.emitted_dust
	for i: int in 30:
		fx.update(DT)
	check(fx.emitted_dust == crashed, "a bike lying still keeps raising dust")
	_end(rig)


func test_detail_levels() -> void:
	var near: Dictionary = _rig()
	var far: Dictionary = _rig()
	var off: Dictionary = _rig()
	(far["fx"] as BikeEffects).set_detail(BikeEffects.Detail.LOW)
	(off["fx"] as BikeEffects).set_detail(BikeEffects.Detail.OFF)
	for rig: Dictionary in [near, far, off]:
		_ride(rig, &"loose_dirt", 10.0, 5.0, 1.0)
	var full: BikeEffects = near["fx"]
	var low: BikeEffects = far["fx"]
	check(low.emitted_clods > 0 and low.emitted_clods * 2 < full.emitted_clods, "distant roost not reduced")
	check(low.front_marks.capacity == 0 and low.rear_marks.capacity < full.rear_marks.capacity, "distant tracks")
	check(low.front_marks.total_segments == 0 and low.rear_marks.total_segments > 0, "distant rear track only")
	var none: BikeEffects = off["fx"]
	check(none.emitted_clods == 0 and none.rear_marks.total_segments == 0 and not none.visible, "off still works")
	for rig: Dictionary in [near, far, off]:
		_end(rig)


## A remote rider's bike is placed from BikeState and never simulated.
func test_remote_bike_still_throws_and_tracks() -> void:
	var rig: Dictionary = _rig()
	var bike: Bike = rig["bike"]
	var state := BikeState.new()
	state.linear_velocity = Vector3(0.0, 0.0, -10.0)
	state.front_compression = 0.08
	state.rear_compression = 0.08
	state.front_wheel_speed = 30.0
	state.rear_wheel_speed = 55.0
	for i: int in 60:
		state.position = Vector3(0.0, 0.0, -10.0 * DT * i)
		bike.apply_state(state)
		(rig["fx"] as BikeEffects).update(DT)
	var fx: BikeEffects = rig["fx"]
	check(fx.emitted_clods > 50, "no roost from a remote rider")
	check(fx.rear_marks.total_segments > 20, "no track from a remote rider")
	_end(rig)


func test_really_riding_on_loose_dirt_throws_and_marks() -> void:
	var park := TestPark.new()
	tree.root.add_child(park)
	var rig: Dictionary = _rig(&"savanna_450", false)
	var bike: Bike = rig["bike"]
	var fx: BikeEffects = rig["fx"]
	bike.ground = park
	bike.input = RiderInput.new()
	var at: Vector3 = park.strip_center(&"loose_dirt") + Vector3(0.0, 0.0, 55.0)
	bike.reset_to(Transform3D(Basis.IDENTITY, at))
	await physics_steps(30)
	bike.input.throttle = 1.0
	for i: int in 180:
		await physics_steps(2)
		fx.update(DT)
	check(not bike.is_crashed and bike.forward_speed() > 5.0, "the bike did not ride")
	check(fx.emitted_clods > 100 and fx.emitted_dust > 20,
			"ridden: %d clods, %d puffs" % [fx.emitted_clods, fx.emitted_dust])
	check(fx.rear_marks.total_segments > 30, "no track laid")
	_end(rig)
	park.queue_free()
	await physics_steps(2)


func test_twelve_bikes_leave_nothing_behind() -> void:
	await _twelve() # warms the shared meshes and materials
	var objects: float = Performance.get_monitor(Performance.OBJECT_COUNT)
	var nodes: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var resources: float = Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
	for i: int in 3:
		await _twelve()
	check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) == nodes, "nodes left behind")
	check(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT) == resources, "resources left behind")
	check(Performance.get_monitor(Performance.OBJECT_COUNT) <= objects + 3.0, "objects left: %d" %
			int(Performance.get_monitor(Performance.OBJECT_COUNT) - objects))


func _twelve() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var rig: Dictionary = _rig(model.id)
		_ride(rig, &"gravel", 15.0, 4.0, 0.2)
		_end(rig)
	await physics_steps(2)


func test_clear_before_setup_and_null_ground_burst_safe() -> void:
	var fx := BikeEffects.new()
	fx.clear()
	fx.free()
	var rig: Dictionary = _rig(&"savanna_450", false)
	var fx2: BikeEffects = rig["fx"]
	fx2._ground = null
	fx2._burst(Vector3.ZERO, Vector3.ZERO, 4, 4, 0.5)
	check(true, "null ground burst did not crash")
	_end(rig)
