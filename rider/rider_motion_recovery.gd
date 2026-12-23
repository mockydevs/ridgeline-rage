class_name RiderMotionRecovery
extends RiderRecovery
## Recovery played from motion capture: get up from however the rider lies, shake the head, run to
## the bike, bend and heave it up, swing a leg over.
##
## The motion scripts and clips are loaded by path, so this file works without them: available()
## says whether to use it.

enum Stage { GET_UP, GATHER, RUN, LIFT, MOUNT }

const PLAYER_PATH: String = "res://rider/motion/motion_player.gd"
const CLIP_DIR: String = "res://assets/rider/motions"
const GETUP_RATE: float = 1.5 ## the recordings take their time; a racer does not
const LIFT_RATE: float = 2.0
const BLEND: float = 0.35 ## s
const GATHER_SECONDS: float = 0.9
const MOUNT_SECONDS_CLIP: float = 0.9
const SPEED: float = 4.2 ## m/s
const ACCELERATION: float = 7.0 ## m/s^2
const TURN_RATE: float = 7.0 ## rad/s

var stage: Stage = Stage.GET_UP
var clip_name: StringName = &""
var clip_time: float = 0.0
var clip: Resource

var _script: GDScript
var _player: RefCounted
var _skeleton: Skeleton3D
var _node: Transform3D ## world transform of the skeleton
var _start_node: Transform3D
var _blend_from: Array[Transform3D] = []
var _way: Array[Vector3] = []
var _speed: float = 0.0
var _slope: Quaternion = Quaternion.IDENTITY ## level ground to the ground lain on
var _riding: Array[Transform3D] = []
var _riding_node: Transform3D


static func available() -> bool:
	if not ResourceLoader.exists(PLAYER_PATH):
		return false
	for name: String in ["getup_front_a", "stand_idle", "run_loop_a", "bend_pick_up_b"]:
		if not ResourceLoader.exists(CLIP_DIR.path_join(name + ".res")):
			return false
	return true


func begin(figure: RiderFigure, bike: Transform3D, seated: Vector3) -> void:
	super.begin(figure, bike, seated)
	_script = load(PLAYER_PATH)
	if _player == null:
		_player = _script.new()
	_skeleton = figure.pose.skeleton
	_player.set(&"ik", figure.detail() < 2)
	_player.set(&"fingers", figure.detail() < 2)
	_player.set(&"ground", _ground_below)
	_node = _skeleton.global_transform
	var up: Vector3 = _node.basis.orthonormalized().inverse() * Vector3.UP
	_use(StringName(_player.call(&"best_getup", _skeleton, up)))
	# Lie along the slope, and come upright on the way to standing.
	var normal: Vector3 = ground_normal(hips_position())
	_slope = Quaternion(Vector3.UP, normal)
	var place: Transform3D = _player.call(&"getup_root", clip, _skeleton, _node.basis.orthonormalized().inverse() * normal)
	var world: Transform3D = (_node * place).orthonormalized()
	world.origin.y = ground(world.origin)
	_blend_from = _player.call(&"rebase", _script.call(&"capture_pose", _skeleton), _skeleton, world.affine_inverse() * _node)
	_start_node = world
	_node = world
	stage = Stage.GET_UP
	_speed = 0.0
	_show()


func step(delta: float) -> bool:
	_time += delta
	match stage:
		Stage.GET_UP:
			clip_time = _time * GETUP_RATE
			_node = _start_node * (_player.call(&"root_transform", clip, clip_time, _skeleton) as Transform3D)
			var upright: float = smoothstep(0.4, 0.8, clip_time / float(clip.call(&"duration")))
			_node.basis = Basis(_slope.slerp(Quaternion.IDENTITY, upright) * _slope.inverse()) * _node.basis
			_settle_height(delta)
			_play(_time / BLEND)
			if clip_time >= float(clip.call(&"duration")):
				_change(Stage.GATHER, &"stand_idle")
		Stage.GATHER:
			clip_time = _time
			_settle_height(delta)
			_play(_time / BLEND)
			_shake_head()
			if _time >= GATHER_SECONDS:
				_plan_route()
				_change(Stage.RUN, &"run_loop_a")
		Stage.RUN:
			var target: Vector3 = _way[0]
			var flat := Vector3(target.x - _node.origin.x, 0.0, target.z - _node.origin.z)
			var away: float = flat.length()
			# Speed up from a standing start, and ease off to arrive at a walk.
			var limit: float = minf(SPEED, 1.0 + away * 3.0) if _way.size() == 1 else SPEED
			_speed = move_toward(_speed, limit, ACCELERATION * delta)
			_turn_towards(target, delta)
			_node.origin += flat.normalized() * minf(_speed * delta, away)
			_settle_height(delta)
			clip_time += delta * maxf(float(_player.call(&"playback_rate", clip, _speed, _skeleton)), 0.4)
			_play(_time / BLEND)
			if away < 0.12:
				_way.remove_at(0)
				if _way.is_empty():
					_change(Stage.LIFT, &"bend_pick_up_b")
					_start_node = _node
		Stage.LIFT:
			clip_time = _time * LIFT_RATE
			_turn_towards(_bike.origin, delta)
			_settle_height(delta)
			_play(_time / BLEND)
			var length: float = float(clip.call(&"duration"))
			# The bike comes up as the rider straightens.
			lift = smoothstep(0.45, 0.95, clip_time / length)
			if clip_time >= length:
				lift = 1.0
				_begin_mount()
		Stage.MOUNT:
			return _mount()
	return false


