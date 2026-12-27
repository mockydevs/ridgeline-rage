class_name MapScreen
extends CanvasLayer
## Full-screen top-down map with route planning (destination, stops in best order, Fastest /
## Off-road / Scenic / Tarmac only), pan and zoom on mouse, keyboard and gamepad, and a worker-rendered map
## picture cached once per map. Matches the slate and burnt-orange menu style.

signal closed
signal language_changed
signal country_requested ## the map of Kenya; offered only when heard
signal picture_ready(texture: ImageTexture)

const PANEL_BG := Color("#12202a")
const PANEL_BORDER := Color("#263b49")
const BTN_NORMAL := Color("#263b49")
const BTN_HOVER := Color("#3b5262")
const BTN_ACTIVE := Color("#a24c17")
const ACCENT := Color("#ffb466")
const MUTED := Color("#b4c5ce")
const ROUTE_LINE := Color("#ff9d3b")
const ROUTE_CASING := Color("#241104")
const GOAL_COLOR := Color("#ff5a3c")
const STOP_COLOR := Color("#ffb466")
const PLAYER_FILL := Color("#ffffff")
const PLAYER_OUTLINE := Color("#0f1c24")

const MIN_ZOOM: float = 0.85
const MAX_ZOOM: float = 12.0
const PAN_SPEED_PX_PER_S: float = 540.0
const ZOOM_TRIGGER_RATE: float = 2.0 ## log-scale speed per second when holding triggers
const DRAG_THRESHOLD_PX: float = 6.0
const SIDE_PANEL_BASE_W: float = 424.0
const MARGIN_BASE: float = 20.0
const PAD_DEADZONE: float = 0.16

## Pad button to open/close the map from DriveSession.
const TOGGLE_PAD_BUTTON: JoyButton = JOY_BUTTON_DPAD_RIGHT

var guidance: RouteGuidance = null
var map_half_extent: float = 1024.0
var map_texture: ImageTexture = null
var player_pos: Vector3 = Vector3.ZERO
var player_forward: Vector3 = Vector3.FORWARD
var view_center: Vector2 = Vector2.ZERO ## world XZ metres
var zoom: float = 1.0
var is_open: bool = false

var canvas: MapCanvas
var side_panel: PanelContainer
var mode_buttons: Dictionary[Route.Mode, Button] = {}
var stops_box: VBoxContainer
var summary_label: Label
var status_label: Label
var hint_label: Label
var clear_button: Button
var close_button: Button
var country_button: Button ## hidden outside the open world
var drawing_label: Label

var clock_fn: Callable = Callable() ## optional () -> float matching RouteGuidance.update()'s clock
var _picture: MapPicture = MapPicture.new()
var _picture_started: bool = false
var _root: Control
var _margin: MarginContainer
var _layout: HBoxContainer
var language_button: Button
var _footer: Label
var _title_label: Label
var _route_title: Label
var _legend_box: HBoxContainer
var _scale: float = 1.0
var _dragging: bool = false
var _drag_moved: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _last_drag_pos: Vector2 = Vector2.ZERO
var _last_focus_crosshair: bool = false
var _base_fonts: Dictionary = {} ## Label -> base font size


## World forward (-Z = north, +X = east) to clockwise 2D angle from UP (0, -1).
static func arrow_angle(forward: Vector3) -> float:
	if forward.x * forward.x + forward.z * forward.z < 0.0001:
		return 0.0
	return atan2(forward.x, -forward.z)


func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_build_ui()
	get_viewport().size_changed.connect(_apply_scale)
	_apply_scale()
	if _picture_started and map_texture == null:
		set_process(true)


func _exit_tree() -> void:
	_picture.wait()


## Call before or after adding to the tree. Starts rendering the map image on a worker thread.
func setup(p_map: RideMap, p_guidance: RouteGuidance, p_snapshot: Dictionary = {}) -> void:
	guidance = p_guidance
	if p_map != null and p_map.info != null:
		map_half_extent = p_map.info.half_extent
	if guidance != null and not guidance.route_changed.is_connected(_refresh_panel):
		guidance.route_changed.connect(_refresh_panel)
	var snap: Dictionary = p_snapshot if not p_snapshot.is_empty() else MapPicture.snapshot_for_map(p_map)
	if snap.has("half"):
		map_half_extent = float(snap["half"])
	map_texture = null
	_picture_started = true
	_picture.start(snap, MapPicture.DEFAULT_SIZE)
	if is_node_ready():
		if drawing_label != null:
			drawing_label.visible = true
		_refresh_panel()


