class_name RiderReflexes
extends RefCounted
## What a falling person does with their muscles. Reads the ragdoll's motion, picks a behaviour and
## gives each joint a target rotation and a share of its strength. The ragdoll's motors do the work,
## so nothing here can push the body through the air: muscles only turn one part against another.

enum Mode { BRACE, FLAIL, REACH, LAND, TUCK, ROLL, SLIDE, REST }
## Index into targets and effort. The four limb joints repeat for the right side.
enum { SPINE, CHEST, NECK, SHOULDER, ELBOW, HIP, KNEE, RIGHT_SIDE }
const JOINTS: int = 11
const PER_SIDE: int = 4

const BRACE_SECONDS: float = 0.18
## An impact is spread over several steps and body parts, so it is added up over about this long.
const IMPACT_SECONDS: float = 0.06
const HARD_HIT: float = 4.5 ## m/s lost in one impact before it stuns
const KNOCKOUT_HIT: float = 12.0 ## m/s that stuns completely
const DAZE_RECOVERY: float = 0.55 ## per second
const TUMBLING: float = 6.5 ## rad/s past which the arms protect the head

var mode: Mode = Mode.BRACE
## Holds one behaviour whatever happens, for tests; negative chooses freely.
var forced_mode: int = -1
var daze: float = 0.0 ## 0 sharp, 1 stunned
var time: float = 0.0
var height: float = INF ## m from the hips to the ground below
var grounded: bool = false
## Wanted rotation of each joint's child in its parent, as turns from the rest pose.
var targets: Array[Basis] = []
var effort: PackedFloat32Array = PackedFloat32Array() ## 0..1 of each joint's strength

var _wanted: Array[Basis] = []
var _braced: Array[Basis] = []
var _rest_arm: Array[Vector3] = []
var _phase: float = 0.0
var _last_chest: Vector3 = Vector3.ZERO
var _last_head: Vector3 = Vector3.ZERO
var _chest_impact: Vector3 = Vector3.ZERO
var _head_impact: Vector3 = Vector3.ZERO
var _mode_time: float = 0.0


## `braced` is the pose the rider had on the bike; `seed_` keeps thirty riders from moving as one.
func start(braced: Array[Basis], arm_directions: Array[Vector3], velocity: Vector3, seed_: int) -> void:
	_braced = braced
	_rest_arm = arm_directions
	targets = braced.duplicate()
	_wanted = braced.duplicate()
	effort.resize(JOINTS)
	effort.fill(1.0)
	_last_chest = velocity
	_last_head = velocity
	_chest_impact = Vector3.ZERO
	_head_impact = Vector3.ZERO
	_phase = float(seed_ % 1000) * 0.0063
	time = 0.0
	daze = 0.0
	mode = Mode.BRACE


func update(dt: float, pelvis: RigidBody3D, chest: RigidBody3D, head: RigidBody3D) -> void:
	dt = maxf(dt, 0.0)
	time += dt
	_mode_time += dt
	_feel(dt, chest, head)
	_look_down(pelvis)
	var next: Mode = _choose(pelvis, chest) if forced_mode < 0 else forced_mode as Mode
	# A person does not change their mind every few milliseconds.
	if next != mode and (_mode_time > 0.15 or mode == Mode.BRACE):
		mode = next
		_mode_time = 0.0
	_pose(chest)
	var follow: float = 1.0 - exp(-12.0 * dt)
	var strength: float = 1.0 - 0.75 * daze
	for i: int in JOINTS:
		targets[i] = targets[i].orthonormalized().slerp(_wanted[i].orthonormalized(), follow)
		effort[i] *= strength


func _feel(dt: float, chest: RigidBody3D, head: RigidBody3D) -> void:
	daze = maxf(daze - DAZE_RECOVERY * dt, 0.0)
	var gravity := Vector3(0.0, -9.8 * dt, 0.0)
	var fade: float = exp(-dt / IMPACT_SECONDS)
	_chest_impact = _chest_impact * fade + chest.linear_velocity - _last_chest - gravity
	_head_impact = _head_impact * fade + head.linear_velocity - _last_head - gravity
	var hit: float = maxf(_chest_impact.length(), _head_impact.length())
	_last_chest = chest.linear_velocity
	_last_head = head.linear_velocity
	if hit > HARD_HIT:
		daze = maxf(daze, clampf(remap(hit, HARD_HIT, KNOCKOUT_HIT, 0.4, 1.0), 0.0, 1.0))


func _look_down(pelvis: RigidBody3D) -> void:
	if not is_instance_valid(pelvis) or not pelvis.is_inside_tree() or pelvis.get_world_3d() == null:
		height = INF
		return
	var from: Vector3 = pelvis.global_position
	var ray := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.3, from + Vector3.DOWN * 4.0, 1)
	var hit: Dictionary = pelvis.get_world_3d().direct_space_state.intersect_ray(ray)
	height = INF if hit.is_empty() else from.y - (hit["position"] as Vector3).y


func _choose(pelvis: RigidBody3D, chest: RigidBody3D) -> Mode:
	var speed: float = pelvis.linear_velocity.length()
	var tumble: float = chest.angular_velocity.length()
	var upright: float = chest.global_basis.y.y
	grounded = height < 0.32 or (height < 0.55 and upright < 0.4)
	if time < BRACE_SECONDS:
		return Mode.BRACE
	if grounded:
		if (speed < 0.7 and tumble < 1.5) or (time > 4.5 and speed < 2.0):
			return Mode.REST
		if tumble > 3.5:
			return Mode.ROLL
		return Mode.SLIDE if speed > 2.0 else Mode.ROLL
	if tumble > TUMBLING:
		return Mode.TUCK
	if upright > 0.75 and height < 2.2 and pelvis.linear_velocity.y < -1.0:
		return Mode.LAND
	if height < 2.5 or pelvis.linear_velocity.y < -2.5:
		return Mode.REACH
	return Mode.FLAIL


