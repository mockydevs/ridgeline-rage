class_name RemoteBikeBuffer
extends RefCounted
## Turns another player's irregular state updates into smooth motion.

const TICKS_PER_SECOND: float = 120.0
const CAPACITY: int = 64
const MAX_PREDICTION_TICKS: float = 30.0
const MAX_BRIDGED_TICKS: int = 120 ## never glide across a longer outage
## A jump is a teleport if it exceeds this multiple of what velocity explains, plus the slack.
const TELEPORT_SPEED_FACTOR: float = 2.0
const TELEPORT_SLACK: float = 2.0

var _states: Array[BikeState] = [] ## ascending tick, no duplicates


func push(state: BikeState) -> void:
	if state == null or not _is_usable(state):
		return
	var index: int = _states.size()
	while index > 0 and _states[index - 1].tick > state.tick:
		index -= 1
	if index > 0 and _states[index - 1].tick == state.tick:
		return
	var stored: BikeState = _copy(state)
	stored.rotation = stored.rotation.normalized()
	_states.insert(index, stored)
	if _states.size() > CAPACITY:
		_states.remove_at(0)


func sample(render_tick: float) -> BikeState:
	if _states.is_empty():
		return null
	var newest: BikeState = _states[_states.size() - 1]
	if not is_finite(render_tick):
		return _copy(newest)
	if render_tick >= newest.tick:
		return _predict(newest, render_tick)
	if render_tick <= _states[0].tick:
		return _copy(_states[0])
	var index: int = _states.size() - 2
	while _states[index].tick > render_tick:
		index -= 1
	return _interpolate(_states[index], _states[index + 1], render_tick)


func newest_tick() -> int:
	return -1 if _states.is_empty() else _states[_states.size() - 1].tick


func clear() -> void:
	_states.clear()


static func _is_usable(state: BikeState) -> bool:
	return state.position.is_finite() and state.linear_velocity.is_finite() \
			and state.angular_velocity.is_finite() and state.rotation.is_finite() \
			and state.rotation.length_squared() > 0.000001


static func _is_teleport(a: BikeState, b: BikeState) -> bool:
	if b.tick - a.tick > MAX_BRIDGED_TICKS:
		return true
	var distance: float = a.position.distance_to(b.position)
	var seconds: float = (b.tick - a.tick) / TICKS_PER_SECOND
	var explained: float = maxf(a.linear_velocity.length(), b.linear_velocity.length()) * seconds
	return distance > explained * TELEPORT_SPEED_FACTOR + TELEPORT_SLACK


func _interpolate(a: BikeState, b: BikeState, render_tick: float) -> BikeState:
	# Before the jump, carry on as if the newer state had not arrived.
	if _is_teleport(a, b):
		return _predict(a, render_tick)
	var span: float = float(b.tick - a.tick)
	var t: float = (render_tick - a.tick) / span
	var seconds: float = span / TICKS_PER_SECOND
	var out: BikeState = _copy(a)
	out.tick = roundi(render_tick)
	var t2: float = t * t
	var t3: float = t2 * t
	out.position = a.position * (2.0 * t3 - 3.0 * t2 + 1.0) \
			+ a.linear_velocity * seconds * (t3 - 2.0 * t2 + t) \
			+ b.position * (-2.0 * t3 + 3.0 * t2) \
			+ b.linear_velocity * seconds * (t3 - t2)
	out.rotation = a.rotation.slerp(b.rotation, t).normalized()
	out.linear_velocity = a.linear_velocity.lerp(b.linear_velocity, t)
	out.angular_velocity = a.angular_velocity.lerp(b.angular_velocity, t)
	out.steer = lerpf(a.steer, b.steer, t)
	out.front_compression = lerpf(a.front_compression, b.front_compression, t)
	out.rear_compression = lerpf(a.rear_compression, b.rear_compression, t)
	out.front_wheel_speed = lerpf(a.front_wheel_speed, b.front_wheel_speed, t)
	out.rear_wheel_speed = lerpf(a.rear_wheel_speed, b.rear_wheel_speed, t)
	out.rpm = lerpf(a.rpm, b.rpm, t)
	out.throttle = lerpf(a.throttle, b.throttle, t)
	return out


func _predict(state: BikeState, render_tick: float) -> BikeState:
	var seconds: float = clampf(render_tick - state.tick, 0.0, MAX_PREDICTION_TICKS) / TICKS_PER_SECOND
	var out: BikeState = _copy(state)
	out.tick = roundi(render_tick)
	out.position += state.linear_velocity * seconds
	var spin: float = state.angular_velocity.length()
	if spin > 0.000001:
		out.rotation = (Quaternion(state.angular_velocity / spin, spin * seconds) * state.rotation).normalized()
	return out


static func _copy(state: BikeState) -> BikeState:
	var out: BikeState = BikeState.new()
	out.tick = state.tick
	out.position = state.position
	out.rotation = state.rotation
	out.linear_velocity = state.linear_velocity
	out.angular_velocity = state.angular_velocity
	out.steer = state.steer
	out.front_compression = state.front_compression
	out.rear_compression = state.rear_compression
	out.front_wheel_speed = state.front_wheel_speed
	out.rear_wheel_speed = state.rear_wheel_speed
	out.rpm = state.rpm
	out.gear = state.gear
	out.crashed = state.crashed
	out.throttle = state.throttle
	return out
