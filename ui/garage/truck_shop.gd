extends CenterContainer
## Menu dealership. Profiles own a finish per truck and can freely trade it back.
signal chosen(id: StringName)

var profile: PlayerProfile
var selected: StringName
var tabs: Array[Button] = []
var balance := Label.new()
var details := Label.new()
var equipment := Label.new()
var status := Label.new()
var buy := Button.new()
var finish := Button.new()
var drive := Button.new()
var pending := false
var kits: Array[Button] = []
var choices: Array = []
var active: StringName
var preview: Dictionary = {}
var rig: MeshInstance3D
var near_view := false
var angle := Button.new()
var listen := Button.new()
const HAULERS: Array[StringName] = [&"tractor_kifaru", &"tractor_nyati"]
var camera := Camera3D.new()
var part_column := VBoxContainer.new()
var library := Button.new()
var paint_materials: Array[StandardMaterial3D] = []
var original_colour: Color
var studio := SubViewport.new()
var model: Node3D
var swatch := ColorRect.new()


func _label(column: VBoxContainer, label: Label, points: int, tint: Color) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	column.add_child(label)


func open_for(owner: PlayerProfile, id: StringName) -> void:
	profile = owner
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("#111c25")
	panel.set_content_margin_all(22)
	panel.set_corner_radius_all(12)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var surface := PanelContainer.new()
	surface.add_theme_stylebox_override("panel", panel)
	add_child(surface)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	surface.add_child(column)
	_label(column, balance, 21, Color("#71dcc3"))
	var car_tabs: Array[Button] = []
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var group := ButtonGroup.new()
	for car_id in CarSpec.IDS:
		var car_tile := Button.new()
		car_tile.custom_minimum_size = Vector2(142, 68)
		car_tile.toggle_mode = true
		car_tile.button_group = group
		car_tile.text = CarSpec.of(car_id).display_name
		car_tile.pressed.connect(select_model.bind(car_id))
		row.add_child(car_tile)
		car_tabs.append(car_tile)
	for truck in CarSpec.TRUCKS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(150, 68)
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(select_model.bind(truck))
		row.add_child(button)
		tabs.append(button)
	for tractor in HAULERS:
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(138, 68)
		tile.toggle_mode = true
		tile.button_group = group
		tile.text = "Kifaru\nSleeper" if tractor == &"tractor_kifaru" else "Nyati\nSleeper"
		tile.pressed.connect(show_hauler.bind(tractor))
		row.add_child(tile)
	for tab: Button in row.get_children():
		_style(tab)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 20)
	column.add_child(layout)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 12)
	layout.add_child(left)
	layout.add_child(part_column)
	part_column.custom_minimum_size.x = 252
	part_column.add_theme_constant_override("separation", 9)
	_showroom(left)
	swatch.custom_minimum_size.y = 5
	left.add_child(swatch)
	_label(left, details, 23, Color.WHITE)
	_label(left, equipment, 17, Color("#ccdae5"))
	_label(left, status, 16, Color("#ffc97d"))
	for i in CarSpec.PARTS.size():
		var part := Button.new()
		part.custom_minimum_size = Vector2(245, 48)
		part.pressed.connect(cycle_part.bind(i))
		part_column.add_child(part)
		_style(part)
		kits.append(part)
	angle.custom_minimum_size.y = 42
	angle.pressed.connect(_zoom)
	part_column.add_child(angle)
	listen.text = "Preview horn"
	listen.pressed.connect(_sound)
	part_column.add_child(listen)
	for control in [listen, angle, library]:
		_style(control)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	for button in [buy, finish, drive]:
		button.custom_minimum_size.y = 56
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style(button)
		actions.add_child(button)
	drive.add_theme_stylebox_override("normal", _plate(Color("#166457")))
	buy.pressed.connect(_trade)
	finish.pressed.connect(_finish)
	drive.pressed.connect(_close)
	library.text = "Open music folder   /   Add your MP3 or Ogg files"
	library.pressed.connect(func() -> void:
		DirAccess.make_dir_recursive_absolute("user://TruckRadio")
		OS.shell_open(ProjectSettings.globalize_path("user://TruckRadio")))
	column.add_child(library)
	select_model(id)
	if id in CarSpec.IDS:
		car_tabs[CarSpec.IDS.find(id)].set_pressed_no_signal(true)
		car_tabs[CarSpec.IDS.find(id)].grab_focus()
	else:
		tabs[CarSpec.TRUCKS.find(id)].grab_focus()


