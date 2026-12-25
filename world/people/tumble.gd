class_name Tumble
extends Node
## Somebody on foot who is knocked over: falls as a real body, lies there for a moment, and gets up with
## a recording of a real person that begins as they lie. Reaction uses it.

signal rose

enum Stage { NONE, FALLS, LIES, RISES, STEADIES }

const RATE: Vector2 = Vector2(1.45, 1.85) ## how much faster than recorded one gets up
const LIES: Vector2 = Vector2(0.7, 2.4) ## s
const LIMIT: float = 7.0 ## s after which the fall is over, still or not
const WAITS: float = 9.0 ## s at most that they wait for somebody who comes to help
const MEETS: float = 0.45 ## s from the way one lies to the recording
const STEADIES: float = 0.4 ## s from the recording to standing by oneself

var person: Person
var stage: Stage = Stage.NONE
var height: Callable ## (Vector3) -> m of the ground
var ragdoll: RiderRagdoll
var for_good: bool = false: ## they stay down
	set(value):
		if for_good and not value and stage == Stage.LIES and not is_processing():
			# Lies at rest: from here on they can come round again.
			ragdoll.process_mode = Node.PROCESS_MODE_INHERIT
			set_process(true)
			_time = 0.0
		for_good = value
var waits: bool = false ## somebody is on the way to help them up

var _skeleton: Skeleton3D
var _pose := RiderPose.new()
var _player := RiderMotionPlayer.new()
var _clip: RiderMotion
var _time: float = 0.0
var _still: float = 0.0
var _rate: float = 1.6
var _start: Transform3D
var _from: Array[Transform3D] = []
var _processed: bool = true
var _random := RandomNumberGenerator.new()


func setup(who: Person, number: int = 0) -> void:
	person = who
	_skeleton = who._skeleton
	_random.seed = number * 4231 + 7
	_player.fingers = false
	# Binding lays every bone back to its rest.
	var stands: Array[Transform3D] = RiderMotionPlayer.capture_pose(_skeleton)
	_pose.bind(_skeleton, _skeleton.transform)
	_player.apply(_skeleton, stands)
	who.add_child(self)
	set_process(false)


func is_down() -> bool:
	return stage != Stage.NONE


## velocity: m/s the body is thrown with; spin: rad/s about its middle.
func fall(velocity: Vector3, spin: Vector3) -> void:
	if is_down():
		return
	_processed = person.is_processing()
	person.set_process(false)
	person.taken = true
	_take_pose()
	ragdoll = RiderRagdoll.new()
	add_child(ragdoll)
	ragdoll.start(_pose, person.global_transform, velocity, spin, person.global_position + Vector3.UP * 0.85, null)
	stage = Stage.FALLS
	waits = false
	_time = 0.0
	_still = 0.0
	set_process(true)


## Up again at once, as after being put somewhere else.
func stop() -> void:
	if not is_down():
		return
	_drop_ragdoll()
	stage = Stage.NONE
	person.taken = false
	person.set_process(_processed)
	person.motion.placed()
	person._relax_hands()
	set_process(false)


func _drop_ragdoll() -> void:
	if ragdoll != null:
		ragdoll.queue_free()
		ragdoll = null


## The body begins as the person is just now.
func _take_pose() -> void:
	for slot: int in RiderPose.NAMES.size():
		var bone: int = _skeleton.find_bone(RiderPose.NAMES[slot])
		var place: Transform3D = _skeleton.transform * _skeleton.get_bone_global_pose(bone)
		_pose.turn[slot] = (place.basis.orthonormalized() * _pose._rest_basis[slot].orthonormalized().transposed()).orthonormalized()
		_pose.joint[slot] = place.origin


func _process(delta: float) -> void:
	_time += delta
	match stage:
		Stage.FALLS:
			_follow()
			var slow: bool = ragdoll.bodies[RiderRagdoll.PELVIS].linear_velocity.length() < 0.3 and ragdoll.bodies[RiderRagdoll.CHEST].linear_velocity.length() < 0.4
			_still = _still + delta if slow else 0.0
			if _still > 0.35 or _time > LIMIT:
				stage = Stage.LIES
				_time = 0.0
				_still = _random.randf_range(LIES.x, LIES.y)
		Stage.LIES:
			_follow()
			if for_good:
				_follow()
				if _time > 2.0:
					# Nothing moves any more: the body need not be reckoned.
					set_process(false)
					ragdoll.process_mode = Node.PROCESS_MODE_DISABLED
			elif _time > (WAITS if waits else _still):
				_rise()
		Stage.RISES:
			var at: float = _time * _rate
			_stand_at(_start * _player.root_transform(_clip, at, _skeleton), delta)
			var pose: Array[Transform3D] = _player.sample(_clip, at, _skeleton)
			if _time < MEETS:
				pose = RiderMotionPlayer.blend_poses(_from, pose, smoothstep(0.0, 1.0, _time / MEETS))
			_player.apply(_skeleton, pose)
			if at >= _clip.duration():
				_from = RiderMotionPlayer.capture_pose(_skeleton)
				stage = Stage.STEADIES
				_time = 0.0
				person.gait = 0.0
				person.turning = 0.0
				person.motion.drift = Vector3.ZERO
				person.motion.placed()
		Stage.STEADIES:
			person.taken = false
			person.pose(delta)
			person.taken = true
			var pose: Array[Transform3D] = RiderMotionPlayer.capture_pose(_skeleton)
			_player.apply(_skeleton, RiderMotionPlayer.blend_poses(_from, pose, smoothstep(0.0, 1.0, _time / STEADIES)))
			if _time >= STEADIES:
				stage = Stage.NONE
				person.taken = false
				person._relax_hands()
				person.set_process(_processed)
				set_process(false)
				rose.emit()


## The person stays over the body, so that whoever asks how far away they are gets the truth.
func _follow() -> void:
	var middle: Vector3 = ragdoll.pelvis_position()
	person.global_position = Vector3(middle.x, _level(middle), middle.z)
	ragdoll.drive(_pose, person.global_transform)


func _rise() -> void:
	var up: Vector3 = _skeleton.global_basis.orthonormalized().inverse() * Vector3.UP
	_clip = RiderMotionPlayer.load_motion(_player.best_getup(_skeleton, up))
	var place: Transform3D = _player.getup_root(_clip, _skeleton, up)
	var world: Transform3D = (_skeleton.global_transform * place).orthonormalized()
	world.origin.y = _level(world.origin)
	_from = _player.rebase(RiderMotionPlayer.capture_pose(_skeleton), _skeleton, world.affine_inverse() * _skeleton.global_transform)
	_start = world
	_drop_ragdoll()
	_stand_at(world, 0.0)
	_player.apply(_skeleton, _from)
	_rate = _random.randf_range(RATE.x, RATE.y)
	stage = Stage.RISES
	_time = 0.0


func _stand_at(world: Transform3D, delta: float) -> void:
	var was: float = person.global_position.y
	person.global_transform = world * _skeleton.transform.affine_inverse()
	var level: float = _level(world.origin)
	person.global_position.y = level if delta <= 0.0 else lerpf(was, level, 1.0 - exp(-10.0 * delta))


func _level(at: Vector3) -> float:
	return float(height.call(at)) if height.is_valid() else person.global_position.y
