class_name StartMenu
extends CanvasLayer
## The first screen: where to ride and how. It sits over the garage, whose bike is the backdrop.

signal explore_chosen ## out into the open world, where the player was last
signal ride_chosen
signal garage_requested
signal graphics_requested
signal names_requested
signal quit_requested

const SKILL_TITLES: Dictionary = {&"easy": "Easy", &"normal": "Normal", &"hard": "Hard"}
const TRAFFIC_TITLES: Dictionary = {&"quiet": "Quiet", &"normal": "Normal", &"busy": "Busy"}
const VEHICLE_TITLES: Dictionary = {PlayerProfile.MOTORBIKE: "Motorbike", &"saloon": "Saloon car", &"pickup": "Pickup",
	&"city_180": "City 180", &"beba_240": "Beba 240", &"rift_320": "Rift 320", &"nyati_460": "Nyati 460", &"kifaru_540": "Kifaru 540", &"simba_660": "Simba 660"}

var map_id: StringName = MapCatalog.MAI_MAHIU
var mode: StringName = &"free"
var skill: StringName = &"normal"
var time: StringName = TimeOfDay.DAY
var profile: PlayerProfile
var vehicle: StringName = PlayerProfile.MOTORBIKE
var traffic: StringName = &"busy" ## one of Traffic.LEVELS

var vehicle_buttons: Dictionary[StringName, Button] = {}
var traffic_buttons: Dictionary[StringName, Button] = {}
var map_buttons: Dictionary[StringName, Button] = {}
var skill_buttons: Dictionary[StringName, Button] = {}
var time_buttons: Dictionary[StringName, Button] = {}
var place: StringName = Journeys.START ## of the open world
var explore_button: Button
var free_button: Button
var race_button: Button
var garage_button: Button
var graphics_button: Button
var names_button: Button
var quit_button: Button

var _backdrop := ColorRect.new()
var _menu := CenterContainer.new()
var _rivals: Array[Control] = []


