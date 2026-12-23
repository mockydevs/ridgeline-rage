extends RefCounted
## Crashes a real ride session again and again, all over the test park, and notes how each one ends.

const GIVE_UP_STEPS: int = 2400 ## 20 s, well past the session's own limit
const AFTER_STEPS: int = 240 ## of sitting on the bike once it is over

class Outcome extends RefCounted:
	var label: String = ""
	var crashed: bool = false
	var ended: bool = false
	var walked: bool = false ## got up and back on, rather than being put there
	var seconds: float = 0.0
	var finite: bool = true
	var gap: float = 0.0 ## widest any joint came apart, metres
	var deepest: float = 0.0 ## furthest the thrown rider's trunk went under the ground, metres
	var highest: float = 0.0 ## bike above the ground, metres
	var fell_again: bool = false ## down once more with nobody touching the controls
	var on_ground: bool = false ## the bike stands on the ground afterwards

class Hands extends PlayerInput:
	var command: RiderInput = RiderInput.new()
	func sample(_dt: float) -> RiderInput:
		return command


static func run(tree: SceneTree, id: StringName, crashes: int, seed_value: int) -> Array[Outcome]:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var session := RideSession.new()
	session.start_build = BikeBuild.stock(id)
	tree.root.add_child(session)
	await tree.physics_frame
	var hands := Hands.new()
	session.add_child(hands)
	session.player_input.queue_free()
	session.player_input = hands
	var outcomes: Array[Outcome] = []
	var zones: Array[StringName] = session._park.zones()
	for i: int in crashes:
		var zone: int = (seed_value + i * 3) % zones.size()
		session.teleport_zone(zone)
		await _steps(tree, 60)
		var outcome := Outcome.new()
		var speed: float = random.randf_range(4.0, 28.0)
		_throw(session.bike, random, speed)
		outcome.label = "%s, %s, %.0f km/h" % [id, zones[zone], speed * 3.6]
		await _follow(tree, session, outcome)
		outcomes.append(outcome)
	session.free()
	await tree.physics_frame
	return outcomes


static func _throw(bike: Bike, random: RandomNumberGenerator, speed: float) -> void:
	var state: BikeState = bike.get_state()
	var axes: Basis = bike.global_basis
	state.linear_velocity = -axes.z * speed + Vector3.UP * random.randf_range(1.0, 5.0) + axes.x * random.randf_range(-3.0, 3.0)
	var roll: float = random.randf_range(5.0, 10.0) * (1.0 if random.randf() < 0.5 else -1.0)
	state.angular_velocity = axes.z * roll + axes.x * random.randf_range(-7.0, 7.0) + axes.y * random.randf_range(-4.0, 4.0)
	bike.apply_state(state)


static func _follow(tree: SceneTree, session: RideSession, outcome: Outcome) -> void:
	var from: int = 0
	for step: int in GIVE_UP_STEPS:
		await tree.physics_frame
		var bike: Bike = session.bike
		outcome.finite = outcome.finite and bike.global_position.is_finite()
		if session.crash_stage != RideSession.Crash.NONE and not outcome.crashed:
			outcome.crashed = true
			from = step
		if not outcome.crashed:
			continue
		if session.crash_stage == RideSession.Crash.THROWN:
			outcome.highest = maxf(outcome.highest, bike.global_position.y - session._park.height_at(bike.global_position))
			_inspect(session, outcome)
		elif session.crash_stage == RideSession.Crash.RECOVERING:
			outcome.walked = true
		elif session.crash_stage == RideSession.Crash.NONE:
			outcome.ended = true
			outcome.seconds = (step - from) / 120.0
			break
	if not outcome.ended:
		session.respawn()
		return
	for step: int in AFTER_STEPS:
		await tree.physics_frame
		outcome.fell_again = outcome.fell_again or session.bike.is_crashed
	outcome.on_ground = absf(session.bike.global_position.y - session._park.height_at(session.bike.global_position)) < 0.6


static func _inspect(session: RideSession, outcome: Outcome) -> void:
	var ragdoll: RiderRagdoll = (session._rider as RiderFigure).ragdoll
	if ragdoll == null:
		return
	for joint: Dictionary in ragdoll.joints:
		var parent: RigidBody3D = ragdoll.bodies[joint["parent"]]
		var child: RigidBody3D = ragdoll.bodies[joint["child"]]
		var apart: float = (parent.global_transform * (joint["in_parent"] as Vector3)).distance_to(
				child.global_transform * (joint["in_child"] as Vector3))
		outcome.gap = maxf(outcome.gap, apart)
	for part: int in [RiderRagdoll.PELVIS, RiderRagdoll.CHEST, RiderRagdoll.HEAD]:
		var at: Vector3 = ragdoll.bodies[part].global_position
		outcome.finite = outcome.finite and at.is_finite()
		outcome.deepest = maxf(outcome.deepest, session._park.height_at(at) - at.y)


static func _steps(tree: SceneTree, count: int) -> void:
	for i: int in count:
		await tree.physics_frame
