extends TestCase


func _state(tick: int, pos: Vector3, vel: Vector3 = Vector3.ZERO) -> BikeState:
	var s := BikeState.new()
	s.tick = tick
	s.position = pos
	s.linear_velocity = vel
	return s


func _start_host_on_free_port(host: ENetSession, max_p: int = 4) -> int:
	for port: int in range(27460, 27500):
		if host.start_host(port, max_p, 30, 0.0, "127.0.0.1") == OK:
			return port
	return 0


func test_delayed_respawn_05s_does_not_ghost_or_kick_rider() -> void:
	# 1) Server side: even if an uncooperative client sends 30 Hz STATE from the new spot
	# while RESPAWN is delayed 0.5 s (60 ticks), the run of teleports counts as one strike.
	var server := RelayServer.new(4, 30, 0.0)
	var rider: int = server.add_peer()
	var watcher: int = server.add_peer()
	server.receive_packet(rider, NetProtocol.encode_join(&"savanna_450", "Rider"))
	server.receive_packet(watcher, NetProtocol.encode_join(&"nyati_650", "Watcher"))
	server.drain_outbox()

	var crashed: BikeState = _state(120, Vector3.ZERO, Vector3.ZERO)
	crashed.crashed = true
	server.step_to_tick(120)
	server.receive_packet(rider, NetProtocol.encode_state(crashed))
	server.drain_outbox()

	var respawn_pos := Vector3(35.0, 0.0, 0.0)
	var respawn_state: BikeState = _state(124, respawn_pos, Vector3.ZERO)
	var delayed_respawn: PackedByteArray = NetProtocol.encode_respawn(respawn_state)

	# Hold delayed_respawn for 0.5 s while 15 new-position STATE packets arrive (30 Hz).
	for i: int in 15:
		var t: int = 128 + i * 4
		server.step_to_tick(t)
		server.receive_packet(rider, NetProtocol.encode_state(_state(t, respawn_pos + Vector3(0.0, 0.0, -0.05 * i))))
		server.drain_outbox()

	check(server.has_peer(rider), "rider kicked during 0.5 s delayed respawn")
	if server.has_peer(rider):
		var g: ServerPeerGuard = server.peer_guard(rider)
		check(not g.is_ghosted(server.server_tick), "rider ghosted during 0.5 s delayed respawn")
		check(g.recent_strikes(server.server_tick) == 1,
			"expected 1 strike for 0.5 s run of teleports, got %d" % g.recent_strikes(server.server_tick))

	# Deliver the delayed RESPAWN 0.5 s late (tick 184).
	server.step_to_tick(184)
	server.receive_packet(rider, delayed_respawn)
	var saw_rider_confirm: bool = false
	var saw_watcher_respawn: bool = false
	for out: Dictionary in server.drain_outbox():
		var msg: Dictionary = NetProtocol.decode(out[&"data"])
		if int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_RESPAWN and int(msg.get(&"peer_id", 0)) == rider:
			if int(out[&"peer_id"]) == rider:
				saw_rider_confirm = true
			elif int(out[&"peer_id"]) == watcher:
				saw_watcher_respawn = true
	check(saw_rider_confirm, "server did not send PEER_RESPAWN confirmation back to respawning rider")
	check(saw_watcher_respawn, "server did not broadcast PEER_RESPAWN to watcher")
	if server.has_peer(rider):
		check(server.peer_guard(rider).last_state.position.distance_to(respawn_pos) < 0.01,
			"server anchor did not reset after delayed respawn")

	# Normal riding after the delayed respawn succeeds with no new strikes.
	server.step_to_tick(188)
	server.receive_packet(rider, NetProtocol.encode_state(_state(188, respawn_pos + Vector3(0.0, 0.0, -0.5), Vector3(0.0, 0.0, -1.0))))
	if server.has_peer(rider):
		check(server.peer_guard(rider).recent_strikes(188) == 1, "post-respawn state added a strike")

	# A sustained teleport cheater over >10 s must still be ghosted and kicked.
	var cheater: int = server.add_peer()
	server.receive_packet(cheater, NetProtocol.encode_join(&"savanna_450", "Cheater"))
	server.step_to_tick(200)
	server.receive_packet(cheater, NetProtocol.encode_state(_state(200, Vector3.ZERO)))
	server.drain_outbox()
	var saw_ghost: bool = false
	var kicked_at: int = -1
	for i: int in range(1, 360):
		var t: int = 200 + i * 4
		server.step_to_tick(t)
		server.receive_packet(cheater, NetProtocol.encode_state(_state(t, Vector3(500.0, 0.0, 0.0))))
		server.drain_outbox()
		if not server.has_peer(cheater):
			kicked_at = t
			break
		if server.peer_guard(cheater).is_ghosted(t):
			saw_ghost = true
	check(saw_ghost, "sustained teleport cheater was never ghosted")
	check(kicked_at > 0 and kicked_at <= 200 + 120 * 11,
		"sustained teleport cheater was not kicked promptly (kicked_at=%d)" % kicked_at)


