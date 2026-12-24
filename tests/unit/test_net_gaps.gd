extends TestCase


func _state(tick: int, pos: Vector3, vel: Vector3 = Vector3.ZERO) -> BikeState:
	var s := BikeState.new()
	s.tick = tick
	s.position = pos
	s.linear_velocity = vel
	return s


func _raw_join(bike: String, raw_name: PackedByteArray) -> PackedByteArray:
	var bike_bytes: PackedByteArray = bike.to_ascii_buffer()
	var data := PackedByteArray()
	data.resize(4 + bike_bytes.size() + raw_name.size())
	data.encode_u8(0, NetProtocol.VERSION)
	data.encode_u8(1, NetProtocol.Type.JOIN)
	data.encode_u8(2, bike_bytes.size())
	data.encode_u8(3, raw_name.size())
	for i: int in bike_bytes.size():
		data[4 + i] = bike_bytes[i]
	for i: int in raw_name.size():
		data[4 + bike_bytes.size() + i] = raw_name[i]
	return data


func test_unified_budget_drops_silently_and_kicks_flooders() -> void:
	var server := RelayServer.new(4, 30, 0.0)
	var flooder: int = server.add_peer()
	server.receive_packet(flooder, NetProtocol.encode_join(&"savanna_450", "Flooder"))
	server.drain_outbox()

	# Burst of PING packets past burst cap: surplus dropped quietly without kicking.
	var pongs: int = 0
	for i: int in 80:
		server.receive_packet(flooder, NetProtocol.encode_ping(i, i))
	for pkt: Dictionary in server.drain_outbox():
		var msg: Dictionary = NetProtocol.decode(pkt[&"data"])
		if int(msg.get(&"type", 0)) == NetProtocol.Type.PONG:
			pongs += 1
	check(pongs < 30, "flooder received %d PONGs for 80 rapid PINGs" % pongs)
	# Sustained flood past the 10 s window limit kicks the flooder.
	for i: int in RelayServer.FLOOD_KICK_PACKETS:
		if not server.has_peer(flooder):
			break
		server.receive_packet(flooder, NetProtocol.encode_ping(100 + i, i))
	server.drain_outbox()
	check(not server.has_peer(flooder), "PING flooder was not kicked")
	check(server.drain_kicks().has(flooder), "flooder missing from kicks list")

	# Flood malformed oversized packets: byte budget drops silently and sustained flood kicks.
	var junk_peer: int = server.add_peer()
	var big_junk := PackedByteArray()
	big_junk.resize(512)
	big_junk.fill(0xAA)
	var needed_junk: int = ceili(float(RelayServer.FLOOD_KICK_BYTES) / 512.0) + 1
	for i: int in needed_junk:
		if not server.has_peer(junk_peer):
			break
		server.receive_packet(junk_peer, big_junk)
	check(server.drain_outbox().is_empty(), "malformed flood produced replies")
	check(not server.has_peer(junk_peer), "malformed byte flooder was not kicked")
	check(server.drain_kicks().has(junk_peer), "malformed flooder missing from kicks list")


