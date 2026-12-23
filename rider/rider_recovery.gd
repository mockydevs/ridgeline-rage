class_name RiderRecovery
extends RefCounted
## Getting from where the rider came to rest back onto the bike. This is the plain fallback; motion
## clips plug in by extending this class and assigning it to RiderFigure.recovery.
##
## Everything is in world space. begin() receives the body as the ragdoll left it and where the hips
## belong on the bike; each step() sets
## `hips` and `turns` (each bone's rotation from the rest pose, indexed as RiderPose) and returns
## true once the rider is sitting on the bike.

const RISE_SECONDS: float = 1.2
const RUN_SPEED: float = 3.5 ## m/s
const MOUNT_SECONDS: float = 0.7

var hips: Vector3 = Vector3.ZERO
var turns: Array[Basis] = []

var _from: Array[Basis] = []
var _from_hips: Vector3 = Vector3.ZERO
var _bike: Transform3D
var _seated: Vector3 = Vector3.ZERO
var _pose: RiderPose
var _space: PhysicsDirectSpaceState3D
var _time: float = 0.0
var _phase: int = 0


func begin(pose: RiderPose, from_hips: Vector3, from_turns: Array[Basis], bike: Transform3D, seated: Vector3,
		space: PhysicsDirectSpaceState3D) -> void:
	_pose = pose
	_from = from_turns.duplicate()
	turns = from_turns.duplicate()
	_from_hips = from_hips
	hips = from_hips
	_bike = bike
	_seated = seated
	_space = space
	_time = 0.0
	_phase = 0


func step(delta: float) -> bool:
	_time += delta
	var beside: Vector3 = _bike * Vector3(-0.55, 0.0, 0.1)
	var height: float = _pose.rest[RiderPose.HIPS].y
	var to_bike: Vector3 = beside - hips
	var yaw: Basis = Basis(Vector3.UP, atan2(-to_bike.x, -to_bike.z))
	match _phase:
		0:
			var t: float = smoothstep(0.0, 1.0, _time / RISE_SECONDS)
			_stand(yaw, t, _from)
			hips = _from_hips.lerp(Vector3(_from_hips.x, _ground(_from_hips) + height, _from_hips.z), t)
			if _time >= RISE_SECONDS:
				_advance()
		1:
			var flat := Vector3(to_bike.x, 0.0, to_bike.z)
			var stride: float = minf(RUN_SPEED * delta, flat.length())
			hips += flat.normalized() * stride
			hips.y = lerpf(hips.y, _ground(hips) + height, 1.0 - exp(-12.0 * delta))
			_stand(yaw, 1.0 - exp(-10.0 * delta), turns)
			if flat.length() < 0.05:
				_advance()
		_:
			var t: float = smoothstep(0.0, 1.0, _time / MOUNT_SECONDS)
			for slot: int in RiderPose.BONES:
				turns[slot] = _from[slot].slerp(_bike.basis.orthonormalized(), t)
			hips = _from_hips.lerp(_seated, t) + Vector3.UP * 0.3 * sin(t * PI)
			return _time >= MOUNT_SECONDS
	return false


func _advance() -> void:
	_phase += 1
	_time = 0.0
	_from = turns.duplicate()
	_from_hips = hips


## Blends towards standing upright facing `yaw`, arms by the sides.
func _stand(yaw: Basis, amount: float, from: Array[Basis]) -> void:
	for slot: int in RiderPose.BONES:
		var wanted: Basis = yaw
		if slot >= RiderPose.L_UPPER_ARM and slot <= RiderPose.R_HAND:
			var side: float = 1.0 if (slot - RiderPose.L_UPPER_ARM) % 2 == 0 else -1.0
			wanted = yaw * Basis(Vector3.BACK, 1.4 * side)
		turns[slot] = from[slot].orthonormalized().slerp(wanted.orthonormalized(), amount)


func _ground(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.0, at + Vector3.DOWN * 4.0, 1)
	var hit: Dictionary = _space.intersect_ray(ray)
	return at.y if hit.is_empty() else (hit["position"] as Vector3).y
