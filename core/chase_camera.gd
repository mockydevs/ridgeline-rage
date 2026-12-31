class_name ChaseCamera
extends Camera3D
## Third-person camera behind a bike. Follows heading and direction of travel, never the lean,
## so the horizon stays level while the rider leans into corners.

const BASE_DISTANCE: float = 4.2 ## metres behind the bike at rest
const SPEED_DISTANCE_GAIN: float = 0.8 ## extra metres at full speed
const HEIGHT: float = 1.9 ## metres above the bike origin
const LOOK_AHEAD: float = 6.0 ## the view aims this far ahead of the bike
const LOOK_HEIGHT: float = 1.0
const FOV_REST: float = 68.0
const FOV_FULL_SPEED: float = 84.0
const FULL_EFFECT_SPEED: float = 40.0 ## m/s at which distance and field of view reach their far value
const BLEND_START_SPEED: float = 1.0 ## below this the camera uses heading only
const BLEND_FULL_SPEED: float = 5.0 ## above this the camera uses direction of travel only
const OFFSET_RATE: float = 6.0 ## per second; how quickly the offset from the bike eases
const DIRECTION_RATE: float = 4.0
const FOV_RATE: float = 2.5
const PIVOT_HEIGHT: float = 1.0 ## the line of sight to the camera starts here
const WALL_CLEARANCE: float = 0.4 ## metres kept from geometry the camera ray hits
const GROUND_CLEARANCE: float = 0.6
const GROUND_SEARCH: float = 50.0
const GLIDES: float = 0.9 ## s
# What a car's camera does besides following, all of it small. See feel_car.
const PULL_PER_ACCEL: float = 0.07 ## m further back for each m/s^2 gained, nearer under the brakes
const PULL_MOST: float = 0.45 ## m
const KICK_PER_ACCEL: float = 0.9 ## degrees of view for each m/s^2 gained
const KICK_MOST: float = 3.0
const ACCEL_RATE: float = 3.0 ## per second; how softly the two of them come and go
const INSIDE_OPENS: float = 4.0 ## degrees the view from the seat widens by, at full speed
const RUMBLE: float = 0.012 ## m on rough ground at speed
const RUMBLE_FROM: float = 16.7 ## m/s under which tarmac gives none
const KNOCK: float = 0.05 ## m over the worst kerb
const KNOCK_FROM: float = 1.0 ## m/s of wheel travel that is felt as a knock
const KNOCK_FULL: float = 5.0
const BUFFET: float = 0.01 ## m, the wind above
const BUFFET_FROM: float = 36.0 ## m/s, 130 km/h
const INSIDE_SHARE: float = 0.2 ## of the movement felt from the seat: the cabin trembles on its own

var target: Node3D
## Where the camera sits and aims: a bike's by default, set otherwise for something bigger.
var base_distance: float = BASE_DISTANCE
var height: float = HEIGHT
var look_height: float = LOOK_HEIGHT
var look_yaw: float = 0.0 ## rad the aim is turned from straight ahead, left positive
## Strength of everything feel_car adds: 0 switches it off, for whoever it makes unwell.
@export_range(0.0, 1.0) var motion: float = 1.0

var _pull: float = 0.0 ## m
var _kick: float = 0.0 ## degrees
var _knock: float = 0.0 ## 0 to 1
var _went: float = NAN ## the car's forward speed a frame ago
var _springs: PackedFloat32Array = []
var _time: float = 0.0

var _has_state: bool = false
var _direction: Vector3 = Vector3.FORWARD ## smoothed horizontal direction the camera sits behind
var _offset: Vector3 = Vector3.ZERO ## smoothed camera offset from the bike origin
var _last_origin: Vector3 = Vector3.ZERO
var _has_last_origin: bool = false
var _came_from: Transform3D ## where it glides from
var _comes: float = 1.0 ## how far it has come from there


func _ready() -> void:
	# Mai Mahiu's far mesh reaches the opposite side of the valley. Keep the far plane
	# beyond the 30 km fog fade so even the diagonal view has no visible cutoff.
	far = 32000.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP


