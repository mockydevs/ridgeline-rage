class_name RiderFigure
extends Node3D
## The person on one bike: poses them while riding, throws them as a ragdoll in a crash and brings
## them back.
##
## Add it to the tree (anywhere in the bike's world), call setup() once the visual is built, then
## update_pose() every frame after the visual is posed. It places itself on the visual, so its
## parent does not matter. One per bike: nothing here assumes a single player.

signal recovered

const MODELS: Dictionary[String, String] = {
	"man": "res://assets/rider/rider.glb",
	"woman": "res://assets/rider/rider_woman.glb",
}
const FAR_INTERVAL: float = 1.0 / 30.0 ## s between pose updates at detail 2
const ABSORB_STEP: float = 1.0 / 240.0
const ABSORB_STIFFNESS: float = 310.0 ## 1/s^2, legs as a spring at about 2.8 Hz
const ABSORB_DAMPING: float = 19.0 ## 1/s
const RISE_DAMPING: float = 58.0 ## 1/s, upward extension never snaps or bounces past standing
const LANDING_DEEP: float = 0.27 ## m the hips go down in the hardest landing
const LANDING_DAMPING: float = 145.0 ## 1/s, on the way up again
const LANDING_LASTS: float = 1.1 ## s
const TRUNK_RATE: float = 6.0 ## 1/s, how fast the trunk follows the turning bars
const TRUNK_LAG: float = 0.08 ## m, the most the elbows make up for
const STEP_RATE: float = 15.0 ## 1/s, a leg thrown out to catch a fall is down in about a quarter of a second
const GRAVITY: float = 9.8
## How closed the two fingers are that lie on a lever, let out and pulled in.
const LEVER_OPEN: float = 0.52
const LEVER_PULLED: float = 0.64
const FINGER_SPEED: float = 2.7 ## of a whole closing of the hand, 1/s
const REST_SPEED: float = 0.9 ## m/s of the trunk, slower than which a thrown rider starts to get up

## Seeds how this rider sits and fidgets. The same number always gives the same rider; -1 picks one.
var temperament: int = -1
var pose: RiderPose
var ragdoll: RiderRagdoll
## What plays after a crash; replace it before recover_to_bike() to change the performance.
var recovery: RiderRecovery = RiderMotionRecovery.new() if RiderMotionRecovery.available() else RiderRecovery.new()
var intent: RiderPose.Intent = RiderPose.Intent.new()
var reactions: RiderReactions = RiderReactions.new()
var controls: RiderControls = RiderControls.new()
var look: RiderLook = RiderLook.new() ## the kit; change it with set_appearance()
var trick: TrickPose ## what a trick does to the pose; set by the ride
var overlay: StrikePose ## what fighting does to the pose; set by Fighter.attach()

var _bike: Bike
var _visual: BikeVisual
var _model: Node3D
var _dressed: bool = false ## true for the real model, which RiderLook paints
var _mounts: RiderPose.Mounts = RiderPose.Mounts.new()
var _detail: int = 0
var _stands_always: float = 0.0 ## trials bikes have nowhere to sit
var _upright: float = 0.0
var _recovering: bool = false
var _seated_hips: Vector3 = Vector3.ZERO ## where the hips were on the bike, in bike space

var _fresh: bool = true ## the next update snaps to its targets
var _waited: float = 0.0
var _velocity: Vector3 = Vector3.ZERO ## last velocity sampled while riding
var _accel: Vector3 = Vector3.ZERO ## smoothed, world space
var _velocity_age: float = 0.0
var _compression: Vector2 = Vector2.ZERO
var _rough: float = 0.0
var _stand_lag: float = 0.0
var _absorb_speed: float = 0.0
var _fell: float = 0.0 ## m/s downwards when last seen in the air
var _landed: float = 0.0 ## 1 just down from a high jump, 0 long ago
var _save_speed: float = 0.0
var _slow_grips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## the grips as the trunk follows them
var _pitch: float = 0.0
var _pitch_rate: float = 0.0
var _front_up: float = 0.0 ## s the front wheel has been off the ground with the rear one on it
var _jolt: Vector3 = Vector3.ZERO
var _wind: float = 0.0
var _curl: PackedFloat32Array = [1.0, 1.0] ## how closed each hand is
var _lever_curl: PackedFloat32Array = [1.0, 1.0] ## and the two fingers that work the lever
var _hook: PackedFloat32Array = [0.0, 0.0] ## and how much these are hooked over it


