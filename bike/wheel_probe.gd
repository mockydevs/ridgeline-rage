class_name WheelProbe
extends RefCounted
## One wheel: where the ground is under its arc, plus the telemetry of that wheel.
## Fields are written by Bike and are read-only for everyone else.

## Angles around the bottom of the wheel, seen from the hub. Spread wide enough to
## meet a rock edge before the hub is above it.
const RAY_ANGLES: Array[float] = [-62.0, -42.0, -21.0, 0.0, 21.0, 42.0, 62.0]
## Rays must start above the wheel even when it is pushed well past full travel.
const HEADROOM: float = 0.35
## Hits this far below the deepest one still help to shape the normal.
const BLEND_DEPTH: float = 0.03
## Faster closing speeds than this are ray hand-overs on an edge, not real motion.
const MAX_CLOSING_SPEED: float = 9.0

var front: bool
var radius: float
var travel: float
var hub: Vector3 ## body space, at full extension

var contact: bool = false
var compression: float = 0.0 ## metres along the suspension axis, may exceed travel
var compression_velocity: float = 0.0
var point: Vector3 = Vector3.ZERO ## world contact point
var normal: Vector3 = Vector3.UP
var load: float = 0.0 ## newtons along the normal
var slip_ratio: float = 0.0
var slip_angle: float = 0.0 ## radians, positive when the patch slides right
var long_use: float = 0.0 ## share of the tyre's grip taken by driving or braking
var surface_id: StringName = &"hardpack"
var spin: float = 0.0 ## rad/s, forward positive
var spin_angle: float = 0.0 ## radians, wrapped

# Transient tyre slip (relaxation length states).
var kappa: float = 0.0
var tan_alpha: float = 0.0

var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(p_front: bool, p_radius: float, p_travel: float, p_hub: Vector3) -> void:
	front = p_front
	radius = p_radius
	travel = p_travel
	hub = p_hub
	_query.collision_mask = 1


func clear() -> void:
	contact = false
	compression = 0.0
	compression_velocity = 0.0
	load = 0.0
	slip_ratio = 0.0
	slip_angle = 0.0
	long_use = 0.0
	spin = 0.0
	spin_angle = 0.0
	kappa = 0.0
	tan_alpha = 0.0
	normal = Vector3.UP


func exclude(body: RID) -> void:
	_query.exclude = [body]


## `up` is the suspension axis and `forward` the wheel's rolling direction, both world space.
func sense(space: PhysicsDirectSpaceState3D, hub_world: Vector3, up: Vector3, forward: Vector3, dt: float) -> void:
	var best: float = 0.0
	var hits: Array[Vector3] = []
	var normals: Array[Vector3] = []
	var depths: PackedFloat32Array = []
	# A wheel lying on its side has no meaningful suspension contact.
	if up.y > 0.3:
		var top: float = travel + HEADROOM
		for degrees: float in RAY_ANGLES:
			var angle: float = deg_to_rad(degrees)
			var along: float = radius * sin(angle)
			var drop: float = radius * cos(angle)
			var start: Vector3 = hub_world + forward * along + up * top
			_query.from = start
			_query.to = start - up * (top + radius + 0.02)
			var hit: Dictionary = space.intersect_ray(_query)
			if hit.is_empty():
				continue
			var where: Vector3 = hit["position"]
			# How far the hub must move up so that this point is one radius away.
			var needed: float = (where - hub_world).dot(up) + drop
			if needed <= 0.0:
				continue
			hits.append(where)
			normals.append(hit["normal"])
			depths.append(needed)
			best = maxf(best, needed)

	if hits.is_empty():
		contact = false
		compression_velocity = 0.0
		compression = 0.0
		return

	var point_sum: Vector3 = Vector3.ZERO
	var normal_sum: Vector3 = Vector3.ZERO
	var total: float = 0.0
	for i: int in hits.size():
		var w: float = maxf(1.0 - (best - depths[i]) / BLEND_DEPTH, 0.0)
		w *= w
		point_sum += hits[i] * w
		normal_sum += normals[i] * w
		total += w
	point = point_sum / total
	normal = normal_sum.normalized()
	compression_velocity = clampf((best - compression) / maxf(dt, 0.0001), -MAX_CLOSING_SPEED, MAX_CLOSING_SPEED)
	compression = best
	contact = true
