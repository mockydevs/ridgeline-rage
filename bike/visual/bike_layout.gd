class_name BikeLayout
extends RefCounted
## Anchor points every part builder shares, derived from the spec and look. Bike space, rest pose.

var wheelbase: float
var front_radius: float
var rear_radius: float
var rake: float
var seat_height: float
var fork_offset: float = 0.028
var up_axis: Vector3 ## along the steering axis
var ahead: Vector3 ## perpendicular to the steering axis, forward
var front_axle: Vector3
var rear_axle: Vector3
var head_top_y: float
var head_bottom_y: float
var clamp_top_y: float
var clamp_bottom_y: float
var fork_split: float ## distance along the fork from the axle to the bottom of the outer tubes
var pivot: Vector3 ## swingarm pivot
var peg: Vector3 ## right foot peg
var grip: Vector3 ## centre of the right grip
var seat_point: Vector3 ## where the rider sits
var seat_front_z: float
var tail_z: float
var engine_centre: Vector3
var engine_scale: float
var head_z: float
var shock_top: Vector3
var shock_bottom: Vector3
var key: String ## the numbers this layout came from, for caches of fitted meshes


func _init(spec: BikeSpec, look: BikeLook) -> void:
	wheelbase = spec.wheelbase
	front_radius = spec.front_radius
	rear_radius = spec.rear_radius
	rake = deg_to_rad(look.rake_deg)
	seat_height = look.seat_height
	up_axis = Vector3(0, cos(rake), sin(rake))
	ahead = Vector3(0, sin(rake), -cos(rake))
	front_axle = Vector3(0, front_radius, -wheelbase * 0.5)
	rear_axle = Vector3(0, rear_radius, wheelbase * 0.5)

	# The lower clamp carries the fender, so it sits above the tyre at full compression.
	var clamp_low: float = front_radius * 2.0 + spec.front_travel + 0.030
	head_top_y = maxf(seat_height + 0.085, clamp_low + 0.168)
	head_bottom_y = head_top_y - 0.15
	clamp_top_y = head_top_y + 0.018
	clamp_bottom_y = head_bottom_y - 0.018
	head_z = fork_point((head_top_y + head_bottom_y) * 0.5).z + fork_offset
	fork_split = fork_distance(clamp_bottom_y) * 0.56

	var arm: float = wheelbase * 0.385
	pivot = Vector3(0, rear_radius + 0.075, rear_axle.z - arm)
	peg = Vector3(0.21, rear_radius + 0.065, pivot.z - 0.07)
	var fork_top: Vector3 = fork_point(clamp_top_y)
	grip = Vector3(look.bar_width * 0.5 - 0.062, clamp_top_y + 0.02 + look.bar_rise, fork_top.z + (0.115 if look.bar_rise >= 0.11 else 0.05))
	seat_point = Vector3(0, seat_height, pivot.z - 0.01)
	seat_front_z = lerpf(head_z, pivot.z, 0.5)
	tail_z = rear_axle.z + 0.08
	engine_scale = clampf(wheelbase / 1.48, 0.82, 1.08)
	engine_centre = Vector3(0, maxf(rear_radius + 0.085, 0.36), pivot.z - 0.22 * engine_scale)
	shock_top = Vector3(0, seat_height - 0.17, pivot.z + 0.015)
	shock_bottom = pivot.lerp(rear_axle, 0.3) + Vector3(0, 0.01, 0)
	key = str([wheelbase, front_radius, rear_radius, rake, seat_height, spec.front_travel, look.bar_width, look.bar_rise])


## Distance along the fork from the front axle up to height y.
func fork_distance(y: float) -> float:
	return (y - front_radius) / cos(rake)


## Point on the fork centre line (between the two legs) at height y.
func fork_point(y: float) -> Vector3:
	return front_axle + up_axis * fork_distance(y)


func fork_along(distance: float) -> Vector3:
	return front_axle + up_axis * distance


## Point on the steering axis at height y.
func steer_point(y: float) -> Vector3:
	return fork_point(y) - ahead * fork_offset + up_axis * (fork_offset * sin(rake) / cos(rake))
