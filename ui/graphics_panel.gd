class_name GraphicsPanel
extends CanvasLayer
## Edit a private draft. Only Apply may update the viewport or the on-disk settings.

signal closed
signal applied(options: GraphicsSettings)

const ACCENT := Color("#ffb466")
const MUTED := Color("#b4c5ce")
const DETAILS: Array[String] = [
	"Short shadows, simpler distant objects and FXAA",
	"Medium shadows, lighter distant detail and FXAA",
	"Full shadows, standard detail and FXAA",
	"Full shadows, finer distant detail and 2x MSAA",
]

var quality: Array[Button] = []
var caps: Array[Button] = []
var adaptive: CheckButton
var stats: CheckButton
var apply_button: Button
var back_button: Button
var _detail: Label
var _target: Label
var _message: Label
var _path: String


func _init(options: GraphicsSettings, path: String) -> void:
	layer = 25
	_path = path
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.03, 0.64)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color("#12202a"), 38))
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 13)
	column.custom_minimum_size.x = 840
	panel.add_child(column)
	_label(column, "Graphics", 42, Color.WHITE)
	_label(column, "QUALITY", 19, ACCENT)
	quality = _choices(column, GraphicsSettings.TITLES)
	_detail = _label(column, "", 21, MUTED)
	column.add_child(HSeparator.new())
	_label(column, "FRAME LIMIT", 19, ACCENT)
	var titles: Array[String] = ["Off"]
	for fps: int in GraphicsSettings.LIMITS.slice(1):
		titles.append("%d FPS" % fps)
	caps = _choices(column, titles)
	_label(column, "Display sync can still limit the frame rate.", 20, MUTED)
	column.add_child(HSeparator.new())
	adaptive = _toggle(column, "Adaptive 3D resolution")
	_target = _label(column, "", 20, MUTED)
	stats = _toggle(column, "Performance readout during rides")
	_label(column, "Shows FPS, 95th percentile frame time, GPU time and 3D resolution.", 20, MUTED)
	_message = _label(column, "", 20, ACCENT)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	var defaults: Button = _button(actions, "Defaults")
	defaults.pressed.connect(_select.bind(GraphicsSettings.new()))
	back_button = _button(actions, "Cancel")
	back_button.pressed.connect(func() -> void: closed.emit())
	apply_button = _button(actions, "Apply")
	apply_button.add_theme_stylebox_override("normal", _box(Color("#a24c17"), 10))
	apply_button.pressed.connect(_apply)
	_select(options)


func _ready() -> void:
	quality[_index(quality)].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


func _select(options: GraphicsSettings) -> void:
	quality[clampi(options.preset, 0, quality.size() - 1)].button_pressed = true
	caps[maxi(GraphicsSettings.LIMITS.find(options.limit), 0)].button_pressed = true
	adaptive.button_pressed = options.adaptive
	stats.button_pressed = options.show_stats
	_update()


func _update() -> void:
	var preset: int = _index(quality)
	var fps: int = GraphicsSettings.LIMITS[_index(caps)]
	_detail.text = "%d%% 3D  /  %s" % [GraphicsSettings.SCALES[preset], DETAILS[preset]]
	_target.text = "Targets %d FPS under GPU load. Keeps menus and instruments sharp." % [fps if fps else 60]


func _apply() -> void:
	var result := GraphicsSettings.new()
	result.preset = _index(quality)
	result.limit = GraphicsSettings.LIMITS[_index(caps)]
	result.adaptive = adaptive.button_pressed
	result.show_stats = stats.button_pressed
	if result.save_to(_path) != OK:
		_message.text = "Could not save graphics settings. Check disk space and permissions."
		return
	applied.emit(result)
	closed.emit()


static func _index(buttons: Array[Button]) -> int:
	for i: int in buttons.size():
		if buttons[i].button_pressed:
			return i
	return 0


func _choices(parent: Control, titles: Array[String]) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var group := ButtonGroup.new()
	var buttons: Array[Button] = []
	for title: String in titles:
		var button: Button = _button(row, title)
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(_update)
		buttons.append(button)
	return buttons


static func _box(color: Color, margin: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	box.set_content_margin_all(margin)
	return box


static func _button(parent: Control, title: String) -> Button:
	var button := Button.new()
	button.text = title
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 56
	button.add_theme_font_size_override("font_size", 23)
	button.add_theme_stylebox_override("normal", _box(Color("#263b49"), 10))
	button.add_theme_stylebox_override("hover", _box(Color("#3b5262"), 10))
	for state: String in ["pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, _box(Color("#a24c17"), 10))
	parent.add_child(button)
	return button


static func _toggle(parent: Control, title: String) -> CheckButton:
	var button := CheckButton.new()
	button.text = title
	button.add_theme_font_size_override("font_size", 25)
	button.custom_minimum_size.y = 48
	parent.add_child(button)
	return button


static func _label(parent: Control, title: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