## Blocks until the background worker finishes and uploads the texture (useful for tests/screenshots).
func wait_for_picture() -> void:
	if not _picture_started or map_texture != null:
		return
	_picture.wait()
	_poll_picture()


func get_map_texture() -> ImageTexture:
	return map_texture


func picture_render_ms() -> float:
	return float(_picture.render_usec()) / 1000.0


func set_player(p_pos: Vector3, p_forward: Vector3) -> void:
	player_pos = p_pos
	player_forward = p_forward
	if canvas != null:
		canvas.queue_redraw()


func open(p_player_pos: Vector3, p_player_forward: Vector3) -> void:
	set_player(p_player_pos, p_player_forward)
	if not is_open:
		view_center = Vector2.ZERO
		zoom = 1.0
	is_open = true
	visible = true
	country_button.visible = not country_requested.get_connections().is_empty()
	_poll_picture()
	_refresh_panel()
	if canvas != null:
		canvas.grab_focus()
		canvas.queue_redraw()


func close() -> void:
	if not is_open and not visible:
		return
	is_open = false
	_dragging = false
	_drag_moved = false
	visible = false
	closed.emit()


func set_view(center_xz: Vector2, p_zoom: float) -> void:
	zoom = clampf(p_zoom, MIN_ZOOM, MAX_ZOOM)
	var limit: float = map_half_extent
	view_center = Vector2(clampf(center_xz.x, -limit, limit), clampf(center_xz.y, -limit, limit))
	if canvas != null:
		canvas.queue_redraw()


func zoom_by(factor: float, anchor_canvas: Vector2 = Vector2(-1.0, -1.0)) -> void:
	var has_anchor: bool = anchor_canvas.x >= 0.0 and anchor_canvas.y >= 0.0 and canvas != null
	var before: Vector2 = canvas_to_world(anchor_canvas) if has_anchor else view_center
	var new_zoom: float = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = new_zoom
	if has_anchor:
		var after: Vector2 = canvas_to_world(anchor_canvas)
		set_view(view_center + (before - after), zoom)
	else:
		set_view(view_center, zoom)


func world_to_canvas(world_xz: Vector2) -> Vector2:
	var c_size: Vector2 = canvas.size if canvas != null and canvas.size.x > 1.0 else Vector2(800.0, 600.0)
	var px_per_m: float = _pixels_per_metre(c_size)
	return c_size * 0.5 + (world_xz - view_center) * px_per_m


func canvas_to_world(canvas_pos: Vector2) -> Vector2:
	var c_size: Vector2 = canvas.size if canvas != null and canvas.size.x > 1.0 else Vector2(800.0, 600.0)
	var px_per_m: float = maxf(_pixels_per_metre(c_size), 0.0001)
	return view_center + (canvas_pos - c_size * 0.5) / px_per_m


func pick_at_canvas(canvas_pos: Vector2) -> bool:
	return pick_at_world(canvas_to_world(canvas_pos))


func pick_at_world(world_xz: Vector2) -> bool:
	if guidance == null:
		return false
	var target := Vector3(world_xz.x, 0.0, world_xz.y)
	var ok: bool = guidance.pick_at(target, player_pos, player_forward, _now_s())
	_refresh_panel()
	if canvas != null:
		canvas.queue_redraw()
	return ok


func _pixels_per_metre(c_size: Vector2) -> float:
	var base: float = minf(c_size.x, c_size.y) / maxf(map_half_extent * 2.0, 1.0)
	return base * zoom


func _process(delta: float) -> void:
	_poll_picture()
	if not is_open:
		return
	_handle_continuous_input(delta)


func _poll_picture() -> void:
	if not _picture_started or map_texture != null:
		return
	var img: Image = _picture.take_image()
	if img != null:
		map_texture = ImageTexture.create_from_image(img)
		if drawing_label != null:
			drawing_label.visible = false
		if canvas != null:
			canvas.queue_redraw()
		picture_ready.emit(map_texture)