func setup(bike: Bike, visual: BikeVisual) -> void:
	_drop_ragdoll()
	_recovering = false
	_bike = bike
	_visual = visual
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _model == null:
		_load_model()
	if RiderMotionRecovery.available():
		RiderMotionRecovery.warm()
	var look: BikeLook = visual.look()
	_mounts.knee_width = 0.19
	_stands_always = 0.0
	_upright = 0.0
	if look != null:
		_mounts.knee_width = {"slim": 0.18, "rally": 0.205, "adventure": 0.23, "teardrop": 0.185, "none": 0.15}.get(look.tank, 0.19)
		_stands_always = 0.85 if look.seat == "trials" else 0.0
		# Benches and stepped seats are for sitting up; a bare motocrosser is for attacking.
		if look.seat == "bench" or look.seat == "stepped":
			_upright = 1.0
		elif look.seat == "flat" and look.wind == "none" and look.luggage == "none":
			_upright = -1.0
	_fresh = true


func update_pose(delta: float) -> void:
	if pose == null or not is_instance_valid(_visual):
		return
	if _recovering:
		_recover(delta)
		return
	global_transform = _visual.global_transform
	if ragdoll != null:
		ragdoll.drive(pose, global_transform)
		return
	if _detail >= 2 and not _fresh:
		_waited += delta
		if _waited < FAR_INTERVAL:
			return
		delta = _waited
	_waited = 0.0
	if not is_instance_valid(_bike):
		return
	_work_controls(clampf(delta, 0.0, 0.1))
	for side: int in 2:
		_mounts.grips[side] = _visual.grip_transform(side == 1)
		_mounts.pegs[side] = _visual.peg_transform(side == 1).origin
	_mounts.seat = _visual.seat_transform().origin
	_mounts.ground = _ground_height()
	_think(clampf(delta, 0.0, 0.1))
	# Too far off to make out.
	var fighting: bool = overlay != null and _detail < 2
	if fighting:
		overlay.apply(intent, _mounts, pose, global_transform, clampf(delta, 0.0, 0.1))
	var tricking: bool = trick != null and (not fighting or overlay.idle())
	if tricking:
		trick.apply(intent, _mounts, pose.size, clampf(delta, 0.0, 0.1))
	pose.solve(intent, _mounts)
	for side: int in 2:
		# A slipping hand only half opens, and no faster than fingers can.
		var wanted: float = 1.0 - 0.7 * smoothstep(0.1, 0.8, intent.hand_free[side])
		wanted = lerpf(wanted, lerpf(1.0, 0.15, intent.open_hand), intent.strike_hand[side])
		var curl: float = move_toward(_curl[side], wanted, (3.0 + 9.0 * intent.strike_hand[side]) * delta)
		var moved: bool = _detail < 2 and absf(curl - _curl[side]) > 0.001
		if moved:
			_curl[side] = curl
			pose.set_fingers(curl, side)
		var busy: float = controls.cover[side] * (1.0 - intent.hand_free[side]) * (1.0 - intent.strike_hand[side])
		var on_lever: float = lerpf(_curl[side], lerpf(LEVER_OPEN, LEVER_PULLED, controls.pull[side]), busy)
		on_lever = move_toward(_lever_curl[side], on_lever, FINGER_SPEED * delta)
		var hook: float = move_toward(_hook[side], float(busy > 0.3), FINGER_SPEED * delta)
		if _detail == 0 and (moved or absf(on_lever - _lever_curl[side]) > 0.001 or hook != _hook[side]):
			# After set_fingers: these two never jump to where the others are.
			_lever_curl[side] = on_lever
			_hook[side] = hook
			pose.set_lever_fingers(on_lever, side, hook)
	if tricking:
		trick.restore(intent)
	if fighting:
		overlay.restore(intent)
	_fresh = false


