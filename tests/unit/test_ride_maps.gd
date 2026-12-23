extends TestCase
## A ride on the Mai Mahiu map: progress down the trail, respawns on it, the camera over the
## ground, the map's edge and zones. One loaded ride serves every test.


class ScriptedInput extends PlayerInput:
	var command: RiderInput = RiderInput.new()

	func sample(_dt: float) -> RiderInput:
		return command


static var session: RideSession


func _ride() -> RideSession:
	if not is_instance_valid(session):
		session = RideSession.new()
		session.start_map = MapCatalog.MAI_MAHIU
		tree.root.add_child(session)
		var scripted := ScriptedInput.new()
		session.add_child(scripted)
		session.player_input.queue_free()
		session.player_input = scripted
		await physics_steps(30)
	return session


func _camera() -> ChaseCamera:
	for child: Node in session.get_children():
		if child is ChaseCamera:
			return child
	return null


## Puts the rider on the trail at a progress, as if ridden there.
func _go(s: float, side: float = 0.0) -> void:
	var line: RacingLine = session.tracker.main
	var ahead: Vector3 = line.direction_at(s)
	var at: Vector3 = line.point_at(s) + Vector3(-ahead.z, 0.0, ahead.x) * side
	session.call(&"_place", session.call(&"_ground_pose", at, ahead))
	session.tracker.reset(s)
	await physics_steps(2)


func _check_on_trail(s: float, what: String) -> void:
	var line: RacingLine = session.tracker.main
	var bike: Bike = session.bike
	var got: float = line.nearest(bike.global_position)
	var beside: float = Vector2(bike.global_position.x - line.point_at(got).x,
			bike.global_position.z - line.point_at(got).z).length()
	check(beside < 1.0, "%s: %.1f m beside the trail" % [what, beside])
	check_between(got, s - 16.0, s + 1.0, what + ": progress of the respawn")
	check((-bike.global_basis.z).dot(line.direction_at(got)) > 0.9, what + ": facing down the trail")
	check_between(bike.global_position.y - session.map.height_at(bike.global_position), -0.4, 0.4,
			what + ": on the ground, not in it")
	await physics_steps(120)
	check(not bike.is_crashed and bike.global_basis.y.y > 0.8, what + ": stays up after the respawn")


func test_starts_at_the_top_of_the_trail() -> void:
	await _ride()
	check(session.map.node is MaiMahiu and session.tracker != null and session.race == null, "a free ride on Mai Mahiu")
	check(session.bike.front_wheel.contact and session.bike.rear_wheel.contact, "on the ground")
	check(session.tracker.progress < 25.0, "at the start: %.0f m" % session.tracker.progress)
	check(session.bike.global_position.distance_to(session.map.spawn_transform().origin) < 5.0, "at the spawn point")


func test_respawn_after_a_crash_returns_to_the_trail() -> void:
	await _ride()
	# The hairpin, the main wall, a shelf, the ravines and the last scarp.
	for s: float in [500.0, 1000.0, 1850.0, 3050.0, 4450.0]:
		await _go(s)
		# Down the bank, well below the trail.
		var line: RacingLine = session.tracker.main
		var right: Vector3 = Vector3(-line.direction_at(s).z, 0.0, line.direction_at(s).x)
		var down: Vector3 = right if session.map.height_at(line.point_at(s) + right * 12.0) \
				< session.map.height_at(line.point_at(s) - right * 12.0) else -right
		var fallen: Vector3 = line.point_at(s) + down * 14.0
		session.bike.is_crashed = true
		session.bike.global_position = Vector3(fallen.x, session.map.height_at(fallen) + 0.5, fallen.z)
		await physics_steps(10)
		session.respawn()
		await _check_on_trail(s, "crash at %.0f m" % s)


func test_a_respawn_that_gets_nowhere_goes_further_back() -> void:
	await _ride()
	await _go(2000.0)
	var places: Array[float] = []
	for i: int in 3:
		session.bike.is_crashed = true
		await physics_steps(5)
		session.respawn()
		places.append(session.tracker.progress)
	check(places[1] < places[0] - 5.0 and places[2] < places[1] - 5.0, "further back each time: %s" % str(places))


func test_a_fall_the_rider_gets_up_from_ends_by_the_trail() -> void:
	await _ride()
	var scripted: ScriptedInput = session.player_input
	for s: float in [1300.0, 2500.0]:
		await _go(s)
		scripted.command.throttle = 0.4
		await physics_steps(240)
		scripted.command.throttle = 0.0
		var state: BikeState = session.bike.get_state()
		state.angular_velocity = -session.bike.global_basis.z * 7.0
		# Spun round as it goes over, to come to rest pointing any way.
		state.angular_velocity += Vector3.UP * 6.0
		session.bike.apply_state(state)
		var steps: int = 0
		while steps < 120 * 16 and (steps < 60 or session.bike.is_crashed):
			await tree.physics_frame
			steps += 1
		check(not session.bike.is_crashed, "riding again after the fall at %.0f m" % s)
		var line: RacingLine = session.tracker.main
		var got: float = line.nearest(session.bike.global_position)
		var off: float = Vector2(session.bike.global_position.x - line.point_at(got).x,
				session.bike.global_position.z - line.point_at(got).z).length()
		print("  fall at %.0f m: riding after %.1f s, %.1f m off the trail at %.0f m" % [s, steps / 120.0, off, got])
		check(off < session.map.half_width(got) + 1.6, "%.1f m off the trail" % off)
		check((-session.bike.global_basis.z).dot(line.direction_at(got)) > 0.7, "facing down the trail")
		check_between(got, s - 20.0, s + 60.0, "near where the fall was")


