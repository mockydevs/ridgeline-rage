extends TestCase
## Crash in a ride: thrown, at rest, up, back to the bike, riding on. And every way out of it.


class ScriptedInput extends PlayerInput:
	var command: RiderInput = RiderInput.new()

	func sample(_dt: float) -> RiderInput:
		var out := RiderInput.new()
		out.throttle = command.throttle
		out.steer = command.steer
		out.reset = command.reset
		command.reset = false
		return out


func _session() -> RideSession:
	var session := RideSession.new()
	tree.root.add_child(session)
	await tree.physics_frame
	var scripted := ScriptedInput.new()
	session.add_child(scripted)
	session.player_input.queue_free()
	session.player_input = scripted
	return session


func _rider(session: RideSession) -> RiderFigure:
	return session.get_node("Rider")


func _camera(session: RideSession) -> ChaseCamera:
	for child: Node in session.get_children():
		if child is ChaseCamera:
			return child
	return null


func _seconds(seconds: float) -> void:
	await physics_steps(int(seconds * 120.0))


## Waits until the condition holds. Returns the seconds it took, or INF after `limit`.
func _until(condition: Callable, limit: float) -> float:
	for step: int in int(limit * 120.0):
		if condition.call():
			return step / 120.0
		await tree.physics_frame
	return INF


## Rides up to speed and then throws the bike onto its side.
func _crash(session: RideSession) -> void:
	var scripted: ScriptedInput = session.player_input
	scripted.command.throttle = 0.6
	await _seconds(3.0)
	var state: BikeState = session.bike.get_state()
	state.angular_velocity = -session.bike.global_basis.z * 7.0
	session.bike.apply_state(state)
	var took: float = await _until(func() -> bool: return session.crash_stage != RideSession.Crash.NONE, 2.0)
	check(took < 2.0, "the bike crashes")


func _end(session: RideSession) -> void:
	session.free()
	await tree.physics_frame
	await tree.physics_frame


func test_a_crash_ends_with_the_rider_back_on_where_they_fell() -> void:
	var session: RideSession = await _session()
	var scripted: ScriptedInput = session.player_input
	var spawn: Vector3 = session.bike.global_position
	await _crash(session)
	var crashed_at: Vector3 = session.bike.global_position
	# The throttle stays pinned throughout: that must not count as impatience.
	var resting: float = await _until(func() -> bool: return session.crash_stage == RideSession.Crash.RECOVERING, 8.0)
	check(resting < 6.0, "gets up once still: %.1f s" % resting)
	check(session.bike.is_crashed and session.bike.freeze, "the fallen bike is held")
	check(_camera(session).target != session.bike, "camera with the rider")
	var fallen_up: float = session.bike.global_basis.y.y
	var most_jump: float = 0.0
	var last: Vector3 = _camera(session).global_position
	var steps: int = 0
	while session.crash_stage == RideSession.Crash.RECOVERING and steps < 1200:
		await tree.process_frame
		most_jump = maxf(most_jump, _camera(session).global_position.distance_to(last))
		last = _camera(session).global_position
		steps += 1
	var riding: float = steps / 120.0
	print("  lying still after %.1f s, riding again %.1f s later" % [resting, riding])
	check_between(riding, 3.0, 7.0, "seconds from rest to riding")
	check(session.crash_stage == RideSession.Crash.NONE and not session.bike.is_crashed and not session.bike.freeze, "riding")
	check(session.bike.global_basis.y.y > 0.95 and fallen_up < 0.9, "the bike was picked up: %.2f to %.2f" % [fallen_up, session.bike.global_basis.y.y])
	check(session.bike.global_position.distance_to(crashed_at) < 25.0 and session.bike.global_position.distance_to(spawn) > 3.0,
			"on from that spot, not a respawn: %.1f m from the crash" % session.bike.global_position.distance_to(crashed_at))
	check(_camera(session).target == session.bike, "camera back on the bike")
	check(most_jump < 0.6, "the view never jumps: %.2f m in a frame" % most_jump)
	var from: Vector3 = session.bike.global_position
	await _seconds(2.5)
	check(session.bike.global_position.distance_to(from) > 3.0 and not session.bike.is_crashed, "and it rides")
	scripted.command.throttle = 0.0
	await _end(session)


