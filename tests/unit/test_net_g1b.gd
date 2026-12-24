extends TestCase


func _state(tick: int, pos: Vector3, vel: Vector3 = Vector3.ZERO) -> BikeState:
	var s := BikeState.new()
	s.tick = tick
	s.position = pos
	s.linear_velocity = vel
	return s


func _start_host_on_free_port(host: ENetSession) -> int:
	for port: int in range(27420, 27460):
		if host.start_host(port, 4, 30, 0.0, "127.0.0.1") == OK:
			return port
	return 0


func test_enet_clock_follows_monotonic_time_not_clamped_delta() -> void:
	var host := ENetSession.new()
	var client := ENetSession.new()
	var port: int = _start_host_on_free_port(host)
	check(port > 0, "could not bind localhost ENet port")
	if port == 0:
		host.free()
		client.free()
		return
	check(client.start_client("127.0.0.1", port, &"savanna_450", "Test") == OK, "client start")
	host.poll(0.0)
	client.poll(0.0)
	var h0: float = host.estimated_server_tick()
	var c0: float = client.estimated_server_tick()
	# Simulate a 120 ms frame where Godot hands in a tiny/zero delta.
	OS.delay_msec(120)
	host.poll(0.0)
	client.poll(0.0)
	var h_adv: float = host.estimated_server_tick() - h0
	var c_adv: float = client.estimated_server_tick() - c0
	check(h_adv >= 10.0, "host clock ignored real elapsed time (delta=0): advanced %.2f ticks" % h_adv)
	check(c_adv >= 10.0, "client clock ignored real elapsed time (delta=0): advanced %.2f ticks" % c_adv)

	# Clamped large delta must not push the clock ahead of wall time either.
	var h1: float = host.estimated_server_tick()
	host.poll(5.0)
	var h_jump: float = host.estimated_server_tick() - h1
	check(h_jump < 60.0, "host clock jumped from delta instead of monotonic clock: +%.2f ticks" % h_jump)

	client.stop()
	host.stop()
	client.free()
	host.free()


func test_tick_ahead_has_no_strike_until_5s_continuous() -> void:
	var guard := ServerPeerGuard.new(1)
	var s0: BikeState = _state(1200, Vector3.ZERO)
	check(bool(guard.validate(s0, BikeStateCodec.encode(s0), 1200)[&"accepted"]), "initial state accepted")

	# 1 s hitch scenario: 20 frames of tick_ahead spanning ~0.7 s must drop without a single strike.
	for i: int in 20:
		var t: int = 1204 + i * 4
		var ahead: BikeState = _state(t + 120, Vector3.ZERO)
		var v: Dictionary = guard.validate(ahead, BikeStateCodec.encode(ahead), t)
		check(not bool(v[&"accepted"]) and v[&"reason"] == &"tick_ahead", "ahead dropped as tick_ahead")
		check(not bool(v[&"ghosted"]), "honest rider ghosted during short hitch at step %d" % i)
		check(not bool(v[&"should_kick"]), "honest rider kicked during short hitch at step %d" % i)
	check(guard.recent_strikes(1284) == 0, "short hitch caused %d strikes" % guard.recent_strikes(1284))

	# Sustained tick_ahead for 4.8 s: still 0 strikes.
	for step: int in range(1, 25):
		var t: int = 1204 + step * 24
		var ahead: BikeState = _state(t + 120, Vector3.ZERO)
		var v: Dictionary = guard.validate(ahead, BikeStateCodec.encode(ahead), t)
		check(not bool(v[&"accepted"]), "ahead rejected at step %d" % step)
		check(not bool(v[&"ghosted"]) and not bool(v[&"should_kick"]), "punished before 5 s at t=%d" % t)
	check(guard.recent_strikes(1204 + 24 * 24) == 0, "strikes given before 5 s continuous tick_ahead")

	# Pause for 2 s, then send tick_ahead again: streak must have reset.
	var after_pause: int = 1204 + 24 * 24 + 240
	var v_reset: Dictionary = guard.validate(
		_state(after_pause + 120, Vector3.ZERO),
		BikeStateCodec.encode(_state(after_pause + 120, Vector3.ZERO)),
		after_pause
	)
	check(not bool(v_reset[&"accepted"]) and guard.recent_strikes(after_pause) == 0,
		"tick_ahead streak did not reset after a pause")

	# Continuous tick_ahead past 5 s without pause MUST eventually strike, ghost, and kick.
	var start: int = after_pause
	var saw_ghost: bool = false
	var saw_kick: bool = false
	for step: int in 45:
		var t: int = start + step * 24
		var ahead: BikeState = _state(t + 120, Vector3.ZERO)
		var v: Dictionary = guard.validate(ahead, BikeStateCodec.encode(ahead), t)
		if bool(v[&"ghosted"]):
			saw_ghost = true
		if bool(v[&"should_kick"]):
			saw_kick = true
			break
	check(saw_ghost, "continuous >5 s tick_ahead was not ghosted")
	check(saw_kick, "continuous >5 s tick_ahead was not kicked")


