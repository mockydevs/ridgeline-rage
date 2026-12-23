class_name Balance
extends RefCounted
## The rider's reflexes: which lean the stick asks for, how to steer to suit the lean,
## and the limited body torques that keep a two-wheeler upright.

const GRAVITY: float = 9.8
const MAX_BAR: float = 0.6 ## rad of steering at full lock
const REFERENCE_RATE: float = 7.5 ## rad/s, how quickly the rider commits to a new lean
const TRACK_RATE: float = 12.0 ## rad/s, how hard the lean is held to that
const YAW_FEEDBACK: float = 3.0
const COUNTERSTEER: float = 0.015

# Per assist level: ARCADE, STANDARD, SIMULATION.
const LEAN_GRIP_USE: Array[float] = [0.92, 0.88, 1.0] ## share of grip the full stick asks for
const ROLL_LIMIT: Array[float] = [1100.0, 800.0, 600.0] ## N m
const YAW_DAMPING: Array[float] = [3.0, 1.2, 0.0] ## 1/s
const AIR_PITCH_LEVEL: Array[float] = [16.0, 8.0, 0.0] ## 1/s^2
const AIR_ROLL_LEVEL: Array[float] = [14.0, 6.0, 0.0]
const AIR_LIMIT: Array[float] = [340.0, 240.0, 0.0] ## N m of self-levelling
const PITCH_DAMPING: Array[float] = [5.0, 3.5, 0.0] ## 1/s, the rider absorbing on the pegs
const PITCH_DAMPING_LIMIT: Array[float] = [500.0, 350.0, 0.0] ## N m

const AIR_WEIGHT_TORQUE: float = 130.0 ## N m a rider can put into pitch
const AIR_PITCH_RATE_MAX: float = 2.5

var lean_target: float = 0.0
var lean_rate_target: float = 0.0
var steer_angle: float = 0.0


func reset(lean: float = 0.0, steer: float = 0.0) -> void:
	lean_target = lean
	lean_rate_target = 0.0
	steer_angle = steer


## Advances the lean the rider is aiming for. Returns its acceleration.
func update_target(dt: float, stick: float, speed: float, grip: float, assist: int, wheelbase: float) -> float:
	var by_grip: float = atan(grip * LEAN_GRIP_USE[assist])
	var by_speed: float = atan(speed * speed * tan(MAX_BAR) / wheelbase / GRAVITY)
	var wanted: float = clampf(stick, -1.0, 1.0) * minf(by_grip, by_speed)
	var accel: float = REFERENCE_RATE * REFERENCE_RATE * (wanted - lean_target) \
			- 2.0 * REFERENCE_RATE * lean_rate_target
	lean_rate_target += accel * dt
	lean_target += lean_rate_target * dt
	return accel


## Steering angle (right positive) that matches the lean the bike actually has.
## `yaw_rate` is about world up, so it is negative in a right turn.
func update_steer(dt: float, stick: float, speed: float, lean: float, yaw_rate: float, wheelbase: float) -> float:
	var v: float = maxf(speed, 1.5)
	var lean_tan: float = tan(clampf(lean, -1.1, 1.1))
	var wanted_yaw: float = -GRAVITY * lean_tan / v
	var on_ground: float = atan(wheelbase * GRAVITY * lean_tan / (v * v)) \
			+ YAW_FEEDBACK * (yaw_rate - wanted_yaw) * wheelbase / v \
			- COUNTERSTEER * lean_rate_target * smoothstep(4.0, 9.0, speed)
	# The steering axis leans with the bike, so the bars must turn further than the track.
	var by_lean: float = atan(tan(clampf(on_ground, -1.0, 1.0)) / maxf(cos(lean), 0.5))
	var by_bar: float = clampf(stick, -1.0, 1.0) * MAX_BAR
	var wanted: float = clampf(lerpf(by_bar, by_lean, smoothstep(2.0, 5.0, speed)), -MAX_BAR, MAX_BAR)
	steer_angle = move_toward(steer_angle, wanted, 4.0 * dt)
	return steer_angle


## Torque about the bike's forward axis (positive rolls right) while a wheel is down.
func roll_torque(lean: float, lean_rate: float, reference_accel: float, lateral_accel: float,
		mass: float, height: float, roll_inertia: float, assist: int) -> float:
	var about_ground: float = roll_inertia + mass * height * height
	var wanted: float = about_ground * (reference_accel
			+ TRACK_RATE * TRACK_RATE * (lean_target - lean)
			+ 2.0 * TRACK_RATE * (lean_rate_target - lean_rate))
	# Cancel what gravity and cornering already do, so only the error costs effort.
	var unbalanced: float = mass * height * (GRAVITY * sin(lean) - lateral_accel * cos(lean))
	return clampf(wanted - unbalanced, -ROLL_LIMIT[assist], ROLL_LIMIT[assist])


## Body-space torque while both wheels are off the ground.
## `path_pitch` is the climb angle of the flight path; `rates` is body-space angular velocity.
static func air_torque(weight: float, pitch: float, path_pitch: float, lean: float, rates: Vector3,
		inertia: Vector3, assist: int) -> Vector3:
	var limit: float = AIR_LIMIT[assist]
	var pitch_torque: float = 0.0
	var roll: float = 0.0 # about the forward axis
	var yaw: float = 0.0
	if limit > 0.0:
		var level: float = AIR_PITCH_LEVEL[assist]
		pitch_torque = clampf(inertia.x * (level * (path_pitch - pitch) - 1.4 * sqrt(level) * rates.x), -limit, limit)
		var side: float = AIR_ROLL_LEVEL[assist]
		roll = clampf(inertia.z * (side * -lean - 1.4 * sqrt(side) * -rates.z), -limit, limit)
		yaw = clampf(-inertia.y * 0.15 * side * rates.y, -limit, limit)
	# Weight forward drops the nose. The push fades as the rotation builds up.
	var push: float = -clampf(weight, -1.0, 1.0)
	var headroom: float = clampf(1.0 - rates.x * signf(push) / AIR_PITCH_RATE_MAX, 0.0, 1.0)
	pitch_torque += push * AIR_WEIGHT_TORQUE * headroom
	return Vector3(pitch_torque, yaw, -roll)
