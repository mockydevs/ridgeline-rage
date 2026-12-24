extends TestCase


func _sample_state(tick: int, pos: Vector3) -> BikeState:
	var s := BikeState.new()
	s.tick = tick
	s.position = pos
	s.rotation = Quaternion(Vector3.UP, 0.35)
	s.linear_velocity = Vector3(12.0, 0.5, -18.0)
	s.angular_velocity = Vector3(0.1, 0.4, -0.2)
	s.steer = -0.25
	s.front_compression = 0.09
	s.rear_compression = 0.11
	s.front_wheel_speed = 55.0
	s.rear_wheel_speed = 58.0
	s.rpm = 6200.0
	s.gear = 3
	s.throttle = 0.75
	s.crashed = false
	return s


func test_all_message_types_round_trip() -> void:
	var join_pkt: PackedByteArray = NetProtocol.encode_join(&"nyati_650", "Wanjiku Mwangi")
	var join_msg: Dictionary = NetProtocol.decode(join_pkt)
	check(int(join_msg.get(&"type", 0)) == NetProtocol.Type.JOIN, "join type")
	check(join_msg.get(&"bike_id", &"") == &"nyati_650", "join bike_id")
	check(join_msg.get(&"name", "") == "Wanjiku Mwangi", "join name")

	var welcome_pkt: PackedByteArray = NetProtocol.encode_welcome(7, 123456, 30, 120, 16)
	var welcome_msg: Dictionary = NetProtocol.decode(welcome_pkt)
	check(int(welcome_msg.get(&"type", 0)) == NetProtocol.Type.WELCOME, "welcome type")
	check(int(welcome_msg.get(&"peer_id", 0)) == 7, "welcome peer_id")
	check(int(welcome_msg.get(&"server_tick", 0)) == 123456, "welcome server_tick")
	check(int(welcome_msg.get(&"send_hz", 0)) == 30, "welcome send_hz")
	check(int(welcome_msg.get(&"tick_hz", 0)) == 120, "welcome tick_hz")
	check(int(welcome_msg.get(&"max_players", 0)) == 16, "welcome max_players")

	var joined_pkt: PackedByteArray = NetProtocol.encode_peer_joined(3, &"savanna_450", "Achieng")
	var joined_msg: Dictionary = NetProtocol.decode(joined_pkt)
	check(int(joined_msg.get(&"type", 0)) == NetProtocol.Type.PEER_JOINED, "peer_joined type")
	check(int(joined_msg.get(&"peer_id", 0)) == 3, "peer_joined peer_id")
	check(joined_msg.get(&"bike_id", &"") == &"savanna_450", "peer_joined bike_id")
	check(joined_msg.get(&"name", "") == "Achieng", "peer_joined name")

	var left_pkt: PackedByteArray = NetProtocol.encode_peer_left(3)
	var left_msg: Dictionary = NetProtocol.decode(left_pkt)
	check(int(left_msg.get(&"type", 0)) == NetProtocol.Type.PEER_LEFT, "peer_left type")
	check(int(left_msg.get(&"peer_id", 0)) == 3, "peer_left peer_id")

	var state: BikeState = _sample_state(420, Vector3(120.5, 42.25, -800.75))
	var state_pkt: PackedByteArray = NetProtocol.encode_state(state)
	var state_msg: Dictionary = NetProtocol.decode(state_pkt)
	check(int(state_msg.get(&"type", 0)) == NetProtocol.Type.STATE, "state type")
	var back: BikeState = state_msg.get(&"state", null)
	check(back != null and back.tick == 420 and back.position.distance_to(state.position) < 0.01, "state payload")

	var peer_state_pkt: PackedByteArray = NetProtocol.encode_peer_state(12, state, true)
	check(peer_state_pkt.size() == NetProtocol.PEER_STATE_PACKET_SIZE, "peer_state size")
	check(peer_state_pkt.size() <= 48, "peer_state exceeds 48 byte budget: %d" % peer_state_pkt.size())
	var peer_state_msg: Dictionary = NetProtocol.decode(peer_state_pkt)
	check(int(peer_state_msg.get(&"type", 0)) == NetProtocol.Type.PEER_STATE, "peer_state type")
	check(int(peer_state_msg.get(&"peer_id", 0)) == 12, "peer_state peer_id")
	check(bool(peer_state_msg.get(&"ghosted", false)), "peer_state ghosted true")
	var peer_back: BikeState = peer_state_msg.get(&"state", null)
	check(peer_back != null and peer_back.tick == 420, "peer_state payload")

	var unghosted_msg: Dictionary = NetProtocol.decode(NetProtocol.encode_peer_state(12, state, false))
	check(not unghosted_msg.is_empty() and not bool(unghosted_msg.get(&"ghosted", true)), "peer_state ghosted false")

	var reject_pkt: PackedByteArray = NetProtocol.encode_reject(&"teleport", 555, state)
	var reject_msg: Dictionary = NetProtocol.decode(reject_pkt)
	check(int(reject_msg.get(&"type", 0)) == NetProtocol.Type.REJECT, "reject type")
	check(reject_msg.get(&"reason", &"") == &"teleport", "reject reason")
	check(int(reject_msg.get(&"rejected_tick", 0)) == 555, "reject tick")
	check((reject_msg.get(&"state", null) as BikeState).tick == 420, "reject fallback state")

	var ping_pkt: PackedByteArray = NetProtocol.encode_ping(9, 1000)
	var ping_msg: Dictionary = NetProtocol.decode(ping_pkt)
	check(int(ping_msg.get(&"type", 0)) == NetProtocol.Type.PING and int(ping_msg.get(&"seq", 0)) == 9
		and int(ping_msg.get(&"client_tick", 0)) == 1000, "ping round trip")

	var pong_pkt: PackedByteArray = NetProtocol.encode_pong(9, 1000, 1042)
	var pong_msg: Dictionary = NetProtocol.decode(pong_pkt)
	check(int(pong_msg.get(&"type", 0)) == NetProtocol.Type.PONG and int(pong_msg.get(&"server_tick", 0)) == 1042,
		"pong round trip")