func _handle_continuous_input(delta: float) -> void:
	var pan_dir := Vector2.ZERO
	var canvas_focused: bool = canvas != null and canvas.has_focus()
	if canvas_focused:
		if Input.is_key_pressed(KEY_LEFT):
			pan_dir.x -= 1.0
		if Input.is_key_pressed(KEY_RIGHT):
			pan_dir.x += 1.0
		if Input.is_key_pressed(KEY_UP):
			pan_dir.y -= 1.0
		if Input.is_key_pressed(KEY_DOWN):
			pan_dir.y += 1.0

	var stick: Vector2 = _read_left_stick()
	if canvas_focused and stick.length() > PAD_DEADZONE:
		var scaled: Vector2 = stick.normalized() * minf((stick.length() - PAD_DEADZONE) / (1.0 - PAD_DEADZONE), 1.0)
		pan_dir += scaled

	if pan_dir.length_squared() > 0.001:
		var c_size: Vector2 = canvas.size if canvas != null else Vector2(800.0, 600.0)
		var world_speed: float = (PAN_SPEED_PX_PER_S * _scale) / maxf(_pixels_per_metre(c_size), 0.0001)
		set_view(view_center + pan_dir.limit_length(1.0) * world_speed * delta, zoom)

	var zoom_axis: float = _read_trigger_zoom()
	if Input.is_key_pressed(KEY_EQUAL) or Input.is_key_pressed(KEY_KP_ADD):
		zoom_axis += 1.0
	if Input.is_key_pressed(KEY_MINUS) or Input.is_key_pressed(KEY_KP_SUBTRACT):
		zoom_axis -= 1.0
	if absf(zoom_axis) > 0.01:
		zoom_by(exp(zoom_axis * ZOOM_TRIGGER_RATE * delta))

	if canvas_focused != _last_focus_crosshair:
		_last_focus_crosshair = canvas_focused
		if canvas != null:
			canvas.queue_redraw()


func _read_left_stick() -> Vector2:
	var devices: Array = Input.get_connected_joypads()
	if devices.is_empty():
		devices = [0]
	var best := Vector2.ZERO
	for device: int in devices:
		var v := Vector2(Input.get_joy_axis(device, JOY_AXIS_LEFT_X), Input.get_joy_axis(device, JOY_AXIS_LEFT_Y))
		if v.length_squared() > best.length_squared():
			best = v
	return best


func _read_trigger_zoom() -> float:
	var devices: Array = Input.get_connected_joypads()
	if devices.is_empty():
		devices = [0]
	var val: float = 0.0
	for device: int in devices:
		var rt: float = maxf(Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT), 0.0)
		var lt: float = maxf(Input.get_joy_axis(device, JOY_AXIS_TRIGGER_LEFT), 0.0)
		var net_val: float = rt - lt
		if absf(net_val) > absf(val):
			val = net_val
	return val if absf(val) > 0.08 else 0.0


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	var key: InputEventKey = event as InputEventKey
	var pad: InputEventJoypadButton = event as InputEventJoypadButton

	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_M or key.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return
		if key.keycode == KEY_TAB:
			_cycle_focus(key.shift_pressed)
			get_viewport().set_input_as_handled()
			return
		if canvas != null and canvas.has_focus():
			if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.keycode == KEY_SPACE:
				pick_at_world(view_center)
				get_viewport().set_input_as_handled()
				return
			if key.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
				# Keep arrow keys panning the map while the canvas holds focus.
				get_viewport().set_input_as_handled()
				return

	if pad != null and pad.pressed:
		if pad.button_index == TOGGLE_PAD_BUTTON or pad.button_index == JOY_BUTTON_B:
			close()
			get_viewport().set_input_as_handled()
			return
		if pad.button_index == JOY_BUTTON_A and canvas != null and canvas.has_focus():
			pick_at_world(view_center)
			get_viewport().set_input_as_handled()
			return
		if pad.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_cycle_focus(false)
			get_viewport().set_input_as_handled()
			return


func _on_canvas_gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(1.22, mb.position)
			canvas.accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(1.0 / 1.22, mb.position)
			canvas.accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				canvas.grab_focus()
				_dragging = true
				_drag_moved = false
				_press_pos = mb.position
				_last_drag_pos = mb.position
			else:
				if _dragging and not _drag_moved:
					pick_at_canvas(mb.position)
				_dragging = false
			canvas.accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
			_drag_moved = true
			_last_drag_pos = mb.position
			canvas.accept_event()
		return

	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null and _dragging:
		if mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
			_drag_moved = true
		if _drag_moved:
			var delta_px: Vector2 = mm.position - _last_drag_pos
			var px_per_m: float = maxf(_pixels_per_metre(canvas.size), 0.0001)
			set_view(view_center - delta_px / px_per_m, zoom)
		_last_drag_pos = mm.position
		canvas.accept_event()


