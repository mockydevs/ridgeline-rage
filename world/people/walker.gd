class_name Walker
extends CharacterBody3D
## The player on foot: walks and runs over ground, kerbs and piers, and swims where the water is deep. Whoever owns it sets `wish`
## before each physics step.

const WALK: float = 1.9 ## m/s
const RUN: float = 5.2
const QUICKEN: float = 12.0 ## m/s^2
const GRAVITY: float = 9.81
const FLOAT: float = -1.45 ## m its feet are under the lake when it swims
const SWIM: float = 1.3 ## m/s
const DRIES: float = 40.0 ## s until the clothes are dry
const SPRINT: float = 2.5

var wish := Vector3.ZERO ## which way, in the world; length 0 to 1
var running: bool = false
var person: Person
var depth_at: Callable ## (Vector3) -> m of water; none, no water
var swimming: bool = false
var wet: float = 0.0 ## 1 when it has just been in the lake
var held: bool = false ## cannot get away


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


## who: "man" or "woman", or another name of Person.NAMES.
func setup(who: String) -> void:
	if person != null:
		person.free()
	person = Person.new()
	add_child(person)
	person.setup_as(who)


func place(at: Vector3, face: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	wish = Vector3.ZERO
	held = false
	rotation = Vector3(0.0, atan2(-face.x, -face.z), 0.0)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	var deep: float = float(depth_at.call(global_position)) if depth_at.is_valid() else 0.0
	swimming = deep > -FLOAT + 0.05 and global_position.y < FLOAT + 0.15
	var pace: float = RUN if running else WALK
	if swimming:
		pace = SPRINT if running else SWIM
	elif deep > 0.0:
		pace *= clampf(1.0 + global_position.y * 0.6, 0.3, 1.0)
	var flat := Vector3(wish.x, 0.0, wish.z).limit_length(1.0) * (0.0 if held else pace)
	var now: Vector3 = Vector3(velocity.x, 0.0, velocity.z).move_toward(flat, QUICKEN * delta)
	velocity = Vector3(now.x, clampf((FLOAT - global_position.y) * 4.0, -2.0, 2.0) if swimming else velocity.y - GRAVITY * delta, now.z)
	move_and_slide()
	if flat.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-flat.x, -flat.z), 1.0 - exp(-10.0 * delta))
	wet = 1.0 if swimming else maxf(wet - delta / DRIES, 0.0)
	if person != null:
		person.set_wet(snappedf(wet, 0.05))
		if person.swimming != swimming:
			person.swimming = swimming
		person.gait = Vector2(get_real_velocity().x, get_real_velocity().z).length() if flat.length() > 0.1 or now.length() > 0.3 else 0.0
