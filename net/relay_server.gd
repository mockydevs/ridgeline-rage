class_name RelayServer
extends RefCounted
## Headless, transport-agnostic authoritative relay for multiplayer sessions.
## Validates incoming packets with NetProtocol and ServerPeerGuard, broadcasts accepted states
## at send_hz to nearby riders only, and tracks bandwidth for hosting-cost measurement.

const DEFAULT_TICK_HZ: int = 120
const DEFAULT_SEND_HZ: int = 30
const DEFAULT_MAX_PLAYERS: int = 16
const DEFAULT_MAX_NEARBY: int = 31

## Single per-peer ingress budget covering all packet types, including malformed ones.
## Burst surplus is dropped quietly so stalled mobile connections are not kicked; only a
## sustained rate exceeding 2x the allowed budget over a full 10 s window kicks the peer.
const PEER_PACKET_RATE_PER_S: float = 60.0
const PEER_PACKET_BURST: float = 24.0
const PEER_BYTE_RATE_PER_S: float = 60.0 * 128.0
const PEER_BYTE_BURST: float = 24.0 * 128.0
const FLOOD_WINDOW_SECONDS: int = 10
const FLOOD_WINDOW_TICKS: int = DEFAULT_TICK_HZ * FLOOD_WINDOW_SECONDS
const FLOOD_KICK_PACKETS: int = int(PEER_PACKET_RATE_PER_S) * FLOOD_WINDOW_SECONDS * 2 ## 1200 in 10 s
const FLOOD_KICK_BYTES: int = int(PEER_BYTE_RATE_PER_S) * FLOOD_WINDOW_SECONDS * 2 ## 153600 B in 10 s

const UNJOINED_TIMEOUT_TICKS: int = DEFAULT_TICK_HZ * 5 ## disconnect if JOIN never arrives
const IDLE_TIMEOUT_TICKS: int = DEFAULT_TICK_HZ * 10 ## drop riders with no valid packet

const MAX_OUTBOX_PACKETS: int = 2048 ## legacy baseline constant; actual caps scale with max_players/max_nearby
const MAX_OUTBOX_BYTES: int = 256 * 1024
const MAX_PEER_OUTBOX_PACKETS: int = 128
const MAX_KICKS_QUEUE: int = 256

var max_outbox_unreliable_packets: int = 1024
var max_outbox_reliable_packets: int = 512
var max_outbox_packets: int = 1536
var max_outbox_unreliable_bytes: int = 1024 * NetProtocol.PEER_STATE_PACKET_SIZE
var max_outbox_reliable_bytes: int = 512 * NetProtocol.MAX_PACKET_SIZE
var max_outbox_bytes: int = 1024 * NetProtocol.PEER_STATE_PACKET_SIZE + 512 * NetProtocol.MAX_PACKET_SIZE
var max_peer_unreliable_packets: int = 124
var max_peer_reliable_packets: int = 64
var max_peer_outbox_packets: int = 188

var tick_hz: int = DEFAULT_TICK_HZ
var send_hz: int = DEFAULT_SEND_HZ
var max_players: int = DEFAULT_MAX_PLAYERS
var max_nearby: int = DEFAULT_MAX_NEARBY
var interest_radius: float = 0.0 ## metres; 0 means everyone sees everyone (small races)
var server_tick: int = 0

var bytes_in: int = 0
var bytes_out: int = 0
var packets_in: int = 0
var packets_out: int = 0
var packets_rejected: int = 0
var packets_dropped: int = 0
var reject_counts: Dictionary[StringName, int] = {}

var _next_peer_id: int = 1
var _peers: Dictionary[int, Dictionary] = {} ## peer_id -> peer state dict
var _outbox: Array[Dictionary] = [] ## {peer_id, data, channel, reliable}
var _outbox_bytes: int = 0
var _outbox_unreliable_packets: int = 0
var _outbox_unreliable_bytes: int = 0
var _peer_outbox_counts: Dictionary[int, int] = {}
var _peer_outbox_unreliable_counts: Dictionary[int, int] = {}
var _kicks: Array[int] = []
var _overflow_kicks: Array[int] = []
var _flushing_overflow_kicks: bool = false
var _last_broadcast_tick: int = -1
var _clock_fn: Callable = Callable() ## optional func() -> int returning monotonic usec (for tests)
var _clock_origin_usec: int = -1


