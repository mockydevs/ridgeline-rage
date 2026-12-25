class_name ENetSession
extends Node
## Direct ENetConnection wrapper around RelayServer (host) and RemoteBikeBuffers (client).
## Avoids SceneTree.multiplayer so multiple sessions can coexist inside one process for testing.

signal connected(peer_id: int)
signal disconnected()
signal peer_joined(peer_id: int, bike_id: StringName, display_name: String)
signal peer_left(peer_id: int)
signal peer_ghosted_changed(peer_id: int, ghosted: bool)
signal state_rejected(reason: StringName, rejected_tick: int, fallback: BikeState)

enum Role { NONE, HOST, CLIENT }

const DEFAULT_PORT: int = 27420
const DEFAULT_INTERP_DELAY_TICKS: float = 12.0 ## 100 ms buffer behind sender
const PING_TIMEOUT_MS: int = 5000
const MAX_PENDING_PINGS: int = 16
const RESPAWN_WAIT_USEC: int = 1000000 ## stop sending STATE until respawn is confirmed, at most 1 s

var role: int = Role.NONE
var local_peer_id: int = 0
var send_hz: int = RelayServer.DEFAULT_SEND_HZ
var tick_hz: int = RelayServer.DEFAULT_TICK_HZ
var max_players: int = RelayServer.DEFAULT_MAX_PLAYERS
var server: RelayServer
var rtt_ms: float = 0.0
var clock_offset_ticks: float = 0.0 ## add to local client tick to estimate server tick
var bytes_sent: int = 0
var bytes_received: int = 0

var _enet: ENetConnection
var _server_peer: ENetPacketPeer ## client only
var _peer_to_enet: Dictionary[int, ENetPacketPeer] = {} ## host: logical id -> ENetPacketPeer
var _enet_to_peer: Dictionary[ENetPacketPeer, int] = {} ## host: ENetPacketPeer -> logical id
var _buffers: Dictionary[int, RemoteBikeBuffer] = {} ## client: peer_id -> RemoteBikeBuffer
var _peer_meta: Dictionary[int, Dictionary] = {} ## client: peer_id -> {bike_id, name}
var _peer_ghosted: Dictionary[int, bool] = {} ## client: peer_id -> ghosted flag from PEER_STATE
var _peer_min_tick: Dictionary[int, int] = {} ## client: peer_id -> last PEER_RESPAWN tick (drop older states)
var _ping_seq: int = 0
var _ping_sent_ms: Dictionary[int, int] = {}
var _elapsed: float = 0.0
var _local_tick: int = 0
var _start_usec: int = 0
var _last_ping_usec: int = 0
var _clock_fn: Callable = Callable() ## optional func() -> int returning monotonic usec (for tests)
var _has_clock: bool = false
var _pending_bike: StringName = &"savanna_450"
var _pending_name: String = "Rider"
var _respawn_pending: bool = false
var _respawn_pending_tick: int = -1
var _respawn_pending_until_usec: int = 0


## Sets an optional monotonic clock callable returning microseconds (for tests).
func set_clock_fn(fn: Callable) -> void:
	_clock_fn = fn
	_start_usec = _now_usec()
	_last_ping_usec = _start_usec
	_elapsed = 0.0
	_local_tick = 0


func start_host(port: int = DEFAULT_PORT, max_players: int = RelayServer.DEFAULT_MAX_PLAYERS,
		p_send_hz: int = RelayServer.DEFAULT_SEND_HZ, interest_radius: float = 0.0,
		bind_address: String = "127.0.0.1") -> Error:
	if not is_local_address(bind_address):
		return ERR_INVALID_PARAMETER
	stop()
	var enet := ENetConnection.new()
	var err: Error = enet.create_host_bound(bind_address, port, max_players, NetProtocol.CHANNEL_COUNT)
	if err != OK:
		return err
	_enet = enet
	role = Role.HOST
	send_hz = clampi(p_send_hz, 1, tick_hz)
	self.max_players = clampi(max_players, 1, 255)
	server = RelayServer.new(self.max_players, send_hz, interest_radius)
	_elapsed = 0.0
	_local_tick = 0
	_start_usec = _now_usec()
	_last_ping_usec = _start_usec
	return OK


## Allows loopback and private LAN addresses only; public exposure requires user approval.
static func is_local_address(address: String) -> bool:
	var clean: String = address.strip_edges().to_lower()
	if clean == "localhost" or clean == "::1":
		return true
	var parts: PackedStringArray = clean.split(".")
	if parts.size() != 4:
		return false
	var octets: Array[int] = []
	for part: String in parts:
		if not part.is_valid_int():
			return false
		var value: int = part.to_int()
		if value < 0 or value > 255 or str(value) != part:
			return false
		octets.append(value)
	if octets[0] == 127 or octets[0] == 10:
		return true
	if octets[0] == 192 and octets[1] == 168:
		return true
	if octets[0] == 172 and octets[1] >= 16 and octets[1] <= 31:
		return true
	return false