func test_client_holds_state_until_respawn_confirmed_or_1s() -> void:
	var host := ENetSession.new()
	var client := ENetSession.new()
	var clock_usec: Array[int] = [0]
	var get_clock := func() -> int: return clock_usec[0]
	host.set_clock_fn(get_clock)
	client.set_clock_fn(get_clock)
	tree.root.add_child(host)
	tree.root.add_child(client)
	host.set_process(false)
	client.set_process(false)

	var port: int = _start_host_on_free_port(host)
	check(port > 0, "could not bind localhost ENet port")
	if port == 0:
		host.queue_free()
		client.queue_free()
		return

	check(client.start_client("127.0.0.1", port, &"savanna_450", "Rider") == OK, "client start")
	var dt_usec: int = 16667
	for _i: int in 60:
		clock_usec[0] += dt_usec
		host.poll(0.016667)
		client.poll(0.016667)
		if client.local_peer_id > 0:
			break
		await tree.process_frame
	check(client.local_peer_id > 0, "client did not connect")

	if client.local_peer_id > 0:
		# Send a crashed state so the server accepts the respawn.
		var t0: int = int(client.estimated_server_tick())
		var crashed: BikeState = _state(t0, Vector3.ZERO, Vector3.ZERO)
		crashed.crashed = true
		check(client.send_state(crashed), "initial crashed STATE should send")
		for _i: int in 10:
			clock_usec[0] += dt_usec
			host.poll(0.016667)
			client.poll(0.016667)
			await tree.process_frame

		# Send RESPAWN: client must refuse STATE until confirmed (or 1 s elapses).
		var t_respawn: int = int(client.estimated_server_tick())
		var back_pos := Vector3(25.0, 0.0, 0.0)
		check(client.send_respawn(_state(t_respawn, back_pos, Vector3.ZERO)), "send_respawn failed")
		var bytes_before: int = client.bytes_sent
		check(not client.send_state(_state(t_respawn + 4, back_pos)),
			"client sent STATE immediately while awaiting respawn confirmation")
		check(client.bytes_sent == bytes_before, "blocked STATE still wrote bytes")

		# Still blocked at 0.5 s if confirmation has not been processed yet.
		clock_usec[0] += 500000
		check(not client.send_state(_state(t_respawn + 60, back_pos)),
			"client stopped waiting at 0.5 s before confirmation")

		# After host receives RESPAWN and sends PEER_RESPAWN confirmation back, client resumes STATE.
		var confirmed: bool = false
		for _i: int in 20:
			clock_usec[0] += dt_usec
			host.poll(0.016667)
			client.poll(0.016667)
			if client.send_state(_state(int(client.estimated_server_tick()), back_pos)):
				confirmed = true
				break
			await tree.process_frame
		check(confirmed, "client did not resume STATE after server confirmed RESPAWN")

		# If confirmation never arrives, client resumes STATE after at most 1 s.
		var t2: int = int(client.estimated_server_tick())
		check(client.send_respawn(_state(t2, back_pos, Vector3.ZERO)), "second send_respawn failed")
		clock_usec[0] += 900000
		check(not client.send_state(_state(t2 + 108, back_pos)),
			"client gave up waiting before 1 s elapsed")
		clock_usec[0] += 150000 # total 1.05 s
		check(client.send_state(_state(t2 + 126, back_pos)),
			"client stayed stuck waiting for respawn past 1 s")

	client.stop()
	host.stop()
	client.queue_free()
	host.queue_free()
	await tree.process_frame


