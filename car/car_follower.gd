class_name CarFollower
extends RefCounted
## A small computer driver: pure pursuit of a line of points, slowing for the bends ahead. It drives
## through CarInput like anybody else. For tests and the try-out scene.

var path: PackedVector3Array
var cruise: float = 20.0 ## m/s on the straights
var bend_accel: float = 4.0 ## m/s^2 taken in bends
var brake_accel: float = 3.5 ## m/s^2 planned when slowing for one

var index: int = 0 ## nearest point of the path to the car
var offset: float = 0.0 ## m from the path, positive to the right of it

var _bend: PackedFloat32Array = [] ## m/s that each point allows


func _init(p_path: PackedVector3Array, p_cruise: float = 20.0) -> void:
	path = p_path
	cruise = p_cruise


func done() -> bool:
	return index >= path.size() - 4


func drive(car: Car) -> CarInput:
	if _bend.is_empty():
		_plan()
	var input := CarInput.new()
	var at: Vector3 = car.global_position
	_find(at)
	var speed: float = car.forward_speed()

	var forward: Vector3 = -car.global_basis.z
	var rear: Vector3 = at - forward * car.spec.wheelbase * 0.5
	var reach: float = clampf(absf(speed) * 0.4, 3.5, 14.0)
	var aim: Vector3 = _ahead(reach)
	var to := Vector2(aim.x - rear.x, aim.z - rear.z)
	var nose := Vector2(forward.x, forward.z).normalized()
	# Positive is to the right: +Z is south, so the angle of (x, z) grows clockwise seen from above.
	var angle: float = nose.angle_to(to)
	var wheel: float = atan(2.0 * car.spec.wheelbase * sin(angle) / maxf(to.length(), 1.0))
	input.steer = clampf(wheel / car.steer_limit(absf(speed)), -1.0, 1.0)

	var target: float = cruise
	var distance: float = 0.0
	var i: int = index
	while i < path.size() - 1 and distance < 90.0:
		target = minf(target, sqrt(_bend[i] * _bend[i] + 2.0 * brake_accel * maxf(distance - 4.0, 0.0)))
		distance += path[i].distance_to(path[i + 1])
		i += 1
	if speed < target:
		input.throttle = clampf((target - speed) * 0.5 + 0.1, 0.0, 1.0)
	elif speed > target + 0.5:
		input.brake = clampf((speed - target) * 0.25, 0.0, 1.0)
	return input


func _plan() -> void:
	_bend.resize(path.size())
	for i: int in path.size():
		var a: Vector3 = path[maxi(i - 3, 0)]
		var b: Vector3 = path[i]
		var c: Vector3 = path[mini(i + 3, path.size() - 1)]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ac := Vector2(c.x - a.x, c.z - a.z)
		var area: float = absf(ab.cross(ac))
		var radius: float = 10000.0
		if area > 0.001:
			radius = ab.length() * ac.length() * Vector2(c.x - b.x, c.z - b.z).length() / (2.0 * area)
		_bend[i] = sqrt(bend_accel * radius)


func _find(at: Vector3) -> void:
	var best: float = INF
	var from: int = maxi(index - 10, 0)
	for i: int in range(from, mini(index + 40, path.size())):
		var d: float = Vector2(path[i].x - at.x, path[i].z - at.z).length_squared()
		if d < best:
			best = d
			index = i
	var k: int = mini(index, path.size() - 2)
	var way := Vector2(path[k + 1].x - path[k].x, path[k + 1].z - path[k].z).normalized()
	offset = Vector2(at.x - path[k].x, at.z - path[k].z).dot(Vector2(-way.y, way.x))


## The point this far along the path from the car.
func _ahead(reach: float) -> Vector3:
	var i: int = index
	var left: float = reach
	while i < path.size() - 1:
		var length: float = path[i].distance_to(path[i + 1])
		if length >= left:
			return path[i].lerp(path[i + 1], left / length)
		left -= length
		i += 1
	return path[path.size() - 1]
