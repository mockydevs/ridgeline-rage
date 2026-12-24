class_name ServerPeerGuard
extends RefCounted
## Server-side authority guard for one connected rider. Combines the clock check that
## MovementCheck leaves to the server, a token-bucket rate limiter, physical plausibility checks,
## and strike tracking for ghosting/kicking repeat offenders.

const TICKS_PER_SECOND: int = 120
const MAX_AHEAD_TICKS: int = 18 ## 150 ms tolerance for clock drift / early arrival
const MAX_BEHIND_TICKS: int = 600 ## 5 s max staleness before rejecting
const TICK_AHEAD_STRIKE_TICKS: int = TICKS_PER_SECOND * 5 ## 5 s continuous before strikes start
const TICK_AHEAD_PAUSE_TICKS: int = TICKS_PER_SECOND ## 1 s quiet gap resets tick_ahead streak
const RATE_TOKENS_MAX: float = 12.0 ## allows short jitter bursts without false drops
const RATE_PER_SECOND: float = 45.0 ## generous above 30 Hz send rate
const REJECT_TOKENS_MAX: float = 3.0 ## reliable REJECT burst cap per peer
const MAX_REJECTS_PER_SECOND: float = 3.0 ## prevents reliable outbox amplification
const VIOLATION_WINDOW_TICKS: int = 120 * 10 ## 10 s sliding window
const GHOST_STRIKES: int = 3
const KICK_STRIKES: int = 10
const TELEPORT_STRIKE_WINDOW_TICKS: int = TICKS_PER_SECOND ## a run of teleports within 1 s is one strike
const RESPAWN_MAX_DISTANCE: float = 60.0 ## metres from last accepted state
const RESPAWN_COOLDOWN_TICKS: int = TICKS_PER_SECOND * 2 ## at most once every 2 s
const RESPAWN_AT_REST_SPEED: float = 1.5 ## m/s; allows slightly rolling stopped bikes

var peer_id: int = 0
var has_state: bool = false
var last_state: BikeState
var last_raw: PackedByteArray = PackedByteArray()
var last_received_tick: int = 0
var ghosted_until_tick: int = -1
var total_accepted: int = 0
var total_rejected: int = 0
var reject_counts: Dictionary[StringName, int] = {}

var _movement_check := MovementCheck.new()
var _tokens: float = RATE_TOKENS_MAX
var _last_refill_tick: int = -1
var _reject_tokens: float = REJECT_TOKENS_MAX
var _last_reject_refill_tick: int = -1
var _strike_ticks: Array[int] = []
var _last_teleport_strike_tick: int = -1
var _tick_ahead_since_tick: int = -1
var _last_tick_ahead_tick: int = -1
var _has_respawned: bool = false
var _last_respawn_tick: int = 0


func _init(id: int = 0) -> void:
	peer_id = id


## Validates one candidate BikeState arriving at `server_tick`.
## Returns {accepted: bool, reason: StringName, last_state: BikeState, ghosted: bool, should_kick: bool}.
func validate(state: BikeState, raw: PackedByteArray, server_tick: int) -> Dictionary:
	_refill_tokens(server_tick)
	_prune_strikes(server_tick)

	if state == null:
		return _reject(&"not_finite", server_tick, true)

	if _tokens < 1.0:
		return _reject(&"rate_limited", server_tick, false)
	_tokens -= 1.0

	if state.tick > server_tick + MAX_AHEAD_TICKS:
		return _handle_tick_ahead(server_tick)
	if server_tick - state.tick > MAX_BEHIND_TICKS:
		return _reject(&"tick_behind", server_tick, false)

	if has_state:
		if state.tick <= last_state.tick:
			return _reject(&"bad_tick", server_tick, false)
		var move_result: StringName = _movement_check.check(last_state, state)
		if move_result != &"ok":
			return _reject(move_result, server_tick, true)

	_tick_ahead_since_tick = -1
	_last_tick_ahead_tick = -1
	has_state = true
	last_state = _copy_state(state)
	last_raw = raw.duplicate()
	last_received_tick = server_tick
	total_accepted += 1
	return {
		&"accepted": true,
		&"reason": &"ok",
		&"last_state": _copy_state(last_state),
		&"ghosted": is_ghosted(server_tick),
		&"should_kick": false,
	}


func is_ghosted(server_tick: int) -> bool:
	return server_tick < ghosted_until_tick


func recent_strikes(server_tick: int) -> int:
	_prune_strikes(server_tick)
	return _strike_ticks.size()


