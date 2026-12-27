class_name CountryMap
extends CanvasLayer
## The map of Kenya: where the player is, the places to travel to and the roads between them. The player
## chooses a place and what kind of roads to take; Game keeps the journey and leads there.
## Outlines, lakes and roads: world/country/kenya.json, from Natural Earth (public domain).

signal chosen(place: StringName, mode: Route.Mode)
signal cleared
signal closed
signal local_requested ## the map of the place the player is in

const DATA: String = "res://world/country/kenya.json"
const KM: float = 111.2 ## in a degree; Kenya lies on the equator, so in both directions
const SHOWN := Rect2(33.95, -2.25, 3.25, 2.6) ## degrees it shows when it opens in the west and the middle of the country
const ZOOMS := Vector2(0.28, 6.0)
const NEAR: float = 26.0 ## px from a place that count as pointing at it
const PANEL_W: float = 424.0
const WATER := Color("#24495c")
const LAND := Color("#26352c")
const ABROAD := Color("#172028")
const BORDER := Color("#8fa58f")
const ROAD := Color("#6d7568")
const JOINED := Color("#e0c98e")

static var _data: Dictionary = {}

var here: StringName = &""
var side: StringName = &"" ## the part of it, see Journeys.side_of()
var goal: StringName = &"" ## of the journey under way
var selected: StringName = &""
var mode: Route.Mode = Route.Mode.FASTEST
var is_open: bool = false
var has_local: bool = true ## whether the place has a map of its own to show
var canvas: Canvas
var place_buttons: Dictionary[StringName, Button] = {}
var mode_buttons: Dictionary[Route.Mode, Button] = {}
var go_button: Button
var clear_button: Button
var local_button: Button
var middle: Vector2 = SHOWN.get_center() ## longitude and latitude
var zoom: float = 1.0

var _root: Control
var _name: Label
var _about: Label
var _picture: TextureRect
var _mode_hint: Label
var _scale: float = 1.0
var _drag: bool = false
var _moved: float = 0.0


func _ready() -> void:
	layer = 23
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	get_viewport().size_changed.connect(_rebuild)


static func data() -> Dictionary:
	if _data.is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		if read is Dictionary:
			for part: String in ["neighbours", "lakes", "roads"]:
				var lines: Array[PackedVector2Array] = []
				for line: Array in read[part]:
					lines.append(_line(line))
				_data[part] = lines
			_data["outline"] = _line(read["outline"])
			var ways: Dictionary[String, PackedVector2Array] = {}
			for way: String in read["ways"]:
				ways[way] = _line(read["ways"][way])
			_data["ways"] = ways
	return _data


