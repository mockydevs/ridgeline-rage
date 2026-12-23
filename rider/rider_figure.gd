class_name RiderFigure
extends Node3D
## The person on one bike: poses them while riding and throws them as a ragdoll in a crash.
##
## Add it to the tree (anywhere in the bike's world), call setup() once the visual is built, then
## update_pose() every frame after the visual is posed. It places itself on the visual, so its
## parent does not matter. One per bike: nothing here assumes a single player.

const MODEL_PATH: String = "res://assets/rider/rider.glb"
const FAR_INTERVAL: float = 1.0 / 30.0 ## s between pose updates at detail 2
const ABSORB_STEP: float = 1.0 / 240.0
const ABSORB_STIFFNESS: float = 310.0 ## 1/s^2, legs as a spring at about 2.8 Hz
const ABSORB_DAMPING: float = 19.0 ## 1/s
const GRAVITY: float = 9.8

var pose: RiderPose
var ragdoll: RiderRagdoll
var intent: RiderPose.Intent = RiderPose.Intent.new()

var _bike: Bike
var _visual: BikeVisual
var _model: Node3D
var _mounts: RiderPose.Mounts = RiderPose.Mounts.new()
var _detail: int = 0
var _stands_always: float = 0.0 ## trials bikes have nowhere to sit

var _fresh: bool = true ## the next update snaps to its targets
var _clock: float = 0.0
var _waited: float = 0.0
var _velocity: Vector3 = Vector3.ZERO ## last velocity sampled while riding
var _accel: Vector3 = Vector3.ZERO ## smoothed, world space
var _velocity_age: float = 0.0
var _compression: Vector2 = Vector2.ZERO
var _rough: float = 0.0
var _stand_lag: float = 0.0
var _absorb_speed: float = 0.0


func setup(bike: Bike, visual: BikeVisual) -> void:
	_drop_ragdoll()
	_bike = bike
	_visual = visual
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _model == null:
		_load_model()
	var look: BikeLook = visual.get(&"_look") as BikeLook
	_mounts.knee_width = 0.19
	_stands_always = 0.0
	if look != null:
		_mounts.knee_width = {"slim": 0.18, "rally": 0.205, "adventure": 0.23, "teardrop": 0.185, "none": 0.15}.get(look.tank, 0.19)
		_stands_always = 0.85 if look.seat == "trials" else 0.0
	_fresh = true
	_clock = 0.0


func update_pose(delta: float) -> void:
	if pose == null or not is_instance_valid(_visual):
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
	_think(clampf(delta, 0.0, 0.1))
	for side: int in 2:
		_mounts.grips[side] = _visual.grip_transform(side == 1)
		_mounts.pegs[side] = _visual.peg_transform(side == 1).origin
	_mounts.seat = _visual.seat_transform().origin
	pose.solve(intent, _mounts)
	_fresh = false


## Lets go of the bike. Call when the bike crashes.
func on_crash() -> void:
	if pose == null or ragdoll != null or not is_inside_tree() or not is_instance_valid(_bike):
		return
	if _fresh:
		update_pose(0.0)
	var velocity: Vector3 = _bike.linear_velocity
	# Hitting something stops the bike at once; the rider carries on.
	if _velocity.length() > velocity.length() + 2.0:
		velocity = _velocity
	ragdoll = RiderRagdoll.new()
	ragdoll.name = "Ragdoll"
	add_child(ragdoll)
	var centre: Vector3 = _bike.global_transform * _bike.center_of_mass
	ragdoll.start(pose, global_transform, velocity, _bike.angular_velocity, centre, _bike)
	_bike.set_rider_collision(false)


## Back on the bike. Call after the bike has been reset and the visual posed there.
func on_respawn() -> void:
	_drop_ragdoll()
	_fresh = true
	_clock = 0.0
	update_pose(0.0)


## 0 full, 1 without the small motions, 2 for distant riders: no fingers, 30 Hz, no layers that
## cannot be seen.
func set_detail(level: int) -> void:
	_detail = clampi(level, 0, 2)
	if pose == null:
		return
	pose.set_fingers(_detail < 2)
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		# A model may carry its own levels of detail, one of which shows.
		var lod: int = String(mesh.name).find("_LOD")
		if lod >= 0:
			mesh.visible = String(mesh.name).substr(lod + 4).to_int() == _detail
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if _detail >= 2 \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Where the rider is, for the camera.
func get_ragdoll_position() -> Vector3:
	if ragdoll != null:
		return ragdoll.pelvis_position()
	if pose == null:
		return global_position
	return global_transform * pose.joint[RiderPose.HIPS]


func _drop_ragdoll() -> void:
	if ragdoll == null:
		return
	remove_child(ragdoll)
	ragdoll.queue_free()
	ragdoll = null
	if is_instance_valid(_bike):
		_bike.set_rider_collision(true)


func _load_model() -> void:
	if ResourceLoader.exists(MODEL_PATH):
		var scene: PackedScene = load(MODEL_PATH) as PackedScene
		if scene != null:
			_model = scene.instantiate() as Node3D
			if _find_skeleton(_model) == null or not RiderPose.has_all_bones(_find_skeleton(_model)):
				push_warning("%s lacks the humanoid bones; using the stand-in rider." % MODEL_PATH)
				_model.free()
				_model = null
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