func test_reject_rate_cap_and_outbox_cap() -> void:
	var server := RelayServer.new(4, 30, 0.0)
	var bad: int = server.add_peer()
	server.receive_packet(bad, NetProtocol.encode_join(&"savanna_450", "Cheater"))
	server.drain_outbox()

	# Send 25 bad tick_ahead packets across 1 second from one peer: REJECTs must stay within burst + 1 s rate.
	# Burst alone (same tick) must never exceed REJECT_TOKENS_MAX.
	var first_bad: int = bad
	var rejects_by_peer: Dictionary[int, int] = {}
	var tick: int = 0
	for i: int in 25:
		tick += 4
		server.step_to_tick(tick)
		var ahead: BikeState = _state(tick + 1000, Vector3.ZERO)
		server.receive_packet(bad, NetProtocol.encode_state(ahead))
	for pkt: Dictionary in server.drain_outbox():
		var msg: Dictionary = NetProtocol.decode(pkt[&"data"])
		if int(msg.get(&"type", 0)) == NetProtocol.Type.REJECT:
			var pid: int = int(pkt[&"peer_id"])
			rejects_by_peer[pid] = int(rejects_by_peer.get(pid, 0)) + 1
	var max_in_one_s: int = int(ServerPeerGuard.REJECT_TOKENS_MAX + ServerPeerGuard.MAX_REJECTS_PER_SECOND)
	check(int(rejects_by_peer.get(first_bad, 0)) <= max_in_one_s,
		"expected first peer REJECTs <= %d in 1 s, got %d" % [max_in_one_s, int(rejects_by_peer.get(first_bad, 0))])

	var burst_bad: int = server.add_peer()
	server.receive_packet(burst_bad, NetProtocol.encode_join(&"savanna_450", "BurstCheater"))
	server.drain_outbox()
	for i: int in 15:
		server.receive_packet(burst_bad, NetProtocol.encode_state(_state(tick + 1000, Vector3.ZERO)))
	var burst_rejects: int = 0
	for pkt: Dictionary in server.drain_outbox():
		var msg: Dictionary = NetProtocol.decode(pkt[&"data"])
		if int(pkt[&"peer_id"]) == burst_bad and int(msg.get(&"type", 0)) == NetProtocol.Type.REJECT:
			burst_rejects += 1
	check(burst_rejects <= int(ServerPeerGuard.REJECT_TOKENS_MAX),
		"expected burst REJECTs <= %d, got %d" % [int(ServerPeerGuard.REJECT_TOKENS_MAX), burst_rejects])

	# Never drain outbox while broadcasting many ticks to 16 peers: hard cap must hold.
	var busy := RelayServer.new(16, 30, 0.0)
	var ids: Array[int] = []
	for i: int in 16:
		var id: int = busy.add_peer()
		ids.append(id)
		busy.receive_packet(id, NetProtocol.encode_join(&"savanna_450", "R%d" % i))
	for t: int in range(4, 400, 4):
		busy.step_to_tick(t)
		for i: int in ids.size():
			busy.receive_packet(ids[i], NetProtocol.encode_state(_state(t, Vector3(float(i) * 4.0, 0.0, -float(t) * 0.1))))
	check(busy.outbox_size() <= RelayServer.MAX_OUTBOX_PACKETS,
		"outbox packet cap exceeded: %d" % busy.outbox_size())
	check(busy.outbox_bytes() <= RelayServer.MAX_OUTBOX_BYTES,
		"outbox byte cap exceeded: %d" % busy.outbox_bytes())
	check(busy.packets_dropped > 0, "expected packets_dropped > 0 when outbox stays undrained")


func test_unjoined_and_idle_timeouts() -> void:
	var server := RelayServer.new(4, 30, 0.0)
	var lurker: int = server.add_peer()
	var active: int = server.add_peer()
	var idle: int = server.add_peer()
	server.receive_packet(active, NetProtocol.encode_join(&"savanna_450", "Active"))
	server.receive_packet(idle, NetProtocol.encode_join(&"savanna_450", "Idle"))
	server.drain_outbox()

	# Lurker sends PINGs without JOIN; must still be disconnected at 5 s.
	for t: int in range(120, 120 * 6, 120):
		server.step_to_tick(t)
		if server.has_peer(lurker):
			server.receive_packet(lurker, NetProtocol.encode_ping(t, t))
		server.receive_packet(active, NetProtocol.encode_ping(t, t))
		server.drain_outbox()
	check(not server.has_peer(lurker), "unjoined peer sending PING survived 5 s timeout")
	check(server.has_peer(active), "active joined peer was wrongly dropped")
	check(server.has_peer(idle), "idle joined peer dropped before 10 s")

	# Idle peer sends only duplicate JOINs (invalid for idle refresh); must be dropped at 10 s.
	for t: int in range(120 * 6, 120 * 11, 120):
		server.step_to_tick(t)
		server.receive_packet(active, NetProtocol.encode_ping(t, t))
		if server.has_peer(idle):
			server.receive_packet(idle, NetProtocol.encode_join(&"nyati_650", "StillIdle"))
	check(not server.has_peer(idle), "idle peer survived 10 s timeout")
	check(server.has_peer(active), "active peer dropped at 10 s despite valid PINGs")
	var saw_left: bool = false
	for pkt: Dictionary in server.drain_outbox():
		var msg: Dictionary = NetProtocol.decode(pkt[&"data"])
		if int(pkt[&"peer_id"]) == active and int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_LEFT \
				and int(msg.get(&"peer_id", 0)) == idle:
			saw_left = true
	check(saw_left, "active peer was not sent PEER_LEFT for timed-out idle peer")


