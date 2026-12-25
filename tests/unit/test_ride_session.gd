extends TestCase
## The first playable scene, driven through its real input path with a scripted rider.


## Replaces the keyboard and pad with a rider whose intent the test sets directly.
class ScriptedInput extends PlayerInput:
	var command: RiderInput = RiderInput.new()

	func sample(_dt: float) -> RiderInput:
		return command


func _load_session() -> RideSession:
	var session := RideSession.new()
	tree.root.add_child(session)
	await tree.physics_frame
	return session


func _script(session: RideSession) -> ScriptedInput:
	var scripted := ScriptedInput.new()
	session.add_child(scripted)
	session.player_input.queue_free()
	session.player_input = scripted
	return scripted


func _count_of(session: RideSession, kind: Variant) -> int:
	var count: int = 0
	for child: Node in session.get_children():
		if is_instance_of(child, kind):
			count += 1
	return count


func _park_of(session: RideSession) -> TestPark:
	for child: Node in session.get_children():
		if child is TestPark:
			return child
	return null


func _end(session: RideSession) -> void:
	session.queue_free()
	await tree.physics_frame
	await tree.physics_frame


## Nose of the front wheel's steering, in bike space: x is to the right.
func _nose_x(session: RideSession) -> float:
	var steering: Node3D = session.bike.get_node("Visual/Steering")
	return (steering.transform.basis * Vector3(0.0, 0.0, -1.0)).x


func test_scene_loads_with_bike_camera_and_park() -> void:
	var session: RideSession = await _load_session()
	check(session.bike != null, "no bike spawned")
	check(session.bike.get_parent() == session, "bike not under the session")
	check(session.bike.get_node_or_null("Visual") is BikeVisual, "no BikeVisual under the bike")
	check(_count_of(session, ChaseCamera) == 1, "no chase camera")
	check(_count_of(session, TestPark) == 1, "no test park")
	check(_count_of(session, RideHud) == 1, "no HUD")
	check(session.bike.spec.wheelbase == BikeCatalog.bike(&"savanna_450").spec.wheelbase,
		"first bike is not the stock Savanna 450")
	await tree.physics_frame
	check(session.bike.front_wheel.contact and session.bike.rear_wheel.contact,
		"bike does not start on the ground")
	await _end(session)


func test_scripted_throttle_moves_bike_forward() -> void:
	var session: RideSession = await _load_session()
	var scripted: ScriptedInput = _script(session)
	var start: Vector3 = session.bike.global_position
	scripted.command.throttle = 1.0
	await tree.physics_frame
	for i: int in 3 * 120:
		await tree.physics_frame
	var moved: Vector3 = session.bike.global_position - start
	var forward: float = -moved.z
	print("  throttle: %.1f m forward in 3 s, speed %.2f m/s" % [forward, session.bike.forward_speed()])
	check(forward > 5.0, "bike did not move forward: %.2f m" % forward)
	check(absf(moved.x) < absf(moved.z), "bike drifted sideways")
	check(not session.bike.is_crashed, "bike crashed on flat ground")
	await _end(session)


func test_reset_after_crash_gives_upright_bike_near_safe_spot() -> void:
	# Without a rider to get up, the session still respawns by itself; test_crash_flow covers the rider.
	var session := RideSession.new()
	session.rider_script = null
	tree.root.add_child(session)
	await tree.physics_frame
	var scripted: ScriptedInput = _script(session)
	scripted.command.throttle = 0.5
	var positions: PackedVector3Array = PackedVector3Array()
	for i: int in 4 * 120:
		await tree.physics_frame
		positions.append(session.bike.global_position)
	var crash_tick: int = positions.size()
	session.bike.is_crashed = true
	# Let the automatic respawn happen after 4 s, while still holding the throttle.
	for i: int in 5 * 120:
		await tree.physics_frame
		positions.append(session.bike.global_position)
		if not session.bike.is_crashed:
			break
	check(not session.bike.is_crashed, "bike was not respawned after the crash")
	var respawned: Vector3 = session.bike.global_position
	# The safe spot is at least 1 s before the crash, so compare with the window 1.0 to 1.25 s before it.
	var nearest: float = 1e9
	for k: int in range(crash_tick - 150, crash_tick - 119):
		nearest = minf(nearest, Vector2(positions[k].x, positions[k].z).distance_to(
			Vector2(respawned.x, respawned.z)))
	print("  respawn: %.2f m from the spot 1 s before the crash" % nearest)
	check(nearest < 0.5, "respawn %.2f m from the safe spot" % nearest)
	check(respawned.z > positions[crash_tick - 1].z, "respawned ahead of the crash point")
	scripted.command.throttle = 0.0
	for i: int in 60:
		await tree.physics_frame
	var lean: float = absf(session.bike.lean_angle())
	print("  upright after respawn: lean %.2f deg" % rad_to_deg(lean))
	check(rad_to_deg(lean) < 3.0, "respawned leaning %.2f deg" % rad_to_deg(lean))
	check(session.bike.front_wheel.contact and session.bike.rear_wheel.contact, "wheels not on the ground")
	await _end(session)