func test_channels_and_bandwidth_budget() -> void:
	check(NetProtocol.channel_for(NetProtocol.Type.STATE) == NetProtocol.CHANNEL_UNRELIABLE, "state unreliable")
	check(NetProtocol.channel_for(NetProtocol.Type.PEER_STATE) == NetProtocol.CHANNEL_UNRELIABLE, "peer_state unreliable")
	check(NetProtocol.channel_for(NetProtocol.Type.PING) == NetProtocol.CHANNEL_UNRELIABLE, "ping unreliable")
	check(NetProtocol.channel_for(NetProtocol.Type.PONG) == NetProtocol.CHANNEL_UNRELIABLE, "pong unreliable")
	check(NetProtocol.channel_for(NetProtocol.Type.JOIN) == NetProtocol.CHANNEL_RELIABLE, "join reliable")
	check(NetProtocol.channel_for(NetProtocol.Type.REJECT) == NetProtocol.CHANNEL_RELIABLE, "reject reliable")
	var bps: int = NetProtocol.bytes_per_second_for_nearby(31, 30)
	check_between(float(bps) / 1024.0, 40.0, 46.0, "31 nearby riders at 30 Hz KB/s")


func test_long_utf8_name_and_bike_id_are_capped_safely() -> void:
	var long_name: String = "Mwangi-Kamau-Ochieng-Otieno-Mutua-Kiptoo-Barasa-Wafula"
	var long_bike: String = "savanna_450_extra_long_custom_variant_name_12345"
	var msg: Dictionary = NetProtocol.decode(NetProtocol.encode_join(StringName(long_bike), long_name))
	check(not msg.is_empty(), "capped join rejected")
	check((msg[&"name"] as String).to_utf8_buffer().size() <= NetProtocol.MAX_NAME_BYTES, "name byte cap")
	check(String(msg[&"bike_id"]).length() <= NetProtocol.MAX_BIKE_ID_BYTES, "bike id cap")


func test_malformed_and_corrupted_packets_are_rejected() -> void:
	var good_state: PackedByteArray = NetProtocol.encode_state(_sample_state(10, Vector3.ZERO))
	var bad_version: PackedByteArray = good_state.duplicate()
	bad_version[0] = NetProtocol.VERSION + 1
	check(NetProtocol.decode(bad_version).is_empty(), "wrong version accepted")

	var bad_type: PackedByteArray = good_state.duplicate()
	bad_type[1] = 99
	check(NetProtocol.decode(bad_type).is_empty(), "unknown type accepted")

	for cut: int in [0, 1, 2, 10, good_state.size() - 1]:
		check(NetProtocol.decode(good_state.slice(0, cut)).is_empty(), "truncated %d accepted" % cut)

	var too_long: PackedByteArray = good_state.duplicate()
	too_long.append(0)
	check(NetProtocol.decode(too_long).is_empty(), "oversized state accepted")

	var zero_peer_state: PackedByteArray = NetProtocol.encode_peer_state(1, _sample_state(10, Vector3.ZERO))
	zero_peer_state.encode_u16(2, 0)
	check(NetProtocol.decode(zero_peer_state).is_empty(), "peer_id 0 accepted in peer_state")

	var bad_flags_peer_state: PackedByteArray = NetProtocol.encode_peer_state(1, _sample_state(10, Vector3.ZERO))
	bad_flags_peer_state.encode_u8(4, 0x02)
	check(NetProtocol.decode(bad_flags_peer_state).is_empty(), "reserved flag bit accepted in peer_state")

	var zero_peer_left: PackedByteArray = NetProtocol.encode_peer_left(1)
	zero_peer_left.encode_u16(2, 0)
	check(NetProtocol.decode(zero_peer_left).is_empty(), "peer_id 0 accepted in peer_left")

	var bad_reject: PackedByteArray = NetProtocol.encode_reject(&"teleport", 10, _sample_state(9, Vector3.ZERO))
	bad_reject.encode_u8(2, 250)
	check(NetProtocol.decode(bad_reject).is_empty(), "invalid reject code accepted")

	var bad_embed: PackedByteArray = good_state.duplicate()
	bad_embed[2] = 255
	check(NetProtocol.decode(bad_embed).is_empty(), "bad embedded BikeState accepted")
