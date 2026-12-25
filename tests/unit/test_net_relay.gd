extends TestCase

const DT: float = 1.0 / 120.0


func _state(tick: int, pos: Vector3, vel: Vector3 = Vector3.ZERO) -> BikeState:
	var s := BikeState.new()
	s.tick = tick
	s.position = pos
	s.linear_velocity = vel
	return s


## Smooth curving motion along a trail, unique per rider index.
func _rider_truth(index: int, seconds: float) -> BikeState:
	var speed: float = 20.0 + index * 2.5
	var lane_offset: float = (index - 1.5) * 3.0
	var z: float = -speed * seconds
	var x: float = lane_offset + sin(seconds * 0.6 + index) * 4.0
	var vx: float = cos(seconds * 0.6 + index) * 4.0 * 0.6
	var vz: float = -speed
	var yaw: float = atan2(-vx, -vz)
	var s := BikeState.new()
	s.tick = roundi(seconds * 120.0)
	s.position = Vector3(x, 0.0, z)
	s.linear_velocity = Vector3(vx, 0.0, vz)
	s.rotation = Quaternion(Vector3.UP, yaw)
	s.angular_velocity = Vector3(0.0, -sin(seconds * 0.6 + index) * 0.04, 0.0)
	s.rpm = 5500.0 + index * 400.0
	s.gear = 3
	s.throttle = 0.8
	return s


func test_guard_clock_rate_limit_and_strikes() -> void:
	var guard := ServerPeerGuard.new(1)
	var s0: BikeState = _state(100, Vector3.ZERO, Vector3(10, 0, 0))
	var r0: Dictionary = guard.validate(s0, BikeStateCodec.encode(s0), 100)
	check(bool(r0[&"accepted"]), "initial state accepted")

	# Clock ahead by more than tolerance must be rejected.
	var ahead: BikeState = _state(100 + ServerPeerGuard.MAX_AHEAD_TICKS + 10, Vector3(2, 0, 0), Vector3(10, 0, 0))
	var ra: Dictionary = guard.validate(ahead, BikeStateCodec.encode(ahead), 100)
	check(not bool(ra[&"accepted"]) and ra[&"reason"] == &"tick_ahead", "tick_ahead: %s" % ra[&"reason"])

	# Replayed / older tick rejected.
	var replay: BikeState = _state(100, Vector3.ZERO, Vector3(10, 0, 0))
	var rr: Dictionary = guard.validate(replay, BikeStateCodec.encode(replay), 104)
	check(not bool(rr[&"accepted"]) and rr[&"reason"] == &"bad_tick", "bad_tick: %s" % rr[&"reason"])

	# Very stale tick rejected.
	var stale: BikeState = _state(105, Vector3.ZERO, Vector3(10, 0, 0))
	var rs: Dictionary = guard.validate(stale, BikeStateCodec.encode(stale), 1000)
	check(not bool(rs[&"accepted"]) and rs[&"reason"] == &"tick_behind", "tick_behind: %s" % rs[&"reason"])

	# Teleport increments strike counter (one strike per 1 s run) and triggers ghosting at GHOST_STRIKES, kick at KICK_STRIKES.
	var kick_guard := ServerPeerGuard.new(2)
	var base: BikeState = _state(100, Vector3.ZERO, Vector3.ZERO)
	kick_guard.validate(base, BikeStateCodec.encode(base), 100)
	var saw_ghost: bool = false
	var saw_kick: bool = false
	for i: int in ServerPeerGuard.KICK_STRIKES:
		var t: int = 104 + i * (ServerPeerGuard.TELEPORT_STRIKE_WINDOW_TICKS + 1)
		var cheat: BikeState = _state(t, Vector3(500.0, 0.0, 0.0), Vector3.ZERO)
		var verdict: Dictionary = kick_guard.validate(cheat, BikeStateCodec.encode(cheat), t)
		check(not bool(verdict[&"accepted"]), "cheat %d accepted" % i)
		if bool(verdict[&"ghosted"]):
			saw_ghost = true
		if bool(verdict[&"should_kick"]):
			saw_kick = true
	check(saw_ghost, "repeat offender was not ghosted")
	check(saw_kick, "severe offender was not flagged for kick")

	# Packet flood hits rate limit without counting as a physics cheat.
	var flood_guard := ServerPeerGuard.new(3)
	var limited: int = 0
	for i: int in 30:
		var f: BikeState = _state(100 + i, Vector3(0.05 * i, 0.0, 0.0), Vector3(6.0, 0.0, 0.0))
		var verdict: Dictionary = flood_guard.validate(f, BikeStateCodec.encode(f), 130)
		if not bool(verdict[&"accepted"]) and verdict[&"reason"] == &"rate_limited":
			limited += 1
	check(limited > 0, "rate limiter allowed 30 packets in one tick")