func _process(delta: float) -> void:
	advance(delta)


## Jumps straight to the ideal spot, for example after a respawn.
func snap() -> void:
	_has_state = false
	_has_last_origin = false
	_comes = 1.0
	_pull = 0.0
	_kick = 0.0
	_knock = 0.0
	_went = NAN
	_springs.clear()
	advance(0.0)


## What the driver's car is doing, once a frame: the camera hangs back as it gains speed and closes up
## under the brakes, and trembles with the ground, the kerbs and the wind. Returns how far the picture is
## to be moved sideways and up, m. inside: the view is from the seat, which is not placed by advance().
func feel_car(car: Car, dt: float, inside: bool) -> Vector2:
	if dt <= 0.0:
		return Vector2.ZERO
	_time += dt
	var forward: float = car.forward_speed()
	var speed: float = car.linear_velocity.length()
	var accel: float = 0.0 if is_nan(_went) else clampf((forward - _went) / dt, -10.0, 10.0)
	_went = forward
	if forward < 0.0:
		accel = 0.0
	var soft: float = 1.0 - exp(-ACCEL_RATE * dt)
	_pull = lerpf(_pull, clampf(accel * PULL_PER_ACCEL, -PULL_MOST, PULL_MOST), soft)
	_kick = lerpf(_kick, clampf(accel * KICK_PER_ACCEL, 0.0, KICK_MOST), soft)
	if inside:
		var wide: float = CarCabin.FOV + INSIDE_OPENS * motion * clampf(speed / FULL_EFFECT_SPEED, 0.0, 1.0)
		fov = lerpf(fov, wide, 1.0 - exp(-FOV_RATE * dt))

	var rough: float = 0.0
	var hit: float = 0.0
	var first: bool = _springs.size() != car.wheels.size()
	if first:
		_springs.resize(car.wheels.size())
	for i: int in car.wheels.size():
		var wheel: WheelProbe = car.wheels[i]
		if wheel.contact:
			if wheel.surface_id == &"tarmac":
				rough = maxf(rough, 0.3 * smoothstep(RUMBLE_FROM, FULL_EFFECT_SPEED, speed))
			else:
				rough = maxf(rough, smoothstep(2.0, 22.0, speed))
		if not first:
			hit = maxf(hit, (wheel.compression - _springs[i]) / dt)
		_springs[i] = wheel.compression
	_knock = maxf(_knock * exp(-7.0 * dt), smoothstep(KNOCK_FROM, KNOCK_FULL, hit))

	# Waves whose periods do not divide each other, so that it never beats like a machine.
	var moved := Vector2(sin(_time * 83.0) + sin(_time * 131.0), sin(_time * 97.0) + sin(_time * 149.0)) \
			* (0.5 * RUMBLE * rough)
	var wind: float = BUFFET * smoothstep(BUFFET_FROM, BUFFET_FROM + 10.0, speed)
	moved += Vector2(sin(_time * 19.0) + sin(_time * 31.0), sin(_time * 23.0)) * (0.5 * wind)
	moved.y -= KNOCK * _knock * cos(_time * 38.0)
	return moved * motion * (INSIDE_SHARE if inside else 1.0)


## Goes from there to the ideal spot in a moment, for example when the player has got in.
func glide(from: Transform3D) -> void:
	_came_from = from
	_comes = 0.0