func test_out_in_the_country_a_respawn_stays_there() -> void:
	await _ride()
	session.teleport_zone(session.map.zones().find(&"highway"))
	var scripted: ScriptedInput = session.player_input
	scripted.command.throttle = 0.4
	await physics_steps(360)
	scripted.command.throttle = 0.0
	var at: Vector3 = session.bike.global_position
	check(session.map.surface_at(at).id == &"tarmac", "riding along the road: %s" % session.map.surface_at(at).id)
	session.bike.is_crashed = true
	await physics_steps(5)
	session.respawn()
	check(session.bike.global_position.distance_to(at) < 30.0, "%.0f m from where the fall was" %
			session.bike.global_position.distance_to(at))


func test_leaving_the_map_brings_the_rider_back() -> void:
	await _ride()
	await _go(3000.0)
	session.bike.global_position = Vector3(2100.0, 500.0, 0.0)
	await physics_steps(5)
	check(session.map.inside(session.bike.global_position, 0.0), "back over the map: %s" % session.bike.global_position)
	check_near(session.tracker.progress, 3000.0, 30.0, "at the place reached")
	session.bike.global_position += Vector3.DOWN * 40.0
	await physics_steps(5)
	check(absf(session.bike.global_position.y - session.map.height_at(session.bike.global_position)) < 0.5,
			"back up from under the ground")


func test_every_zone_puts_the_bike_on_the_ground() -> void:
	await _ride()
	var zones: Array[StringName] = session.map.zones()
	check(zones.size() == 10, "%d zones" % zones.size())
	for i: int in zones.size():
		var event := InputEventKey.new()
		event.keycode = (KEY_1 + i) if i < 9 else KEY_0
		event.pressed = true
		session.get_viewport().push_input(event)
		await physics_steps(60)
		var bike: Bike = session.bike
		check(bike.global_position.distance_to(session.map.zone_center(zones[i])) < 8.0, "%s: by the zone" % zones[i])
		check(not bike.is_crashed and absf(bike.global_position.y - session.map.height_at(bike.global_position)) < 0.5,
				"%s: standing on the ground" % zones[i])


func test_camera_stays_out_of_the_ground() -> void:
	await _ride()
	var camera: ChaseCamera = _camera()
	var probe := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.15
	probe.shape = ball
	probe.collision_mask = 1
	var lowest: float = INF
	var buried: PackedStringArray = []
	var line: RacingLine = session.tracker.main
	var s: float = 20.0
	while s < line.length - 10.0:
		# Along the trail, and across it both ways, with the cut bank behind.
		for turn: float in [0.0, PI * 0.5, -PI * 0.5]:
			var nose: Vector3 = line.direction_at(s).rotated(Vector3.UP, turn)
			session.call(&"_place", session.call(&"_ground_pose", line.point_at(s), nose))
			var at: Vector3 = camera.global_position
			lowest = minf(lowest, at.y - session.map.height_at(at))
			probe.transform = Transform3D(Basis.IDENTITY, at)
			if not session.get_world_3d().direct_space_state.intersect_shape(probe, 1).is_empty():
				buried.append("%.0f m %.1f" % [s, turn])
		s += 90.0
	print("  lowest camera %.2f m above the ground" % lowest)
	check(lowest > 0.3, "camera %.2f m above the ground at its lowest" % lowest)
	check(buried.is_empty(), "camera in the bank at %s" % ", ".join(buried))


## Carries a position along a line into a tracker, a metre at a time.
func _walk(tracker: TrailTracker, line: RacingLine, from: float, to: float) -> void:
	var s: float = from
	while absf(to - s) > 0.01:
		s = move_toward(s, to, 1.0)
		tracker.update(line.point_at(s))


func test_a_shortcut_counts_and_riding_backwards_does_not() -> void:
	await _ride()
	var tracker: TrailTracker = session.tracker
	tracker.anywhere = false
	check(tracker.branches.size() >= 2, "shortcuts")
	for shortcut: RacingLine in tracker.branches:
		var from: float = tracker.main.nearest(shortcut.point_at(0.0))
		var to: float = tracker.main.nearest(shortcut.point_at(shortcut.length))
		tracker.reset(from - 40.0)
		_walk(tracker, tracker.main, from - 40.0, from)
		var before: float = tracker.progress
		var s: float = 0.0
		var last: float = before
		var back: float = 0.0
		while s < shortcut.length:
			s = minf(s + 1.0, shortcut.length)
			tracker.update(shortcut.point_at(s))
			back = maxf(back, last - tracker.progress)
			last = tracker.progress
		_walk(tracker, tracker.main, to, to + 40.0)
		print("  shortcut %.0f m for %.0f m of trail: progress %.0f to %.0f" % [shortcut.length, to - from, before, tracker.progress])
		check_near(tracker.progress, to + 40.0, 3.0, "through the shortcut and on")
		check(back < 8.0, "progress fell back %.0f m on the way" % back)

		# Up the trail again: what was gained is lost.
		_walk(tracker, tracker.main, to + 40.0, to - 60.0)
		check_near(tracker.progress, to - 60.0, 3.0, "riding backwards")

	# Across country from one part of the trail to a part far on gains nothing.
	tracker.reset(300.0)
	tracker.update(tracker.main.point_at(300.0))
	tracker.update(tracker.main.point_at(1500.0))
	check_near(tracker.progress, 300.0, 15.0, "a jump of 1200 m")
	tracker.anywhere = true


func test_leave() -> void:
	await _ride()
	session.free()
	await physics_steps(2)
	check(true, "")
