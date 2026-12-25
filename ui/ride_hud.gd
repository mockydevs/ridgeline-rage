class_name RideHud
extends CanvasLayer
## On-screen ride readout, built in code so the scene needs no assets.
## Bottom right a round instrument with speed, revs and gear, and the warning lamps under it.
## F1 shows the controls for a while, and with them what only a tuner wants to know: pedals, lean,
## suspension and surface.

const HELP_SECONDS: float = 14.0
const REFERENCE_HEIGHT: float = 1080.0 ## layout is designed at 1080p and scales with the window
const MIN_SCALE: float = 0.6
const MAX_SCALE: float = 2.5
const REV_BAR_HEADROOM: float = 1.05 ## rev bar runs to 5% past the redline
const RED_ZONE_FRACTION: float = 0.95 ## rev bar turns red over the last 5% before the redline
const BASE_DIAL: float = 230.0
const BASE_TEXT_FONT: int = 22
const BASE_PANEL_WIDTH: float = 340.0
const BASE_MARGIN: float = 16.0
const BASE_BAR_HEIGHT: float = 14.0
const CONTROLS_TEXT: String = "Controls\nW / right trigger: throttle\nS / left trigger: front brake, plus part of the rear\nSpace / A: rear brake\nA D / left stick: steer\nUp Down / left stick: weight\nShift Ctrl / D-pad: gear up / down\nQ E / LB RB: punch left / right, hold to kick\nSteer into a close rider and attack: shove\nF / B: block\nG / Y in the air, with a direction: trick\nBackspace / Back: reset bike\nL / right stick: tap to flash, hold for high beam\nZ C / X Y buttons: indicate left / right\nX / left stick: hazard lights\nN P: next / previous bike\nT: assist level\n1-9, 0: zones\nEsc / Start: pause\nF1: hide this list"

var dial: SpeedDial
var speed_label: Label
var gear_label: Label
var rpm_bar: ProgressBar
var throttle_bar: ProgressBar
var brake_bar: ProgressBar
var lean_label: Label
var front_susp_bar: ProgressBar
var rear_susp_bar: ProgressBar
var surface_label: Label
var help_panel: PanelContainer
var tell_tales: TellTales

var speed_kmh: float = 0.0
var lean_degrees: float = 0.0 ## right positive
var rpm_warning: bool = false

var _spec: BikeSpec = BikeSpec.new()
var _panel: PanelContainer
var _column: VBoxContainer
var _instruments: VBoxContainer
var _base_font: Dictionary = {} ## Label -> base font size
var _bars: Array[ProgressBar] = []
var _fill_normal: StyleBoxFlat
var _fill_red: StyleBoxFlat
var _help_time_left: float = 0.0
var _scale: float = 1.0
var _red_rpm: float = 0.0


func _ready() -> void:
	layer = 10
	_build()
	_apply_spec()
	get_viewport().size_changed.connect(_apply_scale)
	_apply_scale()


## Sets the bike whose limits the HUD shows: redline, suspension travel and gear count.
func set_spec(spec: BikeSpec) -> void:
	_spec = spec
	if is_node_ready():
		_apply_spec()


func _apply_spec() -> void:
	rpm_bar.max_value = _spec.redline_rpm * REV_BAR_HEADROOM
	_red_rpm = _spec.redline_rpm * RED_ZONE_FRACTION
	gear_label.visible = _spec.overall_ratios.size() > 1 ## one ratio means an electric drive with no gears


## Scale factor for a window height in pixels. 1.0 at 1080p.
static func scale_for_height(height: float) -> float:
	return clampf(height / REFERENCE_HEIGHT, MIN_SCALE, MAX_SCALE)


## Updates every readout from one physics step of the bike.
func show_state(state: BikeState, throttle: float, brake: float, surface_id: StringName) -> void:
	speed_kmh = state.linear_velocity.length() * 3.6
	speed_label.text = str(roundi(speed_kmh))
	gear_label.text = "N" if state.gear == 0 else str(state.gear)

	rpm_bar.value = state.rpm
	dial.show_revs(state.rpm / maxf(rpm_bar.max_value, 1.0))
	var warn: bool = state.rpm >= _red_rpm
	if warn != rpm_warning:
		rpm_warning = warn
		rpm_bar.add_theme_stylebox_override("fill", _fill_red if rpm_warning else _fill_normal)

	throttle_bar.value = clampf(throttle, 0.0, 1.0) * 100.0
	brake_bar.value = clampf(brake, 0.0, 1.0) * 100.0

	var up: Vector3 = state.rotation * Vector3.UP
	lean_degrees = rad_to_deg(atan2(up.x, up.y)) ## top of the bike tipping towards +X is a right lean
	lean_label.text = "Lean %+.1f°" % lean_degrees

	front_susp_bar.value = _fraction(state.front_compression, _spec.front_travel) * 100.0
	rear_susp_bar.value = _fraction(state.rear_compression, _spec.rear_travel) * 100.0

	surface_label.text = str(surface_id).capitalize()


## The warning lights a dash has: indicators and high beam.
func show_lamps(lights: BikeLights) -> void:
	if lights == null:
		tell_tales.set_lit(false, false, false)
	else:
		tell_tales.set_lit(lights.left_level > 0.5, lights.right_level > 0.5, lights.high_level > 0.5)


func toggle_help() -> void:
	_show_help(not help_panel.visible)


func _show_help(on: bool) -> void:
	help_panel.visible = on
	_panel.visible = on
	_help_time_left = HELP_SECONDS


func _process(delta: float) -> void:
	if not help_panel.visible:
		return
	_help_time_left -= delta
	if _help_time_left <= 0.0:
		_show_help(false)


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_F1:
		toggle_help()
		get_viewport().set_input_as_handled()