func test_switching_all_bikes_works_and_leaks_no_nodes() -> void:
	var session: RideSession = await _load_session()
	await tree.physics_frame
	var models: Array[BikeModel] = BikeCatalog.bikes()
	check(models.size() == 12, "expected 12 bikes, found %d" % models.size())
	for model: BikeModel in models:
		session.spawn_bike(BikeBuild.for_model(model))
		await tree.physics_frame
		await tree.physics_frame
		check(session.bike.get_node_or_null("Visual") is BikeVisual, "%s has no visual" % model.id)
		check(session.bike.front_wheel.contact or session.bike.rear_wheel.contact,
			"%s not on the ground after switching" % model.id)
	# Counted from here: the first pass may still make things that are kept, such as a sound player.
	var baseline: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for model: BikeModel in models:
		session.spawn_bike(BikeBuild.for_model(model))
		await tree.physics_frame
		await tree.physics_frame
	var after: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print("  nodes: %d before, %d after 12 more switches" % [baseline, after])
	check(after == baseline, "node count went from %d to %d" % [baseline, after])
	await _end(session)


func test_steer_sign_and_radians_reach_visual() -> void:
	var session: RideSession = await _load_session()
	var scripted: ScriptedInput = _script(session)
	await tree.physics_frame
	var straight: float = _nose_x(session)
	scripted.command.steer = 1.0
	scripted.command.throttle = 0.3
	for i: int in 90:
		await tree.physics_frame
	session.sync_visual()
	var steer_rad: float = session.bike.balance.steer_angle
	var visual_rad: float = session.bike.get_node("Visual").get("_steer_angle")
	print("  steer: bar %.3f rad, visual %.3f rad, nose moved %.3f" % [steer_rad, visual_rad,
			_nose_x(session) - straight])
	check(steer_rad > 0.05, "bike did not steer right: %.3f rad" % steer_rad)
	check_near(visual_rad, steer_rad, 0.01, "visual steer is not the bike's steer in radians")
	check(_nose_x(session) - straight > 0.02, "front wheel turns left for a right steer")
	# Fraction of the bar must become radians: the state reports steer / MAX_BAR.
	check_near(session.bike.get_state().steer * Balance.MAX_BAR, steer_rad, 0.001,
		"state steer is not a fraction of MAX_BAR")
	scripted.command.steer = -1.0
	for i: int in 180:
		await tree.physics_frame
	session.sync_visual()
	check(session.bike.balance.steer_angle < -0.05, "bike did not steer left")
	check(_nose_x(session) - straight < -0.02, "front wheel turns right for a left steer")
	await _end(session)


func test_zones_place_bike_on_the_ground() -> void:
	var session: RideSession = await _load_session()
	_script(session)
	var count: int = _park_of(session).zones().size()
	check(count == 10, "expected 10 zones, found %d" % count)
	for index: int in count:
		session.teleport_zone(index)
		for i: int in 60:
			await tree.physics_frame
		var bike: Bike = session.bike
		var park: TestPark = _park_of(session)
		var zone: String = String(park.zones()[index])
		check(not bike.is_crashed, "%s: crashed on placement" % zone)
		check(bike.front_wheel.contact and bike.rear_wheel.contact, "%s: wheels not on the ground" % zone)
		var height: float = bike.global_position.y - park.height_at(bike.global_position)
		check_between(height, -0.5, 0.5, "%s: bike origin off the ground" % zone)
	await _end(session)


func test_pause_stops_and_resumes_the_tree() -> void:
	var session: RideSession = await _load_session()
	session.set_paused(true)
	check(tree.paused, "tree not paused")
	session.set_paused(false)
	check(not tree.paused, "tree still paused after resume")
	await _end(session)