## Validates a reliable RESPAWN request. Allowed only if the last accepted state was crashed
## or almost at rest, at most RESPAWN_MAX_DISTANCE away, and at most once per RESPAWN_COOLDOWN_TICKS.
func validate_respawn(state: BikeState, raw: PackedByteArray, server_tick: int) -> Dictionary:
	_refill_tokens(server_tick)
	_prune_strikes(server_tick)

	if state == null or not MovementCheck._is_finite_state(state):
		return _reject(&"not_finite", server_tick, true)
	if Vector2(state.linear_velocity.x, state.linear_velocity.z).length() > MovementCheck.MAX_SPEED \
			or absf(state.linear_velocity.y) > MovementCheck.MAX_VERTICAL_SPEED:
		return _reject(&"too_fast", server_tick, true)
	if state.tick > server_tick + MAX_AHEAD_TICKS:
		return _handle_tick_ahead(server_tick)
	if server_tick - state.tick > MAX_BEHIND_TICKS:
		return _reject(&"tick_behind", server_tick, false)
	if has_state and state.tick <= last_state.tick:
		return _reject(&"bad_tick", server_tick, false)

	if not has_state:
		return _reject(&"teleport", server_tick, true)
	var eligible: bool = last_state.crashed or last_state.linear_velocity.length() <= RESPAWN_AT_REST_SPEED
	var dist: float = last_state.position.distance_to(state.position)
	var off_cooldown: bool = (not _has_respawned) or (server_tick - _last_respawn_tick >= RESPAWN_COOLDOWN_TICKS)
	if not eligible or dist > RESPAWN_MAX_DISTANCE or not off_cooldown:
		return _reject(&"teleport", server_tick, true)

	_has_respawned = true
	_last_respawn_tick = server_tick
	reset_anchor(state, raw)
	last_received_tick = server_tick
	total_accepted += 1
	return {
		&"accepted": true,
		&"reason": &"ok",
		&"last_state": _copy_state(last_state),
		&"ghosted": is_ghosted(server_tick),
		&"should_kick": false,
	}


## Returns true if the server may send another reliable REJECT to this peer at `server_tick`.
func consume_reject_token(server_tick: int) -> bool:
	if _last_reject_refill_tick < 0:
		_last_reject_refill_tick = server_tick
	else:
		var elapsed_ticks: int = maxi(server_tick - _last_reject_refill_tick, 0)
		if elapsed_ticks > 0:
			_reject_tokens = minf(REJECT_TOKENS_MAX,
				_reject_tokens + (float(elapsed_ticks) / float(TICKS_PER_SECOND)) * MAX_REJECTS_PER_SECOND)
			_last_reject_refill_tick = server_tick
	if _reject_tokens < 1.0:
		return false
	_reject_tokens -= 1.0
	return true


## Resets the clock/movement anchor when a rider legally respawns or rejoins on the server.
func reset_anchor(state: BikeState = null, raw: PackedByteArray = PackedByteArray()) -> void:
	if state == null:
		has_state = false
		last_state = null
		last_raw = PackedByteArray()
	else:
		has_state = true
		last_state = _copy_state(state)
		last_raw = raw.duplicate()
	_tokens = RATE_TOKENS_MAX
	_last_refill_tick = -1
	_tick_ahead_since_tick = -1
	_last_tick_ahead_tick = -1


func _handle_tick_ahead(server_tick: int) -> Dictionary:
	if _tick_ahead_since_tick < 0 or server_tick - _last_tick_ahead_tick > TICK_AHEAD_PAUSE_TICKS:
		_tick_ahead_since_tick = server_tick
	_last_tick_ahead_tick = server_tick
	var counts_as_strike: bool = (server_tick - _tick_ahead_since_tick) > TICK_AHEAD_STRIKE_TICKS
	return _reject(&"tick_ahead", server_tick, counts_as_strike)


func _reject(reason: StringName, server_tick: int, counts_as_strike: bool) -> Dictionary:
	total_rejected += 1
	reject_counts[reason] = int(reject_counts.get(reason, 0)) + 1
	var should_kick: bool = false
	var effective_strike: bool = counts_as_strike
	if effective_strike and reason == &"teleport":
		# A delayed RESPAWN lets many new-position STATE packets arrive first; count a 1 s run as one strike.
		if _last_teleport_strike_tick >= 0 and server_tick - _last_teleport_strike_tick <= TELEPORT_STRIKE_WINDOW_TICKS:
			effective_strike = false
		else:
			_last_teleport_strike_tick = server_tick
	if effective_strike:
		_strike_ticks.append(server_tick)
		if _strike_ticks.size() >= GHOST_STRIKES:
			ghosted_until_tick = server_tick + VIOLATION_WINDOW_TICKS
		if _strike_ticks.size() >= KICK_STRIKES:
			should_kick = true
	return {
		&"accepted": false,
		&"reason": &"kicked" if should_kick else reason,
		&"last_state": _copy_state(last_state) if has_state else null,
		&"ghosted": is_ghosted(server_tick),
		&"should_kick": should_kick,
	}


func _refill_tokens(server_tick: int) -> void:
	if _last_refill_tick < 0:
		_last_refill_tick = server_tick
		return
	var elapsed_ticks: int = maxi(server_tick - _last_refill_tick, 0)
	if elapsed_ticks > 0:
		_tokens = minf(RATE_TOKENS_MAX, _tokens + (float(elapsed_ticks) / float(TICKS_PER_SECOND)) * RATE_PER_SECOND)
		_last_refill_tick = server_tick


func _prune_strikes(server_tick: int) -> void:
	var cutoff: int = server_tick - VIOLATION_WINDOW_TICKS
	while not _strike_ticks.is_empty() and _strike_ticks[0] < cutoff:
		_strike_ticks.pop_front()


static func _copy_state(state: BikeState) -> BikeState:
	var out := BikeState.new()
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
