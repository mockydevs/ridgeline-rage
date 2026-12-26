class_name Boat
extends RigidBody3D
## An open wooden boat with an outboard engine. The hull is a row of columns, each pushed up by the
## water it stands in, so it heels, pitches and lifts over waves by itself; the engine pushes at the
## stern, wherever it is turned to. Land is met by an ordinary collision shape: it runs aground.
##
## The bow points to -z. The origin lies on the keel line at half length, at the height of the bottom.

const WATER: float = 1000.0 ## kg to the cubic metre
const GRAVITY: float = 9.81
const ROWS: int = 6
const RESTS: float = 120.0 ## m from the viewer at which a boat that nobody drives lies still
const SIDES: Array[float] = [-0.38, 0.0, 0.38] ## of the beam

var length: float = 7.5 ## m
var beam: float = 1.7
var depth: float = 0.75 ## m from the bottom to the gunwale
var push: float = 1500.0 ## N the engine gives standing still
var pitch_speed: float = 14.0 ## m/s at which the propeller no longer pushes

var throttle: float = 0.0 ## -1 astern to 1
var steer: float = 0.0 ## -1 to 1, right positive
## Height of the water's surface in the world: Callable(Vector3) -> float. -INF where there is none.
var water: Callable = Callable()

var engine_wet: bool = false ## the propeller is under water
var afloat: float = 0.0 ## share of the columns that touch water
var turned: float = 0.0 ## the engine's angle now, rad

var _columns: PackedVector3Array = [] ## foot of each column
var _areas: PackedFloat32Array = []
var _rests: bool = false


func _init() -> void:
	mass = 850.0
	can_sleep = false
	collision_layer = 1
	collision_mask = 1
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.32, 0.25)
	linear_damp = 0.0
	angular_damp = 0.0


func _ready() -> void:
	var corners: PackedVector3Array = []
	var whole: float = 0.0
	for row: int in ROWS:
		var along: float = (row + 0.5) / ROWS - 0.5 # bow first
		var wide: float = _width(along)
		for side: float in SIDES:
			# The bottom rises towards the bow and a little towards the sides.
			var up: float = 0.45 * pow(maxf(-along - 0.2, 0.0) / 0.3, 2.0) + absf(side) * 0.18
			_columns.append(Vector3(side * wide * beam, up, along * length))
			_areas.append(wide * beam / SIDES.size() * length / ROWS)
			whole += _areas[-1]
	for along: float in [-0.5, -0.3, 0.0, 0.3, 0.5]:
		var wide: float = _width(along) * beam * 0.5
		var up: float = 0.45 * pow(maxf(-along - 0.2, 0.0) / 0.3, 2.0)
		for side: float in [-1.0, 1.0]:
			corners.append(Vector3(side * wide * 0.7, up, along * length))
			corners.append(Vector3(side * wide, depth + maxf(-along - 0.2, 0.0) * 0.9, along * length))
	var hull := ConvexPolygonShape3D.new()
	hull.points = corners
	var shape := CollisionShape3D.new()
	shape.shape = hull
	add_child(shape)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.6
	inertia = Vector3(mass * length * length / 13.0, mass * length * length / 13.0, mass * beam * beam / 7.0)


## Share of the beam at a place from the bow (-0.5) to the stern (0.5).
static func _width(along: float) -> float:
	return clampf(1.0 - pow(maxf(-along - 0.05, 0.0) / 0.47, 2.2), 0.08, 1.0) * (1.0 - 0.15 * maxf(along, 0.0) * 2.0)


## Along the bow, m/s.
func forward_speed() -> float:
	return -linear_velocity.dot(global_basis.z)


## Weight of the people in it, kg: more of them sink it deeper.
func set_load(kilos: float) -> void:
	var safe_kilos: float = maxf(kilos, 0.0) if is_finite(kilos) else 0.0
	mass = 850.0 + safe_kilos
	center_of_mass = Vector3(0.0, (850.0 * 0.32 + safe_kilos * 0.7) / mass, 0.25 * 850.0 / mass)


## Puts it at rest, floating or lying, bow along -z of `at`.
func place(at: Transform3D) -> void:
	global_transform = at
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	throttle = 0.0
	steer = 0.0
	turned = 0.0
	if is_inside_tree():
		reset_physics_interpolation()


## Far from the viewer nobody sees an empty boat bob: it lies still there until somebody comes or it is driven.
func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	var far: bool = camera != null and camera.global_position.distance_squared_to(global_position) > RESTS * RESTS
	var still: bool = far and is_zero_approx(throttle) and linear_velocity.length() < 0.5 and afloat > 0.5
	if still and not freeze:
		freeze = true
		_rests = true
	elif _rests and not (far and is_zero_approx(throttle)):
		freeze = false
		_rests = false


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	turned = move_toward(turned, clampf(steer, -1.0, 1.0) * 0.55, 1.6 * state.step)
	afloat = 0.0
	engine_wet = false
	if not water.is_valid():
		return
	var frame: Transform3D = state.transform
	var heart: Vector3 = frame * center_of_mass
	var forward: Vector3 = -frame.basis.z
	var side: Vector3 = frame.basis.x
	for i: int in _columns.size():
		var foot: Vector3 = frame * _columns[i]
		var surface_y: float = float(water.call(foot))
		if not is_finite(surface_y):
			continue
		var under: float = surface_y - foot.y
		if under <= 0.0:
			continue
		afloat += 1.0 / _columns.size()
		var wet: float = minf(under, depth)
		var arm: Vector3 = foot - heart
		var velocity: Vector3 = state.linear_velocity + state.angular_velocity.cross(arm)
		var area: float = _areas[i]
		var force := Vector3.UP * WATER * GRAVITY * area * wet
		# Water gives way slowly: up and down, and far more sideways than along.
		force += Vector3.DOWN * velocity.y * area * 900.0
		var ahead: float = velocity.dot(forward)
		var across: float = velocity.dot(side)
		force -= forward * (ahead * 0.5 + ahead * absf(ahead) * 0.32) * (0.6 + wet * 3.0)
		force -= side * (across * 40.0 + across * absf(across) * 60.0) * minf(wet * 5.0, 1.5)
		state.apply_force(force, foot - frame.origin)
	var screw: Vector3 = frame * Vector3(0.0, -0.25, length * 0.5 + 0.15)
	var screw_surface: float = float(water.call(screw))
	engine_wet = is_finite(screw_surface) and screw_surface > screw.y
	if not engine_wet:
		return
	var way: Vector3 = forward.rotated(frame.basis.y, turned)
	way.y = 0.0
	way = way.normalized()
	var speed: float = state.linear_velocity.dot(forward)
	var asked: float = clampf(throttle, -1.0, 1.0)
	var thrust: float = asked * push * (1.0 if asked > 0.0 else 0.5) * clampf(1.0 - speed * signf(asked) / pitch_speed, 0.0, 1.2)
	# The engine's leg steers like a rudder even when it does not push.
	var slip: Vector3 = way.cross(Vector3.UP)
	var drift: float = (state.linear_velocity + state.angular_velocity.cross(screw - heart)).dot(slip)
	state.apply_force(way * thrust - slip * drift * (30.0 + 45.0 * absf(speed)), screw - frame.origin)