func _pose(chest: RigidBody3D) -> void:
	var into_chest: Basis = chest.global_basis.orthonormalized().transposed()
	var travel := Vector3(chest.linear_velocity.x, 0.0, chest.linear_velocity.z)
	for side: int in 2:
		var s: float = -1.0 if side == 0 else 1.0
		var at: int = side * PER_SIDE
		var wobble: float = time * (9.0 if side == 0 else 10.7) + _phase + side * 2.1
		match mode:
			Mode.BRACE, Mode.REST:
				for joint: int in [SHOULDER, ELBOW, HIP, KNEE]:
					_wanted[joint + at] = _braced[joint + at] if mode == Mode.BRACE else targets[joint + at]
					effort[joint + at] = 1.0 if mode == Mode.BRACE else 0.0
			Mode.FLAIL:
				_arm(side, Vector3(s * 0.85, 0.3 + 0.55 * sin(wobble), -0.2 + 0.5 * sin(wobble * 1.3)),
						0.7 + 0.4 * sin(wobble * 0.7), 0.6)
				_leg(side, 0.55 + 0.45 * sin(wobble * 0.8), 0.15, 0.85 + 0.55 * cos(wobble * 0.8), 0.45)
			Mode.REACH:
				# Hands out to meet the ground where the body is going.
				var fall: Vector3 = Vector3.DOWN + travel.limit_length(4.0) * 0.2
				var reach: Vector3 = into_chest * fall.normalized() + Vector3(s * 0.3, 0.0, -0.15)
				if reach.length_squared() < 1e-6:
					reach = Vector3(s * 0.3, -1.0, -0.15)
				_arm(side, reach, 0.3, 1.0)
				_leg(side, 0.45 + 0.1 * s, 0.2, 0.7 - 0.15 * s, 0.4)
			Mode.LAND:
				_arm(side, Vector3(s * 0.75, -0.35, -0.55), 0.8, 0.6)
				_leg(side, 0.75, 0.16, 1.25, 1.0)
			Mode.TUCK:
				_arm(side, Vector3(s * 0.3, 0.55, -0.8), 2.25, 0.9)
				_leg(side, 1.5 + 0.1 * s, 0.05, 1.9, 0.7)
			Mode.ROLL:
				_arm(side, Vector3(s * 0.2, -0.1, -0.95), 2.0, 0.6)
				_leg(side, 1.15 + 0.2 * s, 0.08, 1.45 - 0.2 * s, 0.45)
			Mode.SLIDE:
				_arm(side, Vector3(s * 0.9, 0.35 + 0.1 * s, -0.3), 0.55, 0.55)
				_leg(side, 0.15 - 0.1 * s, 0.38, 0.35 + 0.25 * s, 0.4)

	# Spine and neck: forward bend, and how hard it is held.
	var bend: Vector3 = Vector3(0.1, 0.1, 0.0)
	var hold: Vector2 = Vector2(0.6, 0.7)
	match mode:
		Mode.FLAIL:
			bend = Vector3(-0.05, -0.05, 0.15)
		Mode.REACH:
			bend = Vector3(-0.05, 0.0, 0.35)
			hold = Vector2(0.7, 1.0)
		Mode.TUCK:
			bend = Vector3(0.35, 0.3, 0.65)
			hold = Vector2(0.9, 1.0)
		Mode.ROLL:
			bend = Vector3(0.3, 0.25, 0.6)
			hold = Vector2(0.7, 0.9)
		Mode.SLIDE:
			# Head held up off the dirt.
			bend = Vector3(0.1, 0.1, 0.55)
	if mode == Mode.BRACE or mode == Mode.REST:
		for joint: int in [SPINE, CHEST, NECK]:
			_wanted[joint] = _braced[joint] if mode == Mode.BRACE else targets[joint]
			effort[joint] = 1.0 if mode == Mode.BRACE else 0.0
		return
	_wanted[SPINE] = Basis(Vector3.RIGHT, -bend.x)
	_wanted[CHEST] = Basis(Vector3.RIGHT, -bend.y)
	_wanted[NECK] = Basis(Vector3.RIGHT, -bend.z)
	effort[SPINE] = hold.x
	effort[CHEST] = hold.x
	effort[NECK] = hold.y


## Upper arm towards a direction in the chest's frame, elbow bent by the given angle, forearm
## folding up and forwards.
func _arm(side: int, towards: Vector3, elbow: float, strength: float) -> void:
	var at: int = side * PER_SIDE
	var along: Vector3 = towards.normalized()
	var rest: Vector3 = _rest_arm[side]
	var rest_hinge: Vector3 = rest.cross(Vector3.FORWARD).normalized()
	var fold: Vector3 = Vector3(0.0, 0.6, -0.8)
	var hinge: Vector3 = along.cross(fold)
	if hinge.length_squared() < 0.05:
		hinge = along.cross(Vector3.UP)
	_wanted[SHOULDER + at] = RiderPose._align(rest, rest_hinge, along, hinge)
	_wanted[ELBOW + at] = Basis(rest_hinge, elbow)
	effort[SHOULDER + at] = strength
	effort[ELBOW + at] = strength


func _leg(side: int, flex: float, apart: float, knee: float, strength: float) -> void:
	var at: int = side * PER_SIDE
	var s: float = -1.0 if side == 0 else 1.0
	_wanted[HIP + at] = Basis(Vector3.BACK, s * apart) * Basis(Vector3.RIGHT, flex)
	_wanted[KNEE + at] = Basis(Vector3.RIGHT, -knee)
	effort[HIP + at] = strength
	effort[KNEE + at] = strength