func _cycle_focus(reverse: bool) -> void:
	if canvas == null:
		return
	if canvas.has_focus():
		var first: Button = mode_buttons.get(guidance.mode if guidance != null else Route.Mode.FASTEST, null)
		if reverse and close_button != null:
			close_button.grab_focus()
		elif first != null:
			first.grab_focus()
	else:
		canvas.grab_focus()


func _set_mode(new_mode: Route.Mode) -> void:
	if guidance != null:
		guidance.set_mode(new_mode, player_pos, player_forward, _now_s())
	_refresh_panel()
	if canvas != null:
		canvas.queue_redraw()


func _clear_route() -> void:
	if guidance != null:
		guidance.clear()
	_refresh_panel()
	if canvas != null:
		canvas.queue_redraw()


func _refresh_panel() -> void:
	if stops_box == null:
		return
	var cur_mode: Route.Mode = guidance.mode if guidance != null else Route.Mode.FASTEST
	for m: Route.Mode in mode_buttons:
		mode_buttons[m].set_pressed_no_signal(m == cur_mode)

	for child: Node in stops_box.get_children():
		child.free()

	if guidance == null or not guidance.has_destination:
		summary_label.text = MapText.t(&"no_route_yet")
		status_label.text = ""
		status_label.visible = false
		clear_button.disabled = true
		return

	clear_button.disabled = false
	if guidance.has_route():
		summary_label.text = MapText.fmt(&"eta_left", [
			MapText.distance(guidance.route.length),
			MapText.duration(guidance.route.time_s),
		])
		hint_label.text = MapText.t(&"add_stop_hint")
	else:
		summary_label.text = "—"
		hint_label.text = MapText.t(&"no_route_yet")

	match guidance.status:
		&"off_road":
			status_label.text = MapText.t(&"status_off_road")
			status_label.visible = true
		&"no_tarmac":
			status_label.text = MapText.t(&"status_no_tarmac")
			status_label.visible = true
		&"no_route":
			status_label.text = MapText.t(&"status_no_route")
			status_label.visible = true
		&"arrived":
			status_label.text = MapText.t(&"status_arrived")
			status_label.visible = true
		_:
			status_label.text = ""
			status_label.visible = false

	# Ordered stops list with remove buttons.
	var ordered: PackedInt32Array = guidance.ordered_stop_indices()
	for idx: int in ordered.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.color = STOP_COLOR
		dot.custom_minimum_size = Vector2(12.0 * _scale, 12.0 * _scale)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(dot)
		var label := _label(MapText.fmt(&"stop_numbered", [idx + 1]), 20, Color.WHITE)
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		var rm: Button = _small_button(MapText.t(&"remove"))
		var order_pos: int = idx
		rm.pressed.connect(func() -> void:
			guidance.remove_ordered_stop(order_pos, player_pos, player_forward, _now_s())
			_refresh_panel()
			if canvas != null:
				canvas.queue_redraw())
		row.add_child(rm)
		stops_box.add_child(row)

	# Destination row.
	var dest_row := HBoxContainer.new()
	dest_row.add_theme_constant_override("separation", 8)
	var dest_dot := ColorRect.new()
	dest_dot.color = GOAL_COLOR
	dest_dot.custom_minimum_size = Vector2(12.0 * _scale, 12.0 * _scale)
	dest_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dest_row.add_child(dest_dot)
	var dest_label := _label(MapText.t(&"destination"), 20, Color.WHITE)
	dest_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dest_row.add_child(dest_label)
	stops_box.add_child(dest_row)

	if canvas != null:
		canvas.queue_redraw()


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.03, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_margin)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	_margin.add_child(outer)

	_layout = HBoxContainer.new()
	_layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_layout.add_theme_constant_override("separation", 16)
	outer.add_child(_layout)

	# Left: interactive map canvas inside a framed panel.
	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", _panel_box(Color("#0d171e"), 0, PANEL_BORDER, 2))
	_layout.add_child(map_frame)

	canvas = MapCanvas.new(self)
	canvas.name = "MapCanvas"
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas.focus_mode = Control.FOCUS_ALL
	canvas.clip_contents = true
	canvas.gui_input.connect(_on_canvas_gui_input)
	map_frame.add_child(canvas)

	drawing_label = _label(MapText.t(&"drawing_map"), 24, MUTED)
	drawing_label.set_anchors_preset(Control.PRESET_CENTER)
	drawing_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	drawing_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	drawing_label.visible = _picture_started and map_texture == null
	canvas.add_child(drawing_label)

	# Right: route side panel in the exact menu palette.
	side_panel = PanelContainer.new()
	side_panel.name = "SidePanel"
	side_panel.add_theme_stylebox_override("panel", _panel_box(PANEL_BG, 22, PANEL_BORDER, 1))
	_layout.add_child(side_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	side_panel.add_child(col)

	_title_label = _label(MapText.t(&"map_title"), 38, Color.WHITE)
	col.add_child(_title_label)

	_route_title = _label(MapText.t(&"route_title").to_upper(), 18, ACCENT)
	col.add_child(_route_title)

	summary_label = _label(MapText.t(&"no_route_yet"), 26, Color.WHITE)
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(summary_label)

	hint_label = _label(MapText.t(&"add_stop_hint"), 17, MUTED)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hint_label)

	status_label = _label("", 18, ACCENT)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.visible = false
	col.add_child(status_label)

	col.add_child(HSeparator.new())

	# Four ways, two in a row.
	var mode_row := GridContainer.new()
	mode_row.columns = 2
	col.add_child(mode_row)
	var group := ButtonGroup.new()
	for m: Route.Mode in [Route.Mode.FASTEST, Route.Mode.OFF_ROAD, Route.Mode.SCENIC, Route.Mode.TARMAC_ONLY]:
		var btn: Button = _mode_button(MapText.mode_label(m), group)
		btn.pressed.connect(_set_mode.bind(m))
		mode_row.add_child(btn)
		mode_buttons[m] = btn

	col.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	stops_box = VBoxContainer.new()
	stops_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stops_box.add_theme_constant_override("separation", 8)
	scroll.add_child(stops_box)

	col.add_child(HSeparator.new())

	# Compact key.
	_legend_box = HBoxContainer.new()
	_legend_box.add_theme_constant_override("separation", 12)
	_legend_box.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(_legend_box)
	_add_legend_item(_legend_box, Color("#e0c98e"), MapText.t(&"legend_main"))
	_add_legend_item(_legend_box, Color("#758287"), MapText.t(&"legend_side"))
	_add_legend_item(_legend_box, ROUTE_LINE, MapText.t(&"legend_route"))

	country_button = _action_button(MapText.t(&"country_title"), BTN_NORMAL)
	country_button.visible = not country_requested.get_connections().is_empty()
	country_button.pressed.connect(func() -> void: country_requested.emit())
	col.add_child(country_button)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	col.add_child(actions)

	clear_button = _action_button(MapText.t(&"clear_all"), BTN_NORMAL)
	clear_button.pressed.connect(_clear_route)
	actions.add_child(clear_button)

	language_button = _action_button(MapText.t(&"other_language"), BTN_NORMAL)
	language_button.pressed.connect(_other_language)
	actions.add_child(language_button)

	close_button = _action_button(MapText.t(&"close"), BTN_ACTIVE)
	close_button.pressed.connect(close)
	actions.add_child(close_button)

	_footer = _label(MapText.t(&"map_controls_hint"), 18, MUTED)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(_footer)


