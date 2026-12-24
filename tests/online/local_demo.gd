extends SceneTree
## Standalone playable proof for the local online prototype (no menu edits).
## Starts one ENet host and two clients on 127.0.0.1 in isolated TestPark worlds.
## Left viewport: Client 1 (Wanjiku) seeing Client 2 (Kamau) strictly from network snapshots.
## Right viewport: Client 2 (Kamau) seeing Client 1 (Wanjiku) strictly from network snapshots.
##
## Run:
##   godot --path . --script res://tests/online/local_demo.gd
## Capture screenshot and exit:
##   godot --path . --script res://tests/online/local_demo.gd -- --screenshot path/to/output.png

const SEND_INTERVAL: float = 1.0 / 30.0
const DEMO_SECONDS_BEFORE_SHOT: float = 2.0
const WHEEL_RADIUS: float = 0.34

var _park1: TestPark
var _park2: TestPark
var _host: ENetSession
var _c1: ENetSession
var _c2: ENetSession
var _port: int = 0

var _c1_local_vis: BikeVisual
var _c1_remote_vis: BikeVisual ## C2 seen by C1 over ENet
var _c2_local_vis: BikeVisual
var _c2_remote_vis: BikeVisual ## C1 seen by C2 over ENet

var _c1_cam: Camera3D
var _c2_cam: Camera3D
var _status_label: Label
var _left_label: Label
var _right_label: Label

var _sim_time: float = 0.0
var _send_accum: float = 0.0
var _frame_count: int = 0
var _spin1: float = 0.0
var _spin2: float = 0.0
var _last_c1_truth := BikeState.new()
var _last_c2_truth := BikeState.new()
var _screenshot_path: String = ""
var _shot_taken: bool = false
var _manual_quit: bool = false
var _c1_tick_time: Dictionary[int, float] = {}
var _c2_tick_time: Dictionary[int, float] = {}
var _last_err1: float = 0.0
var _last_err2: float = 0.0


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in args.size():
		if args[i] == "--screenshot" and i + 1 < args.size():
			_screenshot_path = args[i + 1]
	_setup_scene.call_deferred()


func _setup_scene() -> void:
	root.size = Vector2i(1280, 720)

	_host = ENetSession.new()
	_c1 = ENetSession.new()
	_c2 = ENetSession.new()
	_host.set_process(false)
	_c1.set_process(false)
	_c2.set_process(false)
	root.add_child(_host)
	root.add_child(_c1)
	root.add_child(_c2)

	for port: int in range(27420, 27450):
		if _host.start_host(port, 4, 30, 0.0, "127.0.0.1") == OK:
			_port = port
			break
	if _port == 0:
		push_error("local_demo: failed to bind localhost ENet port")
		quit(1)
		return

	var ui: Dictionary = _build_split_ui()
	var vp1: SubViewport = ui[&"vp1"]
	var vp2: SubViewport = ui[&"vp2"]
	_c1_cam = ui[&"cam1"]
	_c2_cam = ui[&"cam2"]
	_left_label = ui[&"lbl1"]
	_right_label = ui[&"lbl2"]

	# Separate World3D per viewport keeps shadows and visuals isolated per client.
	_park1 = TestPark.new()
	_park1.name = "TestPark_C1"
	vp1.add_child(_park1)
	_park2 = TestPark.new()
	_park2.name = "TestPark_C2"
	vp2.add_child(_park2)

	var m1: BikeModel = BikeCatalog.bike(&"savanna_450")
	var m2: BikeModel = BikeCatalog.bike(&"nyati_650")

	_c1_local_vis = _make_bike(vp1, m1, false)
	_c1_remote_vis = _make_bike(vp1, m2, true)
	_c2_local_vis = _make_bike(vp2, m2, false)
	_c2_remote_vis = _make_bike(vp2, m1, true)

	_make_name_tag(_c1_remote_vis, "Kamau (ENet remote)", Color(0.45, 0.85, 1.0))
	_make_name_tag(_c2_remote_vis, "Wanjiku (ENet remote)", Color(1.0, 0.62, 0.45))

	_c1.start_client("127.0.0.1", _port, &"savanna_450", "Wanjiku")
	_c2.start_client("127.0.0.1", _port, &"nyati_650", "Kamau")
	_pose_initial()


func _make_bike(parent: Node, model: BikeModel, remote: bool) -> BikeVisual:
	var vis := BikeVisual.new()
	vis.build(model.spec, model.look)
	vis.set_detail(0)
	vis.visible = not remote
	parent.add_child(vis)
	return vis


func _make_name_tag(parent: Node3D, text: String, color: Color) -> Label3D:
	var tag := Label3D.new()
	tag.text = text
	tag.position = Vector3(0.0, 1.95, 0.0)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 42
	tag.pixel_size = 0.0045
	tag.modulate = color
	tag.outline_size = 10
	tag.outline_modulate = Color(0.05, 0.06, 0.08, 0.92)
	parent.add_child(tag)
	return tag