static func _fraction(value: float, full: float) -> float:
	if full <= 0.0:
		return 0.0
	return clampf(value / full, 0.0, 1.0)


func _build() -> void:
	var root: Control = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_fill_normal = _box(Color(0.25, 0.85, 0.45), 0)
	_fill_red = _box(Color(0.95, 0.2, 0.15), 0)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _box(Color(0.0, 0.0, 0.0, 0.62), 10))
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(_panel)

	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", 6)
	_panel.add_child(_column)

	_panel.visible = false

	_instruments = VBoxContainer.new()
	_instruments.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_instruments.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_instruments.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_instruments.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_instruments)
	dial = SpeedDial.new()
	dial.red_from = RED_ZONE_FRACTION / REV_BAR_HEADROOM
	_instruments.add_child(dial)
	speed_label = dial.speed
	gear_label = dial.gear

	rpm_bar = _bar(_spec.redline_rpm * REV_BAR_HEADROOM)
	rpm_bar.show_percentage = false
	_column.add_child(_row("RPM", rpm_bar))

	throttle_bar = _bar(100.0)
	_column.add_child(_row("Throttle", throttle_bar))

	brake_bar = _bar(100.0)
	_column.add_child(_row("Brake", brake_bar))

	lean_label = _label(BASE_TEXT_FONT)
	_column.add_child(lean_label)

	front_susp_bar = _bar(100.0)
	_column.add_child(_row("Front", front_susp_bar))

	rear_susp_bar = _bar(100.0)
	_column.add_child(_row("Rear", rear_susp_bar))

	surface_label = _label(BASE_TEXT_FONT)
	_column.add_child(surface_label)

	tell_tales = TellTales.new()
	_instruments.add_child(tell_tales)

	help_panel = PanelContainer.new()
	help_panel.add_theme_stylebox_override("panel", _box(Color(0.0, 0.0, 0.0, 0.7), 10))
	help_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	help_panel.visible = false
	root.add_child(help_panel)
	var help_text: Label = _label(BASE_TEXT_FONT)
	help_text.text = CONTROLS_TEXT
	help_panel.add_child(help_text)


func _label(base_size: int) -> Label:
	var label: Label = Label.new()
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	_base_font[label] = base_size
	return label


func _bar(max_value: float) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = max_value
	bar.show_percentage = false
	bar.add_theme_stylebox_override("fill", _fill_normal)
	bar.add_theme_stylebox_override("background", _box(Color(1.0, 1.0, 1.0, 0.15), 3))
	_bars.append(bar)
	return bar


func _row(caption: String, bar: ProgressBar) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var name_label: Label = _label(BASE_TEXT_FONT)
	name_label.text = caption
	name_label.custom_minimum_size = Vector2(96, 0)
	row.add_child(name_label)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	return row


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.content_margin_left = 12.0
	box.content_margin_right = 12.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	return box


func _apply_scale() -> void:
	_scale = scale_for_height(get_viewport().get_visible_rect().size.y)
	for label: Label in _base_font:
		label.add_theme_font_size_override("font_size", roundi(_base_font[label] * _scale))
	_column.custom_minimum_size = Vector2(BASE_PANEL_WIDTH * _scale, 0.0)
	for bar: ProgressBar in _bars:
		bar.custom_minimum_size = Vector2(0.0, BASE_BAR_HEIGHT * _scale)
	dial.set_width(BASE_DIAL * _scale)
	tell_tales.custom_minimum_size = Vector2(0.0, 26.0 * _scale)
	_instruments.offset_right = -BASE_MARGIN * 1.5 * _scale
	_instruments.offset_bottom = -BASE_MARGIN * _scale
	_panel.offset_right = -BASE_MARGIN * _scale
	_panel.offset_bottom = -(BASE_MARGIN * 3.0 + BASE_DIAL + 30.0) * _scale
	help_panel.offset_left = BASE_MARGIN * _scale
	help_panel.offset_top = BASE_MARGIN * _scale


## Green arrows for the indicators and the blue lamp for high beam, dim until lit.
class TellTales extends Control:
	var left: bool = false
	var right: bool = false
	var high: bool = false

	func set_lit(p_left: bool, p_right: bool, p_high: bool) -> void:
		if p_left != left or p_right != right or p_high != high:
			left = p_left
			right = p_right
			high = p_high
			queue_redraw()

	func _draw() -> void:
		var s: float = size.y / 30.0
		var mid: float = size.y * 0.5
		var centre: float = size.x * 0.5
		for side: float in [-1.0, 1.0]:
			var lit: bool = left if side < 0.0 else right
			var x: float = centre + side * 56.0 * s
			var arrow := PackedVector2Array([Vector2(x + side * 17 * s, mid), Vector2(x, mid - 12 * s), Vector2(x, mid - 5 * s),
				Vector2(x - side * 13 * s, mid - 5 * s), Vector2(x - side * 13 * s, mid + 5 * s), Vector2(x, mid + 5 * s),
				Vector2(x, mid + 12 * s)])
			draw_colored_polygon(arrow, Color(0.2, 1.0, 0.35) if lit else Color(1, 1, 1, 0.14))
		var colour: Color = Color(0.25, 0.55, 1.0) if high else Color(1, 1, 1, 0.14)
		var bowl := PackedVector2Array()
		for i: int in 13:
			var a: float = -PI * 0.5 + PI * i / 12.0
			bowl.append(Vector2(centre + 2 * s + cos(a) * 11 * s, mid + sin(a) * 10 * s))
		draw_colored_polygon(bowl, colour)
		for row: int in 4:
			var y: float = mid + (row - 1.5) * 5.5 * s
			draw_line(Vector2(centre - 18 * s, y), Vector2(centre - 3 * s, y), colour, 2.2 * s)
