class_name StartMenu
extends CanvasLayer
## The first screen: where to ride and how. It sits over the garage, whose bike is the backdrop.

signal ride_chosen
signal garage_requested
signal graphics_requested
signal names_requested
signal quit_requested

const SKILL_TITLES: Dictionary = {&"easy": "Easy", &"normal": "Normal", &"hard": "Hard"}

var map_id: StringName = MapCatalog.MAI_MAHIU
var mode: StringName = &"free"
var skill: StringName = &"normal"
var time: StringName = TimeOfDay.DAY

var map_buttons: Dictionary[StringName, Button] = {}
var skill_buttons: Dictionary[StringName, Button] = {}
var time_buttons: Dictionary[StringName, Button] = {}
var free_button: Button
var race_button: Button
var garage_button: Button
var graphics_button: Button
var names_button: Button
var quit_button: Button


## Set map_id, mode, skill and time before adding to the tree.
func _ready() -> void:
	layer = 20
	Garage.add_pad_actions()
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	centre.add_child(column)
	column.add_child(_heading("Ridgeline Rage", 56))

	column.add_child(_heading("Where and when", 24))
	var maps := HBoxContainer.new()
	maps.alignment = BoxContainer.ALIGNMENT_CENTER
	maps.add_theme_constant_override("separation", 14)
	column.add_child(maps)
	var group := ButtonGroup.new()
	for info: MapCatalog.Info in MapCatalog.all():
		var button: Button = _toggle(info.title, group, 320.0)
		button.pressed.connect(_choose_map.bind(info.id))
		maps.add_child(button)
		map_buttons[info.id] = button
	maps.add_child(VSeparator.new())
	var hours := ButtonGroup.new()
	for id: StringName in TimeOfDay.TITLES:
		var button: Button = _toggle(TimeOfDay.TITLES[id], hours, 120.0)
		button.pressed.connect(func() -> void: time = id)
		maps.add_child(button)
		time_buttons[id] = button

	column.add_child(_heading("Rivals", 24))
	var skills := HBoxContainer.new()
	skills.alignment = BoxContainer.ALIGNMENT_CENTER
	skills.add_theme_constant_override("separation", 14)
	column.add_child(skills)
	var levels := ButtonGroup.new()
	for id: StringName in SKILL_TITLES:
		var button: Button = _toggle(SKILL_TITLES[id], levels, 170.0)
		button.pressed.connect(func() -> void: skill = id)
		skills.add_child(button)
		skill_buttons[id] = button

	column.add_child(_heading("", 8))
	free_button = _action(column, "Free ride")
	free_button.pressed.connect(_ride.bind(&"free"))
	race_button = _action(column, "Race three rivals")
	race_button.pressed.connect(_ride.bind(&"race"))
	garage_button = _action(column, "Garage: choose your bike")
	garage_button.pressed.connect(func() -> void: garage_requested.emit())
	names_button = _action(column, "Rider and names")
	names_button.pressed.connect(func() -> void: names_requested.emit())
	graphics_button = _action(column, "Graphics")
	graphics_button.pressed.connect(func() -> void: graphics_requested.emit())
	quit_button = _action(column, "Quit")
	quit_button.pressed.connect(func() -> void: quit_requested.emit())

	if MapCatalog.info(map_id) == null:
		map_id = MapCatalog.MAI_MAHIU
	if not skill_buttons.has(skill):
		skill = &"normal"
	if not time_buttons.has(time):
		time = TimeOfDay.DAY
	map_buttons[map_id].set_pressed_no_signal(true)
	time_buttons[time].set_pressed_no_signal(true)
	skill_buttons[skill].set_pressed_no_signal(true)
	_choose_map(map_id)
	(race_button if mode == &"race" and not race_button.disabled else free_button).grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	# Nothing behind this screen is to hear the keys.
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _choose_map(id: StringName) -> void:
	map_id = id
	var trail: bool = MapCatalog.info(id).has_trail
	race_button.disabled = not trail
	race_button.focus_mode = Control.FOCUS_ALL if trail else Control.FOCUS_NONE
	for button: Button in skill_buttons.values():
		button.disabled = not trail
		button.focus_mode = Control.FOCUS_ALL if trail else Control.FOCUS_NONE


func _ride(p_mode: StringName) -> void:
	mode = p_mode
	ride_chosen.emit()


func _heading(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _toggle(text: String, group: ButtonGroup, width: float) -> Button:
	var button: Button = RideSession.PauseMenu._button(text)
	button.custom_minimum_size.x = width
	button.toggle_mode = true
	button.button_group = group
	var chosen := StyleBoxFlat.new()
	chosen.bg_color = Color(0.75, 0.38, 0.1)
	chosen.set_corner_radius_all(4)
	button.add_theme_stylebox_override("pressed", chosen)
	button.add_theme_stylebox_override("hover_pressed", chosen)
	return button


func _action(column: VBoxContainer, text: String) -> Button:
	var button: Button = RideSession.PauseMenu._button(text)
	button.custom_minimum_size = Vector2(420.0, 56.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(button)
	return button