func _build_split_ui() -> Dictionary:
	var layer := CanvasLayer.new()
	layer.layer = 10
	root.add_child(layer)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.08, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)

	var split := HBoxContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 4)
	split.offset_top = 44.0
	layer.add_child(split)

	var vp1_res: Array = _make_viewport_panel(split)
	var vp2_res: Array = _make_viewport_panel(split)

	var bar := PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = 44.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.13, 0.95)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	bar.add_theme_stylebox_override("panel", style)
	layer.add_child(bar)

	_status_label = Label.new()
	_status_label.text = "Starting local ENet host + 2 clients..."
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", Color(0.93, 0.95, 0.98))
	bar.add_child(_status_label)

	return {
		&"vp1": vp1_res[0], &"cam1": vp1_res[1], &"lbl1": vp1_res[2],
		&"vp2": vp2_res[0], &"cam2": vp2_res[1], &"lbl2": vp2_res[2],
	}


func _make_viewport_panel(parent: Control) -> Array:
	var holder := Control.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(holder)

	var container := SubViewportContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	holder.add_child(container)

	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_2X
	container.add_child(vp)

	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.far = 900.0
	vp.add_child(cam)

	var badge := PanelContainer.new()
	badge.position = Vector2(10, 10)
	var bstyle := StyleBoxFlat.new()
	bstyle.bg_color = Color(0.06, 0.08, 0.11, 0.80)
	bstyle.corner_radius_top_left = 4
	bstyle.corner_radius_top_right = 4
	bstyle.corner_radius_bottom_left = 4
	bstyle.corner_radius_bottom_right = 4
	bstyle.content_margin_left = 10
	bstyle.content_margin_right = 10
	bstyle.content_margin_top = 4
	bstyle.content_margin_bottom = 4
	badge.add_theme_stylebox_override("panel", bstyle)
	holder.add_child(badge)

	var lbl := Label.new()
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	badge.add_child(lbl)
	return [vp, cam, lbl]


func _pose_initial() -> void:
	_last_c1_truth = _rider_state(_park1, 0, 0.0, 0)
	_last_c2_truth = _rider_state(_park2, 1, 0.0, 0)
	_apply_state(_c1_local_vis, _last_c1_truth, 0.0)
	_apply_state(_c2_local_vis, _last_c2_truth, 0.0)


func _rider_state(park: TestPark, index: int, t: float, tick: int) -> BikeState:
	var speed: float = 16.0
	var base_z: float = 140.0 - speed * fmod(t, 18.0)
	var lane: float = -2.2 if index == 0 else 2.2
	var phase: float = t * 1.1 + float(index) * PI
	var x: float = lane + sin(phase) * 0.65
	var vx: float = cos(phase) * 0.65 * 1.1
	var vz: float = -speed
	var z_off: float = -0.9 if index == 1 else 0.0
	var z: float = base_z + z_off
	var y: float = park.height_at(Vector3(x, 0.0, z))
	var yaw: float = atan2(-vx, -vz)
	var roll: float = clampf(sin(phase) * 0.14, -0.22, 0.22)
	var s := BikeState.new()
	s.tick = tick
	s.position = Vector3(x, y, z)
	s.linear_velocity = Vector3(vx, 0.0, vz)
	s.rotation = Quaternion(Vector3.UP, yaw) * Quaternion(Vector3.FORWARD, roll)
	s.steer = clampf(-vx * 0.15, -0.35, 0.35)
	s.front_compression = 0.05 + 0.015 * sin(t * 4.5 + index)
	s.rear_compression = 0.06 + 0.015 * cos(t * 4.5 + index)
	s.front_wheel_speed = speed / WHEEL_RADIUS
	s.rear_wheel_speed = speed / WHEEL_RADIUS
	s.rpm = 5200.0 + index * 600.0
	s.gear = 3
	s.throttle = 0.65
	return s


func _apply_state(vis: BikeVisual, state: BikeState, spin: float) -> void:
	vis.global_transform = Transform3D(Basis(state.rotation), state.position)
	vis.pose(state.steer * 0.4, state.front_compression, state.rear_compression, spin, spin)