func start_client(address: String, port: int = DEFAULT_PORT,
		bike_id: StringName = &"savanna_450", display_name: String = "Rider") -> Error:
	if not is_local_address(address):
		return ERR_INVALID_PARAMETER
	stop()
	var enet := ENetConnection.new()
	var err: Error = enet.create_host(1, NetProtocol.CHANNEL_COUNT)
	if err != OK:
		return err
	var peer: ENetPacketPeer = enet.connect_to_host(address, port, NetProtocol.CHANNEL_COUNT)
	if peer == null:
		enet.destroy()
		return ERR_CANT_CONNECT
	_enet = enet
	_server_peer = peer
	role = Role.CLIENT
	_elapsed = 0.0
	_local_tick = 0
	_start_usec = _now_usec()
	_last_ping_usec = _start_usec
	_has_clock = false
	_pending_bike = bike_id
	_pending_name = display_name
	return OK


func stop() -> void:
	if _server_peer != null:
		_server_peer.peer_disconnect_now(0)
		_server_peer = null
	for peer: ENetPacketPeer in _peer_to_enet.values():
		peer.peer_disconnect_now(0)
	_peer_to_enet.clear()
	_enet_to_peer.clear()
	if _enet != null:
		_enet.flush()
		_enet.destroy()
		_enet = null
	_buffers.clear()
	_peer_meta.clear()
	_peer_ghosted.clear()
	_peer_min_tick.clear()
	_ping_sent_ms.clear()
	_clear_respawn_pending()
	server = null
	local_peer_id = 0
	max_players = RelayServer.DEFAULT_MAX_PLAYERS
	role = Role.NONE
	_has_clock = false


func is_active() -> bool:
	return _enet != null and role != Role.NONE


func remote_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _buffers.keys():
		ids.append(id)
	ids.sort()
	return ids


func sample_peer(peer_id: int, render_tick: float) -> BikeState:
	var buffer: RemoteBikeBuffer = _buffers.get(peer_id, null)
	return buffer.sample(render_tick) if buffer != null else null


func is_peer_ghosted(peer_id: int) -> bool:
	return bool(_peer_ghosted.get(peer_id, false))


func peer_meta(peer_id: int) -> Dictionary:
	return (_peer_meta.get(peer_id, {}) as Dictionary).duplicate()


func pending_ping_count() -> int:
	return _ping_sent_ms.size()


func is_respawn_pending() -> bool:
	if not _respawn_pending:
		return false
	if _now_usec() >= _respawn_pending_until_usec:
		_clear_respawn_pending()
		return false
	return true


func send_state(state: BikeState) -> bool:
	if role != Role.CLIENT or _server_peer == null or local_peer_id == 0:
		return false
	if is_respawn_pending():
		return false
	return _send_to(_server_peer, NetProtocol.encode_state(state), NetProtocol.CHANNEL_UNRELIABLE, false)


func send_respawn(state: BikeState) -> bool:
	if role != Role.CLIENT or _server_peer == null or local_peer_id == 0:
		return false
	var sent: bool = _send_to(_server_peer, NetProtocol.encode_respawn(state), NetProtocol.CHANNEL_RELIABLE, true)
	if sent:
		_respawn_pending = true
		_respawn_pending_tick = state.tick
		_respawn_pending_until_usec = _now_usec() + RESPAWN_WAIT_USEC
	return sent


func send_ping() -> bool:
	if role != Role.CLIENT or _server_peer == null or local_peer_id == 0:
		return false
	var now_ms: int = _now_msec()
	_prune_pending_pings(now_ms)
	_ping_seq += 1
	_ping_sent_ms[_ping_seq] = now_ms
	_enforce_ping_cap()
	return _send_to(_server_peer, NetProtocol.encode_ping(_ping_seq, _local_tick),
		NetProtocol.CHANNEL_UNRELIABLE, false)


## Feeds one raw server packet through the client validation path without needing a socket.
func receive_server_packet(packet: PackedByteArray) -> void:
	_handle_client_packet(packet)


func estimated_server_tick() -> float:
	return float(_local_tick) + clock_offset_ticks


func bandwidth_report() -> Dictionary:
	if role == Role.HOST and server != null:
		return server.bandwidth_summary(_elapsed)
	var seconds: float = maxf(_elapsed, 0.001)
	return {
		&"bytes_sent": bytes_sent,
		&"bytes_received": bytes_received,
		&"bytes_sent_per_s": float(bytes_sent) / seconds,
		&"bytes_received_per_s": float(bytes_received) / seconds,
		&"rtt_ms": rtt_ms,
	}