func _init(p_max_players: int = DEFAULT_MAX_PLAYERS, p_send_hz: int = DEFAULT_SEND_HZ,
		p_interest_radius: float = 0.0) -> void:
	max_players = clampi(p_max_players, 1, 255)
	send_hz = clampi(p_send_hz, 1, tick_hz)
	interest_radius = maxf(p_interest_radius, 0.0)
	_configure_outbox_caps()


func _configure_outbox_caps() -> void:
	var nearby: int = maxi(mini(max_players - 1, max_nearby), 1)
	max_peer_unreliable_packets = maxi(max_nearby * 4, 64)
	# Headroom above max_players so simultaneous joins plus respawns/rejects never kick healthy peers.
	max_peer_reliable_packets = maxi(max_players * 2, 64)
	max_peer_outbox_packets = max_peer_unreliable_packets + max_peer_reliable_packets
	max_outbox_unreliable_packets = maxi(max_players * nearby * 2, 1024)
	# N riders joining in one frame emit N WELCOME + N*(N-1) PEER_JOINED = N^2 reliable packets (+N headroom).
	max_outbox_reliable_packets = maxi(max_players * (max_players + 1), 512)
	max_outbox_packets = max_outbox_unreliable_packets + max_outbox_reliable_packets
	max_outbox_unreliable_bytes = max_outbox_unreliable_packets * NetProtocol.PEER_STATE_PACKET_SIZE
	max_outbox_reliable_bytes = max_outbox_reliable_packets * NetProtocol.MAX_PACKET_SIZE
	max_outbox_bytes = max_outbox_unreliable_bytes + max_outbox_reliable_bytes


func peer_count() -> int:
	return _peers.size()


func has_peer(peer_id: int) -> bool:
	return _peers.has(peer_id)


func peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _peers.keys():
		ids.append(id)
	ids.sort()
	return ids


func peer_guard(peer_id: int) -> ServerPeerGuard:
	var entry: Dictionary = _peers.get(peer_id, {})
	return entry.get(&"guard", null) as ServerPeerGuard


func peer_info(peer_id: int) -> Dictionary:
	var entry: Dictionary = _peers.get(peer_id, {})
	if entry.is_empty():
		return {}
	return {
		&"bike_id": entry[&"bike_id"],
		&"name": entry[&"name"],
		&"joined": bool(entry[&"joined"]),
	}


func outbox_size() -> int:
	return _outbox.size()


func outbox_bytes() -> int:
	return _outbox_bytes


## Allocates a peer ID for a new transport connection. Returns 0 if the server is full.
func add_peer() -> int:
	if _peers.size() >= max_players:
		return 0
	var id: int = _next_peer_id
	_next_peer_id += 1
	if _next_peer_id > NetProtocol.MAX_PEER_ID:
		_next_peer_id = 1
	var tries: int = 0
	while _peers.has(_next_peer_id) and tries < NetProtocol.MAX_PEER_ID:
		_next_peer_id = (_next_peer_id % NetProtocol.MAX_PEER_ID) + 1
		tries += 1
	var win_pkts: Array[int] = []
	win_pkts.resize(FLOOD_WINDOW_SECONDS)
	win_pkts.fill(0)
	var win_bytes: Array[int] = []
	win_bytes.resize(FLOOD_WINDOW_SECONDS)
	win_bytes.fill(0)
	_peers[id] = {
		&"guard": ServerPeerGuard.new(id),
		&"bike_id": NetProtocol.DEFAULT_BIKE_ID,
		&"name": "Rider %d" % id,
		&"joined": false,
		&"dirty": false,
		&"last_broadcast_ghosted": false,
		&"connected_tick": server_tick,
		&"last_valid_tick": server_tick,
		&"pkt_tokens": PEER_PACKET_BURST,
		&"byte_tokens": PEER_BYTE_BURST,
		&"budget_tick": server_tick,
		&"win_sec": -1,
		&"win_pkts": win_pkts,
		&"win_bytes": win_bytes,
		&"win_pkts_sum": 0,
		&"win_bytes_sum": 0,
	}
	return id


func remove_peer(peer_id: int) -> void:
	if not _peers.has(peer_id):
		return
	var was_joined: bool = bool(_peers[peer_id][&"joined"])
	_peers.erase(peer_id)
	_peer_outbox_counts.erase(peer_id)
	_peer_outbox_unreliable_counts.erase(peer_id)
	if was_joined:
		var left_pkt: PackedByteArray = NetProtocol.encode_peer_left(peer_id)
		for other_id: int in _peers.keys():
			if bool(_peers[other_id][&"joined"]):
				_queue(other_id, left_pkt, NetProtocol.CHANNEL_RELIABLE, true)
	if not _flushing_overflow_kicks:
		_flush_overflow_kicks()


