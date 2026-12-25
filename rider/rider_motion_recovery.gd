class_name RiderMotionRecovery
extends RiderRecovery
## Recovery played from motion capture: get up from however the rider lies, shake the head, run to
## the bike, bend and heave it up, swing a leg over.
##
## The motion scripts and clips are loaded by path, so this file works without them: available()
## says whether to use it.

enum Stage { GET_UP, RUN, LIFT, MOUNT }

const PLAYER_PATH: String = "res://rider/motion/motion_player.gd"
const CLIP_DIR: String = "res://assets/rider/motions"
## Seconds each part takes: a racer wants to be riding again within about six of lying still.
const GETUP_SECONDS: float = 1.9
const UP_AT: float = 0.86 ## share of the get-up after which the rider is on their feet and sets off
const LIFT_SECONDS: float = 0.9
const BLEND: float = 0.25 ## s
const MOUNT_SECONDS_CLIP: float = 0.5
const SPEED: float = 4.2 ## m/s, the easiest run
const SPRINT: float = 7.0 ## m/s, when the bike is far off
const RUN_SECONDS: float = 1.4 ## what the run should take, sprinting if it must
const HURRY: float = 1.5 ## how much quicker the lift and mount go when the player is impatient
const HAND_CLEARANCE: float = 0.04 ## m the wrists stay above the ground
const ACCELERATION: float = 14.0 ## m/s^2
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
var _pace: float = SPEED
var _hurry: float = 1.0
var _held: Array = [null, null] ## where each planted boot is being held
var _correction: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## boot offset, fading once lifted


## Loads and decodes the clips a recovery may need. The first use of them would otherwise stall a
## crash for a fifth of a second.
static func warm() -> void:
	var script: GDScript = load(PLAYER_PATH)
	var names: Array[String] = ["stand_idle", "run_loop_a", "bend_pick_up_b"]
	for name: StringName in script.get_script_constant_map()["GETUPS"]:
		names.append_array([String(name), String(name) + "_mirror"])
	for name: String in names:
		var motion: Resource = script.call(&"load_motion", StringName(name))
		if motion != null:
			motion.call(&"quats")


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
	_hurry = 1.0
	_held = [null, null]
	_correction = [Vector3.ZERO, Vector3.ZERO]
	_show()


## The player is at the controls again: get on with it.
func hurry() -> void:
	_hurry = HURRY


func step(delta: float) -> bool:
	if stage == Stage.LIFT or stage == Stage.MOUNT:
		delta *= _hurry
	_time += delta
	match stage:
		Stage.GET_UP:
			clip_time = _time * float(clip.call(&"duration")) / GETUP_SECONDS
			_node = _start_node * (_player.call(&"root_transform", clip, clip_time, _skeleton) as Transform3D)
			var upright: float = smoothstep(0.4, 0.8, clip_time / float(clip.call(&"duration")))
			_node.basis = Basis(_slope.slerp(Quaternion.IDENTITY, upright) * _slope.inverse()) * _node.basis
			_settle_height(delta)
			_play(_time / BLEND)
			if clip_time >= float(clip.call(&"duration")) * UP_AT:
				_plan_route()
				var length: float = 0.0
				var from: Vector3 = _node.origin
				for point: Vector3 in _way:
					length += from.distance_to(point)
					from = point
				_pace = clampf(length / RUN_SECONDS, SPEED, SPRINT)
				_change(Stage.RUN, &"run_loop_a")
		Stage.RUN:
			var target: Vector3 = _way[0]
			var flat := Vector3(target.x - _node.origin.x, 0.0, target.z - _node.origin.z)
			var away: float = flat.length()
			# Speed up from a standing start, and ease off to arrive at a walk.
			var limit: float = minf(_pace, 2.0 + away * 6.0) if _way.size() == 1 else _pace
			_speed = move_toward(_speed, limit, ACCELERATION * delta)
			_turn_towards(target, delta)
			_node.origin += flat.normalized() * minf(_speed * delta, away)
			_settle_height(delta)
			clip_time += delta * maxf(float(_player.call(&"playback_rate", clip, _speed, _skeleton)), 0.4)
			_play(_time / BLEND)
			if _time < 0.4:
				_shake_head()
			if away < 0.12:
				_way.remove_at(0)
				if _way.is_empty():
					_change(Stage.LIFT, &"bend_pick_up_b")
					_start_node = _node
		Stage.LIFT:
			clip_time = _time * float(clip.call(&"duration")) / LIFT_SECONDS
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
	if not is_instance_valid(_skeleton):
		return _figure.global_position if is_instance_valid(_figure) else Vector3.ZERO
	var bone: int = _skeleton.find_bone("Hips")
	if bone < 0:
		return _skeleton.global_position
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
	_ground_hands()
	_hold_feet()


## Hands meet the ground; they do not go through it.
func _ground_hands() -> void:
	for side: String in ["Left", "Right"]:
		var hand: int = _skeleton.find_bone(side + "Hand")
		if hand < 0:
			continue
		var at: Vector3 = _node * _skeleton.get_bone_global_pose(hand).origin
		var floor_y: float = ground(at) + HAND_CLEARANCE
		if at.y < floor_y:
			at.y = floor_y
			_reach(_skeleton.find_bone(side + "UpperArm"), _skeleton.find_bone(side + "LowerArm"), hand,
					_node.affine_inverse() * at)