## The ground beside the feet, in the bike's space: its origin lies as far under it as the springs
## have given.
func _ground_height() -> float:
	if not is_instance_valid(_bike) or _bike.spec == null:
		return 0.1
	var along: float = clampf(_mounts.pegs[0].z / _bike.spec.wheelbase + 0.5, 0.0, 1.0)
	return lerpf(_bike.front_wheel.compression, _bike.rear_wheel.compression, along)


## A blow to the rider: a kick, another bike, a branch. `impulse` is in N s, both in world space.
func apply_hit(world_point: Vector3, impulse: Vector3) -> void:
	if pose == null:
		return
	if ragdoll != null:
		if ragdoll.bodies.is_empty():
			return
		var nearest: RigidBody3D = ragdoll.bodies[0]
		for body: RigidBody3D in ragdoll.bodies:
			if body.global_position.distance_squared_to(world_point) < nearest.global_position.distance_squared_to(world_point):
				nearest = body
		nearest.apply_impulse(impulse, world_point - nearest.global_position)
		return
	if _recovering:
		return
	var to_figure: Transform3D = global_transform.affine_inverse()
	var speed: float = _bike.forward_speed() if is_instance_valid(_bike) else 0.0
	reactions.hit(to_figure * world_point, to_figure.basis * impulse, pose.joint[RiderPose.HIPS], speed)


## Lets go of the bike. Call when the bike crashes.
func on_crash() -> void:
	if overlay != null:
		overlay.reset()
	if pose == null or ragdoll != null or not is_inside_tree() or not is_instance_valid(_bike) or not is_instance_valid(_visual):
		return
	_recovering = false
	if _fresh:
		update_pose(0.0)
	var velocity: Vector3 = _bike.linear_velocity
	# Hitting something stops the bike at once; the rider carries on.
	if _velocity.length() > velocity.length() + 2.0:
		velocity = _velocity
	controls.reset(_bike.drivetrain.gear)
	_visual.work(Vector2.ZERO, Vector3.ZERO)
	ragdoll = RiderRagdoll.new()
	_seated_hips = Vector3(0.0, _mounts.seat.y + 0.12 * pose.size, _mounts.seat.z + 0.08)
	ragdoll.name = "Ragdoll"
	add_child(ragdoll)
	var centre: Vector3 = _bike.global_transform * _bike.center_of_mass
	ragdoll.start(pose, global_transform, velocity, _bike.angular_velocity, centre, _bike)
	pose.set_fingers(0.0)
	_curl = PackedFloat32Array([0.0, 0.0])
	_lever_curl = PackedFloat32Array([0.0, 0.0])
	_hook = PackedFloat32Array([0.0, 0.0])
	_bike.set_rider_collision(false)


## True once a thrown rider's trunk has all but stopped on the ground. An arm or leg may still be
## moving: people start to get up as the slide ends, not once everything is still.
func is_at_rest() -> bool:
	if ragdoll == null or not ragdoll.reflexes.grounded:
		return false
	for part: int in [RiderRagdoll.PELVIS, RiderRagdoll.CHEST, RiderRagdoll.HEAD]:
		if ragdoll.bodies[part].linear_velocity.length() > REST_SPEED:
			return false
	return true


## Gets up from wherever the ragdoll lies and onto the bike standing at bike_transform. Emits
## `recovered` once seated; on_respawn() cuts it short. While it runs, get_bike_lift() says how
## far the rider has heaved the bike up, for whoever is moving the fallen bike.
func recover_to_bike(bike_transform: Transform3D) -> void:
	if ragdoll == null or not is_instance_valid(_visual):
		return
	global_transform = _visual.global_transform
	ragdoll.drive(pose, global_transform)
	remove_child(ragdoll)
	ragdoll.queue_free()
	ragdoll = null
	_recovering = true
	recovery.begin(self, bike_transform, bike_transform * _seated_hips)


