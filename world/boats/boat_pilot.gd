class_name BoatPilot
extends RefCounted
## Somebody who takes a boat along a line of points and slows down at the last of them.

const NEAR: float = 14.0 ## m from a point at which the next is steered for

var points: PackedVector3Array = []
var stop: bool = true ## at the last point; otherwise it is run past
var next: int = 0


func _init(along: PackedVector3Array, stops: bool) -> void:
	points = along
	stop = stops


func done() -> bool:
	return next >= points.size()


func steer(boat: Boat) -> void:
	if done():
		boat.throttle = 0.0
		boat.steer = 0.0
		return
	var last: bool = next == points.size() - 1
	var to: Vector3 = boat.to_local(Vector3(points[next].x, boat.global_position.y, points[next].z))
	var away: float = Vector2(to.x, to.z).length()
	if away < (4.0 if last and stop else NEAR):
		next += 1
		return
	var turn: float = atan2(to.x, -to.z)
	boat.steer = clampf(turn * 1.6 + boat.angular_velocity.y * 0.7, -1.0, 1.0)
	var pace: float = 7.0
	if last and stop:
		pace = clampf(away * 0.14, 0.9, 7.0)
	pace *= clampf(1.25 - absf(turn) * 0.6, 0.35, 1.0)
	boat.throttle = clampf((pace - boat.forward_speed()) * 0.6 + pace * 0.09, -0.6, 1.0)