func test_host_hitch_relay_server_keeps_honest_rider() -> void:
	var s := RelayServer.new(4, 30, 0.0)
	s.step_to_tick(1200)
	var id: int = s.add_peer()
	s.receive_packet(id, NetProtocol.encode_join(&"savanna_450", "Test"))
	var st := BikeState.new()
	st.rotation = Quaternion.IDENTITY
	for i: int in 60:
		s.step_to_tick(1200 + i * 4)
		st.tick = 1200 + i * 4
		s.receive_packet(id, NetProtocol.encode_state(st))
		s.drain_outbox()
	var base: int = s.server_tick
	for f: int in 20:
		s.step_to_tick(base + 8 + f * 2)
		st.tick = base + 120 + f * 2
		if f % 2 == 0:
			s.receive_packet(id, NetProtocol.encode_state(st))
	check(s.has_peer(id), "honest rider kicked after 1 s host hitch: %s" % [s.reject_counts])
	check(not s.peer_guard(id).is_ghosted(s.server_tick), "honest rider ghosted after 1 s host hitch")


func test_mobile_stalls_do_not_kick_and_real_flood_is_kicked_within_15s() -> void:
	var server := RelayServer.new(8, 30, 0.0)
	var peers: Array[int] = []
	var buffers: Array[Dictionary] = []
	for i: int in 4:
		var id: int = server.add_peer()
		peers.append(id)
		buffers.append({})
		server.receive_packet(id, NetProtocol.encode_join(&"savanna_450", "R%d" % i))
	for pkt: Dictionary in server.drain_outbox():
		var msg: Dictionary = NetProtocol.decode(pkt[&"data"])
		if int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_JOINED:
			var r_idx: int = peers.find(int(pkt[&"peer_id"]))
			var other_id: int = int(msg[&"peer_id"])
			if r_idx >= 0 and other_id != peers[r_idx]:
				buffers[r_idx][other_id] = RemoteBikeBuffer.new()

	var stall_durations: Array[int] = [1, 2, 4, 4] # seconds; rider 3 also tests 4 s staggered
	var queued: Array[Array] = [[], [], [], []]
	var stall_remaining: Array[int] = [0, 0, 0, 0]
	var stalls_done: Array[int] = [0, 0, 0, 0]
	var recover_wait: Array[int] = [0, 0, 0, 0]
	var check_at_tick: Array[int] = [-1, -1, -1, -1]
	var next_stall_start: Array[int] = [120, 120, 120, 240]

	var rider_state := func(i: int, t: int) -> BikeState:
		var sec: float = float(t) / 120.0
		var speed: float = 15.0 + float(i) * 1.5
		return _state(t, Vector3(float(i) * 4.0, 0.0, -speed * sec), Vector3(0.0, 0.0, -speed))

	# Run long enough for five 4 s stalls plus 0.5 s recovery windows.
	var total_ticks: int = 120 * 32
	for tick: int in total_ticks:
		server.step_to_tick(tick)
		if tick % 4 == 0:
			for i: int in 4:
				var pkt: PackedByteArray = NetProtocol.encode_state(rider_state.call(i, tick))
				if stall_remaining[i] > 0:
					queued[i].append(pkt)
				else:
					server.receive_packet(peers[i], pkt)

		for i: int in 4:
			if stall_remaining[i] > 0:
				stall_remaining[i] -= 1
				if stall_remaining[i] == 0:
					# Connection returns: deliver the entire stalled burst in one tick.
					for burst_pkt: PackedByteArray in queued[i]:
						server.receive_packet(peers[i], burst_pkt)
					queued[i].clear()
					stalls_done[i] += 1
					check_at_tick[i] = tick + 60 # 0.5 s recovery window
					recover_wait[i] = 120 # 1.0 s normal riding before next stall
			elif recover_wait[i] > 0:
				recover_wait[i] -= 1
			elif stalls_done[i] < 5 and tick >= next_stall_start[i]:
				stall_remaining[i] = stall_durations[i] * 120

		for out: Dictionary in server.drain_outbox():
			var r_idx: int = peers.find(int(out[&"peer_id"]))
			var msg: Dictionary = NetProtocol.decode(out[&"data"])
			if r_idx >= 0 and int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_STATE:
				var sid: int = int(msg[&"peer_id"])
				if buffers[r_idx].has(sid):
					(buffers[r_idx][sid] as RemoteBikeBuffer).push(msg[&"state"])

		for i: int in 4:
			if tick == check_at_tick[i]:
				check_at_tick[i] = -1
				check(server.has_peer(peers[i]), "rider %d kicked after stall #%d (%ds)" % [i, stalls_done[i], stall_durations[i]])
				if server.has_peer(peers[i]):
					check(not server.peer_guard(peers[i]).is_ghosted(tick),
						"rider %d ghosted after stall #%d (%ds)" % [i, stalls_done[i], stall_durations[i]])
				var observer_idx: int = (i + 1) % 4
				var buf: RemoteBikeBuffer = buffers[observer_idx].get(peers[i], null)
				if buf != null:
					var shown: BikeState = buf.sample(float(tick - 12))
					var truth: BikeState = rider_state.call(i, tick - 12)
					var err: float = shown.position.distance_to(truth.position)
					check(err < 0.25, "rider %d position error %.3f m 0.5 s after stall #%d (%ds)" % [
						i, err, stalls_done[i], stall_durations[i]])

	for i: int in 4:
		check(stalls_done[i] == 5, "rider %d only ran %d stalls" % [i, stalls_done[i]])
		check(server.has_peer(peers[i]), "rider %d missing at end of stall test" % i)
		if server.has_peer(peers[i]):
			check(not server.peer_guard(peers[i]).is_ghosted(server.server_tick), "rider %d ghosted at end" % i)

	# A real packet flood (150 pkt/s, 2.5x allowed 60/s) MUST be kicked within 15 s.
	var flood_srv := RelayServer.new(4, 30, 0.0)
	var flooder: int = flood_srv.add_peer()
	flood_srv.receive_packet(flooder, NetProtocol.encode_join(&"savanna_450", "Flooder"))
	flood_srv.drain_outbox()
	var kicked_at: int = -1
	for s_tick: int in range(1, 15 * 120 + 1):
		flood_srv.step_to_tick(s_tick)
		# 150 pkt/s = 5 packets every 4 ticks.
		if s_tick % 4 == 0:
			for p: int in 5:
				flood_srv.receive_packet(flooder, NetProtocol.encode_ping(s_tick * 10 + p, s_tick))
		flood_srv.drain_outbox()
		if not flood_srv.has_peer(flooder):
			kicked_at = s_tick
			break
	check(kicked_at > 0 and kicked_at <= 15 * 120,
		"real 150 pkt/s flooder was not kicked within 15 s (kicked_at=%d)" % kicked_at)

	# A real byte flood (malformed 512 B packets at ~20 KB/s, >2.5x allowed) MUST be kicked within 15 s.
	var bf_srv := RelayServer.new(4, 30, 0.0)
	var byte_flooder: int = bf_srv.add_peer()
	bf_srv.receive_packet(byte_flooder, NetProtocol.encode_join(&"savanna_450", "ByteFlooder"))
	bf_srv.drain_outbox()
	var junk := PackedByteArray()
	junk.resize(512)
	junk.fill(0xAA)
	var bf_kicked_at: int = -1
	for s_tick: int in range(1, 15 * 120 + 1):
		bf_srv.step_to_tick(s_tick)
		if s_tick % 3 == 0: # 40 pkt/s * 512 B = 20,480 B/s
			bf_srv.receive_packet(byte_flooder, junk)
		check(bf_srv.drain_outbox().is_empty(), "malformed byte flood received a reply")
		if not bf_srv.has_peer(byte_flooder):
			bf_kicked_at = s_tick
			break
	check(bf_kicked_at > 0 and bf_kicked_at <= 15 * 120,
		"real byte flooder was not kicked within 15 s (kicked_at=%d)" % bf_kicked_at)


