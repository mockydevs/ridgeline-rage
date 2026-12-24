class_name FootMode
extends Node3D
## The player out of the vehicle: walks, runs and swims, with a view turned by mouse or stick. A
## session owns one, gives it the camera with begin() and takes it back with end().

const BEHIND: float = 3.0 ## m from the shoulder to the camera
const SHOULDER := Vector3(0.38, 1.55, 0.0) ## what the camera turns round, m from the feet
const LENS: float = 0.22 ## m kept between the camera and a wall
const LOWEST: float = -1.15 ## rad the view looks down at most
const HIGHEST: float = 0.75
const LEFT_ALONE: float = 1.6 ## s after which the view swings back behind who walks
const SWING: float = 1.4 ## per second
const EDGE: float = 14.0 ## m inside the map's edge at which nobody gets any further
const FALLEN: float = 6.0 ## m under the ground
const HURTS: float = 2.0 ## m/s of a vehicle under which it only pushes
const HARM: float = 7.0 ## health a m/s over that

var map: RideMap
var traffic: Traffic ## null where there are no roads
var walker: Walker
var input: FootInput
var vitals := Vitals.new()
var active: bool = false
var safe: bool = false ## nobody can run into the player just now, who is half in a car
var sampling: bool = true ## off: a test fills input itself

var _camera: Camera3D
var _yaw: float = 0.0
var _pitch: float = -0.2
var _untouched: float = 0.0 ## s since the view was last turned by hand
var _good := Transform3D.IDENTITY ## the last place it stood on the map
var _hurt_wait: float = 0.0
var _came_from: Transform3D ## where the view was before
var _comes: float = 1.0 ## how far it has come from there


func setup(p_map: RideMap, p_traffic: Traffic, who: String, kit: RiderLook = null) -> void:
	map = p_map
	traffic = p_traffic
	if traffic != null:
		traffic.struck_walker.connect(func(_who: CharacterBody3D, speed: float, way: Vector3) -> void: struck(speed, way, null))
	input = FootInput.new()
	add_child(input)
	walker = Walker.new()
	walker.name = "Walker"
	# Vehicles are as solid as the ground.
	walker.collision_mask = 3
	add_child(walker)
	walker.setup(who, kit)
	if map.node.has_method(&"water_depth"):
		walker.depth_at = Callable(map.node, &"water_depth")
	_put_away()


## Stands the player there, facing that way, and takes the camera.
func begin(at: Vector3, face: Vector3, camera: Camera3D) -> void:
	active = true
	_camera = camera
	_came_from = camera.global_transform
	_comes = 0.0
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	walker.visible = true
	walker.place(at, face)
	_good = walker.global_transform
	_yaw = walker.rotation.y
	_pitch = -0.2
	_untouched = LEFT_ALONE
	input.forget_presses()
	input.take_turned()
	# It brakes and makes room for somebody on foot as for a rider.
	if traffic != null:
		traffic.track(walker)
	_look(0.0)


func end() -> void:
	active = false
	_put_away()


func _put_away() -> void:
	walker.visible = false
	if traffic != null:
		traffic.forget(walker)
	walker.process_mode = Node.PROCESS_MODE_DISABLED


## One physics step, before the walker takes its own.
func step(delta: float) -> void:
	if sampling:
		input.sample_foot(delta)
	vitals.step(delta)
	_hurt_wait = maxf(_hurt_wait - delta, 0.0)
	walker.wish = Vector3(input.move.x, 0.0, -input.move.y).rotated(Vector3.UP, _yaw)
	walker.running = input.run
	var at: Vector3 = walker.global_position
	if at.y < map.height_at(at) - FALLEN or not map.inside(at, EDGE):
		walker.place(_good.origin, -_good.basis.z)
	elif map.inside(at, EDGE + 1.0) and (walker.is_on_floor() or walker.swimming):
		_good = walker.global_transform


## A vehicle has run into the player at so many m/s.
func struck(speed: float, way: Vector3, by: Node3D) -> void:
	if not active or safe or speed < HURTS or _hurt_wait > 0.0:
		return
	_hurt_wait = 1.0
	walker.velocity += way.normalized() * minf(speed, 6.0) + Vector3.UP * 1.5
	vitals.hit((speed - HURTS) * HARM, by)


## Follows with the camera, once a frame.
func follow(delta: float) -> void:
	var turned: Vector2 = input.take_turned()
	_yaw = wrapf(_yaw - turned.x, -PI, PI)
	_pitch = clampf(_pitch - turned.y, LOWEST, HIGHEST)
	_untouched = 0.0 if turned != Vector2.ZERO else _untouched + delta
	# Walking away from the camera or sideways it comes round by itself; walking towards it, it waits.
	if _untouched > LEFT_ALONE and walker.wish.length() > 0.2 and input.move.y > -0.2:
		_yaw = lerp_angle(_yaw, walker.rotation.y, 1.0 - exp(-SWING * delta))
	_look(delta)


func _look(delta: float) -> void:
	var feet: Vector3 = walker.get_global_transform_interpolated().origin
	var turn := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	var neck: Vector3 = feet + Vector3.UP * SHOULDER.y
	var shoulder: Vector3 = _reach(neck, neck + turn.x * SHOULDER.x)
	var to := Transform3D(turn, _reach(shoulder, shoulder + turn.z * BEHIND))
	# It glides over; from further off it cuts.
	if _comes < 1.0 and _came_from.origin.distance_to(to.origin) < 12.0:
		_comes = minf(_comes + delta / 0.9, 1.0)
		to = _came_from.interpolate_with(to, smoothstep(0.0, 1.0, _comes))
	_camera.global_transform = to


## As far from one point towards another as nothing is in the way.
func _reach(from: Vector3, to: Vector3) -> Vector3:
	var way: Vector3 = to - from
	var query := PhysicsRayQueryParameters3D.create(from, to + way.normalized() * LENS, 3, [walker.get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	return from + way.normalized() * maxf(from.distance_to(hit["position"]) - LENS, 0.0)


## Whether somebody can stand there: nothing solid, not deep water, not over a drop from `level`.
func room_at(at: Vector3, level: float, leave_out: Array[RID] = []) -> bool:
	if not map.inside(at, EDGE + 1.0) or absf(at.y - level) > 1.1:
		return false
	if walker.depth_at.is_valid() and float(walker.depth_at.call(at)) > 0.6:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.28
	body.height = 1.4
	query.shape = body
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (0.35 + 0.7 + 0.28))
	query.collision_mask = 3
	query.exclude = leave_out
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