## The same screen in the other language, where it was.
func _other_language() -> void:
	MapText.set_language("en" if MapText.language == "sw" else "sw")
	MapText.keep()
	remove_child(_root)
	_root.queue_free()
	_base_fonts.clear()
	_build_ui()
	_apply_scale()
	_refresh_panel()
	if drawing_label != null:
		drawing_label.visible = map_texture == null
	language_button.grab_focus()
	language_changed.emit()


func _add_legend_item(parent: Control, color: Color, caption: String) -> void:
	var item := HBoxContainer.new()
	item.add_theme_constant_override("separation", 5)
	var swatch := ColorRect.new()
	swatch.color = color
	swatch.custom_minimum_size = Vector2(14.0, 5.0)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	item.add_child(swatch)
	item.add_child(_label(caption, 15, MUTED))
	parent.add_child(item)


func _label(text: String, base_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", roundi(base_size * _scale))
	_base_fonts[label] = base_size
	return label


func _mode_button(text: String, group: ButtonGroup) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.toggle_mode = true
	btn.button_group = group
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size.y = 46.0
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_stylebox_override("normal", GraphicsPanel._box(BTN_NORMAL, 8))
	btn.add_theme_stylebox_override("hover", GraphicsPanel._box(BTN_HOVER, 8))
	btn.add_theme_stylebox_override("pressed", GraphicsPanel._box(BTN_ACTIVE, 8))
	btn.add_theme_stylebox_override("hover_pressed", GraphicsPanel._box(BTN_ACTIVE, 8))
	return btn


func _small_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(88.0 * _scale, 34.0 * _scale)
	btn.add_theme_font_size_override("font_size", roundi(17.0 * _scale))
	btn.add_theme_stylebox_override("normal", GraphicsPanel._box(BTN_NORMAL, 5))
	btn.add_theme_stylebox_override("hover", GraphicsPanel._box(BTN_HOVER, 5))
	return btn


func _action_button(text: String, bg: Color) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size.y = 50.0
	btn.add_theme_font_size_override("font_size", 21)
	btn.add_theme_stylebox_override("normal", GraphicsPanel._box(bg, 10))
	btn.add_theme_stylebox_override("hover", GraphicsPanel._box(BTN_HOVER if bg == BTN_NORMAL else bg.lightened(0.14), 10))
	return btn


static func _panel_box(bg: Color, margin: int, border: Color, border_w: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = GraphicsPanel._box(bg, margin)
	box.border_color = border
	box.set_border_width_all(border_w)
	return box


func _apply_scale() -> void:
	_scale = RideHud.scale_for_height(get_viewport().get_visible_rect().size.y)
	var m: int = roundi(MARGIN_BASE * _scale)
	_margin.add_theme_constant_override("margin_left", m)
	_margin.add_theme_constant_override("margin_right", m)
	_margin.add_theme_constant_override("margin_top", m)
	_margin.add_theme_constant_override("margin_bottom", m)
	side_panel.custom_minimum_size.x = SIDE_PANEL_BASE_W * _scale
	for label: Variant in _base_fonts:
		if is_instance_valid(label):
			(label as Label).add_theme_font_size_override("font_size", roundi(int(_base_fonts[label]) * _scale))
	for btn: Button in mode_buttons.values():
		btn.custom_minimum_size.y = 46.0 * _scale
		btn.add_theme_font_size_override("font_size", roundi(17.0 * _scale))
	if language_button != null:
		language_button.custom_minimum_size.y = 50.0 * _scale
		language_button.add_theme_font_size_override("font_size", roundi(21.0 * _scale))
	if clear_button != null:
		clear_button.custom_minimum_size.y = 50.0 * _scale
		clear_button.add_theme_font_size_override("font_size", roundi(21.0 * _scale))
	if country_button != null:
		country_button.custom_minimum_size.y = 50.0 * _scale
		country_button.add_theme_font_size_override("font_size", roundi(21.0 * _scale))
	if close_button != null:
		close_button.custom_minimum_size.y = 50.0 * _scale
		close_button.add_theme_font_size_override("font_size", roundi(21.0 * _scale))
	if canvas != null:
		canvas.queue_redraw()


func _now_s() -> float:
	if clock_fn.is_valid():
		return float(clock_fn.call())
	return float(Time.get_ticks_usec()) / 1000000.0


## Custom drawing surface inside MapScreen: draws the cached map picture, route polyline, stop
## pins, destination pin, player arrow, crosshair and compass mark.
class MapCanvas extends Control:
	var owner_screen: MapScreen

	func _init(p_screen: MapScreen) -> void:
		owner_screen = p_screen
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var s: MapScreen = owner_screen
		if s == null:
			return
		var half: float = s.map_half_extent
		var top_left: Vector2 = s.world_to_canvas(Vector2(-half, -half))
		var bot_right: Vector2 = s.world_to_canvas(Vector2(half, half))
		var map_rect := Rect2(top_left, bot_right - top_left)
		if s.map_texture != null:
			draw_texture_rect(s.map_texture, map_rect, false)
		else:
			draw_rect(map_rect, Color("#1a262e"))

		# Subtle border around the world square.
		draw_rect(map_rect, Color(1, 1, 1, 0.16), false, 1.5)

		var sc: float = maxf(s._scale, 0.65)
		# Route line.
		if s.guidance != null and s.guidance.has_route():
			var pts: PackedVector3Array = s.guidance.route.points
			if pts.size() >= 2:
				var line := PackedVector2Array()
				line.resize(pts.size())
				for i: int in pts.size():
					line[i] = s.world_to_canvas(Vector2(pts[i].x, pts[i].z))
				draw_polyline(line, ROUTE_CASING, 9.0 * sc, true)
				draw_polyline(line, ROUTE_LINE, 5.2 * sc, true)

			# Stop markers in optimal order.
			var font: Font = get_theme_font("font")
			var ordered: PackedInt32Array = s.guidance.ordered_stop_indices()
			for idx: int in ordered.size():
				var sp: Vector3 = s.guidance.stops[ordered[idx]]
				var p2: Vector2 = s.world_to_canvas(Vector2(sp.x, sp.z))
				var r: float = 13.0 * sc
				draw_circle(p2, r + 2.0 * sc, PANEL_BG)
				draw_circle(p2, r, STOP_COLOR)
				var num: String = str(idx + 1)
				var fsize: int = roundi(16.0 * sc)
				var tsize: Vector2 = font.get_string_size(num, HORIZONTAL_ALIGNMENT_CENTER, -1.0, fsize)
				draw_string(font, p2 + Vector2(-tsize.x * 0.5, tsize.y * 0.34), num, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, PANEL_BG)

		# Destination pin.
		if s.guidance != null and s.guidance.has_destination:
			var gp: Vector2 = s.world_to_canvas(Vector2(s.guidance.destination.x, s.guidance.destination.z))
			draw_circle(gp, 13.0 * sc, PANEL_BG)
			draw_circle(gp, 10.0 * sc, GOAL_COLOR)
			draw_circle(gp, 4.2 * sc, Color.WHITE)

		# Player directional arrow (points exactly where the car points).
		var pp: Vector2 = s.world_to_canvas(Vector2(s.player_pos.x, s.player_pos.z))
		var ang: float = MapScreen.arrow_angle(s.player_forward)
		var arrow_scale: float = 14.0 * sc
		var local_pts: Array[Vector2] = [
			Vector2(0.0, -1.25),
			Vector2(0.85, 0.9),
			Vector2(0.0, 0.42),
			Vector2(-0.85, 0.9),
		]
		var poly := PackedVector2Array()
		for lp: Vector2 in local_pts:
			poly.append(pp + (lp * arrow_scale).rotated(ang))
		draw_colored_polygon(poly, PLAYER_FILL)
		poly.append(poly[0])
		draw_polyline(poly, PLAYER_OUTLINE, 3.0 * sc, true)

		# Centre crosshair when focused (for keyboard / gamepad destination picking).
		if has_focus():
			var mid: Vector2 = size * 0.5
			var arm: float = 12.0 * sc
			var gap: float = 4.0 * sc
			var ch_col := Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.78)
			draw_line(mid + Vector2(-arm, 0.0), mid + Vector2(-gap, 0.0), ch_col, 2.0)
			draw_line(mid + Vector2(gap, 0.0), mid + Vector2(arm, 0.0), ch_col, 2.0)
			draw_line(mid + Vector2(0.0, -arm), mid + Vector2(0.0, -gap), ch_col, 2.0)
			draw_line(mid + Vector2(0.0, gap), mid + Vector2(0.0, arm), ch_col, 2.0)

		# North indicator top-right of the map canvas.
		var n_pos := Vector2(size.x - 28.0 * sc, 28.0 * sc)
		draw_circle(n_pos, 16.0 * sc, Color(0.0, 0.0, 0.0, 0.55))
		var n_font: Font = get_theme_font("font")
		var n_size: int = roundi(17.0 * sc)
		var n_txt: String = MapText.t(&"compass_north")
		var nw: Vector2 = n_font.get_string_size(n_txt, HORIZONTAL_ALIGNMENT_CENTER, -1.0, n_size)
		draw_string(n_font, n_pos + Vector2(-nw.x * 0.5, nw.y * 0.34), n_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, n_size, ACCENT)
