class_name RiderRecovery
extends RefCounted
## Getting from where the rider came to rest back onto the bike. This is the plain fallback, used
## when there are no motion clips; RiderMotionRecovery extends it with the recordings.
##
## begin() is called with the skeleton still holding the pose the ragdoll left. Each step() poses the
## figure and returns true once the rider is on the bike. The recovery may move figure.global_transform.

const RISE_SECONDS: float = 1.2
const RUN_SPEED: float = 3.5 ## m/s
const MOUNT_SECONDS: float = 0.7

var lift: float = 0.0 ## 0..1, how far the rider has the bike back on its wheels

var _figure: RiderFigure
var _bike: Transform3D
var _seated: Vector3 ## world position of the hips once on the bike
var _time: float = 0.0
var _phase: int = 0
var _hips: Vector3
var _turns: Array[Basis] = []
var _from: Array[Basis] = []
var _from_hips: Vector3


func begin(figure: RiderFigure, bike: Transform3D, seated: Vector3) -> void:
	_figure = figure
	_bike = bike
	_seated = seated
	_time = 0.0
	_phase = 0
	lift = 0.0
	var frame: Basis = figure.global_basis.orthonormalized()
	_turns.clear()
	for slot: int in RiderPose.BONES:
		_turns.append((frame * figure.pose.turn[slot]).orthonormalized())
	_from = _turns.duplicate()
	_hips = figure.global_transform * figure.pose.joint[RiderPose.HIPS]
	_from_hips = _hips


func step(delta: float) -> bool:
	_time += delta
	var beside: Vector3 = _bike * Vector3(-0.55, 0.0, 0.1)
	var height: float = _figure.pose.rest[RiderPose.HIPS].y
	var to_bike: Vector3 = beside - _hips
	var yaw: Basis = Basis(Vector3.UP, atan2(-to_bike.x, -to_bike.z))
	var done: bool = false
	match _phase:
		0:
			var t: float = smoothstep(0.0, 1.0, _time / RISE_SECONDS)
			_stand(yaw, t, _from)
			_hips = _from_hips.lerp(Vector3(_from_hips.x, ground(_from_hips) + height, _from_hips.z), t)
			if _time >= RISE_SECONDS:
				_advance()
		1:
			var flat := Vector3(to_bike.x, 0.0, to_bike.z)
			_hips += flat.normalized() * minf(RUN_SPEED * delta, flat.length())
			_hips.y = lerpf(_hips.y, ground(_hips) + height, 1.0 - exp(-12.0 * delta))
			_stand(yaw, 1.0 - exp(-10.0 * delta), _turns)
			if flat.length() < 0.05:
				_advance()
		_:
			var t: float = smoothstep(0.0, 1.0, _time / MOUNT_SECONDS)
			lift = t
			for slot: int in RiderPose.BONES:
				_turns[slot] = _from[slot].slerp(_bike.basis.orthonormalized(), t)
			_hips = _from_hips.lerp(_seated, t) + Vector3.UP * 0.3 * sin(t * PI)
			done = _time >= MOUNT_SECONDS
	var into: Basis = _figure.global_basis.orthonormalized().transposed()
	for slot: int in RiderPose.BONES:
		_figure.pose.turn[slot] = into * _turns[slot]
	_figure.pose.joint[RiderPose.HIPS] = _figure.global_transform.affine_inverse() * _hips
	_figure.pose.apply()
	return done


func hips_position() -> Vector3:
	return _hips


## The player wants to be off: quicken what is left.
func hurry() -> void:
	pass


## Height of the ground under a world point.
func ground(at: Vector3) -> float:
	if not is_instance_valid(_figure) or not _figure.is_inside_tree() or _figure.get_world_3d() == null:
		return at.y
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 4.0, 1)
	var hit: Dictionary = _figure.get_world_3d().direct_space_state.intersect_ray(ray)
	return at.y if hit.is_empty() else (hit["position"] as Vector3).y


func _advance() -> void:
	_phase += 1
	_time = 0.0
	_from = _turns.duplicate()
	_from_hips = _hips


## Blends towards standing upright facing `yaw`, arms by the sides.
func _stand(yaw: Basis, amount: float, from: Array[Basis]) -> void:
	for slot: int in RiderPose.BONES:
		var wanted: Basis = yaw
		if slot >= RiderPose.L_UPPER_ARM and slot <= RiderPose.R_HAND:
			var side: float = 1.0 if (slot - RiderPose.L_UPPER_ARM) % 2 == 0 else -1.0
			wanted = yaw * Basis(Vector3.BACK, 1.4 * side)
		_turns[slot] = from[slot].orthonormalized().slerp(wanted.orthonormalized(), amount)


func ground_normal(at: Vector3) -> Vector3:
	if not is_instance_valid(_figure) or not _figure.is_inside_tree() or _figure.get_world_3d() == null:
		return Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 4.0, 1)
	var hit: Dictionary = _figure.get_world_3d().direct_space_state.intersect_ray(ray)
	return Vector3.UP if hit.is_empty() else hit["normal"]
