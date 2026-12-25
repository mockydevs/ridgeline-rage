class_name Pillion
extends Node3D
## Somebody riding behind the rider: seated astride, feet on the pegs, hands at the rider's waist. Thrown
## off when the bike crashes, and back on the seat once the rider is.

const BEHIND: float = 0.34 ## m from the rider's seat to the passenger's
const HIGHER: float = 0.05
const PEGS: Vector3 = Vector3(0.05, 0.12, 0.30) ## from the rider's pegs: further out, up and back

var person := Person.new()

var _pose := RiderPose.new()
var _intent := RiderPose.Intent.new()
var _mounts := RiderPose.Mounts.new()
var _rider: RiderFigure
var _visual: BikeVisual
var _ground: Callable
var _fall: Reaction


func _init() -> void:
	name = "Pillion"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## called: one of Person.NAMES. ground: (Vector3) -> m of the ground there.
func setup(called: String, rider: RiderFigure, visual: BikeVisual, ground: Callable) -> void:
	_rider = rider
	_visual = visual
	_ground = ground
	add_child(person)
	person.setup_as(called)
	person.ground = ground
	person.set_process(false)
	_bind()


func _bind() -> void:
	var skeleton: Skeleton3D = person.find_children("*", "Skeleton3D", true, false)[0]
	_pose.bind(skeleton, person.global_transform.affine_inverse() * skeleton.global_transform)
	_pose.set_fingers(0.45)
	_intent.upright = 1.0


func thrown() -> bool:
	return _fall != null


## Off the bike with its speed, to fall and lie there.
func throw(velocity: Vector3) -> void:
	if _fall != null:
		return
	person.global_transform = Transform3D(Basis(Vector3.UP, _visual.global_rotation.y), person.global_position)
	person.global_position.y = _ground.call(person.global_position)
	_pose.skeleton.reset_bone_poses()
	_fall = Reaction.new(person, 0)
	_fall.knock(velocity.limit_length(4.0), person.global_position - velocity.normalized())


## Once a frame, after the rider has been posed.
func follow(delta: float, crashed: bool) -> void:
	if crashed:
		if _fall != null:
			_fall.step(clampf(delta, 0.0, 0.05), Vector3.ZERO, null)
		return
	if _fall != null:
		_fall = null
		person.queue_free()
		var called: String = person.looks_like
		person = Person.new()
		setup(called, _rider, _visual, _ground)
	person.global_transform = _visual.global_transform
	var seat: Vector3 = _visual.seat_transform().origin
	_mounts.seat = seat + Vector3(0.0, HIGHER, BEHIND)
	_mounts.knee_width = 0.24
	var waist: Vector3 = _rider.pose.joint[RiderPose.HIPS] + Vector3(0.0, 0.10, 0.03)
	for side: int in 2:
		var s: float = -1.0 if side == 0 else 1.0
		_mounts.grips[side] = Transform3D(Basis.IDENTITY, waist + Vector3(s * 0.19, 0.0, 0.0))
		var peg: Vector3 = _visual.peg_transform(side == 1).origin
		_mounts.pegs[side] = peg + Vector3(s * PEGS.x, PEGS.y, PEGS.z)
	var follow_on: float = 1.0 - exp(-7.0 * delta)
	_intent.lean = lerpf(_intent.lean, _rider.intent.lean, follow_on)
	_intent.chest_lean = _intent.lean
	_intent.brake = lerpf(_intent.brake, _rider.intent.brake, follow_on)
	_intent.absorb = lerpf(_intent.absorb, clampf(_rider.intent.absorb * 0.5, -0.06, 0.06), follow_on)
	_intent.world_up = _visual.global_basis.orthonormalized().transposed() * Vector3.UP
	_pose.solve(_intent, _mounts)