func test_respawn_message_rules_and_observer_jump() -> void:
	# Framing and reliability checks.
	var r_state: BikeState = _state(120, Vector3(30.0, 1.0, -50.0))
	var r_pkt: PackedByteArray = NetProtocol.encode_respawn(r_state)
	check(NetProtocol.channel_for(NetProtocol.Type.RESPAWN) == NetProtocol.CHANNEL_RELIABLE, "RESPAWN must be reliable")
	check(NetProtocol.channel_for(NetProtocol.Type.PEER_RESPAWN) == NetProtocol.CHANNEL_RELIABLE, "PEER_RESPAWN must be reliable")
	var r_msg: Dictionary = NetProtocol.decode(r_pkt)
	check(int(r_msg.get(&"type", 0)) == NetProtocol.Type.RESPAWN, "RESPAWN decode type")
	var pr_pkt: PackedByteArray = NetProtocol.encode_peer_respawn(2, r_state)
	var pr_msg: Dictionary = NetProtocol.decode(pr_pkt)
	check(int(pr_msg.get(&"type", 0)) == NetProtocol.Type.PEER_RESPAWN and int(pr_msg.get(&"peer_id", 0)) == 2,
		"PEER_RESPAWN decode")

	# Server validation.
	var server := RelayServer.new(4, 30, 0.0)
	var rider: int = server.add_peer()
	var watcher: int = server.add_peer()
	server.receive_packet(rider, NetProtocol.encode_join(&"savanna_450", "Rider"))
	server.receive_packet(watcher, NetProtocol.encode_join(&"nyati_650", "Watcher"))
	server.drain_outbox()

	# Respawn before any state is rejected as teleport.
	server.step_to_tick(10)
	server.receive_packet(rider, NetProtocol.encode_respawn(_state(10, Vector3(5.0, 0.0, 0.0))))
	check(int(server.reject_counts.get(&"teleport", 0)) == 1, "respawn without prior state must be teleport")
	server.drain_outbox()

	# Fast moving (not crashed) rider cannot respawn 20 m away.
	server.step_to_tick(20)
	server.receive_packet(rider, NetProtocol.encode_state(_state(20, Vector3.ZERO, Vector3(0.0, 0.0, -15.0))))
	server.step_to_tick(30)
	server.receive_packet(rider, NetProtocol.encode_respawn(_state(30, Vector3(20.0, 0.0, 0.0))))
	check(int(server.reject_counts.get(&"teleport", 0)) == 2, "fast moving respawn must be teleport")
	server.drain_outbox()

	# Crashed rider trying to jump > 60 m is rejected as teleport.
	server.step_to_tick(40)
	var crashed: BikeState = _state(40, Vector3(0.0, 0.0, -2.5), Vector3.ZERO)
	crashed.crashed = true
	server.receive_packet(rider, NetProtocol.encode_state(crashed))
	server.step_to_tick(50)
	server.receive_packet(rider, NetProtocol.encode_respawn(_state(50, Vector3(65.0, 0.0, -2.5))))
	check(int(server.reject_counts.get(&"teleport", 0)) == 3, ">60 m respawn must be teleport")
	server.drain_outbox()

	# Crashed rider respawning 35 m back is accepted, resets anchor, and notifies watcher reliably.
	server.step_to_tick(60)
	var back_pos := Vector3(35.0, 0.0, -2.5)
	server.receive_packet(rider, NetProtocol.encode_respawn(_state(60, back_pos)))
	var saw_peer_respawn: bool = false
	var peer_respawn_reliable: bool = false
	var peer_respawn_pkt := PackedByteArray()
	for out: Dictionary in server.drain_outbox():
		if int(out[&"peer_id"]) == watcher:
			var m: Dictionary = NetProtocol.decode(out[&"data"])
			if int(m.get(&"type", 0)) == NetProtocol.Type.PEER_RESPAWN and int(m.get(&"peer_id", 0)) == rider:
				saw_peer_respawn = true
				peer_respawn_reliable = bool(out[&"reliable"])
				peer_respawn_pkt = out[&"data"]
	check(saw_peer_respawn and peer_respawn_reliable, "watcher did not get reliable PEER_RESPAWN")
	check(server.peer_guard(rider).last_state.position.distance_to(back_pos) < 0.01, "server anchor did not reset")

	# Normal riding from the new anchor succeeds without teleport.
	server.step_to_tick(64)
	server.receive_packet(rider, NetProtocol.encode_state(_state(64, back_pos + Vector3(0.0, 0.0, -0.02), Vector3(0.0, 0.0, -0.6))))
	check(server.peer_guard(rider).last_state.position.distance_to(back_pos + Vector3(0.0, 0.0, -0.02)) < 0.01,
		"post-respawn normal STATE was rejected")

	# Second respawn within 2 s (at rest) is rejected as teleport.
	server.step_to_tick(70)
	server.receive_packet(rider, NetProtocol.encode_state(_state(70, back_pos + Vector3(0.0, 0.0, -0.3), Vector3(0.5, 0.0, 0.0))))
	server.step_to_tick(200) # only 140 ticks (1.17 s) since tick 60
	server.receive_packet(rider, NetProtocol.encode_respawn(_state(200, back_pos + Vector3(15.0, 0.0, 0.0))))
	check(int(server.reject_counts.get(&"teleport", 0)) == 4, "respawn within 2 s cooldown must be teleport")

	# Almost-at-rest rider after 2 s cooldown IS allowed to respawn <= 60 m away.
	server.step_to_tick(310) # 250 ticks (> 2 s) since tick 60
	var rest_state: BikeState = _state(310, back_pos + Vector3(0.0, 0.0, -0.3), Vector3(0.8, 0.0, 0.0))
	server.receive_packet(rider, NetProtocol.encode_state(rest_state))
	server.step_to_tick(314)
	var second_pos: Vector3 = back_pos + Vector3(20.0, 0.0, 0.0)
	server.receive_packet(rider, NetProtocol.encode_respawn(_state(314, second_pos)))
	check(server.peer_guard(rider).last_state.position.distance_to(second_pos) < 0.01,
		"at-rest respawn after 2 s cooldown was rejected")

	# Spoofed PEER_RESPAWN from client must be rejected.
	server.receive_packet(rider, NetProtocol.encode_peer_respawn(watcher, _state(320, Vector3(999.0, 0.0, 0.0))))
	check(int(server.reject_counts.get(&"unknown", 0)) >= 1, "spoofed PEER_RESPAWN was not rejected")

	# Client clears buffer on PEER_RESPAWN and jumps immediately instead of sliding.
	var client := ENetSession.new()
	client.receive_server_packet(NetProtocol.encode_welcome(watcher, 50, 30, 120, 4))
	client.receive_server_packet(NetProtocol.encode_peer_joined(rider, &"savanna_450", "Rider"))
	client.receive_server_packet(NetProtocol.encode_peer_state(rider, _state(50, Vector3.ZERO)))
	client.receive_server_packet(NetProtocol.encode_peer_state(rider, _state(54, Vector3(0.0, 0.0, -1.0))))
	client.receive_server_packet(peer_respawn_pkt)
	var sampled: BikeState = client.sample_peer(rider, 48.0) # even behind respawn tick
	check(sampled != null and sampled.position.distance_to(back_pos) < 0.01,
		"client slid instead of jumping on PEER_RESPAWN: %s" % [sampled.position if sampled != null else Vector3.INF])
	client.free()