func test_pre_respawn_peer_state_after_peer_respawn_is_dropped_by_tick() -> void:
	var client := ENetSession.new()
	var ghost_changes: Array[bool] = []
	client.peer_ghosted_changed.connect(func(_id: int, g: bool) -> void: ghost_changes.append(g))
	client.receive_server_packet(NetProtocol.encode_welcome(1, 200, 30, 120, 4))
	client.receive_server_packet(NetProtocol.encode_peer_joined(2, &"savanna_450", "Kamau"))

	var old_pos := Vector3(0.0, 0.0, -5.0)
	var respawn_pos := Vector3(40.0, 0.0, -10.0)
	var after_pos := Vector3(40.0, 0.0, -12.0)

	# Rider moves before respawn, then respawns at tick 200.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(180, Vector3.ZERO)))
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(192, old_pos)))
	client.receive_server_packet(NetProtocol.encode_peer_respawn(2, _state(200, respawn_pos)))

	# Pre-respawn STATE packets arriving late after PEER_RESPAWN must be dropped by tick.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(196, old_pos), true))
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(200, old_pos), true))

	var at_196: BikeState = client.sample_peer(2, 196.0)
	check(at_196 != null and at_196.position.distance_to(respawn_pos) < 0.01,
		"pre-respawn STATE at tick 196 leaked into buffer after PEER_RESPAWN: %s" % [at_196.position if at_196 != null else Vector3.INF])
	var at_198: BikeState = client.sample_peer(2, 198.0)
	check(at_198 != null and at_198.position.distance_to(respawn_pos) < 0.01,
		"sample interpolated toward pre-respawn STATE after PEER_RESPAWN: %s" % [at_198.position if at_198 != null else Vector3.INF])
	check(not client.is_peer_ghosted(2) and ghost_changes.is_empty(),
		"stale pre-respawn STATE changed ghosted flag: %s" % [ghost_changes])

	# Post-respawn STATE at tick 204 must be accepted normally.
	client.receive_server_packet(NetProtocol.encode_peer_state(2, _state(204, after_pos), false))
	var at_204: BikeState = client.sample_peer(2, 204.0)
	check(at_204 != null and at_204.position.distance_to(after_pos) < 0.01,
		"post-respawn STATE at tick 204 was wrongly dropped")

	# A stale PEER_RESPAWN from before tick 200 must also be ignored.
	client.receive_server_packet(NetProtocol.encode_peer_respawn(2, _state(190, old_pos)))
	var after_stale_respawn: BikeState = client.sample_peer(2, 204.0)
	check(after_stale_respawn != null and after_stale_respawn.position.distance_to(after_pos) < 0.01,
		"stale PEER_RESPAWN overwrote newer respawn state")
	client.free()