func get_bike_lift() -> float:
	return recovery.lift if _recovering else 1.0


func detail() -> int:
	return _detail


## Poses the rider seated at rest on a bike standing at bike_transform and returns where the
## figure is for that. For recoveries, which blend into it.
func seat_now(bike_transform: Transform3D) -> Transform3D:
	if pose == null or not is_instance_valid(_visual):
		return bike_transform
	pose.skeleton.reset_bone_poses()
	pose.set_fingers(1.0 if _detail < 2 else 0.0)
	var still := RiderPose.Intent.new()
	still.stand = _stands_always
	still.world_up = bike_transform.basis.orthonormalized().transposed() * Vector3.UP
	for side: int in 2:
		_mounts.grips[side] = _visual.grip_transform(side == 1)
		_mounts.pegs[side] = _visual.peg_transform(side == 1).origin
	_mounts.seat = _visual.seat_transform().origin
	_mounts.ground = _ground_height()
	global_transform = bike_transform
	pose.solve(still, _mounts)
	return bike_transform


func is_recovering() -> bool:
	return _recovering


## Back on the bike. Call after the bike has been reset and the visual posed there.
func on_respawn() -> void:
	if overlay != null:
		overlay.reset()
	_drop_ragdoll()
	_recovering = false
	if is_instance_valid(_bike):
		_bike.set_rider_collision(true)
	if pose != null:
		# A recovery poses bones the riding pose never touches.
		pose.skeleton.reset_bone_poses()
		pose.set_fingers(1.0 if _detail < 2 else 0.0)
	_curl = PackedFloat32Array([1.0, 1.0])
	_lever_curl = PackedFloat32Array([1.0, 1.0])
	_hook = PackedFloat32Array([0.0, 0.0])
	_fresh = true
	update_pose(0.0)


## Colours and number from a saved profile. Whatever is missing or malformed stays as it comes.
func set_appearance(data: Dictionary) -> void:
	var before: String = look.body
	look = look_from(data)
	if look.body != before and _model != null:
		on_respawn()
		remove_child(_model)
		_model.queue_free()
		_model = null
		_load_model()
		_fresh = true
	else:
		_dress()


static func look_from(data: Dictionary) -> RiderLook:
	var made := RiderLook.for_body("woman" if data.get("body") is String and data["body"] == "woman" else "man")
	for slot: String in RiderLook.SLOTS:
		var text: Variant = data.get(slot, data.get("jacket") if slot == "jersey" else null)
		if text is String and text.length() <= 9 and Color.html_is_valid(text):
			made.set(slot, Color(Color.html(text), 1.0))
	var design: Variant = data.get("design")
	if design is String and design in ["plain", "stripe", "beadwork"]:
		made.design = design
	var number: Variant = data.get("number")
	if (number is int or number is float) and number >= 0 and number <= 999:
		made.number = int(number)
	var dirt: Variant = data.get("dirt")
	if (dirt is int or dirt is float) and dirt >= 0 and dirt <= 1:
		made.dirt = float(dirt)
	return made


## The player wants to be off: quicken what is left of a recovery.
func hurry() -> void:
	if _recovering:
		recovery.hurry()


## 0 full, 1 without the small motions, 2 for distant riders: no fingers, 30 Hz, no layers that
## cannot be seen.
func set_detail(level: int) -> void:
	_detail = clampi(level, 0, 2)
	if pose == null:
		return
	pose.set_fingers(1.0 if _detail < 2 else 0.0)
	_curl = PackedFloat32Array([1.0, 1.0])
	_lever_curl = PackedFloat32Array([1.0, 1.0])
	_hook = PackedFloat32Array([0.0, 0.0])
	RiderLook.set_detail(_model, _detail)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _detail >= 2 \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Where the rider is, for the camera.
func get_ragdoll_position() -> Vector3:
	if _recovering:
		return recovery.hips_position()
	if ragdoll != null:
		return ragdoll.pelvis_position()
	if pose == null:
		return global_position
	return global_transform * pose.joint[RiderPose.HIPS]