func test_outbox_reserves_room_for_reliable_and_scales_with_players() -> void:
	# 1) Unreliable states may not starve reliable PEER_JOINED / WELCOME messages.
	var srv := RelayServer.new(16, 30, 0.0)
	var ids: Array[int] = []
	for i: int in 14:
		var id: int = srv.add_peer()
		ids.append(id)
		srv.receive_packet(id, NetProtocol.encode_join(&"savanna_450", "R%d" % i))
	srv.drain_outbox()

	# Saturate unreliable broadcasts without draining.
	for t: int in range(4, 400, 4):
		srv.step_to_tick(t)
		for i: int in ids.size():
			srv.receive_packet(ids[i], NetProtocol.encode_state(_state(t, Vector3(float(i) * 3.0, 0.0, -float(t) * 0.05))))
	var drops_before_join: int = srv.packets_dropped
	check(drops_before_join > 0, "expected unreliable saturation drops before join")

	var newcomer: int = srv.add_peer()
	srv.receive_packet(newcomer, NetProtocol.encode_join(&"nyati_650", "Newcomer"))
	check(srv.packets_dropped == drops_before_join, "reliable join packets were dropped due to unreliable flood")
	var saw_welcome: bool = false
	var joined_notices: int = 0
	for out: Dictionary in srv.drain_outbox():
		var m: Dictionary = NetProtocol.decode(out[&"data"])
		var t: int = int(m.get(&"type", 0))
		if int(out[&"peer_id"]) == newcomer and t == NetProtocol.Type.WELCOME:
			saw_welcome = true
		if t == NetProtocol.Type.PEER_JOINED and int(m.get(&"peer_id", 0)) == newcomer:
			joined_notices += 1
	check(saw_welcome, "newcomer did not get WELCOME after unreliable saturation")
	check(joined_notices == ids.size(), "expected %d PEER_JOINED notices, got %d" % [ids.size(), joined_notices])

	# 2) Caps scale for 255 riders with 31 nearby each (255 * 31 = 7905 PEER_STATE packets in one tick).
	var big := RelayServer.new(255, 30, 0.0)
	var big_ids: Array[int] = []
	for i: int in 255:
		var id: int = big.add_peer()
		big_ids.append(id)
		big.receive_packet(id, NetProtocol.encode_join(&"savanna_450", "B%d" % i))
		big.drain_outbox()
	big.step_to_tick(4)
	for i: int in big_ids.size():
		big.receive_packet(big_ids[i], NetProtocol.encode_state(_state(4, Vector3(float(i) * 2.0, 0.0, 0.0))))
	big.step_to_tick(8)
	var expected_states: int = 255 * 31
	check(big.packets_dropped == 0, "255-player single tick dropped %d packets" % big.packets_dropped)
	check(big.outbox_size() == expected_states,
		"expected %d outbox packets for 255x31 tick, got %d" % [expected_states, big.outbox_size()])
	big.drain_outbox()

	# 3) If a peer's reliable outbox truly overflows, that peer MUST be disconnected (never silently drop reliable).
	var tiny := RelayServer.new(4, 30, 0.0)
	var victim: int = tiny.add_peer()
	tiny.receive_packet(victim, NetProtocol.encode_join(&"savanna_450", "Victim"))
	tiny.drain_outbox()
	var kicked: bool = false
	for i: int in 400:
		if not tiny.has_peer(victim):
			kicked = true
			break
		var churn: int = tiny.add_peer()
		if churn > 0:
			tiny.receive_packet(churn, NetProtocol.encode_join(&"savanna_450", "C%d" % i))
			tiny.remove_peer(churn)
	check(kicked and not tiny.has_peer(victim), "peer whose reliable outbox overflowed stayed connected")
	check(tiny.drain_kicks().has(victim), "overflowed peer missing from kicks list")