func test_reset_skips_at_any_moment() -> void:
	var session: RideSession = await _session()
	var scripted: ScriptedInput = session.player_input
	for stage: int in [RideSession.Crash.THROWN, RideSession.Crash.RECOVERING]:
		await _crash(session)
		scripted.command.throttle = 0.0
		if stage == RideSession.Crash.RECOVERING:
			await _until(func() -> bool: return session.crash_stage == stage, 8.0)
			await _seconds(1.5)
		check(session.crash_stage == stage, "in the stage being skipped")
		scripted.command.reset = true
		await _seconds(0.1)
		check(session.crash_stage == RideSession.Crash.NONE and not session.bike.is_crashed and not session.bike.freeze,
				"riding at once")
		check(_camera(session).target == session.bike and not _rider(session).is_recovering() and _rider(session).ragdoll == null,
				"rider and camera back")
		check(_rider(session).get_ragdoll_position().distance_to(session.bike.global_position) < 2.0, "seated")
	await _end(session)


func test_new_throttle_hurries_the_remount() -> void:
	var times: Array[float] = []
	for eager: bool in [false, true]:
		var session: RideSession = await _session()
		var scripted: ScriptedInput = session.player_input
		await _crash(session)
		scripted.command.throttle = 0.0
		await _until(func() -> bool: return session.crash_stage == RideSession.Crash.RECOVERING, 8.0)
		var recovery: RiderMotionRecovery = _rider(session).recovery as RiderMotionRecovery
		if recovery == null:
			check(true, "no clips to hurry")
			await _end(session)
			return
		await _until(func() -> bool: return recovery.stage >= RiderMotionRecovery.Stage.RUN, 8.0)
		# Asked during the run; only the lift and the mount after it may be shortened.
		scripted.command.throttle = 1.0 if eager else 0.0
		await _until(func() -> bool: return recovery.stage >= RiderMotionRecovery.Stage.LIFT, 8.0)
		times.append(await _until(func() -> bool: return session.crash_stage == RideSession.Crash.NONE, 12.0))
		check(not session.bike.is_crashed, "still ends on the bike")
		await _end(session)
	check(times[1] < times[0] - 0.3 and times[1] > 0.5, "lift and mount quicker when asked: %.2f against %.2f s" % [times[1], times[0]])


func _walled(session: RideSession) -> StaticBody3D:
	# A box of walls close round the rider.
	var walls := StaticBody3D.new()
	var at: Vector3 = _rider(session).get_ragdoll_position()
	for side: int in 4:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = Vector3(3.0, 5.0, 0.3)
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		shape.transform = Transform3D(turn, turn * Vector3(0.0, 0.0, 1.4))
		walls.add_child(shape)
	walls.position = Vector3(at.x, session.bike.global_position.y, at.z)
	session.add_child(walls)
	return walls


func test_blocked_way_or_too_long_ends_in_a_respawn() -> void:
	var session: RideSession = await _session()
	var scripted: ScriptedInput = session.player_input
	await _crash(session)
	scripted.command.throttle = 0.0
	await _seconds(0.7)
	# The bike is taken well away, with walls between.
	var away: Vector3 = _rider(session).get_ragdoll_position() + Vector3(0.0, 0.0, 9.0)
	var walls: StaticBody3D = _walled(session)
	session.bike.global_position = Vector3(away.x, session.bike.global_position.y, away.z)
	session.bike.linear_velocity = Vector3.ZERO
	var took: float = await _until(func() -> bool: return session.crash_stage != RideSession.Crash.THROWN, 8.0)
	check(took < 8.0 and session.crash_stage == RideSession.Crash.NONE and not session.bike.is_crashed, "respawned, not recovered")
	walls.free()

	await _crash(session)
	scripted.command.throttle = 0.0
	await _until(func() -> bool: return session.crash_stage == RideSession.Crash.RECOVERING, 8.0)
	session.set(&"_sim_time", float(session.get(&"_sim_time")) + 13.9)
	await _seconds(0.3)
	check(session.crash_stage == RideSession.Crash.NONE and not session.bike.is_crashed and not session.bike.freeze,
			"gives up after 14 s")
	await _end(session)


func test_a_bike_on_a_steep_slope_is_not_picked_up() -> void:
	var session: RideSession = await _session()
	var park: TestPark = session.get(&"_park")
	var steep := Vector3.INF
	for x: int in range(-230, -70, 2):
		var at := Vector3(x, 0.0, -138.0)
		if park.normal_at(at).y < 0.88:
			steep = Vector3(x, park.height_at(at), -138.0)
			break
	check(steep != Vector3.INF, "the park has a steep face")
	session.bike.global_position = steep + Vector3.UP * 0.5
	await tree.process_frame
	await tree.process_frame
	check(session.call(&"_find_stand") == null, "nowhere to stand a bike on %s" % steep)
	session.bike.global_position = park.spawn_transform().origin + Vector3(3.0, 0.0, 0.0)
	await tree.process_frame
	await tree.process_frame
	check(session.call(&"_find_stand") is Transform3D, "but there is on the flat")
	await _end(session)