func test_same_frame_batch_joins_16_and_64() -> void:
	for count: int in [16, 64]:
		var server := RelayServer.new(count, 30, 0.0)
		var ids: Array[int] = []
		var long_bike: StringName = &"savanna_450_long_variant_1234567"
		for i: int in count:
			var id: int = server.add_peer()
			check(id > 0, "failed to allocate peer %d/%d" % [i, count])
			ids.append(id)
			var long_name: String = "Rider_%02d_Mwangi_Kamau_Ochieng_Kiptoo" % i
			server.receive_packet(id, NetProtocol.encode_join(long_bike, long_name))

		check(server.peer_count() == count,
			"%d same-frame joins: only %d peers left connected" % [count, server.peer_count()])
		check(server.packets_dropped == 0,
			"%d same-frame joins: dropped %d reliable packets" % [count, server.packets_dropped])
		check(server.drain_kicks().is_empty(),
			"%d same-frame joins: disconnected joining peers" % count)

		var welcomes: Dictionary[int, int] = {}
		var joined_seen: Dictionary[int, Dictionary] = {}
		for out: Dictionary in server.drain_outbox():
			var recipient: int = int(out[&"peer_id"])
			var msg: Dictionary = NetProtocol.decode(out[&"data"])
			var msg_type: int = int(msg.get(&"type", 0))
			if msg_type == NetProtocol.Type.WELCOME:
				welcomes[recipient] = int(welcomes.get(recipient, 0)) + 1
			elif msg_type == NetProtocol.Type.PEER_JOINED:
				if not joined_seen.has(recipient):
					joined_seen[recipient] = {}
				(joined_seen[recipient] as Dictionary)[int(msg[&"peer_id"])] = true

		for id: int in ids:
			check(int(welcomes.get(id, 0)) == 1,
				"%d same-frame joins: peer %d got %d WELCOMEs" % [count, id, int(welcomes.get(id, 0))])
			var seen_count: int = (joined_seen.get(id, {}) as Dictionary).size()
			check(seen_count == count - 1,
				"%d same-frame joins: peer %d saw %d/%d other riders" % [count, id, seen_count, count - 1])

	# Also verify the reliable reserve itself holds N*(N) packets even when unreliable slots are full,
	# and that a peer with a pending REJECT/RESPAWN during a 64-player join is not disconnected.
	var sat := RelayServer.new(64, 30, 0.0)
	check(sat.max_outbox_reliable_packets >= 64 * 64,
		"reliable reserve %d is too small for 64 same-frame joins (need >= %d)" % [
			sat.max_outbox_reliable_packets, 64 * 64])
	check(sat.max_peer_reliable_packets > 64,
		"per-peer reliable reserve %d leaves no headroom during 64-join burst" % sat.max_peer_reliable_packets)
	var seed_ids: Array[int] = []
	for i: int in 16:
		var id: int = sat.add_peer()
		seed_ids.append(id)
		sat.receive_packet(id, NetProtocol.encode_join(&"savanna_450_long_variant_1234567", "Seed_%02d" % i))
	sat.drain_outbox()
	# Trigger one REJECT on seed_ids[0] so it will need 64 + 1 reliable packets in the same burst.
	var tick: int = 0
	sat.step_to_tick(4)
	sat.receive_packet(seed_ids[0], NetProtocol.encode_state(_state(4, Vector3.ZERO)))
	sat.receive_packet(seed_ids[0], NetProtocol.encode_state(_state(8, Vector3(500.0, 0.0, 0.0))))
	# Fill all 16 seed peers' unreliable queues with PONGs (16 * 124 = 1,984 unreliable packets).
	for _i: int in 200:
		tick += 4
		sat.step_to_tick(tick)
		for sid: int in seed_ids:
			sat.receive_packet(sid, NetProtocol.encode_ping(tick, tick))
	var drops_before: int = sat.packets_dropped
	check(drops_before > 0, "expected seed peers' unreliable outbox to saturate before batch join")
	for i: int in 48:
		var id: int = sat.add_peer()
		sat.receive_packet(id, NetProtocol.encode_join(&"savanna_450_long_variant_1234567",
			"R%02d_Achieng_Wanjiku_Otieno_Barasa" % i))
	check(sat.peer_count() == 64,
		"saturated 64-join: only %d/64 peers connected" % sat.peer_count())
	check(sat.packets_dropped == drops_before,
		"saturated 64-join: dropped %d reliable packets" % (sat.packets_dropped - drops_before))
	check(sat.drain_kicks().is_empty(), "saturated 64-join: kicked peers")
	var seed_saw: Dictionary = {}
	for out: Dictionary in sat.drain_outbox():
		if int(out[&"peer_id"]) == seed_ids[0]:
			var msg: Dictionary = NetProtocol.decode(out[&"data"])
			if int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_JOINED:
				seed_saw[int(msg[&"peer_id"])] = true
	check(seed_saw.size() == 48,
		"saturated 64-join: seed peer saw %d/48 joining riders" % seed_saw.size())