## Turns what the bike is doing into what the body should do, smoothed at rates per second.
func _think(dt: float) -> void:
	var bike: Bike = _bike
	var snap: bool = _fresh
	var basis_: Basis = _visual.global_basis.orthonormalized()
	var velocity: Vector3 = bike.linear_velocity
	var speed: float = velocity.dot(-basis_.z)
	var compression := Vector2(bike.front_wheel.compression, bike.rear_wheel.compression)
	if snap:
		_velocity = velocity
		_compression = compression
		_accel = Vector3.ZERO
		_velocity_age = 0.0
		_rough = 0.0
		_absorb_speed = 0.0

	# The bike moves in physics steps, frames do not: measure over the time between changes.
	_velocity_age += dt
	if velocity != _velocity or _velocity_age > 0.05:
		if _velocity_age > 0.0:
			var measured: Vector3 = ((velocity - _velocity) / _velocity_age).limit_length(60.0)
			_accel = _accel.lerp(measured, 1.0 - exp(-30.0 * _velocity_age))
			var shaking: float = (absf(compression.x - _compression.x) + absf(compression.y - _compression.y)) / _velocity_age
			_rough = _ease(_rough, minf(shaking, 3.0), 3.0, _velocity_age)
		_velocity = velocity
		_compression = compression
		_velocity_age = 0.0

	var input: RiderInput = bike.input
	var steer: float = 0.0
	var across: Vector3 = _visual.grip_transform(true).basis.x
	steer = atan2(across.z, across.x)
	var lean: float = atan2(-basis_.x.y, basis_.y.y)
	var forward: Vector3 = -basis_.z
	var load_: float = (_accel.y + GRAVITY) / GRAVITY
	var airborne: bool = bike.air_time > 0.12 or load_ < 0.25
	var moving: float = smoothstep(0.5, 2.5, absf(speed))

	var decel: float = -_accel.dot(forward) * signf(speed)
	var brake: float = smoothstep(2.5, 7.5, decel)
	if input != null:
		brake = maxf(brake, input.front_brake)
	brake *= smoothstep(1.0, 4.0, speed)
	var weight: float = clampf(input.weight, -1.0, 1.0) if input != null else 0.0

	var stand: float = smoothstep(0.18, 0.5, _rough) * moving
	stand = maxf(stand, smoothstep(0.12, 0.24, -forward.y) * moving)
	stand = maxf(stand, 1.0 if airborne else 0.0)
	stand = maxf(stand, _stands_always * moving)

	var tight: float = maxf(smoothstep(0.2, 0.4, absf(steer)), smoothstep(0.3, 0.5, absf(lean)))
	var slow: float = smoothstep(0.8, 1.8, speed) * (1.0 - smoothstep(6.0, 9.0, speed))
	var side: float = signf(lean) if absf(lean) > 0.12 else signf(steer)
	var foot_out: float = 0.0 if airborne else side * tight * slow

	var tuck: float = smoothstep(19.0, 27.0, speed) * (1.0 - brake) * (1.0 - 0.6 * stand)
	var look: float = clampf(steer * 1.1 + lean * 0.55, -0.9, 0.9)
	var absorb: float = clampf((1.0 - load_) * 0.075, -0.17, 0.05)

	if snap:
		_stand_lag = stand
		intent.stand = stand
		intent.weight = weight
		intent.tuck = tuck
		intent.brake = brake
		intent.lean = lean
		intent.steer = steer
		intent.foot_out = foot_out
		intent.look = look
		intent.absorb = absorb
	else:
		# Quick to rise, slower to sit back down; twice smoothed so it never starts with a jolt.
		_stand_lag = _ease(_stand_lag, stand, 9.0 if stand > _stand_lag else 2.0, dt)
		intent.stand = _ease(intent.stand, _stand_lag, 8.0, dt)
		intent.weight = _ease(intent.weight, weight, 7.0, dt)
		intent.tuck = _ease(intent.tuck, tuck, 3.0, dt)
		intent.brake = _ease(intent.brake, brake, 7.0, dt)
		intent.lean = _ease(intent.lean, lean, 14.0, dt)
		intent.steer = _ease(intent.steer, steer, 10.0, dt)
		intent.foot_out = _ease(intent.foot_out, foot_out, 4.5, dt)
		intent.look = _ease(intent.look, look, 5.0, dt)
		var steps: int = ceili(dt / ABSORB_STEP)
		for i: int in steps:
			var h: float = dt / steps
			_absorb_speed += (ABSORB_STIFFNESS * (absorb - intent.absorb) - ABSORB_DAMPING * _absorb_speed) * h
			intent.absorb = clampf(intent.absorb + _absorb_speed * h, -0.19, 0.07)

	intent.world_up = basis_.transposed() * Vector3.UP
	_clock += dt
	if _detail == 0:
		var revs: float = clampf(bike.drivetrain.rpm / maxf(bike.spec.redline_rpm, 1.0), 0.0, 1.0)
		intent.breath = sin(_clock * 1.7) * 0.018
		intent.buzz = Vector3(sin(_clock * 47.0), sin(_clock * 61.0), 0.0) * (0.0004 + 0.0016 * revs)
	else:
		intent.breath = 0.0
		intent.buzz = Vector3.ZERO