func _process(delta: float) -> bool:
	if _manual_quit:
		return true
	if _park1 == null or _host == null:
		return false

	var dt: float = clampf(delta, 0.004, 0.05)
	_sim_time += dt
	_frame_count += 1
	_spin1 += 16.0 / WHEEL_RADIUS * dt
	_spin2 += 16.0 / WHEEL_RADIUS * dt

	var tick1: int = maxi(int(_c1.estimated_server_tick()), 1)
	var tick2: int = maxi(int(_c2.estimated_server_tick()), 1)
	_last_c1_truth = _rider_state(_park1, 0, _sim_time, tick1)
	_last_c2_truth = _rider_state(_park2, 1, _sim_time, tick2)
	_apply_state(_c1_local_vis, _last_c1_truth, _spin1)
	_apply_state(_c2_local_vis, _last_c2_truth, _spin2)

	_send_accum += dt
	if _send_accum >= SEND_INTERVAL:
		_send_accum -= SEND_INTERVAL
		if _c1.local_peer_id > 0:
			_c1_tick_time[_last_c1_truth.tick] = _sim_time
			if _c1_tick_time.size() > 120:
				_c1_tick_time.erase(_c1_tick_time.keys()[0])
			_c1.send_state(_last_c1_truth)
		if _c2.local_peer_id > 0:
			_c2_tick_time[_last_c2_truth.tick] = _sim_time
			if _c2_tick_time.size() > 120:
				_c2_tick_time.erase(_c2_tick_time.keys()[0])
			_c2.send_state(_last_c2_truth)

	_host.poll(dt)
	_c1.poll(dt)
	_c2.poll(dt)

	var c2_sample: BikeState = _c1.sample_peer(_c2.local_peer_id, _c1.estimated_server_tick() - 12.0)
	if c2_sample != null:
		_c1_remote_vis.visible = true
		_apply_state(_c1_remote_vis, c2_sample, _spin2)
		if _c2_tick_time.has(c2_sample.tick):
			_last_err1 = c2_sample.position.distance_to(_rider_state(_park2, 1, _c2_tick_time[c2_sample.tick], c2_sample.tick).position)

	var c1_sample: BikeState = _c2.sample_peer(_c1.local_peer_id, _c2.estimated_server_tick() - 12.0)
	if c1_sample != null:
		_c2_remote_vis.visible = true
		_apply_state(_c2_remote_vis, c1_sample, _spin1)
		if _c1_tick_time.has(c1_sample.tick):
			_last_err2 = c1_sample.position.distance_to(_rider_state(_park1, 0, _c1_tick_time[c1_sample.tick], c1_sample.tick).position)

	_place_camera(_c1_cam, _last_c1_truth.position, _last_c2_truth.position, -2.5, 4.9)
	_place_camera(_c2_cam, _last_c2_truth.position, _last_c1_truth.position, 2.5, 5.4)
	_update_labels()

	if not _screenshot_path.is_empty() and not _shot_taken and _sim_time >= DEMO_SECONDS_BEFORE_SHOT \
			and _c1_remote_vis.visible and _c2_remote_vis.visible and _frame_count >= 10:
		_shot_taken = true
		_save_screenshot.call_deferred()
	return false


func _place_camera(cam: Camera3D, own_pos: Vector3, other_pos: Vector3,
		side_offset: float, back_offset: float) -> void:
	var focus: Vector3 = own_pos.lerp(other_pos, 0.52) + Vector3(0.0, 0.85, -0.4)
	cam.global_position = own_pos + Vector3(side_offset, 2.15, back_offset)
	cam.look_at(focus, Vector3.UP)


func _update_labels() -> void:
	var bw: Dictionary = _host.bandwidth_report()
	_status_label.text = "LOCAL ENET 127.0.0.1:%d  |  peers: %d  |  in: %.1f KB/s  out: %.1f KB/s  |  dropped: %d  rejected: %d  |  PEER_STATE: %d B" % [
		_port,
		int(bw.get(&"peers", 0)),
		float(bw.get(&"bytes_in_per_s", 0.0)) / 1024.0,
		float(bw.get(&"bytes_out_per_s", 0.0)) / 1024.0,
		int(bw.get(&"packets_dropped", 0)),
		int(bw.get(&"packets_rejected", 0)),
		NetProtocol.PEER_STATE_PACKET_SIZE,
	]
	_left_label.text = "Client 1: Wanjiku (Savanna 450, peer #%d)\nSees Kamau via ENet | ghosted: %s" % [
		_c1.local_peer_id,
		"yes" if _c1.is_peer_ghosted(_c2.local_peer_id) else "no",
	]
	_right_label.text = "Client 2: Kamau (Nyati 650, peer #%d)\nSees Wanjiku via ENet | ghosted: %s" % [
		_c2.local_peer_id,
		"yes" if _c2.is_peer_ghosted(_c1.local_peer_id) else "no",
	]


func _save_screenshot() -> void:
	await process_frame
	var img: Image = root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(_screenshot_path.get_base_dir())
	var err: Error = img.save_png(_screenshot_path)
	print("LOCAL_DEMO shot=%s err=%d peers=%d c1_sees_c2=%s c2_sees_c1=%s err1=%.3fm err2=%.3fm" % [
		_screenshot_path, err, _host.server.peer_count() if _host.server != null else 0,
		str(_c1_remote_vis.visible), str(_c2_remote_vis.visible), _last_err1, _last_err2,
	])
	_shutdown()
	quit(0 if err == OK else 1)


func _shutdown() -> void:
	_manual_quit = true
	if _c1 != null:
		_c1.stop()
	if _c2 != null:
		_c2.stop()
	if _host != null:
		_host.stop()


func _finalize() -> void:
	_shutdown()