func test_second_join_is_ignored() -> void:
	var server := RelayServer.new(4, 30, 0.0)
	var a: int = server.add_peer()
	var b: int = server.add_peer()
	server.receive_packet(a, NetProtocol.encode_join(&"nyati_650", "Wanjiku"))
	server.receive_packet(b, NetProtocol.encode_join(&"savanna_450", "Kamau"))
	server.drain_outbox()

	server.receive_packet(a, NetProtocol.encode_join(&"duma_450", "Impostor"))
	check(server.drain_outbox().is_empty(), "second JOIN produced packets")
	var info: Dictionary = server.peer_info(a)
	check(info[&"bike_id"] == &"nyati_650", "second JOIN changed bike_id")
	check(info[&"name"] == "Wanjiku", "second JOIN changed name")


func test_bike_id_and_name_sanitization() -> void:
	check(NetProtocol.sanitize_bike_id(&"nyati_650") == &"nyati_650", "known bike preserved")
	check(NetProtocol.sanitize_bike_id(&"not_a_real_bike") == NetProtocol.DEFAULT_BIKE_ID, "unknown bike fallback")
	check(NetProtocol.sanitize_bike_id(&"") == NetProtocol.DEFAULT_BIKE_ID, "empty bike fallback")

	var dirty_name: String = "<b>\u202E[r]Ng'ang'a\n{x}\\  Mwangi</b>\u200F"
	var raw_pkt: PackedByteArray = _raw_join("fake_bike_999", dirty_name.to_utf8_buffer())
	var msg: Dictionary = NetProtocol.decode(raw_pkt)
	check(not msg.is_empty(), "raw dirty join rejected unexpectedly")
	var cleaned: String = msg.get(&"name", "")
	check(cleaned == "brNg'ang'ax Mwangi/b", "control/bidi/markup remained: '%s'" % cleaned)
	check(not cleaned.contains("\n") and not cleaned.contains("[") and not cleaned.contains("<")
		and not cleaned.contains("\u202E") and not cleaned.contains("\u200F"), "unsafe char survived")

	var invalid_utf8: PackedByteArray = PackedByteArray([0xFF, 0xFE, 0x80])
	check(NetProtocol.decode(_raw_join("savanna_450", invalid_utf8)).is_empty(), "invalid UTF-8 accepted")

	var server := RelayServer.new(4, 30, 0.0)
	var p: int = server.add_peer()
	server.receive_packet(p, raw_pkt)
	check(server.peer_info(p)[&"bike_id"] == NetProtocol.DEFAULT_BIKE_ID, "server accepted unknown bike id")


func test_ghosted_flag_is_broadcast_and_received() -> void:
	var server := RelayServer.new(4, 30, 0.0)
	var honest: int = server.add_peer()
	var cheater: int = server.add_peer()
	server.receive_packet(honest, NetProtocol.encode_join(&"savanna_450", "Honest"))
	server.receive_packet(cheater, NetProtocol.encode_join(&"savanna_450", "Cheater"))
	server.drain_outbox()

	server.step_to_tick(100)
	server.receive_packet(honest, NetProtocol.encode_state(_state(100, Vector3.ZERO)))
	server.receive_packet(cheater, NetProtocol.encode_state(_state(100, Vector3(2.0, 0.0, 0.0))))
	server.step_to_tick(104)
	server.drain_outbox()

	# Three teleport strikes (spaced past the 1 s run window) trigger ghosting without sending any new valid state.
	var last_t: int = 108
	for i: int in ServerPeerGuard.GHOST_STRIKES:
		var t: int = 108 + i * (ServerPeerGuard.TELEPORT_STRIKE_WINDOW_TICKS + 1)
		last_t = t
		server.step_to_tick(t)
		server.receive_packet(cheater, NetProtocol.encode_state(_state(t, Vector3(500.0, 0.0, 0.0))))
	server.step_to_tick(last_t + 12)
	var saw_ghost_flag: bool = false
	for pkt: Dictionary in server.drain_outbox():
		if int(pkt[&"peer_id"]) == honest:
			var msg: Dictionary = NetProtocol.decode(pkt[&"data"])
			if int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_STATE \
					and int(msg.get(&"peer_id", 0)) == cheater and bool(msg.get(&"ghosted", false)):
				saw_ghost_flag = true
	check(saw_ghost_flag, "honest peer did not receive ghosted=true flag in PEER_STATE")