## A boot the clip has planted stays on its spot, whatever blending and turning go on above it.
func _hold_feet() -> void:
	var count: int = clip.get("frame_count")
	if count <= 0:
		return
	var frame: int = int(clip_time * 60.0)
	frame = posmod(frame, count) if clip.get("loop") else clampi(frame, 0, count - 1)
	for side: int in 2:
		var name: String = "Left" if side == 0 else "Right"
		var toes: int = _skeleton.find_bone(name + "Toes")
		if toes < 0:
			continue
		var at: Vector3 = _node * _skeleton.get_bone_global_pose(toes).origin
		var planted: bool = clip.call(&"planted", frame, side) and at.y - ground(at) < 0.16
		if planted:
			if _held[side] == null or (_held[side] as Vector3).distance_to(at) > 0.35:
				_held[side] = at + _correction[side]
			_correction[side] = (_held[side] as Vector3) - at
			_correction[side].y = 0.0
		else:
			_held[side] = null
			_correction[side] *= 0.75
		# On a slope a swinging boot would clip the ground: lift it over.
		var over: float = maxf(ground(at + _correction[side]) + 0.025 - at.y, 0.0)
		if _correction[side].length_squared() < 1e-6 and over <= 0.0:
			continue
		var foot: int = _skeleton.find_bone(name + "Foot")
		if foot < 0:
			continue
		var ankle: Vector3 = _node * _skeleton.get_bone_global_pose(foot).origin + _correction[side] + Vector3.UP * over
		_reach(_skeleton.find_bone(name + "UpperLeg"), _skeleton.find_bone(name + "LowerLeg"), foot,
				_node.affine_inverse() * ankle)


## Two bone reach on the posed skeleton, keeping the joint bending the way it did and the end bone
## facing as it was. `target` is in skeleton space.
func _reach(upper: int, lower: int, end: int, target: Vector3) -> void:
	if upper < 0 or lower < 0 or end < 0:
		return
	var a: Vector3 = _skeleton.get_bone_global_pose(upper).origin
	var b: Vector3 = _skeleton.get_bone_global_pose(lower).origin
	var c: Vector3 = _skeleton.get_bone_global_pose(end).origin
	var facing: Basis = _skeleton.get_bone_global_pose(end).basis.orthonormalized()
	var first: float = a.distance_to(b)
	var second: float = b.distance_to(c)
	var to: Vector3 = target - a
	var length: float = clampf(to.length(), absf(first - second) + 0.001, (first + second) * 0.999)
	if first < 1e-5 or second < 1e-5 or length < 1e-5:
		return
	var along: Vector3 = to.normalized()
	if along.length_squared() < 1e-8:
		along = (c - a).normalized()
	var line: Vector3 = (c - a).normalized()
	var bulge: Vector3 = (b - a) - line * (b - a).dot(line)
	bulge = bulge - along * bulge.dot(along)
	if bulge.length_squared() < 1e-8:
		var fallback: Vector3 = Vector3.FORWARD if absf(along.z) < 0.9 else Vector3.RIGHT
		bulge = fallback - along * fallback.dot(along)
	bulge = bulge.normalized()
	var cosine: float = clampf((first * first + length * length - second * second) / (2.0 * first * length), -1.0, 1.0)
	var mid: Vector3 = a + (along * cosine + bulge * sqrt(1.0 - cosine * cosine)) * first
	_aim(upper, b - a, mid - a)
	var now: Vector3 = _skeleton.get_bone_global_pose(end).origin - _skeleton.get_bone_global_pose(lower).origin
	_aim(lower, now, a + along * length - mid)
	var above: Basis = _skeleton.get_bone_global_pose(lower).basis.orthonormalized()
	_skeleton.set_bone_pose_rotation(end, (above.transposed() * facing).get_rotation_quaternion())


## Turns a bone, about its own origin, so that direction `from` becomes `to`.
func _aim(bone: int, from: Vector3, to: Vector3) -> void:
	var parent: int = _skeleton.get_bone_parent(bone)
	var above: Basis = Basis.IDENTITY if parent < 0 else _skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var turned: Basis = Basis(Quaternion(from.normalized(), to.normalized())) * _skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	_skeleton.set_bone_pose_rotation(bone, (above.transposed() * turned).get_rotation_quaternion())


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


## Shaking the fall out of the helmet, on the first strides.
func _shake_head() -> void:
	var bone: int = _skeleton.find_bone("Head")
	if bone < 0:
		return
	var size: float = sin(PI * clampf((_time - 0.03) / 0.3, 0.0, 1.0))
	var up: Vector3 = _skeleton.get_bone_global_pose(bone).basis.inverse() * Vector3.UP
	_skeleton.set_bone_pose_rotation(bone, _skeleton.get_bone_pose_rotation(bone)
			* Quaternion(up.normalized(), 0.3 * size * sin((_time - 0.03) * 34.0)))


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