## Feeds one raw packet received from `peer_id`.
func receive_packet(peer_id: int, data: PackedByteArray) -> void:
	bytes_in += data.size()
	packets_in += 1
	if not _peers.has(peer_id):
		_record_reject(&"unknown")
		return
	if not _consume_peer_budget(peer_id, data.size()):
		_record_reject(&"rate_limited")
		return
	var msg: Dictionary = NetProtocol.decode(data)
	if msg.is_empty():
		_record_reject(&"unknown")
		return
	var msg_type: int = int(msg[&"type"])
	match msg_type:
		NetProtocol.Type.JOIN:
			_handle_join(peer_id, msg)
		NetProtocol.Type.STATE:
			_handle_state(peer_id, msg)
		NetProtocol.Type.RESPAWN:
			_handle_respawn(peer_id, msg)
		NetProtocol.Type.PING:
			var entry: Dictionary = _peers[peer_id]
			if bool(entry[&"joined"]):
				entry[&"last_valid_tick"] = server_tick
			var pong: PackedByteArray = NetProtocol.encode_pong(
				int(msg[&"seq"]), int(msg[&"client_tick"]), server_tick)
			_queue(peer_id, pong, NetProtocol.CHANNEL_UNRELIABLE, false)
		_:
			# Clients may never spoof WELCOME, PEER_JOINED, PEER_LEFT, PEER_STATE, PEER_RESPAWN, REJECT or PONG.
			_record_reject(&"unknown")
	_flush_overflow_kicks()


## Sets an optional monotonic clock callable returning microseconds (for tests).
func set_clock_fn(fn: Callable) -> void:
	_clock_fn = fn
	_clock_origin_usec = _now_usec()


## Advances server_tick from the monotonic clock (Time.get_ticks_usec() or injected clock).
func sync_clock() -> void:
	if _clock_origin_usec < 0:
		_clock_origin_usec = _now_usec()
	var elapsed_usec: int = maxi(_now_usec() - _clock_origin_usec, 0)
	@warning_ignore("integer_division")
	step_to_tick((elapsed_usec * tick_hz) / 1000000)


func _now_usec() -> int:
	if _clock_fn.is_valid():
		return int(_clock_fn.call())
	return Time.get_ticks_usec()


## Advances the server clock, enforces join/idle timeouts, and broadcasts dirty states at send_hz.
func step_to_tick(new_tick: int) -> void:
	if new_tick > server_tick:
		server_tick = new_tick
	_sweep_timeouts()
	@warning_ignore("integer_division")
	var interval: int = maxi(tick_hz / send_hz, 1)
	if _last_broadcast_tick < 0 or server_tick - _last_broadcast_tick >= interval:
		_last_broadcast_tick = server_tick
		_broadcast_states()
	_flush_overflow_kicks()


func drain_outbox() -> Array[Dictionary]:
	var batch: Array[Dictionary] = _outbox.duplicate()
	_outbox.clear()
	_outbox_bytes = 0
	_outbox_unreliable_packets = 0
	_outbox_unreliable_bytes = 0
	_peer_outbox_counts.clear()
	_peer_outbox_unreliable_counts.clear()
	return batch


func drain_kicks() -> Array[int]:
	var batch: Array[int] = _kicks.duplicate()
	_kicks.clear()
	return batch


## Measured bandwidth summary over `elapsed_seconds` for hosting-cost estimates.
func bandwidth_summary(elapsed_seconds: float) -> Dictionary:
	var seconds: float = maxf(elapsed_seconds, 0.001)
	var peers: int = maxi(peer_count(), 1)
	return {
		&"peers": peer_count(),
		&"bytes_in": bytes_in,
		&"bytes_out": bytes_out,
		&"bytes_in_per_s": float(bytes_in) / seconds,
		&"bytes_out_per_s": float(bytes_out) / seconds,
		&"kb_out_per_player_per_s": (float(bytes_out) / seconds) / float(peers) / 1024.0,
		&"packets_in": packets_in,
		&"packets_out": packets_out,
		&"packets_rejected": packets_rejected,
		&"packets_dropped": packets_dropped,
		&"reject_counts": reject_counts.duplicate(),
	}