func test_client_hardening_against_untrusted_server() -> void:
	var client := ENetSession.new()
	var joined: Array[int] = []
	var ghost_changes: Array[bool] = []
	client.peer_joined.connect(func(id: int, _b: StringName, _n: String) -> void: joined.append(id))
	client.peer_ghosted_changed.connect(func(_id: int, g: bool) -> void: ghost_changes.append(g))

	# Pre-WELCOME messages must be ignored.
	client.receive_server_packet(NetProtocol.encode_peer_joined(2, &"savanna_450", "Early"))
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(10, Vector3.ZERO)))
	check(client.remote_peer_ids().is_empty(), "client accepted peers before WELCOME")

	# WELCOME sets peer id 1 and max_players 2 (at most 1 remote peer).
	client.receive_server_packet(NetProtocol.encode_welcome(1, 100, 30, 120, 2))
	check(client.local_peer_id == 1, "client welcome peer id")
	# Duplicate WELCOME must be ignored.
	client.receive_server_packet(NetProtocol.encode_welcome(99, 99999, 10, 60, 16))
	check(client.local_peer_id == 1 and client.max_players == 2, "client accepted duplicate WELCOME")

	# Unannounced peer state must be ignored.
	client.receive_server_packet(NetProtocol.encode_peer_state(5, _state(100, Vector3(1, 0, 0))))
	check(client.remote_peer_ids().is_empty(), "client created buffer for unannounced peer")

	# Self PEER_JOINED ignored, first valid remote accepted, extra past max_players rejected.
	client.receive_server_packet(NetProtocol.encode_peer_joined(1, &"savanna_450", "Self"))
	client.receive_server_packet(NetProtocol.encode_peer_joined(2, &"unknown_bike", "<b>Achieng</b>"))
	client.receive_server_packet(NetProtocol.encode_peer_joined(3, &"nyati_650", "Overflow"))
	check(client.remote_peer_ids() == [2], "client violated max_players bound: %s" % [client.remote_peer_ids()])
	check(client.peer_meta(2)[&"bike_id"] == NetProtocol.DEFAULT_BIKE_ID, "client kept unknown bike id")

	# Ghosted flag propagates and emits signal.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(104, Vector3(3, 0, 0)), true))
	check(client.is_peer_ghosted(2), "client did not record ghosted=true")
	check(ghost_changes == [true], "peer_ghosted_changed did not fire")

	# Unanswered pings are bounded and expired.
	client._ping_sent_ms[1] = Time.get_ticks_msec() - (ENetSession.PING_TIMEOUT_MS + 1000)
	client._prune_pending_pings(Time.get_ticks_msec())
	check(client.pending_ping_count() == 0, "expired unanswered ping was not pruned")
	for i: int in 40:
		client._ping_sent_ms[10 + i] = Time.get_ticks_msec()
	client._enforce_ping_cap()
	check(client.pending_ping_count() <= ENetSession.MAX_PENDING_PINGS,
		"pending ping count exceeded cap: %d" % client.pending_ping_count())
	client.free()