func test_ghosted_flag_ignores_late_and_duplicate_packets() -> void:
	var client := ENetSession.new()
	var changes: Array[bool] = []
	client.peer_ghosted_changed.connect(func(_id: int, g: bool) -> void: changes.append(g))
	client.receive_server_packet(NetProtocol.encode_welcome(1, 200, 30, 120, 4))
	client.receive_server_packet(NetProtocol.encode_peer_joined(2, &"savanna_450", "Kamau"))

	# Newer state marks peer ghosted.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(200, Vector3.ZERO), true))
	check(client.is_peer_ghosted(2), "peer should be ghosted from tick 200")
	check(changes == [true], "expected [true], got %s" % [changes])

	# Late packet with ghosted=false must NOT clear ghosted.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(180, Vector3.ZERO), false))
	check(client.is_peer_ghosted(2), "late packet at tick 180 overwrote ghosted flag")
	check(changes == [true], "late packet emitted peer_ghosted_changed: %s" % [changes])

	# Duplicate tick packet with ghosted=false must NOT clear ghosted.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(200, Vector3.ZERO), false))
	check(client.is_peer_ghosted(2), "duplicate packet at tick 200 overwrote ghosted flag")
	check(changes == [true], "duplicate packet emitted peer_ghosted_changed: %s" % [changes])

	# Newer packet with ghosted=false MUST clear ghosted.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(204, Vector3.ZERO), false))
	check(not client.is_peer_ghosted(2), "newer packet at tick 204 did not clear ghosted flag")
	check(changes == [true, false], "expected [true, false], got %s" % [changes])

	# Late packet with ghosted=true must NOT re-ghost.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(190, Vector3.ZERO), true))
	check(not client.is_peer_ghosted(2), "late packet at tick 190 re-ghosted peer")
	check(changes == [true, false], "late packet re-emitted peer_ghosted_changed: %s" % [changes])
	client.free()


func test_local_demo_is_excluded_from_exports() -> void:
	check(not FileAccess.file_exists("res://net/local_demo.gd"), "local_demo.gd is still in shipped net/ folder")
	check(FileAccess.file_exists("res://tests/online/local_demo.gd"), "local_demo.gd missing from tests/online/")
	var cfg := ConfigFile.new()
	check(cfg.load("res://export_presets.cfg") == OK, "failed to load export_presets.cfg")
	var presets: int = 0
	for section: String in cfg.get_sections():
		if section.begins_with("preset.") and not section.ends_with(".options"):
			presets += 1
			var filter: String = String(cfg.get_value(section, "exclude_filter", ""))
			var patterns: PackedStringArray = filter.split(",")
			var excludes_tests: bool = false
			for pat: String in patterns:
				if pat.strip_edges() == "tests/*":
					excludes_tests = true
			check(excludes_tests, "export preset %s does not exclude tests/*" % section)
	check(presets >= 2, "expected at least Windows and Linux export presets")