func _process(delta: float) -> void:
	if is_active():
		poll(delta)


func poll(_delta: float) -> void:
	if not is_active():
		return
	_sync_clock()

	for _i: int in 64:
		var ev: Array = _enet.service(0)
		var ev_type: int = int(ev[0])
		if ev_type == ENetConnection.EVENT_NONE:
			break
		if ev_type == ENetConnection.EVENT_ERROR:
			break
		var peer: ENetPacketPeer = ev[1]
		if role == Role.HOST:
			_handle_host_event(ev_type, peer)
		else:
			_handle_client_event(ev_type, peer)

	if role == Role.HOST and server != null:
		server.step_to_tick(_local_tick)
		for pkt: Dictionary in server.drain_outbox():
			var target: ENetPacketPeer = _peer_to_enet.get(int(pkt[&"peer_id"]), null)
			if target != null:
				_send_to(target, pkt[&"data"], int(pkt[&"channel"]), bool(pkt[&"reliable"]))
		for kick_id: int in server.drain_kicks():
			var target: ENetPacketPeer = _peer_to_enet.get(kick_id, null)
			if target != null:
				target.peer_disconnect_later(0)
	elif role == Role.CLIENT and local_peer_id != 0:
		var now_usec: int = _now_usec()
		@warning_ignore("integer_division")
		_prune_pending_pings(now_usec / 1000)
		if now_usec - _last_ping_usec >= 1000000:
			_last_ping_usec = now_usec
			send_ping()
	_enet.flush()


func _now_usec() -> int:
	if _clock_fn.is_valid():
		return int(_clock_fn.call())
	return Time.get_ticks_usec()


func _now_msec() -> int:
	@warning_ignore("integer_division")
	return _now_usec() / 1000


func _sync_clock() -> void:
	var elapsed_usec: int = maxi(_now_usec() - _start_usec, 0)
	_elapsed = float(elapsed_usec) / 1000000.0
	@warning_ignore("integer_division")
	_local_tick = (elapsed_usec * tick_hz) / 1000000


func _exit_tree() -> void:
	stop()


func _handle_host_event(ev_type: int, peer: ENetPacketPeer) -> void:
	match ev_type:
		ENetConnection.EVENT_CONNECT:
			var id: int = server.add_peer()
			if id == 0:
				peer.peer_disconnect_now(0)
				return
			_peer_to_enet[id] = peer
			_enet_to_peer[peer] = id
		ENetConnection.EVENT_DISCONNECT:
			if _enet_to_peer.has(peer):
				var id: int = int(_enet_to_peer[peer])
				_enet_to_peer.erase(peer)
				_peer_to_enet.erase(id)
				server.remove_peer(id)
		ENetConnection.EVENT_RECEIVE:
			if _enet_to_peer.has(peer):
				var id: int = int(_enet_to_peer[peer])
				var packet: PackedByteArray = peer.get_packet()
				bytes_received += packet.size()
				server.receive_packet(id, packet)


func _handle_client_event(ev_type: int, peer: ENetPacketPeer) -> void:
	match ev_type:
		ENetConnection.EVENT_CONNECT:
			_send_to(peer, NetProtocol.encode_join(_pending_bike, _pending_name),
				NetProtocol.CHANNEL_RELIABLE, true)
		ENetConnection.EVENT_DISCONNECT:
			local_peer_id = 0
			_buffers.clear()
			_peer_meta.clear()
			_peer_ghosted.clear()
			_peer_min_tick.clear()
			_ping_sent_ms.clear()
			_clear_respawn_pending()
			disconnected.emit()
		ENetConnection.EVENT_RECEIVE:
			_handle_client_packet(peer.get_packet())