static func _line(points: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for point: Array in points:
		line.append(Vector2(point[0], point[1]))
	# Closed rings end where they began, which no polygon may.
	if line.size() > 3 and line[0] == line[-1]:
		line.remove_at(line.size() - 1)
	return line


## The road between two joined places as drawn, from the first to the second.
static func road(from: StringName, to: StringName) -> PackedVector2Array:
	var ways: Dictionary = data()["ways"]
	if ways.has("%s-%s" % [from, to]):
		return ways["%s-%s" % [from, to]]
	if ways.has("%s-%s" % [to, from]):
		var back: PackedVector2Array = (ways["%s-%s" % [to, from]] as PackedVector2Array).duplicate()
		back.reverse()
		return back
	return PackedVector2Array([Journeys.WHERE[from], Journeys.WHERE[to]])


## The ways of a journey by road, as far as roads lead: from the harbour, or to it, where only boats go.
static func ways(from: StringName, to: StringName, side: StringName = &"", mode: Route.Mode = Route.Mode.FASTEST) -> Array[StringName]:
	if Journeys.by_boat(from):
		from = Journeys.HARBOUR
	return Journeys.plan(from, Journeys.HARBOUR if Journeys.by_boat(to) else to, side, mode)


## The places of a journey, from the first to the last.
static func legs(from: StringName, to: StringName) -> Array[StringName]:
	var stops: Array[StringName] = [from]
	if from == to:
		return stops
	if Journeys.by_boat(from) and not Journeys.by_boat(to):
		stops.append(Journeys.HARBOUR)
	if not (Journeys.by_boat(from) and Journeys.by_boat(to)):
		for way: StringName in ways(from, to):
			if Journeys.WAYS[way]["to"] != stops[-1]:
				stops.append(Journeys.WAYS[way]["to"])
	if stops[-1] != to:
		stops.append(to)
	return stops


func open(p_here: StringName, p_goal: StringName, p_mode: Route.Mode, p_side: StringName = &"") -> void:
	here = p_here
	side = p_side
	goal = p_goal
	mode = p_mode
	selected = goal
	is_open = true
	visible = true
	_show_both()
	_rebuild()
	var first: Button = place_buttons.get(selected if selected != &"" else here)
	if first != null:
		first.grab_focus()


## Looks at where the player is and where he is going, further off where they are far apart.
func _show_both() -> void:
	var box := Rect2(Journeys.WHERE.get(here, SHOWN.get_center()), Vector2.ZERO)
	if selected != &"":
		box = box.expand(Journeys.WHERE[selected])
	middle = SHOWN.get_center()
	zoom = 1.0
	if SHOWN.encloses(box):
		return
	box = box.grow(0.45)
	middle = box.get_center()
	zoom = clampf(minf(SHOWN.size.x / box.size.x, SHOWN.size.y / box.size.y), ZOOMS.x, 1.0)


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	closed.emit()


func select(place: StringName) -> void:
	if not Journeys.known(place):
		return
	selected = place
	if canvas != null and canvas.size.x > 90.0 and canvas.size.y > 90.0 and not Rect2(Vector2.ZERO, canvas.size).grow(-30.0).has_point(to_canvas(Journeys.WHERE[place])):
		_show_both()
		canvas.queue_redraw()
	_tell()


func set_mode(new_mode: Route.Mode) -> void:
	mode = new_mode
	_tell()


## Pixels a degree.
func _size_of_degree() -> float:
	return minf(canvas.size.x / SHOWN.size.x, canvas.size.y / SHOWN.size.y) * zoom


func to_canvas(at: Vector2) -> Vector2:
	return canvas.size * 0.5 + Vector2(at.x - middle.x, middle.y - at.y) * _size_of_degree()


func to_country(at: Vector2) -> Vector2:
	var off: Vector2 = (at - canvas.size * 0.5) / _size_of_degree()
	return middle + Vector2(off.x, -off.y)


func zoom_by(factor: float, at: Vector2) -> void:
	var before: Vector2 = to_country(at)
	zoom = clampf(zoom * factor, ZOOMS.x, ZOOMS.y)
	_move(before - to_country(at))


func _move(by: Vector2) -> void:
	middle = (middle + by).clamp(Vector2(33.9, -4.7), Vector2(41.9, 5.0))
	canvas.queue_redraw()


func place_at(at: Vector2) -> StringName:
	var best: StringName = &""
	var least: float = NEAR * _scale
	for place: StringName in Journeys.WHERE:
		var off: float = to_canvas(Journeys.WHERE[place]).distance_to(at)
		if off < least:
			least = off
			best = place
	return best


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	var key: InputEventKey = event as InputEventKey
	var pad: InputEventJoypadButton = event as InputEventJoypadButton
	if key != null and key.pressed and not key.echo:
		if key.keycode == KEY_TAB or key.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()
		elif key.keycode == KEY_M and local_button.visible:
			get_viewport().set_input_as_handled()
			local_requested.emit()
	elif pad != null and pad.pressed and pad.button_index == JOY_BUTTON_B:
		get_viewport().set_input_as_handled()
		close()


func _on_canvas_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if button != null:
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			zoom_by(1.2, button.position)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			zoom_by(1.0 / 1.2, button.position)
		elif button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_moved = 0.0
			elif _drag and _moved < 6.0:
				select(place_at(button.position))
			_drag = button.pressed
	elif motion != null and _drag:
		_moved += motion.relative.length()
		if _moved >= 6.0:
			_move(Vector2(-motion.relative.x, motion.relative.y) / _size_of_degree())


func _confirm() -> void:
	if selected != &"":
		chosen.emit(selected, mode)


## What the side says about the place that is selected.
func _tell() -> void:
	for place: StringName in place_buttons:
		place_buttons[place].set_pressed_no_signal(place == selected)
	for one: Route.Mode in mode_buttons:
		mode_buttons[one].set_pressed_no_signal(one == mode)
	_mode_hint.text = MapText.t(&"country_off_road_hint") if mode == Route.Mode.OFF_ROAD else ""
	_mode_hint.visible = not _mode_hint.text.is_empty()
	clear_button.disabled = goal == &""
	go_button.disabled = selected == &""
	canvas.queue_redraw()
	_picture.visible = selected != &""
	if selected == &"":
		_name.text = MapText.t(&"country_choose")
		_about.text = ""
		return
	_name.text = Journeys.title(selected)
	var path: String = "res://assets/journeys/%s.jpg" % selected
	_picture.texture = load(path) if ResourceLoader.exists(path) else null
	_picture.visible = _picture.texture != null
	_about.text = about(here, selected, side, mode)


static func about(from: StringName, to: StringName, side: StringName = &"", mode: Route.Mode = Route.Mode.FASTEST) -> String:
	if from == to:
		return MapText.t(&"country_here")
	var stops: Array[StringName] = legs(from, to)
	var km: int = 0 if Journeys.by_boat(from) and Journeys.by_boat(to) else Journeys.km_of(ways(from, to, side, mode))
	var boat: bool = Journeys.by_boat(from) or Journeys.by_boat(to)
	var said: PackedStringArray = []
	if km > 0:
		said.append(MapText.fmt(&"country_km", [km]))
	var between: PackedStringArray = []
	for stop: StringName in stops.slice(1, -1):
		between.append(Journeys.title(stop))
	if not between.is_empty():
		said.append(MapText.fmt(&"country_via", [", ".join(between)]))
	if boat:
		said.append(MapText.t(&"country_boat"))
	return "\n".join(said)


func _px(base: float) -> float:
	return base * _scale


func _rebuild() -> void:
	if not is_open:
		return
	if _root != null:
		remove_child(_root)
		_root.queue_free()
	_scale = RideHud.scale_for_height(get_viewport().get_visible_rect().size.y)
	place_buttons.clear()
	mode_buttons.clear()
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.03, 0.96)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, roundi(_px(20.0)))
	_root.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", roundi(_px(10.0)))
	margin.add_child(outer)
	var across := HBoxContainer.new()
	across.size_flags_vertical = Control.SIZE_EXPAND_FILL
	across.add_theme_constant_override("separation", roundi(_px(16.0)))
	outer.add_child(across)

	canvas = Canvas.new(self)
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.clip_contents = true
	canvas.gui_input.connect(_on_canvas_input)
	across.add_child(canvas)

	var side_panel := PanelContainer.new()
	side_panel.add_theme_stylebox_override("panel", MapScreen._panel_box(MapScreen.PANEL_BG, 18, MapScreen.PANEL_BORDER, 1))
	side_panel.custom_minimum_size.x = _px(PANEL_W)
	across.add_child(side_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(_px(9.0)))
	side_panel.add_child(column)
	column.add_child(_label(MapText.t(&"country_title"), 34, Color.WHITE))
	for place: StringName in Journeys.WHERE:
		var title: String = Journeys.title(place)
		var button: Button = _button(title + ("   " + MapText.t(&"country_here_short") if place == here else ""), 20, 40.0)
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_entered.connect(select.bind(place))
		button.pressed.connect(func() -> void:
			select(place)
			go_button.grab_focus())
		column.add_child(button)
		place_buttons[place] = button
	column.add_child(HSeparator.new())
	_name = _label("", 26, Color.WHITE)
	column.add_child(_name)
	_picture = TextureRect.new()
	_picture.custom_minimum_size.y = _px(150.0)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	column.add_child(_picture)
	_about = _label("", 19, MapScreen.MUTED)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_about)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(filler)
	column.add_child(_label(MapText.t(&"country_roads").to_upper(), 17, MapScreen.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	for one: Route.Mode in [Route.Mode.FASTEST, Route.Mode.OFF_ROAD, Route.Mode.SCENIC, Route.Mode.TARMAC_ONLY]:
		var button: Button = _button(MapText.mode_label(one), 18, 40.0)
		button.toggle_mode = true
		button.pressed.connect(set_mode.bind(one))
		grid.add_child(button)
		mode_buttons[one] = button
	_mode_hint = _label("", 17, MapScreen.MUTED)
	_mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_mode_hint)
	go_button = _button(MapText.t(&"country_go"), 24, 54.0, MapScreen.BTN_ACTIVE)
	go_button.pressed.connect(_confirm)
	column.add_child(go_button)
	var last := HBoxContainer.new()
	column.add_child(last)
	clear_button = _button(MapText.t(&"country_clear"), 18, 42.0)
	clear_button.pressed.connect(func() -> void:
		goal = &""
		selected = &""
		cleared.emit()
		_tell())
	last.add_child(clear_button)
	local_button = _button(MapText.t(&"country_local"), 18, 42.0)
	local_button.visible = has_local
	local_button.pressed.connect(func() -> void: local_requested.emit())
	last.add_child(local_button)
	var foot: Label = _label(MapText.t(&"country_controls"), 18, MapScreen.MUTED)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(foot)
	_tell()


func _label(text: String, font: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", roundi(_px(font)))
	return label


func _button(text: String, font: int, height: float, color: Color = MapScreen.BTN_NORMAL) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = _px(height)
	button.add_theme_font_size_override("font_size", roundi(_px(font)))
	button.add_theme_stylebox_override("normal", GraphicsPanel._box(color, 8))
	button.add_theme_stylebox_override("hover", GraphicsPanel._box(MapScreen.BTN_HOVER, 8))
	button.add_theme_stylebox_override("pressed", GraphicsPanel._box(MapScreen.BTN_ACTIVE, 8))
	button.add_theme_stylebox_override("hover_pressed", GraphicsPanel._box(MapScreen.BTN_ACTIVE, 8))
	return button


class Canvas extends Control:
	const LEFT_NAMES: Array[StringName] = [&"hells_gate", &"mbita", &"mai_mahiu_town"] ## written left of the place, clear of the next one

	var screen: CountryMap

	func _init(p_screen: CountryMap) -> void:
		screen = p_screen
		resized.connect(queue_redraw)

	func _map(line: PackedVector2Array) -> PackedVector2Array:
		var drawn := PackedVector2Array()
		for at: Vector2 in line:
			drawn.append(screen.to_canvas(at))
		return drawn

	func _draw() -> void:
		var data: Dictionary = CountryMap.data()
		var px: float = screen._scale
		draw_rect(Rect2(Vector2.ZERO, size), WATER)
		for land: PackedVector2Array in data["neighbours"]:
			draw_colored_polygon(_map(land), ABROAD)
		var kenya: PackedVector2Array = _map(data["outline"])
		draw_colored_polygon(kenya, LAND)
		for lake: PackedVector2Array in data["lakes"]:
			draw_colored_polygon(_map(lake), WATER)
		for line: PackedVector2Array in data["roads"]:
			draw_polyline(_map(line), ROAD if screen.zoom > 0.5 else Color(ROAD, 0.6), 1.6 * px, true)
		kenya.append(kenya[0])
		draw_polyline(kenya, BORDER, 2.0 * px, true)
		for way: String in data["ways"]:
			draw_polyline(_map(data["ways"][way]), JOINED, 3.6 * px, true)
		if screen.selected != &"" and screen.selected != screen.here:
			var stops: Array[StringName] = CountryMap.legs(screen.here, screen.selected)
			for n: int in stops.size() - 1:
				var line: PackedVector2Array = _map(CountryMap.road(stops[n], stops[n + 1]))
				if Journeys.by_boat(stops[n]) or Journeys.by_boat(stops[n + 1]):
					draw_dashed_line(line[0], line[-1], MapScreen.ROUTE_LINE, 4.0 * px, 10.0 * px)
				else:
					draw_polyline(line, MapScreen.ROUTE_CASING, 10.0 * px, true)
					draw_polyline(line, MapScreen.ROUTE_LINE, 6.0 * px, true)
		var font: Font = get_theme_font("font")
		for coming: String in Journeys.COMING:
			var at: Vector2 = screen.to_canvas(Journeys.COMING[coming])
			draw_circle(at, 4.0 * px, Color(MapScreen.MUTED, 0.6))
			if screen.zoom > 0.6:
				_write(font, at, "%s (%s)" % [coming, MapText.t(&"country_coming")], 14, Color(MapScreen.MUTED, 0.75), false)
		for place: StringName in Journeys.WHERE:
			var at: Vector2 = screen.to_canvas(Journeys.WHERE[place])
			var chosen: bool = place == screen.selected
			draw_circle(at, (11.0 if chosen else 8.5) * px, MapScreen.PANEL_BG)
			draw_circle(at, (8.0 if chosen else 6.0) * px, MapScreen.GOAL_COLOR if chosen else Color.WHITE)
			if place == screen.here:
				draw_arc(at, 15.0 * px, 0.0, TAU, 32, MapScreen.ACCENT, 3.0 * px, true)
			if screen.zoom > 0.4 or chosen or place == screen.here:
				_write(font, at, Journeys.title(place), 20, Color.WHITE, place in LEFT_NAMES)

	func _write(font: Font, at: Vector2, text: String, base: int, color: Color, left: bool) -> void:
		var tall: int = roundi(base * screen._scale)
		var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, tall).x
		var from := at + Vector2(-wide - 19.0 * screen._scale if left else 19.0 * screen._scale, tall * 0.35)
		draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, tall, maxi(roundi(5.0 * screen._scale), 2), Color(0.03, 0.06, 0.08, 0.9))
		draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, tall, color)
