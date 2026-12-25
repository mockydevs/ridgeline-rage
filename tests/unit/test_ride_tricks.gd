extends TestCase
## Tricks through the real ride: the control held over the big jump, the rider's body, the points.


class ScriptedInput extends PlayerInput:
	var command: RiderInput = RiderInput.new()

	func sample(_dt: float) -> RiderInput:
		var out := RiderInput.new()
		for key: String in ["throttle", "steer", "trick", "trick_way", "weight"]:
			out.set(key, command.get(key))
		return out


func _ride() -> RideSession:
	var session := RideSession.new()
	tree.root.add_child(session)
	await tree.physics_frame
	var scripted := ScriptedInput.new()
	session.add_child(scripted)
	session.player_input.queue_free()
	session.player_input = scripted
	return session


## Over the big jump at speed with the trick control held in the air. The best air time, s.
func _jump(session: RideSession, way: Vector2, held: bool, seen: Callable) -> float:
	var at := Vector3(TestPark.TRICK_JUMPS_X, 0.0, 200.0)
	session._place(session._ground_pose(at, Vector3.FORWARD))
	for i: int in 30:
		await tree.physics_frame
	var state: BikeState = session.bike.get_state()
	state.linear_velocity = -session.bike.global_basis.z * 17.0
	state.front_wheel_speed = 17.0 / session.bike.spec.front_radius
	state.rear_wheel_speed = 17.0 / session.bike.spec.rear_radius
	state.gear = 3
	session.bike.apply_state(state)
	var command: RiderInput = (session.player_input as ScriptedInput).command
	command.trick_way = way
	var most: float = 0.0
	for i: int in 1200:
		command.trick = held and session.bike.air_time > 0.15
		command.throttle = clampf((17.0 - session.bike.linear_velocity.length()) * 0.6 + 0.15, 0.0, 1.0)
		var heading: float = atan2(session.bike.linear_velocity.x, -session.bike.linear_velocity.z)
		command.steer = clampf((clampf((at.x - session.bike.global_position.x) * 0.04, -0.15, 0.15) - heading) * 1.5, -0.3, 0.3)
		await tree.physics_frame
		most = maxf(most, session.bike.air_time)
		if session.bike.air_time > 0.15:
			seen.call()
		elif most > 0.4:
			break
	command.trick = false
	command.throttle = 0.0
	for i: int in 200:
		await tree.physics_frame
	return most


func test_a_trick_over_the_big_jump_scores_and_moves_the_rider() -> void:
	var session: RideSession = await _ride()
	var names: Dictionary = {}
	var off: Array[float] = [0.0]
	var air: float = await _jump(session, Vector2.ZERO, true, func() -> void:
		var name: String = session.tricks.engine.snapshot()[&"trick_name"]
		if not name.is_empty():
			names[name] = true
		off[0] = maxf(off[0], session.tricks.pose._feet[0].length()))
	print("  air %.2f s, tricks %s, foot off by %.2f m, points %d" % [air, names.keys(), off[0], session.tricks.engine.banked_score])
	check(air > 0.8, "no real jump: %.2f s" % air)
	check(names.has("No-Footer"), "the control alone did no trick: %s" % [names.keys()])
	check(not session.bike.is_crashed, "crashed")
	check(session.tricks.engine.banked_score > 0, "no points")
	check(not session.tricks.pose.busy(), "the rider is still off the pegs after landing")
	session.queue_free()
	await tree.physics_frame
	await tree.physics_frame


func test_the_control_on_the_ground_does_nothing() -> void:
	var session: RideSession = await _ride()
	var bike: Bike = session.bike
	var input := RiderInput.new()
	input.trick = true
	input.steer = 0.5
	for i: int in 60:
		await tree.physics_frame
	session.tricks.take(input, bike)
	check(input.steer == 0.5, "steering taken away on the ground")
	session.tricks.step(1.0 / 120.0, bike, true, Vector2(1.0, 0.0))
	check(session.tricks.engine.active_trick == null, "a trick on the ground")
	session.queue_free()
	await tree.physics_frame
	await tree.physics_frame