func test_switching_bikes_or_leaving_mid_crash_leaks_nothing() -> void:
	var session: RideSession = await _session()
	var scripted: ScriptedInput = session.player_input
	await tree.process_frame
	var models: Array[BikeModel] = BikeCatalog.bikes()
	session.spawn_bike(BikeBuild.for_model(models[0]))
	await _seconds(0.5)
	var baseline: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for round_: int in 3:
		await _crash(session)
		scripted.command.throttle = 0.0
		if round_ > 0:
			await _until(func() -> bool: return session.crash_stage == RideSession.Crash.RECOVERING, 8.0)
		if round_ == 2:
			# The garage takes the session out of the tree, and hands it back later.
			var profile := PlayerProfile.new()
			tree.root.remove_child(session)
			await _seconds(0.2)
			tree.root.add_child(session)
			session.resume(profile)
			check(session.crash_stage == RideSession.Crash.NONE and not session.bike.is_crashed, "back on after the garage")
		session.spawn_bike(BikeBuild.for_model(models[0]))
		await _seconds(0.5)
		check(session.crash_stage == RideSession.Crash.NONE and not session.bike.freeze, "a fresh bike rides")
	var after: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	check(after == baseline, "nodes went from %d to %d" % [baseline, after])
	await _end(session)


func test_the_rider_wears_the_colours_in_the_profile() -> void:
	var look: RiderLook = RiderFigure.look_from({"jacket": "00ff00", "helmet": "0000ff", "design": "beadwork",
			"number": 46, "boots": "not a colour", "dirt": 9.0})
	check(look.jersey.is_equal_approx(Color.GREEN) and look.helmet.is_equal_approx(Color.BLUE), "colours taken")
	check(look.design == "beadwork" and look.number == 46, "design and number too")
	check(look.boots.is_equal_approx(RiderLook.new().boots) and look.dirt == RiderLook.new().dirt, "junk is ignored")
	var profile := PlayerProfile.new()
	profile.rider = {"jersey": "00ff00"}
	var session := RideSession.new()
	session.profile = profile
	tree.root.add_child(session)
	await tree.physics_frame
	check(_rider(session).look.jersey.is_equal_approx(Color.GREEN), "the ridden rider has the saved jersey")
	await _end(session)


## However a bike goes down it loses energy: it is never fired into the air by its own suspension.
## Riders are back on within seconds, too.
func test_no_crash_launches_the_bike_or_takes_long() -> void:
	var slowest: float = 0.0
	for id: StringName in [&"mbuzi_300", &"marsabit_900", &"savanna_450"]:
		for spin: Vector3 in [Vector3(0.0, 0.0, 9.0), Vector3(-7.0, 0.0, 0.0), Vector3(-5.0, 3.0, 6.0)]:
			var session := RideSession.new()
			session.start_build = BikeBuild.stock(id)
			tree.root.add_child(session)
			await tree.physics_frame
			var scripted := ScriptedInput.new()
			session.add_child(scripted)
			session.player_input.queue_free()
			session.player_input = scripted
			scripted.command.throttle = 0.7
			await _seconds(4.0)
			scripted.command.throttle = 0.0
			var state: BikeState = session.bike.get_state()
			state.angular_velocity = session.bike.global_basis * spin
			state.linear_velocity += Vector3.UP * 3.0
			session.bike.apply_state(state)
			await _until(func() -> bool: return session.crash_stage != RideSession.Crash.NONE, 3.0)
			var label: String = "%s spun %s" % [id, spin]
			check(session.crash_stage != RideSession.Crash.NONE, label + " crashes")
			var from: float = session.bike.global_position.y
			var highest: float = 0.0
			var wildest: float = 0.0
			var steps: int = 0
			while session.crash_stage != RideSession.Crash.NONE and steps < 1700:
				await tree.physics_frame
				steps += 1
				if session.crash_stage == RideSession.Crash.THROWN:
					highest = maxf(highest, session.bike.global_position.y - from)
					wildest = maxf(wildest, session.bike.angular_velocity.length())
			print("  %-32s up %.1f m, spin %.0f rad/s, riding after %.1f s" % [label, highest, wildest, steps / 120.0])
			check(highest < 2.5, "%s rose %.1f m" % [label, highest])
			check(wildest < 30.0, "%s span at %.0f rad/s" % [label, wildest])
			slowest = maxf(slowest, steps / 120.0)
			await _end(session)
	check(slowest < 9.0, "slowest from crash to riding: %.1f s" % slowest)
