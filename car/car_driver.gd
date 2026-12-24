class_name CarDriver
extends Poser
## The person at the wheel, as seen from outside: hands on the rim, a foot that goes from pedal to pedal, a
## trunk that the bends and bumps push about, and a head that looks into the bend, into the mirrors and
## over the shoulder. Sits in the CarView, in the place the cabin's own table gives.

const RECLINE: float = 0.26 ## rad the trunk leans back
const EYES := Vector3(0.0, 0.085, -0.095) ## m from the head's joint
const CLOSER := Vector3(0.0, -0.01, -0.075) ## m from the cabin camera's place: that one sits back to see more
const FLOOR: float = 0.62 ## m the wheel's middle is above the heels
const PEDALS: float = 0.36 ## m these are in front of the wheel's middle
const REST: float = -0.17 ## m from the driver's middle to the left foot
const BRAKE: float = 0.03
const GAS: float = 0.13
const SWAY := Vector3(0.016, 0.010, 0.0042) ## rad for each m/s^2: sideways, to and fro; m down for each m/s^2
const SEEN: float = 30.0 ## m from the camera where it still moves

var boarding: CarBoarding ## while getting in or out
var lean := Vector3.ZERO ## x to the right, y forwards (rad), z down (m)
var looks := Vector2.ZERO ## the head: to the right, down; rad
var twist: float = 0.0 ## rad the trunk is turned to the left, to look back

var _car: Car
var _lamps: CarLamps
var _wheel: Transform3D ## the steering wheel's rest, in the car's space
var _radius: float
var _wrist: Vector3
var _hips: Vector3
var _turned: float = 0.0
var _sway := Spring.new(9.0, 0.45)
var _neck := Spring.new(8.5, 0.9)
var _velocity := Vector3.ZERO
var _push := Vector3.ZERO
var _foot := Vector2(GAS, 0.0) ## where the right foot is, from the middle; how far it presses
var _breath: float = 0.0
var _glance_in: float = 2.0
var _glance_left: float = 0.0
var _glance := Vector2.ZERO
var _random := RandomNumberGenerator.new()


## body: "man" or "woman", as the player chose.
func sit(view: Node3D, car: Car, lamps: CarLamps, body: String) -> void:
	_car = car
	_lamps = lamps
	name = "Posing"
	_random.seed = 5
	var who := Person.new()
	who.name = "Driver"
	who.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.add_child(who)
	who.setup_as(body)
	setup(who)
	var info: Dictionary = CarCabin.info_of(car.spec.model)
	var place: Dictionary = info["wheel"]
	_wheel = Transform3D(Basis(Vector3.RIGHT, -float(place["tilt"])), Vector3(place["at"][0], place["at"][1], place["at"][2]))
	_radius = place["radius"]
	var made: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CarCabin.DIR.path_join("hands.json")))
	var at_: Array = made["wrist"][body]
	_wrist = Vector3(at_[0], at_[1], at_[2])
	_velocity = car.linear_velocity
	on = true
	curl(0, 0.72)
	curl(1, 0.72)
	# The eyes are given; the seat is then where the trunk of this one ends.
	_whole.clear()
	place_hips(Vector3.ZERO)
	_trunk()
	var eye := Vector3(info["eye"][0], info["eye"][1], info["eye"][2])
	_hips = eye + CLOSER - (_whole["Head"] as Transform3D).origin - EYES
	_pose(0.0)


func _process(delta: float) -> void:
	if not person.is_visible_in_tree():
		return
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(person.global_position) > SEEN:
		return
	_pose_now(minf(delta, 0.05))


