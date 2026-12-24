class_name Caught
extends Poser
## Somebody between an animal's teeth: the body whips after every jerk, the hands push and beat at
## the head, the legs kick.

const ARMS: Array[Array] = [["LeftUpperArm", "LeftLowerArm", "LeftHand"], ["RightUpperArm", "RightLowerArm", "RightHand"]]
const LEGS: Array[Array] = [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes"], ["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes"]]

var beast: Beast
var _was := Basis.IDENTITY
var _spine := Spring.new(13.0, 0.35)
var _neck := Spring.new(17.0, 0.4)
var _hang: Array[Spring] = [Spring.new(11.0, 0.32), Spring.new(9.5, 0.32)]
var _hands: Array[Spring] = [Spring.new(24.0, 0.55), Spring.new(21.0, 0.55)]
var _kick: Array[float] = [0.0, 2.1]
var _busy: Array[float] = [0.0, 0.2] ## s each hand goes on with what it does
var _does: Array[int] = [0, 1] ## 0 pushes, 1 beats, 2 is thrown about
var _beat: Array[float] = [0.0, 0.0]
var _time: float = 0.0


func seize(by: Beast) -> void:
	beast = by
	_was = person.global_basis.orthonormalized()
	for side: int in 2:
		_hands[side].value = person.joint(ARMS[side][2])
		_hands[side].speed = Vector3.ZERO
	on = true


func let_go() -> void:
	beast = null
	on = false
	person.face(&"Talk", 0.0)


## The player's own blow, with one hand and then the other.
func punch() -> void:
	var side: int = 0 if _beat[0] < _beat[1] else 1
	_does[side] = 1
	_busy[side] = 0.45
	_beat[side] = 1.0


func _pose(delta: float) -> void:
	if beast == null or delta <= 0.0:
		return
	_time += delta
	var now: Basis = person.global_basis.orthonormalized()
	var turned: Quaternion = (_was.inverse() * now).get_rotation_quaternion()
	_was = now
	var spin: Vector3 = (turned.get_axis() * wrapf(turned.get_angle(), -PI, PI) / delta).limit_length(16.0) if absf(turned.get_angle()) > 0.0001 else Vector3.ZERO
	var fear: float = 0.35 + 0.65 * beast.violence
	var rolled: float = beast.rolling
	# What is not held stays behind when the middle is thrown round.
	var lag: Vector3 = _spine.step((-spin * 0.075).limit_length(0.75) + Vector3(-0.22 + 0.16 * _wander(1.7, 0.0), 0.22 * _wander(1.3, 5.0), 0.20 * _wander(1.5, 9.0)) * fear, delta)
	var nod: Vector3 = _neck.step((-spin * 0.06).limit_length(0.6) + Vector3(-0.25, 0.4 * _wander(2.1, 3.0), 0.2 * _wander(1.9, 7.0)) * fear, delta)
	place_hips(hips_at_rest())
	var bent := Vector3.ZERO
	for bone: String in ["Spine", "Chest", "UpperChest"]:
		bent += lag * 0.36
		turn(bone, Basis.from_euler(bent))
	turn("Neck", Basis.from_euler(bent + nod * 0.5))
	turn("Head", Basis.from_euler(bent + nod))
	for side: int in 2:
		_leg(side, delta, spin, fear, rolled)
		_arm(side, delta, spin, fear, rolled)
	person.face(&"Talk", clampf(0.55 + 0.5 * _wander(3.1, 2.0), 0.0, 1.0))


func _leg(side: int, delta: float, spin: Vector3, fear: float, rolled: float) -> void:
	var out: float = -1.0 if side == 0 else 1.0
	# Kicks come in bursts, never both legs alike.
	var hurry: float = (5.0 + 5.0 * maxf(_wander(0.9, side * 4.0), 0.0)) * fear
	_kick[side] += delta * hurry
	var swing: float = sin(_kick[side]) * (0.35 + 0.35 * _wander(0.7, 11.0 + side)) * (1.0 - 0.6 * rolled)
	var hang: Vector3 = _hang[side].step((-spin * 0.11).limit_length(1.0) + Vector3(0.25 + swing, 0.0, out * (0.12 + 0.25 * rolled)), delta)
	var knee: float = clampf(0.45 + 0.65 * sin(_kick[side] - 1.2) * fear + hang.x * 0.5, 0.05, 1.9)
	turn_with("%sUpperLeg" % ["Left", "Right"][side])
	aim(LEGS[side][0], LEGS[side][1], _down(clampf(hang.x, -0.7, 1.6), hang.z))
	aim(LEGS[side][1], LEGS[side][2], _down(clampf(hang.x, -0.7, 1.6) - knee, hang.z * 0.8))
	turn(LEGS[side][2], Basis(Vector3.RIGHT, clampf(hang.x, -0.7, 1.6) - knee - 0.5))
	turn_with(LEGS[side][3])


func _arm(side: int, delta: float, spin: Vector3, fear: float, rolled: float) -> void:
	var out: float = -1.0 if side == 0 else 1.0
	turn_with(["LeftShoulder", "RightShoulder"][side])
	var shoulder: Vector3 = _whole[["LeftShoulder", "RightShoulder"][side]].origin + Vector3(out * 0.13, 0.0, 0.0)
	_busy[side] -= delta
	if _busy[side] <= 0.0:
		_busy[side] = randf_range(0.35, 1.1)
		_does[side] = [0, 1, 1, 2][randi() % 4]
	if rolled > 0.35:
		_does[side] = 2
	_beat[side] = move_toward(_beat[side], 0.0, delta * 3.2)
	if _does[side] == 1 and _beat[side] <= 0.0 and randf() < delta * 7.0:
		_beat[side] = 1.0
	# The animal's head, as the hands find it.
	var head: Transform3D = person.global_transform.affine_inverse() * beast.head()
	var on_it: Vector3 = head * Vector3(out * -0.10, 0.12, 0.52 + 0.10 * _wander(1.1, side * 3.0))
	var to: Vector3
	match _does[side]:
		0:
			to = on_it + Vector3(0.0, 0.02, 0.0)
		1:
			# Up and back, then down on it.
			to = on_it + (Vector3.UP * 0.42 + Vector3(out * 0.12, 0.0, 0.18)) * sin(PI * clampf(_beat[side], 0.0, 1.0))
		_:
			to = shoulder + Vector3(out * 0.40, 0.12 + 0.3 * _wander(2.3, side * 6.0), -0.18 + 0.25 * _wander(1.9, side * 8.0)) - spin.cross(Vector3(out * 0.4, 0.2, 0.0)) * 0.05 * fear
	var hand: Vector3 = _hands[side].step(to, delta)
	reach(ARMS[side], hand, Vector3(out * 0.8, -0.5, 0.5))


static func _down(forward: float, sideways: float) -> Vector3:
	return Vector3(sin(sideways), -cos(forward), -sin(forward))


## -1 to 1, never the same twice.
func _wander(quick: float, lane: float) -> float:
	var t: float = _time * quick
	return sin(t * 2.3 + lane) * 0.5 + sin(t * 3.7 + lane * 2.1 + 1.3) * 0.32 + sin(t * 6.1 + lane * 0.7) * 0.18