func _handle_join(peer_id: int, msg: Dictionary) -> void:
	var entry: Dictionary = _peers[peer_id]
	if bool(entry[&"joined"]):
		_record_reject(&"duplicate_join")
		return
	var bike_id: StringName = NetProtocol.sanitize_bike_id(msg[&"bike_id"])
	var display_name: String = NetProtocol.clean_name(msg[&"name"])
	if display_name.is_empty():
		display_name = "Rider %d" % peer_id
	entry[&"bike_id"] = bike_id
	entry[&"name"] = display_name
	entry[&"joined"] = true
	entry[&"last_valid_tick"] = server_tick

	_queue(peer_id, NetProtocol.encode_welcome(peer_id, server_tick, send_hz, tick_hz, max_players),
		NetProtocol.CHANNEL_RELIABLE, true)

	var announced: PackedByteArray = NetProtocol.encode_peer_joined(peer_id, bike_id, display_name)
	for other_id: int in _peers.keys():
		if other_id == peer_id:
			continue
		var other: Dictionary = _peers[other_id]
		if not bool(other[&"joined"]):
			continue
		_queue(other_id, announced, NetProtocol.CHANNEL_RELIABLE, true)
		_queue(peer_id, NetProtocol.encode_peer_joined(other_id, other[&"bike_id"], other[&"name"]),
			NetProtocol.CHANNEL_RELIABLE, true)


func _handle_state(peer_id: int, msg: Dictionary) -> void:
	var entry: Dictionary = _peers[peer_id]
	if not bool(entry[&"joined"]):
		_record_reject(&"unknown")
		return
	var guard: ServerPeerGuard = entry[&"guard"]
	var state: BikeState = msg[&"state"]
	var raw: PackedByteArray = msg[&"raw"]
	var verdict: Dictionary = guard.validate(state, raw, server_tick)
	if bool(verdict[&"accepted"]):
		entry[&"dirty"] = true
		entry[&"last_valid_tick"] = server_tick
		return
	var reason: StringName = verdict[&"reason"]
	_record_reject(reason)
	# Out-of-order or stale unreliable packets are expected over jittery links; drop them silently.
	if reason != &"bad_tick" and reason != &"tick_behind":
		if guard.consume_reject_token(server_tick):
			_queue(peer_id, NetProtocol.encode_reject(reason, state.tick, verdict[&"last_state"]),
				NetProtocol.CHANNEL_RELIABLE, true)
	if bool(verdict[&"should_kick"]):
		_kick_peer(peer_id)


func _handle_respawn(peer_id: int, msg: Dictionary) -> void:
	var entry: Dictionary = _peers[peer_id]
	if not bool(entry[&"joined"]):
		_record_reject(&"unknown")
		return
	var guard: ServerPeerGuard = entry[&"guard"]
	var old_pos: Vector3 = guard.last_state.position if guard.has_state else Vector3.ZERO
	var had_old: bool = guard.has_state
	var state: BikeState = msg[&"state"]
	var raw: PackedByteArray = msg[&"raw"]
	var verdict: Dictionary = guard.validate_respawn(state, raw, server_tick)
	if bool(verdict[&"accepted"]):
		entry[&"last_valid_tick"] = server_tick
		entry[&"dirty"] = false
		var pkt: PackedByteArray = NetProtocol.encode_peer_respawn(peer_id, state)
		# Confirm the respawn to its sender so the client can resume sending STATE packets.
		_queue(peer_id, pkt, NetProtocol.CHANNEL_RELIABLE, true)
		var new_pos: Vector3 = state.position
		var radius_sq: float = interest_radius * interest_radius
		for other_id: int in _peers.keys():
			if other_id == peer_id:
				continue
			var other: Dictionary = _peers[other_id]
			if not bool(other[&"joined"]):
				continue
			if interest_radius > 0.0:
				var other_guard: ServerPeerGuard = other[&"guard"]
				if not other_guard.has_state:
					continue
				var other_pos: Vector3 = other_guard.last_state.position
				var near_old: bool = had_old and other_pos.distance_squared_to(old_pos) <= radius_sq
				var near_new: bool = other_pos.distance_squared_to(new_pos) <= radius_sq
				if not near_old and not near_new:
					continue
			_queue(other_id, pkt, NetProtocol.CHANNEL_RELIABLE, true)
		return
	var reason: StringName = verdict[&"reason"]
	_record_reject(reason)
	if reason != &"bad_tick" and reason != &"tick_behind":
		if guard.consume_reject_token(server_tick):
			_queue(peer_id, NetProtocol.encode_reject(reason, state.tick, verdict[&"last_state"]),
				NetProtocol.CHANNEL_RELIABLE, true)
	if bool(verdict[&"should_kick"]):
		_kick_peer(peer_id)


