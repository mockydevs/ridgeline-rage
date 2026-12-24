extends TestCase
## Unit tests for MapScreen, MapPicture and MapText (G6b).


func _make_kisumu() -> CityMap:
	var city := CityMap.new(&"kisumu")
	tree.root.add_child(city)
	return city


func _make_screen(half: float, guidance: RouteGuidance, snap: Dictionary = {}) -> MapScreen:
	var screen := MapScreen.new()
	screen.setup(null, guidance, snap if not snap.is_empty() else {"kind": "empty", "half": half})
	tree.root.add_child(screen)
	return screen


func _send_click(screen: MapScreen, pos: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	screen._on_canvas_gui_input(down)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	screen._on_canvas_gui_input(up)


func _send_key(viewport: Viewport, code: Key, pressed: bool = true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	viewport.push_input(ev)


func _send_pad(viewport: Viewport, button: JoyButton, pressed: bool = true) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = pressed
	viewport.push_input(ev)


func test_click_on_known_street_gives_that_street() -> void:
	var city: CityMap = _make_kisumu()
	var net := RoadNet.new()
	net.build(city.roads(), city.height_at)
	var guidance := RouteGuidance.new(net)
	var screen: MapScreen = _make_screen(city.extent().x * 0.5, guidance)
	await tree.process_frame
	await tree.process_frame

	var start_lane: RoadNet.Lane = null
	var target_lane: RoadNet.Lane = null
	for lane: RoadNet.Lane in net.lanes:
		if lane.node < 0 and not lane.closed and lane.length > 80.0:
			if start_lane == null:
				start_lane = lane
			elif lane.point(lane.length * 0.5).distance_to(start_lane.point(start_lane.length * 0.5)) > 350.0:
				var probe: Route = guidance.finder.find_route(
						start_lane.point(start_lane.length * 0.5),
						start_lane.heading(start_lane.length * 0.5),
						lane.point(lane.length * 0.5), Vector3.ZERO, Route.Mode.FASTEST, 40.0)
				if probe.valid:
					target_lane = lane
					break
	check(start_lane != null and target_lane != null, "found two reachable Kisumu streets")
	if start_lane == null or target_lane == null:
		screen.free()
		city.free()
		return

	var sp: Vector3 = start_lane.point(start_lane.length * 0.5)
	var sh: Vector3 = start_lane.heading(start_lane.length * 0.5)
	var tp: Vector3 = target_lane.point(target_lane.length * 0.5)
	screen.open(sp, sh)
	await tree.process_frame

	var canvas_pt: Vector2 = screen.world_to_canvas(Vector2(tp.x, tp.z))
	_send_click(screen, canvas_pt)
	check(guidance.has_destination, "clicking sets a destination")
	check(guidance.has_route(), "clicking computes a valid route")
	var snapped_end: Dictionary = guidance.finder.snap(guidance.destination, Vector3.ZERO, Route.Mode.FASTEST, 12.0)
	check(not snapped_end.is_empty(), "destination snaps onto a road")
	var d_end: float = Vector2(guidance.destination.x - tp.x, guidance.destination.z - tp.z).length()
	check(d_end < 18.0, "clicked point landed on the chosen street (err=%.2f m)" % d_end)
	if guidance.has_route():
		check(guidance.route.end_lane == target_lane.id or guidance.route.end_lane == target_lane.twin,
				"route ends on lane %d or its twin %d, got %d" % [target_lane.id, target_lane.twin, guidance.route.end_lane])

	screen.free()
	city.free()


func test_stops_keep_best_order_remove_and_clear() -> void:
	# Straight road along +X from x=0 to x=600.
	var net := RoadNet.new()
	net.build([{"kind": "trunk", "points": [[0, 0], [600, 0]]}], func(_p: Vector3) -> float: return 0.0)
	var guidance := RouteGuidance.new(net)
	var screen: MapScreen = _make_screen(400.0, guidance)
	await tree.process_frame
	screen.open(Vector3(30, 0, 2.2), Vector3.RIGHT)
	await tree.process_frame

	# Click destination at x=520, then stop far (x=400), then stop near (x=150).
	_send_click(screen, screen.world_to_canvas(Vector2(520, 2.2)))
	check(guidance.has_destination and guidance.stops.is_empty(), "first click is destination")
	_send_click(screen, screen.world_to_canvas(Vector2(400, 2.2)))
	_send_click(screen, screen.world_to_canvas(Vector2(150, 2.2)))
	check(guidance.stops.size() == 2, "two stops added")
	var order: PackedInt32Array = guidance.ordered_stop_indices()
	check(order.size() == 2 and order[0] == 1 and order[1] == 0,
			"optimal order visits near stop (1) before far stop (0): %s" % [order])
	check(screen.stops_box.get_child_count() == 3, "side list shows 2 stops + destination")

	# Remove first ordered stop (the near one, x=150).
	guidance.remove_ordered_stop(0, screen.player_pos, screen.player_forward, 1.0)
	await tree.process_frame
	check(guidance.stops.size() == 1 and absf(guidance.stops[0].x - 400.0) < 10.0, "near stop removed, far stop kept")
	check(screen.stops_box.get_child_count() == 2, "side list updated after remove")

	# Clear all.
	screen.clear_button.pressed.emit()
	await tree.process_frame
	check(not guidance.has_destination and guidance.stops.is_empty() and not guidance.has_route(), "clear all wipes route")
	check(screen.clear_button.disabled, "clear button disabled when empty")
	screen.free()


func test_modes_switch_and_tarmac_only_avoids_dirt() -> void:
	# Parallel routes: fast straight dirt (unclassified) vs longer tarmac (tertiary) detour.
	var roads: Array = [
		{"kind": "trunk", "points": [[0, 0], [100, 0]]},
		{"kind": "trunk", "points": [[400, 0], [500, 0]]},
		{"kind": "unclassified", "points": [[100, 0], [400, 0]]},
		{"kind": "tertiary", "points": [[100, 0], [100, 180], [400, 180], [400, 0]]},
	]
	var net := RoadNet.new()
	net.build(roads, func(_p: Vector3) -> float: return 0.0)
	var guidance := RouteGuidance.new(net)
	var screen: MapScreen = _make_screen(600.0, guidance)
	await tree.process_frame
	screen.open(Vector3(30, 0, 2.2), Vector3.RIGHT)
	await tree.process_frame

	_send_click(screen, screen.world_to_canvas(Vector2(470, 2.2)))
	check(guidance.has_route(), "fastest route found")
	var fast_len: float = guidance.route.length
	screen.mode_buttons[Route.Mode.TARMAC_ONLY].pressed.emit()
	check(guidance.mode == Route.Mode.TARMAC_ONLY and guidance.has_route(), "tarmac mode switched")
	for seg: Route.Segment in guidance.route.segments:
		check(seg.kind != &"unclassified", "tarmac-only route avoided dirt lane")
	check(guidance.route.length > fast_len + 100.0, "tarmac detour is longer than dirt shortcut")
	screen.mode_buttons[Route.Mode.SCENIC].pressed.emit()
	check(guidance.mode == Route.Mode.SCENIC and guidance.has_route(), "scenic mode switched")
	screen.free()


func test_player_arrow_points_where_car_points() -> void:
	var cases: Array[Vector3] = [
		Vector3(0.0, 0.0, -1.0),   # North
		Vector3(1.0, 0.0, 0.0),    # East
		Vector3(0.0, 0.0, 1.0),    # South
		Vector3(-1.0, 0.0, 0.0),   # West
		Vector3(1.0, 0.0, -1.0),   # North-East
		Vector3(-0.6, 0.0, 0.8),   # South-West
	]
	for fwd: Vector3 in cases:
		var ang: float = MapScreen.arrow_angle(fwd)
		var drawn_dir: Vector2 = Vector2(0.0, -1.0).rotated(ang)
		var expected := Vector2(fwd.x, fwd.z).normalized()
		check(drawn_dir.distance_to(expected) < 0.001,
				"arrow for %s points %s, expected %s" % [fwd, drawn_dir, expected])


func test_worker_renders_kisumu_and_mai_mahiu_and_words_table() -> void:
	# Every word key must resolve to a non-empty plain English string.
	for key: StringName in MapText.WORDS:
		var txt: String = MapText.t(key)
		check(not txt.is_empty() and txt != String(key), "word key %s resolves" % key)

	var pic_city := MapPicture.new()
	pic_city.start({"kind": "city", "id": "kisumu", "half": 1024.0, "base_dir": CityMap.CITIES.path_join("kisumu")}, 512)
	pic_city.wait()
	var img_city: Image = pic_city.take_image()
	check(img_city != null and img_city.get_width() == 512 and img_city.get_height() == 512, "Kisumu worker image rendered")
	if img_city != null:
		var has_water: bool = false
		var has_road: bool = false
		for y: int in range(0, 512, 8):
			for x: int in range(0, 512, 8):
				var c: Color = img_city.get_pixel(x, y)
				if c.b > c.r + 0.12 and c.b > 0.3:
					has_water = true
				if c.r > 0.65 and c.g > 0.60:
					has_road = true
		check(has_water, "Kisumu map shows lake water")
		check(has_road, "Kisumu map shows main streets")
	print("     Kisumu 512px map worker render: %.1f ms" % (float(pic_city.render_usec()) / 1000.0))

	var pic_mm := MapPicture.new()
	pic_mm.start({"kind": "country", "half": float(MaiMahiu.HALF), "data_dir": MaiMahiu.DATA_DIR,
			"base_size": MaiMahiu.BASE, "size": MaiMahiu.SIZE}, 512)
	pic_mm.wait()
	var img_mm: Image = pic_mm.take_image()
	check(img_mm != null and img_mm.get_width() == 512, "Mai Mahiu worker image rendered")
	if img_mm != null:
		var min_l: float = 1.0
		var max_l: float = 0.0
		for y: int in range(0, 512, 16):
			for x: int in range(0, 512, 16):
				var lum: float = img_mm.get_pixel(x, y).get_luminance()
				min_l = minf(min_l, lum)
				max_l = maxf(max_l, lum)
		check(max_l - min_l > 0.25, "Mai Mahiu map has clear relief and road contrast (span=%.2f)" % (max_l - min_l))
	print("     Mai Mahiu 512px map worker render: %.1f ms" % (float(pic_mm.render_usec()) / 1000.0))


func test_drive_session_pause_controls_and_clean_world() -> void:
	var drive := DriveSession.new()
	drive.start_map = &"kisumu"
	drive.traffic_share = 0.0
	tree.root.add_child(drive)
	await physics_steps(4)
	check(drive.map_screen != null and drive.guidance != null and drive.guidance_hud != null,
			"DriveSession creates map screen and guidance on Kisumu")

	# Open via M key, pauses tree.
	_send_key(drive.get_viewport(), KEY_M, true)
	await tree.process_frame
	check(drive.map_screen.is_open and tree.paused, "M opens map and pauses game")
	check(not drive.guidance_hud.visible, "guidance HUD hides behind map screen")
	# Pan and zoom work.
	drive.map_screen.zoom_by(2.0)
	check_near(drive.map_screen.zoom, 2.0, 0.01, "zoom doubles")
	var start_nodes: int = drive.map.node.get_child_count()
	drive.map_screen.pick_at_world(Vector2(drive.car.global_position.x + 120.0, drive.car.global_position.z))
	check(drive.map.node.get_child_count() == start_nodes, "no route line added into the 3D world")

	# Close via M key.
	_send_key(drive.get_viewport(), KEY_M, true)
	await tree.process_frame
	check(not drive.map_screen.is_open and not tree.paused, "M closes map and resumes game")
	check(drive.guidance_hud.visible, "guidance HUD returns after closing map")

	# Open and close via LB pad button (since BACK is taken by drive_reset).
	_send_pad(drive.get_viewport(), MapScreen.TOGGLE_PAD_BUTTON, true)
	await tree.process_frame
	check(drive.map_screen.is_open and tree.paused, "LB opens map on gamepad")
	_send_pad(drive.get_viewport(), MapScreen.TOGGLE_PAD_BUTTON, true)
	await tree.process_frame
	check(not drive.map_screen.is_open and not tree.paused, "LB closes map on gamepad")

	# Check layout fits cleanly at 1280x720 and 1920x1080 using real SubViewports.
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		var sv := SubViewport.new()
		sv.size = res
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		tree.root.add_child(sv)
		var sc := MapScreen.new()
		sc.setup(null, drive.guidance, {"kind": "empty", "half": 1024.0})
		sv.add_child(sc)
		sc.open(drive.car.global_position, Vector3.FORWARD)
		await tree.process_frame
		await tree.process_frame
		check(sc.side_panel.size.x < float(res.x) * 0.45,
				"side panel fits comfortably at %s (w=%.0f)" % [res, sc.side_panel.size.x])
		check(sc.canvas.size.x > float(res.x) * 0.5,
				"map canvas gets majority width at %s (w=%.0f)" % [res, sc.canvas.size.x])
		sc.wait_for_picture()
		sv.free()

	drive.map_screen.wait_for_picture()
	drive.free()
	tree.paused = false
	await tree.process_frame