func _recover(delta: float) -> void:
	if recovery.step(delta):
		on_respawn()
		recovered.emit()


func _drop_ragdoll() -> void:
	if ragdoll == null:
		return
	remove_child(ragdoll)
	ragdoll.queue_free()
	ragdoll = null
	if is_instance_valid(_bike):
		_bike.set_rider_collision(true)


func _load_model() -> void:
	var path: String = MODELS[look.body]
	if ResourceLoader.exists(path):
		var scene: PackedScene = load(path) as PackedScene
		if scene != null:
			var instance: Node = scene.instantiate()
			_model = instance as Node3D
			if _model == null or _find_skeleton(_model) == null or not RiderPose.has_all_bones(_find_skeleton(_model)):
				push_warning("%s lacks the humanoid bones; using the stand-in rider." % path)
				if instance != null:
					instance.free()
				_model = null
	_dressed = _model != null
	if _model == null:
		_model = RiderStandIn.build()
	add_child(_model)
	var skeleton: Skeleton3D = _find_skeleton(_model)
	var to_figure: Transform3D = _relative(skeleton)
	# A model made facing +Z is turned round.
	var foot: int = skeleton.find_bone("LeftFoot")
	var toes: int = skeleton.find_bone("LeftToes")
	if toes >= 0 and (to_figure * skeleton.get_bone_global_rest(toes).origin).z \
			> (to_figure * skeleton.get_bone_global_rest(foot).origin).z:
		_model.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * _model.transform
		to_figure = _relative(skeleton)
	pose = RiderPose.new()
	pose.bind(skeleton, to_figure)
	_wind = 0.0
	_dress()
	set_detail(_detail)


func _dress() -> void:
	if _dressed:
		look.apply_to(_model)
		set_detail(_detail)


func _relative(node: Node3D) -> Transform3D:
	var result: Transform3D = node.transform
	var above: Node = node.get_parent()
	while above != self and above is Node3D:
		result = (above as Node3D).transform * result
		above = above.get_parent()
	return result


static func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	var found: Array[Node] = root.find_children("*", "Skeleton3D", true, false)
	return null if found.is_empty() else found[0]


static func _ease(value: float, target: float, rate: float, dt: float) -> float:
	return lerpf(value, target, 1.0 - exp(-rate * dt))


## Hands and feet at work, and what they work: the levers move and the engine shakes the bars before the
## grips are read. The bike keeps no shake once its rider is off it.
func _work_controls(dt: float) -> void:
	var wind: float = smoothstep(4.0, 30.0, _bike.linear_velocity.length())
	if _dressed and _detail < 2 and absf(wind - _wind) > 0.03:
		_wind = wind
		RiderLook.set_wind(_model, wind)
	if _detail > 0:
		if controls.shake != Vector3.ZERO or controls.pull != Vector2.ZERO:
			controls.reset(_bike.drivetrain.gear)
			_visual.work(controls.pull, controls.shake)
		return
	if _fresh:
		controls.reset(_bike.drivetrain.gear)
	var box: Drivetrain = _bike.drivetrain
	var ahead: Vector3 = -_visual.global_basis.z.normalized()
	controls.step(dt, _bike.input, _bike.throttle, box.gear, box.rpm, box.rpm / maxf(_bike.spec.redline_rpm, 1.0),
			_bike.linear_velocity.dot(ahead), _accel.dot(ahead))
	_visual.work(controls.pull, controls.shake)