## Set map_id, mode, skill, time and vehicle before adding to the tree.
func _ready() -> void:
	layer = 20
	Garage.add_pad_actions()
	var dim := _backdrop
	dim.color = Color(0.015, 0.025, 0.035, 0.32)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var centre := _menu
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.anchor_left = .39
	add_child(centre)
	var panel := PanelContainer.new()
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color("101c25f6")
	surface.set_content_margin_all(34)
	surface.set_corner_radius_all(16)
	panel.add_theme_stylebox_override("panel", surface)
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	column.add_child(_heading("RIDGELINE RAGE", 46))
	explore_button = _action(column, "Explore Kenya: %s" % Journeys.title(place))
	explore_button.pressed.connect(func() -> void:
		mode = PlayerProfile.EXPLORE
		explore_chosen.emit())

	var vehicles := HBoxContainer.new()
	vehicles.alignment = BoxContainer.ALIGNMENT_CENTER
	vehicles.add_theme_constant_override("separation", 7)
	column.add_child(vehicles)
	vehicles.add_child(_heading("Vehicle", 21))
	var ways := ButtonGroup.new()
	for id: StringName in VEHICLE_TITLES:
		var button: Button = _toggle(VEHICLE_TITLES[id], ways, 99.0)
		button.add_theme_font_size_override("font_size", 18)
		if id in CarSpec.TRUCKS:
			var spec := CarSpec.of(id)
			button.tooltip_text = "Diesel truck · %d Nm · %d speeds" % [roundi(spec.torque_curve[1].y), spec.gears.size()]
		button.pressed.connect(_choose_vehicle.bind(id))
		vehicles.add_child(button)
		vehicle_buttons[id] = button

	column.add_child(_heading("Quick drive    /    Route and time", 21))
	var maps := HBoxContainer.new()
	maps.alignment = BoxContainer.ALIGNMENT_CENTER
	maps.add_theme_constant_override("separation", 14)
	# The expanded route catalogue must not set the width of the whole menu.
	var routes := ScrollContainer.new()
	routes.follow_focus = true
	routes.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	routes.custom_minimum_size.y = 68
	column.add_child(routes)
	routes.add_child(maps)
	var group := ButtonGroup.new()
	for info: MapCatalog.Info in MapCatalog.all():
		var button: Button = _toggle(info.title, group, 240.0)
		button.pressed.connect(_choose_map.bind(info.id))
		maps.add_child(button)
		map_buttons[info.id] = button
	var time_row := HBoxContainer.new()
	time_row.alignment = BoxContainer.ALIGNMENT_CENTER
	time_row.add_theme_constant_override("separation", 12)
	column.add_child(time_row)
	var hours := ButtonGroup.new()
	for id: StringName in TimeOfDay.TITLES:
		var button: Button = _toggle(TimeOfDay.TITLES[id], hours, 120.0)
		button.pressed.connect(func() -> void: time = id)
		time_row.add_child(button)
		time_buttons[id] = button

	var roads := time_row
	roads.add_child(VSeparator.new())
	roads.add_child(_heading("Traffic", 24))
	var fullness := ButtonGroup.new()
	for id: StringName in TRAFFIC_TITLES:
		var button: Button = _toggle(TRAFFIC_TITLES[id], fullness, 132.0)
		button.pressed.connect(func() -> void: traffic = id)
		roads.add_child(button)
		traffic_buttons[id] = button

	var rivals: Label = _heading("Rivals", 24)
	column.add_child(rivals)
	var skills := HBoxContainer.new()
	_rivals = [rivals, skills]
	skills.alignment = BoxContainer.ALIGNMENT_CENTER
	skills.add_theme_constant_override("separation", 14)
	column.add_child(skills)
	var levels := ButtonGroup.new()
	for id: StringName in SKILL_TITLES:
		var button: Button = _toggle(SKILL_TITLES[id], levels, 170.0)
		button.pressed.connect(func() -> void: skill = id)
		skills.add_child(button)
		skill_buttons[id] = button

	column.add_child(HSeparator.new())
	free_button = _action(column, "Free ride")
	free_button.pressed.connect(func() -> void:
		_ride(&"free" if vehicle == PlayerProfile.MOTORBIKE or mode == PlayerProfile.EXPLORE else mode))
	race_button = _action(column, "Race three rivals")
	race_button.pressed.connect(_ride.bind(&"race"))
	garage_button = _action(column, "Garage")
	garage_button.pressed.connect(_open_garage)
	names_button = _action(column, "Rider and names")
	names_button.pressed.connect(func() -> void: names_requested.emit())
	graphics_button = _action(column, "Graphics")
	graphics_button.pressed.connect(func() -> void: graphics_requested.emit())
	quit_button = _action(column, "Quit")
	quit_button.pressed.connect(func() -> void: quit_requested.emit())
	var primary := HBoxContainer.new()
	primary.alignment = BoxContainer.ALIGNMENT_CENTER
	primary.add_theme_constant_override("separation", 12)
	column.add_child(primary)
	for button in [free_button, race_button, garage_button]:
		button.reparent(primary)
		button.custom_minimum_size = Vector2(280, 58)
		button.add_theme_stylebox_override("normal", _plate(Color("#bb591e") if button == free_button else Color("#245763")))
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(footer)
	for button in [names_button, graphics_button, quit_button]:
		button.reparent(footer)
		button.custom_minimum_size = Vector2(225, 46)
		button.add_theme_font_size_override("font_size", 21)
		button.add_theme_stylebox_override("normal", _plate(Color("#162832")))
	for button: Button in skill_buttons.values():
		button.focus_neighbor_bottom = button.get_path_to(free_button)
		var lane := skill_buttons.values().find(button)
		button.focus_neighbor_top = button.get_path_to(map_buttons.values()[mini(lane, map_buttons.size() - 1)])
		if button == skill_buttons[&"hard"]:
			button.focus_neighbor_bottom = button.get_path_to(race_button)


	if not map_buttons.has(map_id):
		map_id = MapCatalog.MAI_MAHIU
	if not skill_buttons.has(skill):
		skill = &"normal"
	if not time_buttons.has(time):
		time = TimeOfDay.DAY
	if not traffic_buttons.has(traffic):
		traffic = &"busy"
	traffic_buttons[traffic].set_pressed_no_signal(true)
	if not vehicle_buttons.has(vehicle):
		vehicle = PlayerProfile.MOTORBIKE
	vehicle_buttons[vehicle].set_pressed_no_signal(true)
	map_buttons[map_id].set_pressed_no_signal(true)
	routes.ensure_control_visible.call_deferred(map_buttons[map_id])
	time_buttons[time].set_pressed_no_signal(true)
	skill_buttons[skill].set_pressed_no_signal(true)
	_choose_map(map_id)
	if mode == PlayerProfile.EXPLORE:
		explore_button.grab_focus()
		return
	(race_button if mode == &"race" and not race_button.disabled and race_button.visible else free_button).grab_focus()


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
	_choose_vehicle(vehicle)