func test_four_players_at_150ms_rtt_and_2pct_loss() -> void:
	var server := RelayServer.new(8, 30, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var names: Array[String] = ["Wanjiku", "Kamau", "Achieng", "Kiptoo"]
	var peers: Array[int] = []
	var buffers: Array[Dictionary] = [] # peer_index -> {other_peer_id -> RemoteBikeBuffer}
	for i: int in 4:
		var id: int = server.add_peer()
		check(id > 0, "peer %d allocated" % i)
		peers.append(id)
		buffers.append({})
		server.receive_packet(id, NetProtocol.encode_join(&"savanna_450", names[i]))
	for msg: Dictionary in server.drain_outbox():
		var decoded: Dictionary = NetProtocol.decode(msg[&"data"])
		if int(decoded.get(&"type", 0)) == NetProtocol.Type.PEER_JOINED:
			var recipient_idx: int = peers.find(int(msg[&"peer_id"]))
			var other_id: int = int(decoded[&"peer_id"])
			if recipient_idx >= 0 and other_id != peers[recipient_idx]:
				buffers[recipient_idx][other_id] = RemoteBikeBuffer.new()

	# Virtual network: in-flight [delivery_tick, to_server, peer_id, packet].
	var inflight: Array[Array] = []
	var duration_ticks: int = 120 * 60
	var worst_pos_error: float = 0.0
	var worst_rot_error: float = 0.0

	for tick: int in duration_ticks:
		# Clients send at 30 Hz (every 4 physics ticks) with 75 +/- 20 ms one-way delay (150 ms RTT) and 2% loss.
		if tick % 4 == 0:
			for i: int in 4:
				if rng.randf() < 0.02:
					continue
				var delay_ticks: int = roundi(rng.randf_range(0.055, 0.095) * 120.0)
				var pkt: PackedByteArray = NetProtocol.encode_state(_rider_truth(i, float(tick) * DT))
				inflight.append([tick + delay_ticks, true, peers[i], pkt])

		# Deliver arrived packets.
		var remaining: Array[Array] = []
		for item: Array in inflight:
			if int(item[0]) <= tick:
				if bool(item[1]):
					server.receive_packet(int(item[2]), item[3])
				else:
					var recipient_idx: int = peers.find(int(item[2]))
					var decoded: Dictionary = NetProtocol.decode(item[3])
					if recipient_idx >= 0 and int(decoded.get(&"type", 0)) == NetProtocol.Type.PEER_STATE:
						var sender_id: int = int(decoded[&"peer_id"])
						if not buffers[recipient_idx].has(sender_id):
							buffers[recipient_idx][sender_id] = RemoteBikeBuffer.new()
						(buffers[recipient_idx][sender_id] as RemoteBikeBuffer).push(decoded[&"state"])
			else:
				remaining.append(item)
		inflight = remaining

		# Server ticks and broadcasts at 30 Hz; apply downstream 75 +/- 20 ms delay and 2% loss.
		server.step_to_tick(tick)
		for out: Dictionary in server.drain_outbox():
			if not bool(out[&"reliable"]) and rng.randf() < 0.02:
				continue
			var delay_ticks: int = roundi(rng.randf_range(0.055, 0.095) * 120.0)
			inflight.append([tick + delay_ticks, false, int(out[&"peer_id"]), out[&"data"]])

		# Sample every second after initial buffer warmup (rendered 300 ms behind: 150 ms RTT + buffer).
		if tick >= 120 * 2 and tick % 12 == 0:
			var render_tick: float = float(tick - 36)
			for viewer: int in 4:
				for other: int in 4:
					if viewer == other:
						continue
					var buf: RemoteBikeBuffer = buffers[viewer].get(peers[other], null)
					check(buf != null, "viewer %d missing buffer for %d" % [viewer, other])
					var shown: BikeState = buf.sample(render_tick)
					var truth: BikeState = _rider_truth(other, render_tick * DT)
					worst_pos_error = maxf(worst_pos_error, shown.position.distance_to(truth.position))
					worst_rot_error = maxf(worst_rot_error, shown.rotation.angle_to(truth.rotation))

	var bw: Dictionary = server.bandwidth_summary(60.0)
	var counts: Dictionary = bw[&"reject_counts"]
	var cheat_rejects: int = 0
	for reason: StringName in counts.keys():
		if reason != &"bad_tick":
			cheat_rejects += int(counts[reason])
	var reordered: int = int(counts.get(&"bad_tick", 0))
	print("     4p 150ms/2%%: max pos err %.3f m, max rot err %.2f deg, %.2f KB/s out per player, reordered %d, cheats %d" % [
		worst_pos_error, rad_to_deg(worst_rot_error), float(bw[&"kb_out_per_player_per_s"]),
		reordered, cheat_rejects])
	check(worst_pos_error < 0.25, "4p max pos error %.3f m" % worst_pos_error)
	check(rad_to_deg(worst_rot_error) < 2.0, "4p max rot error %.2f deg" % rad_to_deg(worst_rot_error))
	check(cheat_rejects == 0, "honest 4p race flagged %d cheat packets: %s" % [cheat_rejects, counts])
	check(float(bw[&"kb_out_per_player_per_s"]) < 6.0, "4p bandwidth unexpectedly high: %.2f KB/s" % float(bw[&"kb_out_per_player_per_s"]))


func test_relay_blocks_cheats_and_spoofed_server_messages() -> void:
	var server := RelayServer.new(4, 30, 0.0)
	var honest: int = server.add_peer()
	var cheater: int = server.add_peer()
	server.receive_packet(honest, NetProtocol.encode_join(&"savanna_450", "Honest"))
	server.receive_packet(cheater, NetProtocol.encode_join(&"savanna_450", "Cheater"))
	server.drain_outbox()

	server.step_to_tick(100)
	server.receive_packet(honest, NetProtocol.encode_state(_state(100, Vector3(0, 0, 0), Vector3(10, 0, 0))))
	server.receive_packet(cheater, NetProtocol.encode_state(_state(100, Vector3(2, 0, 0), Vector3(10, 0, 0))))
	server.step_to_tick(104)
	server.drain_outbox()

	# Cheater sends a teleport and a spoofed PEER_LEFT packet.
	server.receive_packet(cheater, NetProtocol.encode_state(_state(104, Vector3(900, 0, 0), Vector3(10, 0, 0))))
	server.receive_packet(cheater, NetProtocol.encode_peer_left(honest))
	server.step_to_tick(108)
	var outbox: Array[Dictionary] = server.drain_outbox()
	var saw_reject: bool = false
	for out: Dictionary in outbox:
		var msg: Dictionary = NetProtocol.decode(out[&"data"])
		var t: int = int(msg.get(&"type", 0))
		if int(out[&"peer_id"]) == cheater and t == NetProtocol.Type.REJECT:
			saw_reject = true
			check(msg[&"reason"] == &"teleport", "wrong reject reason: %s" % msg[&"reason"])
		if int(out[&"peer_id"]) == honest and t == NetProtocol.Type.PEER_STATE:
			var pos: Vector3 = (msg[&"state"] as BikeState).position
			check(pos.x < 50.0, "cheater teleport leaked to honest peer: %s" % pos)
		check(t != NetProtocol.Type.PEER_LEFT, "spoofed PEER_LEFT was broadcast")
	check(saw_reject, "cheater did not receive REJECT")
	check(server.has_peer(honest), "honest peer was removed by spoof")


func test_interest_radius_and_disconnect_notify() -> void:
	var server := RelayServer.new(8, 30, 100.0)
	var a: int = server.add_peer()
	var near_peer: int = server.add_peer()
	var far_peer: int = server.add_peer()
	for id: int in [a, near_peer, far_peer]:
		server.receive_packet(id, NetProtocol.encode_join(&"savanna_450", "R%d" % id))
	server.drain_outbox()

	server.step_to_tick(100)
	server.receive_packet(a, NetProtocol.encode_state(_state(100, Vector3(0, 0, 0))))
	server.receive_packet(near_peer, NetProtocol.encode_state(_state(100, Vector3(50, 0, 0))))
	server.receive_packet(far_peer, NetProtocol.encode_state(_state(100, Vector3(500, 0, 0))))
	server.step_to_tick(104)

	var received_for_a: Array[int] = []
	for out: Dictionary in server.drain_outbox():
		if int(out[&"peer_id"]) == a:
			var msg: Dictionary = NetProtocol.decode(out[&"data"])
			if int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_STATE:
				received_for_a.append(int(msg[&"peer_id"]))
	check(received_for_a.has(near_peer), "near peer missing")
	check(not received_for_a.has(far_peer), "far peer leaked past interest radius")

	server.remove_peer(near_peer)
	var notified: int = 0
	for out: Dictionary in server.drain_outbox():
		var msg: Dictionary = NetProtocol.decode(out[&"data"])
		if int(msg.get(&"type", 0)) == NetProtocol.Type.PEER_LEFT and int(msg[&"peer_id"]) == near_peer:
			notified += 1
	check(notified == 2, "expected 2 PEER_LEFT notices, got %d" % notified)


func test_add_peer_skips_occupied_id_on_wraparound() -> void:
	var server := RelayServer.new(4, 30, 0.0)
	var first: int = server.add_peer()
	check(first == 1, "first peer id")
	server.receive_packet(first, NetProtocol.encode_join(&"savanna_450", "Alice"))
	server._next_peer_id = first
	var second: int = server.add_peer()
	check(second != first and second > 0, "wraparound collided with active peer id %d" % first)
	check(server.peer_info(first).get(&"name", "") == "Alice", "active peer was overwritten")