func _broadcast_states() -> void:
	var sender_ids: Array[int] = []
	var recipient_ids: Array[int] = []
	for id: int in _peers.keys():
		var entry: Dictionary = _peers[id]
		if not bool(entry[&"joined"]):
			continue
		var guard: ServerPeerGuard = entry[&"guard"]
		var has_pos: bool = guard.has_state
		if has_pos:
			if guard.is_ghosted(server_tick) != bool(entry[&"last_broadcast_ghosted"]):
				entry[&"dirty"] = true
			sender_ids.append(id)
		# Without an interest radius, joined observers see active riders before sending their own first state.
		if interest_radius <= 0.0 or has_pos:
			recipient_ids.append(id)

	for recipient_id: int in recipient_ids:
		var recipient_guard: ServerPeerGuard = _peers[recipient_id][&"guard"]
		var candidates: Array[Dictionary] = []
		for sender_id: int in sender_ids:
			if sender_id == recipient_id:
				continue
			var sender: Dictionary = _peers[sender_id]
			if not bool(sender[&"dirty"]):
				continue
			var sender_guard: ServerPeerGuard = sender[&"guard"]
			var dist_sq: float = 0.0
			if interest_radius > 0.0:
				dist_sq = recipient_guard.last_state.position.distance_squared_to(
					sender_guard.last_state.position)
				if dist_sq > interest_radius * interest_radius:
					continue
			candidates.append({
				&"id": sender_id,
				&"dist_sq": dist_sq,
				&"raw": sender_guard.last_raw,
				&"ghosted": sender_guard.is_ghosted(server_tick),
			})
		if candidates.size() > max_nearby:
			candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return float(a[&"dist_sq"]) < float(b[&"dist_sq"]))
			candidates.resize(max_nearby)
		for candidate: Dictionary in candidates:
			var pkt: PackedByteArray = NetProtocol.encode_peer_state_bytes(
				int(candidate[&"id"]), candidate[&"raw"], bool(candidate[&"ghosted"]))
			_queue(recipient_id, pkt, NetProtocol.CHANNEL_UNRELIABLE, false)

	for id: int in sender_ids:
		var entry: Dictionary = _peers[id]
		entry[&"dirty"] = false
		entry[&"last_broadcast_ghosted"] = (entry[&"guard"] as ServerPeerGuard).is_ghosted(server_tick)


func _consume_peer_budget(peer_id: int, packet_bytes: int) -> bool:
	var entry: Dictionary = _peers[peer_id]
	if _record_window_and_check_flood(entry, packet_bytes):
		_kick_peer(peer_id)
		return false

	var last_tick: int = int(entry[&"budget_tick"])
	var elapsed_ticks: int = maxi(server_tick - last_tick, 0)
	var pkt_tokens: float = float(entry[&"pkt_tokens"])
	var byte_tokens: float = float(entry[&"byte_tokens"])
	if elapsed_ticks > 0:
		var dt: float = float(elapsed_ticks) / float(tick_hz)
		pkt_tokens = minf(PEER_PACKET_BURST, pkt_tokens + dt * PEER_PACKET_RATE_PER_S)
		byte_tokens = minf(PEER_BYTE_BURST, byte_tokens + dt * PEER_BYTE_RATE_PER_S)
		entry[&"budget_tick"] = server_tick

	var cost_bytes: float = maxf(float(packet_bytes), 1.0)
	if pkt_tokens < 1.0 or byte_tokens < cost_bytes:
		entry[&"pkt_tokens"] = pkt_tokens
		entry[&"byte_tokens"] = byte_tokens
		return false

	entry[&"pkt_tokens"] = pkt_tokens - 1.0
	entry[&"byte_tokens"] = byte_tokens - cost_bytes
	return true