## Racing is available on bikes. Every vehicle has access to the garage.
func _choose_vehicle(id: StringName) -> void:
	vehicle = id
	var bike: bool = id == PlayerProfile.MOTORBIKE
	for node: Control in _rivals:
		node.visible = bike
	race_button.visible = bike
	free_button.text = "Free ride" if bike else "Drive"
	if id in CarSpec.TRUCKS and profile != null and not profile.fleet.has(id):
		free_button.text = "Test drive"
	for button: Button in time_buttons.values() + traffic_buttons.values():
		button.focus_neighbor_bottom = button.get_path_to(skill_buttons[skill] if bike and not race_button.disabled else free_button)
	free_button.focus_neighbor_top = free_button.get_path_to(skill_buttons[skill] if bike and not race_button.disabled else time_buttons[time])
	# By geometry alone the keys would jump over this row.
	explore_button.focus_neighbor_bottom = explore_button.get_path_to(vehicle_buttons[id])
	var row: Array[Button] = []
	row.assign(vehicle_buttons.values())
	for n: int in row.size():
		row[n].focus_neighbor_top = row[n].get_path_to(explore_button)
		row[n].focus_neighbor_left = row[n].get_path_to(row[maxi(n - 1, 0)])
		row[n].focus_neighbor_right = row[n].get_path_to(row[mini(n + 1, row.size() - 1)])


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
	button.add_theme_font_size_override("font_size", 21)
	button.custom_minimum_size.y = 48
	button.add_theme_stylebox_override("normal", _plate(Color("#22343f")))
	var chosen := StyleBoxFlat.new()
	chosen.bg_color = Color(0.75, 0.38, 0.1)
	chosen.set_corner_radius_all(4)
	button.add_theme_stylebox_override("pressed", chosen)
	button.add_theme_stylebox_override("hover_pressed", chosen)
	return button


func _action(column: VBoxContainer, text: String) -> Button:
	var button: Button = RideSession.PauseMenu._button(text)
	button.custom_minimum_size = Vector2(540.0, 56.0)
	button.add_theme_stylebox_override("normal", _plate(Color("#254454")))
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(button)
	return button


func _open_garage() -> void:
	if vehicle == PlayerProfile.MOTORBIKE:
		garage_requested.emit()
		return
	if profile == null:
		return
	var shop := preload("res://ui/garage/truck_shop.gd").new()
	_menu.hide()
	_backdrop.color.a = .72
	add_child(shop)
	shop.chosen.connect(func(id: StringName) -> void:
		_menu.show()
		_backdrop.color.a = .32
		vehicle_buttons[id].set_pressed_no_signal(true)
		_choose_vehicle(id)
		free_button.grab_focus())
	shop.open_for(profile, vehicle)

func _plate(colour: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = colour
	style.set_corner_radius_all(6)
	return style