## Moves the camera one frame. dt in seconds; called from _process and from tests.
func advance(dt: float) -> void:
	if target == null or not is_instance_valid(target) or not is_inside_tree():
		return
	dt = maxf(dt, 0.0)

	var xform: Transform3D = target.get_global_transform_interpolated()
	var origin: Vector3 = xform.origin
	var velocity: Vector3 = _target_velocity(origin, dt)
	var speed: float = Vector3(velocity.x, 0.0, velocity.z).length()

	var heading: Vector3 = _horizontal(-xform.basis.z, Vector3.FORWARD)
	var travel: Vector3 = _horizontal(velocity, heading)
	var wanted: Vector3 = heading
	var blend: float = smoothstep(BLEND_START_SPEED, BLEND_FULL_SPEED, speed)
	if blend > 0.0 and travel.dot(heading) > 0.0:
		wanted = heading.lerp(travel, blend).normalized()

	var fraction: float = clampf(speed / FULL_EFFECT_SPEED, 0.0, 1.0)
	var distance: float = base_distance + SPEED_DISTANCE_GAIN * fraction + _pull * motion
	var fov_wanted: float = lerpf(FOV_REST, FOV_FULL_SPEED, fraction) + _kick * motion
	var ideal_offset: Vector3 = -wanted * distance + Vector3.UP * height

	if _has_state:
		var k_dir: float = 1.0 - exp(-DIRECTION_RATE * dt)
		var k_offset: float = 1.0 - exp(-OFFSET_RATE * dt)
		var k_fov: float = 1.0 - exp(-FOV_RATE * dt)
		_direction = _horizontal(_direction.lerp(wanted, k_dir), wanted)
		_offset = _offset.lerp(-_direction * distance + Vector3.UP * height, k_offset)
		fov = lerpf(fov, fov_wanted, k_fov)
	else:
		_direction = wanted
		_offset = ideal_offset
		fov = fov_wanted
		_has_state = true

	var desired: Vector3 = origin + _offset
	var clear: Vector3 = _clear_of_geometry(origin + Vector3.UP * PIVOT_HEIGHT, desired)
	var final_position: Vector3 = _clear_of_ground(clear)

	global_position = final_position
	look_at(origin + _direction.rotated(Vector3.UP, look_yaw) * LOOK_AHEAD + Vector3.UP * look_height, Vector3.UP)
	if _comes < 1.0:
		_comes = minf(_comes + dt / GLIDES, 1.0)
		global_transform = _came_from.interpolate_with(global_transform, smoothstep(0.0, 1.0, _comes)) if _came_from.origin.distance_to(global_position) < 12.0 else global_transform


## Horizontal unit vector; returns fallback when v has no horizontal part.
static func _horizontal(v: Vector3, fallback: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(v.x, 0.0, v.z)
	if flat.length_squared() < 1e-8:
		return fallback
	return flat.normalized()


func _target_velocity(origin: Vector3, dt: float) -> Vector3:
	if target is RigidBody3D:
		return (target as RigidBody3D).linear_velocity
	var velocity: Vector3 = Vector3.ZERO
	if _has_last_origin and dt > 0.0:
		velocity = (origin - _last_origin) / dt
	_last_origin = origin
	_has_last_origin = true
	return velocity


func _excluded_bodies() -> Array[RID]:
	var exclude: Array[RID] = []
	if target is CollisionObject3D:
		exclude.append((target as CollisionObject3D).get_rid())
	return exclude


## Pulls the camera in front of any geometry between the bike and the ideal spot.
func _clear_of_geometry(from: Vector3, desired: Vector3) -> Vector3:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, desired, 1, _excluded_bodies())
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return desired
	var hit_position: Vector3 = hit["position"]
	var hit_normal: Vector3 = hit["normal"]
	return hit_position + hit_normal * WALL_CLEARANCE


## Lifts the camera onto the first surface below it, so it never sits in a hill. A bridge or a roof over the target
## is no hill: the search begins under it.
func _clear_of_ground(p: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var top: Vector3 = p + Vector3.UP * GROUND_SEARCH
	var over: Vector3 = target.get_global_transform_interpolated().origin + Vector3.UP * PIVOT_HEIGHT
	var roof: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + Vector3.UP * GROUND_SEARCH, 1, _excluded_bodies()))
	if not roof.is_empty():
		top.y = maxf((roof["position"] as Vector3).y - 0.1, p.y)
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		top, p + Vector3.DOWN * GROUND_SEARCH, 1, _excluded_bodies())
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return p
	var ground_y: float = (hit["position"] as Vector3).y
	return Vector3(p.x, maxf(p.y, ground_y + GROUND_CLEARANCE), p.z)