func _handle_client_packet(packet: PackedByteArray) -> void:
	bytes_received += packet.size()
	var msg: Dictionary = NetProtocol.decode(packet)
	if msg.is_empty():
		return
	var msg_type: int = int(msg[&"type"])
	if msg_type == NetProtocol.Type.WELCOME:
		if local_peer_id != 0:
			return
		local_peer_id = int(msg[&"peer_id"])
		send_hz = int(msg[&"send_hz"])
		tick_hz = int(msg[&"tick_hz"])
		max_players = clampi(int(msg[&"max_players"]), 1, 255)
		clock_offset_ticks = float(int(msg[&"server_tick"]) - _local_tick)
		_has_clock = true
		connected.emit(local_peer_id)
		return
	if local_peer_id == 0:
		return
	match msg_type:
		NetProtocol.Type.PEER_JOINED:
			var id: int = int(msg[&"peer_id"])
			if id == local_peer_id or _buffers.has(id):
				return
			if _buffers.size() >= maxi(max_players - 1, 0):
				return
			var bike_id: StringName = NetProtocol.sanitize_bike_id(msg[&"bike_id"])
			var display_name: String = NetProtocol.clean_name(msg[&"name"])
			if display_name.is_empty():
				display_name = "Rider %d" % id
			_buffers[id] = RemoteBikeBuffer.new()
			_peer_meta[id] = {&"bike_id": bike_id, &"name": display_name}
			_peer_ghosted[id] = false
			_peer_min_tick.erase(id)
			peer_joined.emit(id, bike_id, display_name)
		NetProtocol.Type.PEER_LEFT:
			var id: int = int(msg[&"peer_id"])
			if not _buffers.has(id):
				return
			_buffers.erase(id)
			_peer_meta.erase(id)
			_peer_ghosted.erase(id)
			_peer_min_tick.erase(id)
			peer_left.emit(id)
		NetProtocol.Type.PEER_STATE:
			var id: int = int(msg[&"peer_id"])
			if not _buffers.has(id):
				return
			var state: BikeState = msg[&"state"]
			var respawn_tick: int = int(_peer_min_tick.get(id, -1))
			if respawn_tick >= 0 and state.tick <= respawn_tick:
				return
			var buf: RemoteBikeBuffer = _buffers[id]
			var prev_newest: int = buf.newest_tick()
			buf.push(state)
			if buf.newest_tick() > prev_newest:
				var ghosted: bool = bool(msg[&"ghosted"])
				var was_ghosted: bool = bool(_peer_ghosted.get(id, false))
				_peer_ghosted[id] = ghosted
				if ghosted != was_ghosted:
					peer_ghosted_changed.emit(id, ghosted)
		NetProtocol.Type.PEER_RESPAWN:
			var id: int = int(msg[&"peer_id"])
			var state: BikeState = msg[&"state"]
			if id == local_peer_id:
				if _respawn_pending and state.tick >= _respawn_pending_tick:
					_clear_respawn_pending()
				return
			if not _buffers.has(id):
				return
			var prev_respawn: int = int(_peer_min_tick.get(id, -1))
			if prev_respawn >= 0 and state.tick <= prev_respawn:
				return
			_peer_min_tick[id] = state.tick
			var buf: RemoteBikeBuffer = _buffers[id]
			buf.clear()
			buf.push(state)
		NetProtocol.Type.REJECT:
			var rejected_tick: int = int(msg[&"rejected_tick"])
			if _respawn_pending and rejected_tick == _respawn_pending_tick:
				_clear_respawn_pending()
			state_rejected.emit(msg[&"reason"], rejected_tick, msg[&"state"])
		NetProtocol.Type.PONG:
			var now_ms: int = _now_msec()
			_prune_pending_pings(now_ms)
			var seq: int = int(msg[&"seq"])
			if _ping_sent_ms.has(seq):
				var sample_rtt: float = float(maxi(now_ms - int(_ping_sent_ms[seq]), 0))
				_ping_sent_ms.erase(seq)
				rtt_ms = sample_rtt if rtt_ms <= 0.0 else lerpf(rtt_ms, sample_rtt, 0.25)
				var one_way_ticks: float = (sample_rtt * 0.5) / 1000.0 * float(tick_hz)
				var sample_offset: float = float(int(msg[&"server_tick"])) + one_way_ticks - float(_local_tick)
				clock_offset_ticks = sample_offset if not _has_clock else lerpf(clock_offset_ticks, sample_offset, 0.2)
				_has_clock = true


func _clear_respawn_pending() -> void:
	_respawn_pending = false
	_respawn_pending_tick = -1
	_respawn_pending_until_usec = 0


func _prune_pending_pings(now_ms: int) -> void:
	var expired: Array[int] = []
	for seq: int in _ping_sent_ms.keys():
		var sent_ms: int = int(_ping_sent_ms[seq])
		var age_ms: int = now_ms - sent_ms
		if age_ms < 0 or age_ms > PING_TIMEOUT_MS:
			expired.append(seq)
	for seq: int in expired:
		_ping_sent_ms.erase(seq)


func _enforce_ping_cap() -> void:
	if _ping_sent_ms.size() <= MAX_PENDING_PINGS:
		return
	var seqs: Array[int] = []
	for seq: int in _ping_sent_ms.keys():
		seqs.append(seq)
	seqs.sort()
	var excess: int = seqs.size() - MAX_PENDING_PINGS
	for i: int in excess:
		_ping_sent_ms.erase(seqs[i])


func _send_to(peer: ENetPacketPeer, data: PackedByteArray, channel: int, reliable: bool) -> bool:
	var flags: int = ENetPacketPeer.FLAG_RELIABLE if reliable else ENetPacketPeer.FLAG_UNSEQUENCED
	var err: Error = peer.send(channel, data, flags)
	if err == OK:
		bytes_sent += data.size()
		return true
	return false