func hips_position() -> Vector3:
	var bone: int = _skeleton.find_bone("Hips")
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


func _use(name: StringName) -> void:
	clip_name = name
	clip = _script.call(&"load_motion", name)
	clip_time = 0.0


func _change(next: Stage, name: StringName) -> void:
	_blend_from = _script.call(&"capture_pose", _skeleton)
	stage = next
	_time = 0.0
	_use(name)


## Poses the clip, blended in from the pose left by the stage before.
func _play(blend: float) -> void:
	var pose: Array = _player.call(&"sample", clip, clip_time, _skeleton)
	if blend < 1.0:
		# The pose left behind is held still in the world while the node moves on.
		pose = _script.call(&"blend_poses", _blend_from, pose, smoothstep(0.0, 1.0, blend))
	_show()
	_player.call(&"apply", _skeleton, pose)


## Moves the figure so that its skeleton stands where the clip wants it.
func _show() -> void:
	_figure.global_transform = _node * _figure.pose.to_figure.affine_inverse()


func _ground_below(x: float, z: float) -> float:
	var at: Vector3 = _node * Vector3(x, 0.0, z)
	return clampf((_node.affine_inverse() * Vector3(at.x, ground(at), at.z)).y, -0.5, 0.5)


func _settle_height(delta: float) -> void:
	_node.origin.y = lerpf(_node.origin.y, ground(_node.origin), 1.0 - exp(-10.0 * delta))


func _beside() -> Vector3:
	return _bike * Vector3(-0.62, 0.0, 0.12)


## Round the back of the bike rather than through it, to the side the stand is on.
func _plan_route() -> void:
	_way.clear()
	var local: Vector3 = _bike.affine_inverse() * _node.origin
	if local.x > -0.3 and local.z < 1.2:
		if local.x > 0.0:
			_way.append(_bike * Vector3(0.9, 0.0, 1.5))
		_way.append(_bike * Vector3(-0.8, 0.0, 1.3))
	_way.append(_beside())


func _turn_towards(target: Vector3, delta: float) -> void:
	var to: Vector3 = target - _node.origin
	if Vector2(to.x, to.z).length() < 0.1:
		return
	var wanted: float = atan2(-to.x, -to.z)
	var now: float = atan2(_node.basis.z.x, _node.basis.z.z)
	var turn: float = clampf(angle_difference(now, wanted), -TURN_RATE * delta, TURN_RATE * delta)
	_node.basis = Basis(Vector3.UP, turn) * _node.basis


## Shaking the fall out of the helmet.
func _shake_head() -> void:
	var bone: int = _skeleton.find_bone("Head")
	var size: float = sin(PI * clampf((_time - 0.15) / 0.7, 0.0, 1.0))
	var up: Vector3 = _skeleton.get_bone_global_pose(bone).basis.inverse() * Vector3.UP
	_skeleton.set_bone_pose_rotation(bone, _skeleton.get_bone_pose_rotation(bone)
			* Quaternion(up.normalized(), 0.32 * size * sin((_time - 0.15) * 19.0)))


func _begin_mount() -> void:
	var standing: Array = _script.call(&"capture_pose", _skeleton)
	var from_node: Transform3D = _node
	_riding_node = _figure.seat_now(_bike) * _figure.pose.to_figure
	_riding = _script.call(&"capture_pose", _skeleton)
	_blend_from = _player.call(&"rebase", standing, _skeleton, _riding_node.affine_inverse() * from_node)
	_node = _riding_node
	stage = Stage.MOUNT
	_time = 0.0
	_show()
	_player.call(&"apply", _skeleton, _blend_from)


## Up and over: the hips rise clear of the seat and the far leg swings round behind.
func _mount() -> bool:
	var t: float = clampf(_time / MOUNT_SECONDS_CLIP, 0.0, 1.0)
	var pose: Array = _script.call(&"blend_poses", _blend_from, _riding, smoothstep(0.0, 1.0, t))
	_show()
	_player.call(&"apply", _skeleton, pose)
	var arc: float = sin(t * PI)
	var hips: int = _skeleton.find_bone("Hips")
	var above: int = _skeleton.get_bone_parent(hips)
	var rise: Vector3 = _node.basis.inverse() * Vector3.UP * 0.22 * arc
	if above >= 0:
		rise = _skeleton.get_bone_global_pose(above).basis.inverse() * rise
	_skeleton.set_bone_pose_position(hips, _skeleton.get_bone_pose_position(hips) + rise)
	var thigh: int = _skeleton.find_bone("RightUpperLeg")
	var side: Vector3 = _skeleton.get_bone_global_pose(thigh).basis.inverse() * (_node.basis.inverse() * -_bike.basis.z)
	_skeleton.set_bone_pose_rotation(thigh, _skeleton.get_bone_pose_rotation(thigh) * Quaternion(side.normalized(), -1.1 * arc))
	return t >= 1.0
