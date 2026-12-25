class_name CarWheel
extends WheelProbe
## A car's wheel: the bike's probe with three rays for seven, as four wheels would otherwise cost more
## than the rest of the car together. A car's tyre is wide and its wheel small, so three find a kerb.

const ARC: float = 0.6428 ## sine of the angle of the outer rays, 40 degrees
const DROP: float = 0.7660 ## cosine of it

var _points: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _normals: PackedVector3Array = [Vector3.UP, Vector3.UP, Vector3.UP]
var _depths: PackedFloat32Array = [0.0, 0.0, 0.0]
var _bias: float = 0.0 ## how much deeper the rays found the ground than its plane under the hub


## Between two looks at the ground: the same plane, met by the wheel where the car has moved it. False
## when there is nothing to go on and the wheel has to look.
func follow(hub_world: Vector3, up: Vector3, dt: float) -> bool:
	var facing: float = up.dot(normal)
	if not contact or facing < 0.5:
		return false
	var below: float = (point - hub_world).dot(normal) / facing
	var needed: float = below + radius + _bias
	if needed <= 0.0:
		return false
	point = hub_world + up * below
	compression_velocity = clampf((needed - compression) / maxf(dt, 0.0001), -MAX_CLOSING_SPEED, MAX_CLOSING_SPEED)
	compression = needed
	return true


func sense(space: PhysicsDirectSpaceState3D, hub_world: Vector3, up: Vector3, forward: Vector3, dt: float) -> void:
	var best: float = 0.0
	# A wheel lying on its side has no meaningful suspension contact.
	if up.y > 0.3:
		var top: float = travel + HEADROOM
		var length: Vector3 = up * (top + radius + 0.02)
		var lifted: Vector3 = hub_world + up * top
		for i: int in 3:
			var start: Vector3 = lifted + forward * (radius * ARC * (i - 1))
			_query.from = start
			_query.to = start - length
			var hit: Dictionary = space.intersect_ray(_query)
			var needed: float = 0.0
			if not hit.is_empty():
				_points[i] = hit["position"]
				_normals[i] = hit["normal"]
				# How far the hub must move up so that this point is one radius away.
				needed = (_points[i] - hub_world).dot(up) + (radius if i == 1 else radius * DROP)
			_depths[i] = needed
			best = maxf(best, needed)

	if best <= 0.0:
		contact = false
		compression_velocity = 0.0
		compression = 0.0
		return

	var point_sum: Vector3 = Vector3.ZERO
	var normal_sum: Vector3 = Vector3.ZERO
	var total: float = 0.0
	for i: int in 3:
		if _depths[i] <= 0.0:
			continue
		var w: float = maxf(1.0 - (best - _depths[i]) / BLEND_DEPTH, 0.0)
		w *= w
		point_sum += _points[i] * w
		normal_sum += _normals[i] * w
		total += w
		_depths[i] = 0.0
	point = point_sum / total
	normal = normal_sum.normalized()
	compression_velocity = clampf((best - compression) / maxf(dt, 0.0001), -MAX_CLOSING_SPEED, MAX_CLOSING_SPEED)
	compression = best
	contact = true
	var facing: float = up.dot(normal)
	_bias = best - ((point - hub_world).dot(normal) / facing + radius) if facing >= 0.5 else 0.0