func _pose_now(delta: float) -> void:
	_whole.clear()
	if boarding == null:
		_pose(delta)
		return
	var driving: float = boarding.seated()
	var kept: Array[Transform3D] = []
	if driving > 0.0:
		_pose(delta)
		kept = _taken(skeleton)
		_whole.clear()
	boarding.pose()
	if driving > 0.0:
		_mix(kept, driving)
	if boarding.afoot() > 0.0 and boarding.standing != null:
		var other: Person = boarding.standing
		kept = _taken(other._skeleton)
		var hips: int = skeleton.find_bone("Hips")
		var across: Transform3D = person.global_transform.affine_inverse() * other.global_transform
		kept[hips] = across * kept[hips]
		_mix(kept, boarding.afoot())


func _taken(from: Skeleton3D) -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for i: int in from.get_bone_count():
		all.append(from.get_bone_pose(i))
	return all


## Leads the pose over to another one of the same skeleton.
func _mix(other: Array[Transform3D], share: float) -> void:
	for i: int in other.size():
		skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp(other[i].basis.get_rotation_quaternion(), share))
	var hips: int = skeleton.find_bone("Hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_pose_position(hips).lerp(other[hips].origin, share))


## The hip joint on the seat.
func seat_at() -> Vector3:
	return _hips


func _pose(delta: float) -> void:
	_feel(delta)
	_look(delta)
	_breath = fmod(_breath + delta * TAU * 0.24, TAU)
	place_hips(_hips + Vector3(lean.x * 0.05, -lean.z, 0.0), _recline(0.2))
	_trunk()
	_hold()
	_press(delta)


## What the car does to a body on a seat.
func _feel(delta: float) -> void:
	if delta <= 0.0:
		return
	var velocity: Vector3 = _car.linear_velocity
	var felt: Vector3 = (velocity - _velocity) / delta
	_velocity = velocity
	# A crash or a car put back on the road is no reason to fold in two.
	felt = (_car.global_basis.inverse() * felt).limit_length(14.0)
	_push = _push.lerp(felt, 1.0 - exp(-14.0 * delta))
	lean = _sway.step(Vector3(-_push.x * SWAY.x, _push.z * SWAY.y, clampf(_push.y * SWAY.z, -0.03, 0.03)), delta)


func _look(delta: float) -> void:
	var back: bool = _car.drivetrain.gear < 0 and (_car.forward_speed() < -0.2 or _car.input.throttle > 0.05 or _car.input.brake > 0.05)
	twist = lerpf(twist, 0.62 if back else 0.0, 1.0 - exp(-3.5 * delta))
	_glance_in -= delta
	_glance_left -= delta
	if _glance_in <= 0.0:
		_glance_left = _random.randf_range(0.45, 0.9)
		var left: bool = _lamps != null and _lamps.left_lit()
		var right: bool = _lamps != null and _lamps.right_lit()
		if left != right:
			_glance = Vector2(-0.85, 0.05) if left else Vector2(0.75, 0.12)
			_glance_in = _random.randf_range(1.4, 2.2)
		else:
			# The middle mirror, a side one or the dials.
			_glance = [Vector2(-0.42, -0.08), Vector2(-0.42, -0.08), Vector2(0.6, 0.1), Vector2(0.0, 0.3), Vector2(-0.6, 0.0)][_random.randi_range(0, 4)]
			_glance_in = _random.randf_range(3.5, 8.0)
	var wanted: Vector2 = _glance if _glance_left > 0.0 else Vector2(clampf(_car.steer_angle * 0.9, -0.5, 0.5), 0.02)
	if back:
		wanted = Vector2(-1.15, 0.0)
	var turned: Vector3 = _neck.step(Vector3(wanted.x, wanted.y, 0.0), delta)
	looks = Vector2(turned.x, turned.y)


## The seat's lean and whatever pushes the trunk, up to `share` of the way.
func _recline(share: float) -> Basis:
	return Basis(Vector3.UP, twist * share) * Basis(Vector3.BACK, -lean.x * share) * Basis(Vector3.RIGHT, RECLINE - lean.y * share)


func _trunk() -> void:
	var air: float = sin(_breath) * 0.012
	turn("Spine", _recline(0.45))
	turn("Chest", _recline(0.75) * Basis(Vector3.RIGHT, -0.05))
	turn("UpperChest", _recline(1.0) * Basis(Vector3.RIGHT, -0.10 + air))
	# The head stays level, a little behind the body in what it does.
	var level := Basis(Vector3.BACK, -lean.x * 0.25)
	turn("Neck", Basis(Vector3.UP, twist * 0.9 - looks.x * 0.35) * level * Basis(Vector3.RIGHT, 0.05 - looks.y * 0.4 - lean.y * 0.6))
	turn("Head", Basis(Vector3.UP, twist * 0.9 - looks.x) * level * Basis(Vector3.RIGHT, -0.03 - looks.y - lean.y * 0.4))
	for side: String in ["Left", "Right"]:
		var out: float = -1.0 if side == "Left" else 1.0
		turn(side + "Shoulder", _recline(1.0) * Basis(Vector3.UP, out * 0.18) * Basis(Vector3.BACK, out * (air * 0.8 - 0.04)))


func _hold() -> void:
	var lock: float = deg_to_rad(_car.spec.steer_lock_deg)
	_turned = lerpf(_turned, clampf(_car.steer_angle / lock, -1.0, 1.0) * CarCabin.WHEEL_TURN, 0.35)
	var held: float = CarCabin.hand_turn(_turned)
	for side: int in 2:
		var out_: float = side * 2.0 - 1.0
		var at_wheel: Array = grip(side, held)
		var called: String = "Left" if side == 0 else "Right"
		reach([called + "UpperArm", called + "LowerArm", called + "Hand"], at_wheel[0], Vector3(0.55 * out_, -1.0, 0.15))
		hand(side, at_wheel[1], at_wheel[2])


## A hand on the rim: where the wrist is, where the fingers point, where the palm faces.
func grip(side: int, held: float = 0.0) -> Array:
	var out_: float = side * 2.0 - 1.0
	var angle: float = (PI - CarCabin.HAND_REST if side == 0 else CarCabin.HAND_REST) - held
	var out := Vector3(cos(angle), sin(angle), 0.0)
	var x: Vector3 = out * out_
	var rim: Transform3D = _wheel * Transform3D(Basis(x, Vector3.BACK.cross(x), Vector3.BACK), out * _radius)
	return [rim * Vector3(_wrist.x * out_, _wrist.y, _wrist.z), rim.basis * Vector3(0.25 * out_, 0.0, -1.0), rim.basis * Vector3(-out_, 0.0, -0.25)]


## The right foot goes over from one pedal to the other and presses as hard as the player does.
func _press(delta: float) -> void:
	var brakes: float = _car.drivetrain.brake_pedal
	var gas: float = _car.drivetrain.drive_pedal
	var to := Vector2(BRAKE, brakes) if brakes > 0.02 else Vector2(GAS if gas > 0.02 or _foot.x > 0.08 else BRAKE, gas)
	var over: bool = absf(_foot.x - to.x) > 0.02
	_foot.x = move_toward(_foot.x, to.x, 0.55 * delta)
	_foot.y = move_toward(_foot.y, 0.0 if over else to.y, 4.5 * delta)
	for side: int in 2:
		var called: String = "Left" if side == 0 else "Right"
		var out: float = side * 2.0 - 1.0
		var tip: float = 0.62 if side == 0 else 0.72 - _foot.y * 0.42
		reach([called + "UpperLeg", called + "LowerLeg", called + "Foot"], heel(side), Vector3(out * 0.42 + lean.x * 0.6, 1.0, -0.2))
		turn(called + "Foot", Basis(Vector3.UP, -out * 0.12) * Basis(Vector3.RIGHT, tip))
		turn_with(called + "Toes")


## Where an ankle is, by the pedals.
func heel(side: int) -> Vector3:
	return _wheel.origin + Vector3(REST if side == 0 else _foot.x, person.ankle - FLOOR, 0.16 - PEDALS)
