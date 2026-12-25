extends TestCase


func _start_host_on_free_port(host: ENetSession) -> int:
	for port: int in range(27420, 27450):
		if host.start_host(port, 4, 30, 0.0, "127.0.0.1") == OK:
			return port
	return 0


func test_public_addresses_are_refused() -> void:
	check(ENetSession.is_local_address("127.0.0.1"), "loopback ipv4")
	check(ENetSession.is_local_address("localhost"), "localhost")
	check(ENetSession.is_local_address("192.168.1.42"), "lan 192.168")
	check(ENetSession.is_local_address("10.0.0.5"), "lan 10.x")
	check(ENetSession.is_local_address("172.16.4.9"), "lan 172.16")
	check(not ENetSession.is_local_address("0.0.0.0"), "wildcard refused")
	check(not ENetSession.is_local_address("8.8.8.8"), "public ipv4 refused")
	check(not ENetSession.is_local_address("172.32.0.1"), "outside 172.16-31 refused")
	check(not ENetSession.is_local_address("example.com"), "hostname refused")
	var session := ENetSession.new()
	check(session.start_host(27420, 4, 30, 0.0, "0.0.0.0") == ERR_INVALID_PARAMETER, "host wildcard refused")
	check(session.start_client("8.8.8.8", 27420) == ERR_INVALID_PARAMETER, "client public refused")
	session.free()


func test_loopback_host_and_two_clients_sync_states() -> void:
	var host := ENetSession.new()
	var c1 := ENetSession.new()
	var c2 := ENetSession.new()
	var clock_usec: Array[int] = [0]
	var get_clock := func() -> int: return clock_usec[0]
	host.set_clock_fn(get_clock)
	c1.set_clock_fn(get_clock)
	c2.set_clock_fn(get_clock)
	tree.root.add_child(host)
	tree.root.add_child(c1)
	tree.root.add_child(c2)
	host.set_process(false)
	c1.set_process(false)
	c2.set_process(false)

	var port: int = _start_host_on_free_port(host)
	check(port > 0, "could not bind localhost ENet port")
	check(host.max_players == 4, "host.max_players did not match start_host argument")
	if port == 0:
		host.queue_free()
		c1.queue_free()
		c2.queue_free()
		return

	var joined_c1: Array[int] = []
	var joined_c2: Array[int] = []
	c1.peer_joined.connect(func(id: int, _b: StringName, _n: String) -> void: joined_c1.append(id))
	c2.peer_joined.connect(func(id: int, _b: StringName, _n: String) -> void: joined_c2.append(id))

	check(c1.start_client("127.0.0.1", port, &"savanna_450", "Wanjiku") == OK, "c1 start")
	check(c2.start_client("127.0.0.1", port, &"nyati_650", "Kamau") == OK, "c2 start")

	var dt: float = 1.0 / 60.0
	var dt_usec: int = roundi(dt * 1000000.0)
	var connected_ok: bool = false
	for step: int in 120:
		clock_usec[0] += dt_usec
		host.poll(dt)
		c1.poll(dt)
		c2.poll(dt)
		if c1.local_peer_id > 0 and c2.local_peer_id > 0 and joined_c1.size() == 1 and joined_c2.size() == 1:
			connected_ok = true
			break
		await tree.process_frame

	check(connected_ok, "clients did not finish handshake (ids %d,%d)" % [c1.local_peer_id, c2.local_peer_id])
	if connected_ok:
		# Send 0.5 s of smooth legal motion from c1 to c2.
		for step: int in 30:
			clock_usec[0] += dt_usec
			var t: float = float(step) * dt
			var tick: int = int(c1.estimated_server_tick())
			var s := BikeState.new()
			s.tick = tick
			s.position = Vector3(0.0, 0.0, -15.0 * t)
			s.linear_velocity = Vector3(0.0, 0.0, -15.0)
			s.throttle = 0.7
			if step % 2 == 0:
				c1.send_state(s)
			host.poll(dt)
			c1.poll(dt)
			c2.poll(dt)
			await tree.process_frame

		var sample: BikeState = c2.sample_peer(c1.local_peer_id, c2.estimated_server_tick() - 12.0)
		check(sample != null, "c2 never received c1 state over ENet")
		if sample != null:
			check(sample.position.z < -0.5, "c2 sampled unmoved c1 state: %s" % sample.position)
		var report: Dictionary = host.bandwidth_report()
		check(int(report[&"bytes_in"]) > 0 and int(report[&"bytes_out"]) > 0, "host bandwidth counters empty")

	c1.stop()
	c2.stop()
	host.stop()
	c1.queue_free()
	c2.queue_free()
	host.queue_free()
	await tree.process_frame
