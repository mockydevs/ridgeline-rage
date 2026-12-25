class_name BikeComfortMeter
extends RefCounted
## Samples comfort and shock signals from a live Bike (or plain kinematics in tests):
## vertical jolt, braking deceleration, lean angle relative to ground, hard landings and speed.

const HARD_LANDING_MIN_AIR_S: float = 0.18
const HARD_LANDING_MIN_DROP_MPS: float = 3.8
const BRAKE_MIN_FORWARD_SPEED_MPS: float = 1.0
const MAX_ACCEL_MPS2: float = 80.0 ## clamp single-step spikes from respawns/collisions

var speed_mps: float = 0.0
var vertical_jolt_mps2: float = 0.0
var brake_decel_mps2: float = 0.0
var lean_rad: float = 0.0
var hard_landing: bool = false
var crashed: bool = false

var _initialized: bool = false
var _prev_velocity: Vector3 = Vector3.ZERO
var _was_airborne: bool = false
var _prev_air_time: float = 0.0


func reset() -> void:
	speed_mps = 0.0
	vertical_jolt_mps2 = 0.0
	brake_decel_mps2 = 0.0
	lean_rad = 0.0
	hard_landing = false
	crashed = false
	_initialized = false
	_prev_velocity = Vector3.ZERO
	_was_airborne = false
	_prev_air_time = 0.0


## Reads one physics step from a Bike node.
func sample_bike(bike: Bike, dt: float) -> void:
	if bike == null:
		reset()
		return
	var up: Vector3 = Vector3.UP
	if bike.ground != null and bike.ground.has_method("normal_at"):
		var n: Variant = bike.ground.call("normal_at", bike.global_position)
		if n is Vector3 and (n as Vector3).length_squared() > 0.01:
			up = (n as Vector3).normalized()
	var forward: Vector3 = -bike.global_basis.z
	var bike_up: Vector3 = bike.global_basis.y
	var airborne: bool = bike.air_time > 0.0
	if bike.front_wheel != null and bike.rear_wheel != null:
		airborne = not bike.front_wheel.contact and not bike.rear_wheel.contact
	sample_kinematics(dt, bike.linear_velocity, forward, bike_up, up, airborne, bike.air_time, bike.is_crashed)


## Pure kinematics entry point used by sample_bike() and unit tests.
func sample_kinematics(dt: float, velocity: Vector3, bike_forward: Vector3,
		bike_up: Vector3, ground_up: Vector3, airborne: bool, air_time_s: float,
		is_crashed: bool) -> void:
	var step_dt: float = maxf(dt, 0.0001)
	var up: Vector3 = ground_up.normalized() if ground_up.length_squared() > 0.001 else Vector3.UP
	var fwd: Vector3 = bike_forward.normalized() if bike_forward.length_squared() > 0.001 else Vector3.FORWARD
	var b_up: Vector3 = bike_up.normalized() if bike_up.length_squared() > 0.001 else up

	speed_mps = velocity.length()
	crashed = is_crashed
	hard_landing = false

	# Roll lean measured relative to ground normal perpendicular to bike forward axis.
	var side_axis: Vector3 = fwd.cross(up)
	if side_axis.length_squared() > 0.001:
		side_axis = side_axis.normalized()
		var proj_len: float = b_up.dot(side_axis)
		var up_len: float = b_up.dot(up)
		lean_rad = atan2(proj_len, maxf(up_len, 0.001))
	else:
		lean_rad = 0.0

	if not _initialized:
		_initialized = true
		_prev_velocity = velocity
		_was_airborne = airborne
		_prev_air_time = air_time_s
		vertical_jolt_mps2 = 0.0
		brake_decel_mps2 = 0.0
		return

	var raw_accel: Vector3 = (velocity - _prev_velocity) / step_dt
	var up_accel: float = clampf(raw_accel.dot(up), -MAX_ACCEL_MPS2, MAX_ACCEL_MPS2)
	vertical_jolt_mps2 = absf(up_accel)

	var fwd_speed: float = velocity.dot(fwd)
	if fwd_speed > BRAKE_MIN_FORWARD_SPEED_MPS and not airborne:
		brake_decel_mps2 = clampf(-raw_accel.dot(fwd), 0.0, MAX_ACCEL_MPS2)
	else:
		brake_decel_mps2 = 0.0

	var prev_drop_mps: float = maxf(-_prev_velocity.dot(up), 0.0)
	if _was_airborne and not airborne and _prev_air_time >= HARD_LANDING_MIN_AIR_S \
			and prev_drop_mps >= HARD_LANDING_MIN_DROP_MPS:
		hard_landing = true

	_prev_velocity = velocity
	_was_airborne = airborne
	_prev_air_time = air_time_s