func select_model(id: StringName) -> void:
	selected = id
	buy.visible = true
	pending = false
	var spec := CarSpec.of(id)
	var owned := profile.fleet.has(id)
	var credit := profile.truck_balance()
	balance.text = "GARAGE     /     Fleet %d of 3     /     KSh %.2fM available" % [profile.fleet.size(), credit / 1e6]
	for i in tabs.size():
		var truck := CarSpec.TRUCKS[i]
		tabs[i].text = "%s\n%s" % [CarSpec.of(truck).display_name,
			"In garage" if profile.fleet.has(truck) else "KSh %.2fM" % (CarSpec.PRICES[truck] / 1e6)]
		tabs[i].set_pressed_no_signal(truck == id)
	part_column.visible = id in CarSpec.TRUCKS
	library.visible = id in [&"beba_240", &"rift_320"]
	if id in CarSpec.IDS:
		buy.hide()
		finish.hide()
		swatch.color = spec.paint
		details.text = spec.display_name
		equipment.text = "%d gears    /    %.1f t    /    %d km/h" % [spec.gears.size(), spec.mass / 1000., spec.top_speed_kmh]
		status.text = "Ready to drive"
		drive.text = "Select " + spec.display_name + " and return"
		_display(spec.model, spec.paint)
		camera.look_at_from_position(Vector3(6.4, 2.85, -6.0), Vector3(0, .89, 0))
		studio.render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	details.text = CarSpec.TRIMS[id]
	equipment.text = "%d hp    /    %d Nm    /    %d gears    /    9 tonnes\n%s" % [
		int(String(id).get_slice("_", 1)), roundi(spec.torque_curve[1].y), spec.gears.size(),
		"Navigation and rear camera" if id == &"city_180" else "Navigation and local audio    •    K play / pause    Shift+K next"]
	drive.text = "Select " + spec.display_name + " and return"
	var finish_index: int = profile.fleet.get(id, 0)
	swatch.color = CarSpec.trim_colour(id, finish_index)
	_display(spec.model, spec.paint)
	_load_parts(id)
	buy.disabled = not owned and credit < CarSpec.PRICES[id]
	buy.text = ("Trade in" if owned else "Buy") + "    KSh %.2fM" % (CarSpec.PRICES[id] / 1e6)
	finish.visible = owned
	if owned:
		finish.text = "Upholstery   /   " + CarSpec.FINISHES[profile.fleet[id]]
	status.text = "Trade in a truck to free up funds." if buy.disabled else (
		"Parts included   •   Changes saved to garage" if owned else "Preview parts below   •   Buy to keep your build")


func _trade() -> void:
	if not pending:
		pending = true
		buy.text = "Confirm   ·   " + buy.text
		return
	_apply(-1 if profile.fleet.has(selected) else 0)


func _finish() -> void:
	_apply((profile.fleet[selected] + 1) % CarSpec.FINISHES.size())


func _apply(value: int) -> void:
	var saved := profile.change_truck(selected, value, choices)
	if saved and value == -1:
		preview.erase(selected)
	select_model(selected)
	if not saved:
		status.text = "Could not save. Your garage is unchanged."