func _record_window_and_check_flood(entry: Dictionary, packet_bytes: int) -> bool:
	@warning_ignore("integer_division")
	var cur_sec: int = server_tick / tick_hz
	var win_sec: int = int(entry[&"win_sec"])
	var win_pkts: Array[int] = entry[&"win_pkts"]
	var win_bytes: Array[int] = entry[&"win_bytes"]
	var pkts_sum: int = int(entry[&"win_pkts_sum"])
	var bytes_sum: int = int(entry[&"win_bytes_sum"])
	if win_sec < 0:
		win_sec = cur_sec
	elif cur_sec > win_sec:
		var advance: int = cur_sec - win_sec
		if advance >= FLOOD_WINDOW_SECONDS:
			win_pkts.fill(0)
			win_bytes.fill(0)
			pkts_sum = 0
			bytes_sum = 0
		else:
			for step: int in range(1, advance + 1):
				var clear_idx: int = (win_sec + step) % FLOOD_WINDOW_SECONDS
				pkts_sum -= win_pkts[clear_idx]
				bytes_sum -= win_bytes[clear_idx]
				win_pkts[clear_idx] = 0
				win_bytes[clear_idx] = 0
		win_sec = cur_sec
	var idx: int = cur_sec % FLOOD_WINDOW_SECONDS
	var counted_bytes: int = maxi(packet_bytes, 0)
	win_pkts[idx] += 1
	win_bytes[idx] += counted_bytes
	pkts_sum += 1
	bytes_sum += counted_bytes
	entry[&"win_sec"] = win_sec
	entry[&"win_pkts_sum"] = pkts_sum
	entry[&"win_bytes_sum"] = bytes_sum
	return pkts_sum > FLOOD_KICK_PACKETS or bytes_sum > FLOOD_KICK_BYTES


func _sweep_timeouts() -> void:
	var unjoined_limit: int = tick_hz * 5
	var idle_limit: int = tick_hz * 10
	var to_kick: Array[int] = []
	for id: int in _peers.keys():
		var entry: Dictionary = _peers[id]
		if not bool(entry[&"joined"]):
			if server_tick - int(entry[&"connected_tick"]) >= unjoined_limit:
				to_kick.append(id)
		elif server_tick - int(entry[&"last_valid_tick"]) >= idle_limit:
			to_kick.append(id)
	for id: int in to_kick:
		_record_reject(&"timeout")
		_kick_peer(id)


func _kick_peer(peer_id: int) -> void:
	if not _peers.has(peer_id):
		return
	if _kicks.size() < MAX_KICKS_QUEUE:
		_kicks.append(peer_id)
	remove_peer(peer_id)


func _queue(peer_id: int, data: PackedByteArray, channel: int, reliable: bool) -> bool:
	var pkt_size: int = data.size()
	var peer_queued: int = int(_peer_outbox_counts.get(peer_id, 0))
	if not reliable:
		var peer_unreliable: int = int(_peer_outbox_unreliable_counts.get(peer_id, 0))
		if _outbox_unreliable_packets >= max_outbox_unreliable_packets \
				or _outbox_unreliable_bytes + pkt_size > max_outbox_unreliable_bytes \
				or peer_unreliable >= max_peer_unreliable_packets:
			packets_dropped += 1
			return false
		_outbox_unreliable_packets += 1
		_outbox_unreliable_bytes += pkt_size
		_peer_outbox_unreliable_counts[peer_id] = peer_unreliable + 1
	else:
		var peer_reliable: int = peer_queued - int(_peer_outbox_unreliable_counts.get(peer_id, 0))
		if _outbox.size() >= max_outbox_packets \
				or _outbox_bytes + pkt_size > max_outbox_bytes \
				or peer_reliable >= max_peer_reliable_packets \
				or peer_queued >= max_peer_outbox_packets:
			packets_dropped += 1
			if not _overflow_kicks.has(peer_id):
				_overflow_kicks.append(peer_id)
			return false
	bytes_out += pkt_size
	packets_out += 1
	_outbox_bytes += pkt_size
	_peer_outbox_counts[peer_id] = peer_queued + 1
	_outbox.append({
		&"peer_id": peer_id,
		&"data": data,
		&"channel": channel,
		&"reliable": reliable,
	})
	return true


func _flush_overflow_kicks() -> void:
	if _flushing_overflow_kicks or _overflow_kicks.is_empty():
		return
	_flushing_overflow_kicks = true
	while not _overflow_kicks.is_empty():
		var kick_id: int = _overflow_kicks.pop_front()
		_kick_peer(kick_id)
	_flushing_overflow_kicks = false


func _record_reject(reason: StringName) -> void:
	packets_rejected += 1
	reject_counts[reason] = int(reject_counts.get(reason, 0)) + 1
