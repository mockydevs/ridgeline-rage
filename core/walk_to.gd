class_name WalkTo
extends RefCounted
## The player walks to a vehicle by themself, round it if need be, and turns to where the door or the seat
## is. Taking over with the keys ends it.

enum State { WALKING, THERE, STOPPED, LATE }

const LASTS: float = 7.0 ## s after which it is late, whatever is in the way

var left: float = LASTS

var _walker: Walker
var _input: FootInput
var _goal: Vector3 ## in the vehicle's space
var _yaw: float ## rad the player faces there, against the vehicle
var _half: Vector2 ## of the vehicle's width and length
var _side: float ## 1 the goal is on the right, -1 on the left
var _let_go: bool = false ## of the walking keys, since it began
var _round: float = 0.0 ## the way there leads round the front (-1) or the back (1)


func _init(foot: FootMode, goal: Vector3, yaw: float, size: Vector2) -> void:
	_walker = foot.walker
	_input = foot.input
	_goal = goal
	_yaw = yaw
	_half = size * 0.5
	_side = signf(goal.x)


## One physics step, after the foot mode's own. vehicle: where it stands.
func step(delta: float, vehicle: Transform3D) -> State:
	left -= delta
	var moves: float = _input.move.length()
	_let_go = _let_go or moves < 0.2
	if (_let_go and moves > 0.5) or _input.act:
		return State.STOPPED
	var at: Vector3 = vehicle.affine_inverse() * _walker.global_position
	var far: float = Vector2(_goal.x - at.x, _goal.z - at.z).length()
	var to: Vector3 = _goal
	if _side != 0.0 and at.x * _side < _half.x + 0.25 and far > 0.35:
		# Round the front or the back, whichever is shorter; once chosen it stays.
		var corner: float = _half.y + 0.55
		if _round == 0.0:
			_round = -1.0 if absf(at.z + corner) + absf(_goal.z + corner) < absf(at.z - corner) + absf(_goal.z - corner) else 1.0
		if at.x * _side < -_half.x - 0.1 and at.z * _round < _half.y + 0.25:
			to = Vector3(-_side * (_half.x + 0.5), 0.0, _round * corner)
		else:
			to = Vector3(_side * (_half.x + 0.55), 0.0, _round * corner)
		far += 3.0
	if far > 0.12:
		var flat: Vector3 = (vehicle.basis * (to - at)).slide(Vector3.UP)
		_walker.wish = (flat.normalized() if flat.length_squared() > 0.0001 else Vector3.ZERO) * clampf(far * 2.5, 0.35, 1.0)
		_walker.running = far > 4.5
	else:
		# There: now face it.
		_walker.wish = vehicle.basis * (Basis(Vector3.UP, _yaw) * Vector3.FORWARD) * 0.07
		_walker.running = false
		var turned: float = _walker.rotation.y - atan2(vehicle.basis.z.x, vehicle.basis.z.z)
		if absf(angle_difference(turned, _yaw)) < 0.25:
			return State.THERE
	return State.LATE if left <= 0.0 else State.WALKING
