class_name Walker
extends CharacterBody3D
## The player on foot: walks and runs over ground, kerbs and piers, and swims where the water is deep. Whoever owns it sets `wish`
## before each physics step.

signal dipped(at: Vector3) ## a swimming hand has gone into the water

const WALK: float = 1.6 ## m/s
const RUN: float = 4.8
const QUICKEN: float = 5.5 ## m/s^2
const SLOWS: Vector2 = Vector2(5.0, 8.5) ## m/s^2 out of a walk and out of a run
const TURNS: Vector2 = Vector2(4.8, 3.2) ## rad/s standing and at a run
const PULL: float = 0.35 ## how much faster a swimmer is while the arms pull
const GRAVITY: float = 9.81
const FLOAT: float = -1.45 ## m its feet are under the lake when it swims
const SWIM: float = 1.0 ## m/s
const DRIES: float = 40.0 ## s until the clothes are dry
const SPRINT: float = 2.1

var wish := Vector3.ZERO ## which way, in the world; length 0 to 1
var running: bool = false
var person: Person
var depth_at: Callable ## (Vector3) -> m of water; none, no water
var swimming: bool = false
var wet: float = 0.0 ## 1 when it has just been in the lake
var pace: float = 1.0 ## what is left of it, of somebody who is hurt
var held: bool = false ## cannot get away

var _turn: float = 0.0 ## rad/s
var _speed: float = 0.0 ## m/s forwards, last step


func _init() -> void:
	collision_layer = 2
	collision_mask = 1
	# A capsule meets a kerb of 0.12 m as a slope of 53 degrees.
	floor_max_angle = deg_to_rad(56.0)
	floor_snap_length = 0.3
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.76
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.88
	add_child(shape)


## who: "man" or "woman", or another name of Person.NAMES. kit: the riding kit instead of everyday clothes.
func setup(who: String, kit: RiderLook = null) -> void:
	if person != null:
		person.free()
	person = Person.new()
	add_child(person)
	if kit != null:
		person.setup_rider(kit)
	else:
		person.setup_as(who)
	person.ground = _ground
	person.motion.pastime.patience = 5.0
	Pastime.warm()
	person.motion.dipped.connect(func(at: Vector3) -> void: dipped.emit(at))


func place(at: Vector3, face: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	wish = Vector3.ZERO
	held = false
	_turn = 0.0
	_speed = 0.0
	if person != null:
		person.motion.placed()
	rotation = Vector3(0.0, atan2(-face.x, -face.z), 0.0)
	reset_physics_interpolation()


## m/s over the ground.
func gait_now() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _physics_process(delta: float) -> void:
	var deep: float = float(depth_at.call(global_position)) if depth_at.is_valid() else 0.0
	swimming = deep > -FLOAT + 0.05 and global_position.y < FLOAT + 0.15
	var pace: float = (RUN if running else WALK) * self.pace
	if swimming:
		pace = SPRINT if running else SWIM
	elif deep > 0.0:
		pace *= clampf(1.0 + global_position.y * 0.6, 0.3, 1.0)
	var way := Vector3(wish.x, 0.0, wish.z).limit_length(1.0) * float(not held)
	var goes: float = way.length() * pace
	var now := Vector3(velocity.x, 0.0, velocity.z)
	# People go where they face: they turn first, in a bend if they are already moving, and slow down
	# for a sharp one.
	var off: float = 0.0
	if goes > 0.1:
		off = angle_difference(rotation.y, atan2(-way.x, -way.z))
	var quickest: float = lerpf(TURNS.x, TURNS.y, clampf(now.length() / RUN, 0.0, 1.0)) * (0.45 if swimming else 1.0)
	_turn = move_toward(_turn, clampf(off * 9.0, -quickest, quickest), lerpf(22.0, 40.0, clampf(now.length() / WALK, 0.0, 1.0)) * delta)
	rotation.y += _turn * delta
	goes *= clampf(cos(off) * 1.3, 0.0, 1.0)
	if swimming and person != null:
		goes *= 1.0 + PULL * (person.motion.stroke - 0.4)
	now = now.move_toward(-global_basis.z * goes, (QUICKEN if goes >= now.length() else lerpf(SLOWS.x, SLOWS.y, clampf(inverse_lerp(WALK, RUN, now.length()), 0.0, 1.0))) * (0.5 if swimming else 1.0) * delta)
	velocity = Vector3(now.x, clampf((FLOAT - global_position.y) * 4.0, -2.0, 2.0) if swimming else velocity.y - GRAVITY * delta, now.z)
	move_and_slide()
	wet = 1.0 if swimming else maxf(wet - delta / DRIES, 0.0)
	if person == null:
		return
	person.set_wet(snappedf(wet, 0.05))
	person.motion.pastime.allowed = not held and not swimming and way == Vector3.ZERO
	if person.swimming != swimming:
		person.swimming = swimming
	var real: Vector3 = get_real_velocity()
	var speed: float = maxf(-global_basis.z.dot(Vector3(real.x, 0.0, real.z)), 0.0)
	person.gait = speed if speed > 0.05 else 0.0
	person.turning = _turn
	person.push = lerpf(person.push, (speed - _speed) / delta, 0.2)
	_speed = speed


## Where a foot finds something to stand on, near the walker's own height.
func _ground(at: Vector3) -> float:
	var level: float = global_position.y
	var from := Vector3(at.x, level + 0.45, at.z)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 0.9, 1, [get_rid()]))
	return level if hit.is_empty() else (hit["position"] as Vector3).y