## Turns what the bike is doing into what the body should do, smoothed at rates per second.
func _think(dt: float) -> void:
	var bike: Bike = _bike
	var snap: bool = _fresh
	var basis_: Basis = _visual.global_basis.orthonormalized()
	var velocity: Vector3 = bike.linear_velocity
	var speed: float = velocity.dot(-basis_.z)
	var forward: Vector3 = -basis_.z
	var pitch: float = asin(clampf(forward.y, -1.0, 1.0))
	var compression := Vector2(bike.front_wheel.compression, bike.rear_wheel.compression)
	if snap:
		_velocity = velocity
		_compression = compression
		_accel = Vector3.ZERO
		_velocity_age = 0.0
		_rough = 0.0
		_absorb_speed = 0.0
		_fell = 0.0
		_landed = 0.0
		_save_speed = 0.0
		_pitch = pitch
		_pitch_rate = 0.0

	# The bike moves in physics steps, frames do not: measure over the time between changes.
	_velocity_age += dt
	_jolt = Vector3.ZERO
	if velocity != _velocity or _velocity_age > 0.05:
		if _velocity_age > 0.0:
			var change: Vector3 = velocity - _velocity
			_jolt = basis_.transposed() * (change - _accel * _velocity_age)
			_accel = _accel.lerp((change / _velocity_age).limit_length(60.0), 1.0 - exp(-30.0 * _velocity_age))
			var moved: Vector2 = (compression - _compression) / _velocity_age
			# One end up as the other goes down is the bike rocking on a gear change or the throttle, not the ground.
			var shaking: float = absf(moved.x + moved.y) if moved.x * moved.y < 0.0 else absf(moved.x) + absf(moved.y)
			_rough = _ease(_rough, minf(shaking, 3.0), 3.0, _velocity_age)
		_velocity = velocity
		_compression = compression
		_velocity_age = 0.0
	if dt > 0.0:
		_pitch_rate = _ease(_pitch_rate, clampf((pitch - _pitch) / dt, -4.0, 4.0), 10.0, dt)
		_pitch = pitch

	var input: RiderInput = bike.input
	var across: Vector3 = _mounts.grips[1].basis.x
	var steer: float = atan2(across.z, across.x)
	var lean: float = atan2(-basis_.x.y, basis_.y.y)
	var load_: float = (_accel.y + GRAVITY) / GRAVITY
	var airborne: bool = bike.air_time > 0.12 or load_ < 0.25
	var moving: float = smoothstep(0.5, 2.5, absf(speed))

	var decel: float = -_accel.dot(forward) * signf(speed)
	var brake: float = smoothstep(2.5, 7.5, decel)
	if input != null:
		brake = maxf(brake, input.front_brake)
	brake *= smoothstep(1.0, 4.0, speed)
	var weight: float = clampf(input.weight, -1.0, 1.0) if input != null else 0.0

	# A wheel in the air and the nose up on the other is a wheelie; both wheels on a slope is a climb or a drop.
	# A front wheel that only skips over a crest is neither.
	if bike.front_wheel.contact:
		_front_up = 0.0
	elif bike.rear_wheel.contact:
		_front_up += dt
	var wheelie: float = 0.0
	if not airborne and bike.rear_wheel.contact and not bike.front_wheel.contact:
		wheelie = smoothstep(0.1, 0.28, pitch) * smoothstep(0.2, 0.45, _front_up) * moving
	var climb: float = 0.0 if airborne else smoothstep(0.17, 0.4, pitch) * moving * (1.0 - wheelie)
	var descent: float = 0.0 if airborne else smoothstep(0.15, 0.36, -pitch) * moving
	# The face of a jump: the nose swings up fast at speed.
	var preload_: float = 0.0 if airborne else smoothstep(0.25, 0.9, _pitch_rate) * smoothstep(6.0, 10.0, speed) * (1.0 - wheelie)
	var corner: float = 0.0 if airborne else smoothstep(8.0, 12.0, speed) * smoothstep(0.25, 0.5, absf(lean)) * signf(lean)

	var stand: float = smoothstep(0.18, 0.5, _rough) * moving
	stand = maxf(stand, 1.0 if airborne else 0.0)
	stand = maxf(stand, _stands_always)
	stand = maxf(stand, maxf(wheelie, maxf(descent, 0.75 * climb)))
	# Off the seat for the brakes on a trail bike; on a bench the arms and knees do it.
	stand = maxf(stand, 0.6 * brake * smoothstep(6.0, 12.0, speed) * (1.0 - 0.85 * maxf(_upright, 0.0)))
	stand = maxf(stand, preload_)
	stand *= 1.0 - 0.8 * absf(corner)

	var tight: float = maxf(smoothstep(0.2, 0.4, absf(steer)), smoothstep(0.3, 0.5, absf(lean)))
	var slow: float = smoothstep(0.8, 1.8, speed) * (1.0 - smoothstep(6.0, 9.0, speed))
	var side: float = signf(lean) if absf(lean) > 0.12 else signf(steer)
	var foot_out: float = 0.0 if airborne else side * tight * slow

	var tuck: float = smoothstep(19.0, 27.0, speed) * (1.0 - brake) * (1.0 - 0.6 * stand)
	# Into the wind and against the engine's pull; on a bench seat people sit up and take it on the chest.
	var pull: float = smoothstep(1.0, 5.0, -decel) * moving
	var press: float = clampf(0.6 * smoothstep(5.0, 19.0, speed) + 0.55 * pull, 0.0, 1.0)
	press *= (1.0 - brake) * (1.0 - 0.65 * maxf(_upright, 0.0)) * (0.0 if airborne else 1.0)
	# Eyes go to the corner before the bike does.
	var asked: float = input.steer if input != null else 0.0
	var look: float = clampf(steer * 0.8 + lean * 0.5 + asked * 0.45, -0.9, 0.9)
	# Down from a real jump: the legs are let sink deep, and stand up again without hurry.
	if airborne:
		_fell = maxf(-bike.linear_velocity.y, 0.0) if bike.air_time > 0.2 else _fell
	elif _fell > 0.0:
		_landed = maxf(_landed, smoothstep(1.5, 5.0, _fell))
		_fell = 0.0
	# Hold landing damping while the hips are still deep and rising back up.
	if intent.absorb > -0.03 or _absorb_speed <= 0.0:
		_landed = move_toward(_landed, 0.0, dt / LANDING_LASTS)
	var absorb: float = clampf((1.0 - load_) * 0.075, lerpf(-0.17, -LANDING_DEEP, _landed), 0.05)

	if snap:
		reactions.reset(temperament if temperament >= 0 else int(get_instance_id() % 100003), lean)
		_stand_lag = stand
		intent.stand = stand
		intent.weight = weight
		intent.tuck = tuck
		intent.press = press
		intent.brake = brake
		intent.lean = lean
		intent.chest_lean = lean
		intent.steer = steer
		intent.foot_out = foot_out
		intent.look = look
		intent.absorb = absorb
		intent.wheelie = wheelie
		intent.climb = climb
		intent.descent = descent
		intent.takeoff = preload_
		intent.flight = 1.0 if airborne else 0.0
		intent.corner = corner
	else:
		# Quick to rise, slower to sit back down; twice smoothed so it never starts with a jolt.
		_stand_lag = _ease(_stand_lag, stand, 9.0 if stand > _stand_lag else 2.0, dt)
		intent.stand = _ease(intent.stand, _stand_lag, 8.0, dt)
		intent.weight = _ease(intent.weight, weight, 7.0, dt)
		intent.tuck = _ease(intent.tuck, tuck, 3.0, dt)
		intent.press = _ease(intent.press, press, 3.5, dt)
		intent.brake = _ease(intent.brake, brake, 7.0, dt)
		# Head first, then chest, then hips.
		intent.look = _ease(intent.look, look, 8.0, dt)
		intent.chest_lean = _ease(intent.chest_lean, lean, 14.0, dt)
		intent.lean = _ease(intent.lean, lean, 8.0, dt)
		intent.steer = _ease(intent.steer, steer, 10.0, dt)
		intent.foot_out = _ease(intent.foot_out, foot_out, 4.5, dt)
		intent.wheelie = _ease(intent.wheelie, wheelie, 6.0, dt)
		intent.climb = _ease(intent.climb, climb, 4.0, dt)
		intent.descent = _ease(intent.descent, descent, 4.0, dt)
		intent.takeoff = _ease(intent.takeoff, preload_, 10.0, dt)
		intent.flight = _ease(intent.flight, 1.0 if airborne else 0.0, 7.0, dt)
		intent.corner = _ease(intent.corner, corner, 4.0, dt)
		var steps: int = ceili(dt / ABSORB_STEP)
		for i: int in steps:
			var h: float = dt / steps
			var damping: float = ABSORB_DAMPING
			if _absorb_speed > 0.0:
				var deep: float = smoothstep(0.015, 0.09, -intent.absorb)
				damping = lerpf(RISE_DAMPING, LANDING_DAMPING, maxf(_landed, deep))
			_absorb_speed += (ABSORB_STIFFNESS * (absorb - intent.absorb) - damping * _absorb_speed) * h
			intent.absorb = clampf(intent.absorb + _absorb_speed * h, -LANDING_DEEP, 0.07)

	# As far as none of these shows, a body lets the bike rock beneath it. Inertia does not wait: no easing.
	intent.tilt = clampf(pitch, -0.4, 0.4) * (1.0 - intent.wheelie) * (1.0 - intent.climb) * (1.0 - intent.descent) * moving
	for hand: int in 2:
		var grip: Vector3 = _mounts.grips[hand].origin
		_slow_grips[hand] = grip if snap else grip + ((_slow_grips[hand] - grip) * exp(-TRUNK_RATE * dt)).limit_length(TRUNK_LAG)
		intent.grip_lag[hand] = _slow_grips[hand] - grip
	# Nothing while the bike flies or lies. The bike is caught at once, but a leg has weight: it starts and stops softly.
	var save: float = smoothstep(0.03, 0.4, bike.balance.saving) * bike.balance.saving_side
	if snap:
		intent.save = save
	else:
		var swings: int = ceili(dt / ABSORB_STEP)
		for i: int in swings:
			var h: float = dt / swings
			_save_speed += (STEP_RATE * STEP_RATE * (save - intent.save) - 2.0 * STEP_RATE * _save_speed) * h
			intent.save = clampf(intent.save + _save_speed * h, -1.0, 1.0)
	intent.upright = _upright * (1.0 - intent.stand)
	intent.world_up = basis_.transposed() * Vector3.UP
	_react(dt, lean, speed, load_, airborne)


