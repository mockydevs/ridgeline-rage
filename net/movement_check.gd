class_name MovementCheck
extends RefCounted
## Server-side plausibility test between two reported states of one bike. It knows nothing of
## the terrain, so it rejects only what no ground could produce. The server must separately
## check that ticks do not run ahead of its own clock.

const TICKS_PER_SECOND: float = 120.0
const MAX_GAP_TICKS: int = 600 ## 5 s; a longer gap would excuse almost any jump
const MAX_SPEED: float = 80.0 ## horizontal, m/s; the fastest tuned bike does about 63 on the flat
const MAX_VERTICAL_SPEED: float = 80.0
const GRAVITY: float = 9.81
const MAX_DRIVE_ACCELERATION: float = 10.0 ## tyres and engine, with margin
const SPEED_MARGIN: float = 2.0 ## suspension kicks, contacts, rounding
const POSITION_SLACK: float = 0.75 ## metres


func check(previous: BikeState, next: BikeState) -> StringName:
	var gap: int = next.tick - previous.tick
	if gap <= 0 or gap > MAX_GAP_TICKS:
		return &"bad_tick"
	if not (_is_finite_state(previous) and _is_finite_state(next)):
		return &"not_finite"

	var velocity: Vector3 = next.linear_velocity
	var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
	if horizontal_speed > MAX_SPEED or absf(velocity.y) > MAX_VERTICAL_SPEED:
		return &"too_fast"

	var seconds: float = gap / TICKS_PER_SECOND
	var start_speed: float = previous.linear_velocity.length()
	# Slopes turn at most half of gravity into horizontal speed, including after a landing.
	var horizontal_gain: float = MAX_DRIVE_ACCELERATION + 0.5 * GRAVITY
	var total_gain: float = MAX_DRIVE_ACCELERATION + GRAVITY

	var moved: Vector3 = next.position - previous.position
	var horizontal_reach: float = minf(MAX_SPEED * seconds,
			start_speed * seconds + 0.5 * horizontal_gain * seconds * seconds) + POSITION_SLACK
	var vertical_reach: float = minf(MAX_VERTICAL_SPEED * seconds,
			start_speed * seconds + 0.5 * total_gain * seconds * seconds) + POSITION_SLACK
	if Vector2(moved.x, moved.z).length() > horizontal_reach or absf(moved.y) > vertical_reach:
		return &"teleport"

	# Only gains are limited: hitting something may stop a bike at once. Speed is compared with
	# the whole previous velocity because ramps and landings redirect it.
	if horizontal_speed > start_speed + horizontal_gain * seconds + SPEED_MARGIN \
			or absf(velocity.y) > start_speed + total_gain * seconds + SPEED_MARGIN:
		return &"impossible_acceleration"
	return &"ok"


static func _is_finite_state(state: BikeState) -> bool:
	return state.position.is_finite() and state.rotation.is_finite() \
			and state.rotation.length_squared() > 0.000001 \
			and state.linear_velocity.is_finite() and state.angular_velocity.is_finite() \
			and is_finite(state.steer) and is_finite(state.rpm) and is_finite(state.throttle) \
			and is_finite(state.front_compression) and is_finite(state.rear_compression) \
			and is_finite(state.front_wheel_speed) and is_finite(state.rear_wheel_speed)