func test_fuzz_20000_random_and_mutated_packets_server_and_client() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var server := RelayServer.new(8, 30, 0.0)
	var observer: int = server.add_peer()
	server.receive_packet(observer, NetProtocol.encode_join(&"savanna_450", "Observer"))
	var fuzz_peer: int = server.add_peer()
	server.receive_packet(fuzz_peer, NetProtocol.encode_join(&"nyati_650", "Fuzzer"))
	server.drain_outbox()

	var client := ENetSession.new()
	client.receive_server_packet(NetProtocol.encode_welcome(1, 100, 30, 120, 4))
	client.receive_server_packet(NetProtocol.encode_peer_joined(2, &"savanna_450", "Friend"))

	var seeds: Array[PackedByteArray] = [
		NetProtocol.encode_join(&"savanna_450", "Wanjiku"),
		NetProtocol.encode_welcome(2, 500, 30, 120, 8),
		NetProtocol.encode_peer_joined(3, &"nyati_650", "Kamau"),
		NetProtocol.encode_peer_left(3),
		NetProtocol.encode_state(_state(120, Vector3(1, 2, -3), Vector3(0, 0, -10))),
		NetProtocol.encode_peer_state(2, _state(120, Vector3(1, 2, -3), Vector3(0, 0, -10)), true),
		NetProtocol.encode_reject(&"teleport", 120, _state(116, Vector3.ZERO)),
		NetProtocol.encode_ping(7, 120),
		NetProtocol.encode_pong(7, 120, 125),
		NetProtocol.encode_respawn(_state(120, Vector3(1, 2, -3), Vector3.ZERO)),
		NetProtocol.encode_peer_respawn(2, _state(120, Vector3(1, 2, -3), Vector3.ZERO)),
	]

	var tick: int = 120
	for i: int in 20000:
		var pkt: PackedByteArray
		if i % 2 == 0:
			var length: int = rng.randi_range(0, 160)
			pkt = PackedByteArray()
			pkt.resize(length)
			for b: int in length:
				pkt[b] = rng.randi_range(0, 255)
		else:
			pkt = seeds[rng.randi_range(0, seeds.size() - 1)].duplicate()
			var flips: int = rng.randi_range(1, 3)
			for _f: int in flips:
				if not pkt.is_empty():
					var idx: int = rng.randi_range(0, pkt.size() - 1)
					pkt[idx] = pkt[idx] ^ rng.randi_range(1, 255)
			var cut_mode: int = rng.randi_range(0, 5)
			if cut_mode == 0 and pkt.size() > 1:
				pkt = pkt.slice(0, rng.randi_range(0, pkt.size() - 1))
			elif cut_mode == 1:
				pkt.append(rng.randi_range(0, 255))

		# Keep peer alive periodically so most packets actually hit decode/guard paths.
		if i % 20 == 0:
			tick += 4
			server.step_to_tick(tick)
			server.drain_outbox()
			server.drain_kicks()
			if not server.has_peer(observer):
				observer = server.add_peer()
				if observer > 0:
					server.receive_packet(observer, NetProtocol.encode_join(&"savanna_450", "Observer"))
			if not server.has_peer(fuzz_peer):
				fuzz_peer = server.add_peer()
				if fuzz_peer > 0:
					server.receive_packet(fuzz_peer, NetProtocol.encode_join(&"nyati_650", "Fuzzer"))
		if i % 200 == 0 and server.has_peer(observer):
			server.receive_packet(observer, NetProtocol.encode_ping(i, tick))

		server.receive_packet(fuzz_peer, pkt)
		client.receive_server_packet(pkt)

	check(server.peer_count() <= server.max_players, "server peer count exceeded max_players")
	check(server.outbox_size() <= RelayServer.MAX_OUTBOX_PACKETS, "server outbox grew unbounded")
	check(server.outbox_bytes() <= RelayServer.MAX_OUTBOX_BYTES, "server outbox bytes grew unbounded")
	check(server.reject_counts.size() <= 16, "server reject_counts grew unbounded: %d" % server.reject_counts.size())
	check(client.remote_peer_ids().size() <= client.max_players - 1, "client peers grew past max_players")
	check(client.pending_ping_count() <= ENetSession.MAX_PENDING_PINGS, "client pending pings grew unbounded")
	client.free()