func _react(dt: float, lean: float, speed: float, load_: float, airborne: bool) -> void:
	if _detail >= 2:
		intent.sway = Vector3.ZERO
		intent.nod = Vector2.ZERO
		intent.hand_free = Vector2.ZERO
		intent.dab = 0.0
		intent.breath = 0.0
		intent.buzz = Vector3.ZERO
		return
	reactions.sits = _stands_always <= 0.0
	reactions.update(dt, lean, speed, _jolt, load_, _rough, not airborne, pose.joint[RiderPose.HIPS])
	intent.sway = reactions.sway
	intent.nod = reactions.nod
	intent.dab = reactions.dab
	intent.hand_free = reactions.hand_off
	for side: int in 2:
		var s: float = -1.0 if side == 0 else 1.0
		intent.hand_at[side] = _mounts.grips[side].origin + Vector3(s * 0.08, 0.12, 0.07)
	var small: bool = _detail == 0
	intent.droop = reactions.droop if small else Vector2.ZERO
	intent.foot_shift = reactions.foot_shift if small else Vector2.ZERO
	intent.shrug = reactions.shrug if small else 0.0
	intent.bias = reactions.bias if small else 0.0
	intent.breath = reactions.breath if small else 0.0
	intent.toe = controls.toe if small else Vector2.ZERO
	if small:
		intent.droop.y -= controls.wrist
		intent.sway.x += controls.lag
		if controls.kick != 0.0:
			reactions.nudge(controls.kick)
		intent.look += reactions.glance * dt * 4.0
		var revs: float = clampf(_bike.drivetrain.rpm / maxf(_bike.spec.redline_rpm, 1.0), 0.0, 1.0)
		var t: float = reactions.buzz_time
		intent.buzz = Vector3.ZERO if _fresh else Vector3(sin(t * 47.0), sin(t * 61.0), 0.0) * (0.0004 + 0.0016 * revs)
	else:
		intent.buzz = Vector3.ZERO