## The preview renders once per selection and is released when the shop closes.
func _showroom(column: VBoxContainer) -> void:
	studio.own_world_3d = true
	studio.size = Vector2i(1440, 568)
	studio.msaa_3d = Viewport.MSAA_2X
	add_child(studio)
	var image := TextureRect.new()
	image.texture = studio.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(795, 314)
	column.add_child(image)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("#526573")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("#dfeeff")
	camera.environment.ambient_light_energy = .70
	camera.fov = 23
	studio.add_child(camera)
	camera.look_at_from_position(Vector3(9.6, 4.15, -8.25), Vector3(0, 1.63, 0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-51, 145, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 24
	sun.light_energy = 1.6
	studio.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var ground := PlaneMesh.new()
	ground.size = Vector2(80, 80)
	floor_mesh.mesh = ground
	var finish_floor := StandardMaterial3D.new()
	finish_floor.albedo_color = Color("#465969")
	floor_mesh.material_override = finish_floor
	studio.add_child(floor_mesh)

func show_hauler(tractor: StringName) -> void:
	part_column.show()
	library.hide()
	pending = false
	buy.visible = false
	finish.visible = false
	var cold := tractor == &"tractor_kifaru"
	details.text = "Kifaru   /   Lake Fresh refrigerated trailer" if cold else "Nyati   /   Curtain-side trailer"
	equipment.text = "Sleeper cab    •    Tandem rear axles    •    12.4 m semi-trailer"
	status.text = "Highway traffic preview    •    Choose a rigid truck above to drive"
	drive.text = "Back to " + CarSpec.of(selected).display_name
	swatch.color = Color("#207185") if cold else Color("#b04725")
	_display(tractor, swatch.color, &"trailer_cold" if cold else &"trailer_curtain")
	_load_parts(tractor)


func _display(kind: StringName, colour: Color, trailer: StringName = &"") -> void:
	if model != null and model.name == kind:
		return
	if model != null:
		model.free()
	model = (load(VehicleKinds.DIR.path_join("%s.glb" % kind)) as PackedScene).instantiate()
	model.name = kind
	original_colour = colour
	paint_materials.clear()
	studio.add_child(model)
	if trailer != &"":
		var rear := (load(VehicleKinds.DIR.path_join("%s.glb" % trailer)) as PackedScene).instantiate() as Node3D
		model.add_child(rear)
		rear.position = (model.get_node("Fifth") as Node3D).position - (rear.get_node("Hitch") as Node3D).position
		camera.look_at_from_position(Vector3(15.8, 5.32, -7.46), Vector3(0, 1.51, 4.1))
	else:
		camera.look_at_from_position(Vector3(9.6, 4.15, -8.25), Vector3(0, 1.63, 0))
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = not ("_LOD" in String(mesh.name))
		for surface in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if mat != null and mat.resource_name == "paint":
				var paint := mat.duplicate() as StandardMaterial3D
				paint.albedo_color = colour
				paint_materials.append(paint)
				mesh.set_surface_override_material(surface, paint)
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE

func _load_parts(id: StringName) -> void:
	active = id
	near_view = false
	choices = profile.equipment.get(id, preview.get(id, [0, 0, 0, 0, 0])).duplicate()
	_update_parts()
	_pose()


func cycle_part(index: int) -> void:
	var next := choices.duplicate()
	next[index] = (next[index] + 1) % CarSpec.PARTS[index].size()
	if profile.fleet.has(active) and not profile.fit_parts(active, next):
		status.text = "Could not save these parts."
		return
	pending = false
	if buy.visible:
		buy.text = ("Trade in" if profile.fleet.has(active) else "Buy") + "    KSh %.2fM" % (CarSpec.PRICES[active] / 1e6)
	choices = next
	preview[active] = next
	_update_parts()


func _update_parts() -> void:
	if is_instance_valid(rig):
		rig.free()
	for i in kits.size():
		kits[i].text = ["Bumper", "Lamps", "Horn", "Trim", "Paint"][i] + "   /   " + CarSpec.PARTS[i][choices[i]]
	for paint in paint_materials:
		paint.albedo_color = original_colour if choices[4] == 0 else CarSpec.PAINTS[choices[4]]
	if choices.slice(0, 4) != [0, 0, 0, 0]:
		var parts := preload("res://car/truck_equipment.gd").new()
		parts.fit(choices, active in HAULERS, active == &"tractor_nyati")
		parts.light(true)
		model.add_child(parts)
		rig = parts
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE


func _zoom() -> void:
	near_view = not near_view
	_pose()


func _pose() -> void:
	angle.text = "Full vehicle" if near_view else "Inspect cab"
	if near_view:
		var high := active in HAULERS
		camera.look_at_from_position(Vector3(5.5,3.54,-11.5), Vector3(0,1.98 if high else 1.67,-2.41))
	elif active in HAULERS:
		camera.look_at_from_position(Vector3(15.8,5.32,-7.46), Vector3(0,1.51,4.1))
	else:
		camera.look_at_from_position(Vector3(9.6,4.15,-8.25), Vector3(0,1.63,0))
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE


func _sound() -> void:
	if listen.disabled:
		return
	listen.disabled = true
	var voices: Array[AudioStreamPlayer] = []
	for pitch: float in [[1.0], [.64], [.64, .8]][choices[2]]:
		var voice := AudioStreamPlayer.new()
		voice.stream = TrafficAudio._stream(&"horn")
		voice.pitch_scale = pitch
		voice.volume_db = -12.0
		voice.bus = &"Impacts"
		add_child(voice)
		voices.append(voice)
		voice.play()
	await get_tree().create_timer(.55).timeout
	for voice in voices:
		voice.queue_free()
	listen.disabled = false

func _plate(colour: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(6)
	style.bg_color = colour
	return style


func _style(button: Button) -> void:
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_stylebox_override("normal", _plate(Color("#233642")))
	button.add_theme_stylebox_override("hover", _plate(Color("#335564")))
	button.add_theme_stylebox_override("pressed", _plate(Color("#b1531b")))
	button.add_theme_stylebox_override("hover_pressed", _plate(Color("#c56123")))

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if is_queued_for_deletion():
		return
	chosen.emit(selected)
	queue_free()
