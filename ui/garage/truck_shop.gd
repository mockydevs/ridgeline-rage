extends PopupPanel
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
const HAULERS: Array[StringName] = [&"tractor_kifaru", &"tractor_nyati"]
var camera := Camera3D.new()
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
	add_theme_stylebox_override("panel", panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	_label(column, balance, 19, Color("#71dcc3"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var group := ButtonGroup.new()
	for truck in CarSpec.TRUCKS:
		var button := Button.new()
		button.custom_minimum_size = Vector2(146, 76)
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(select_model.bind(truck))
		row.add_child(button)
		tabs.append(button)
	for tractor in HAULERS:
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(124, 76)
		tile.toggle_mode = true
		tile.button_group = group
		tile.text = "Kifaru\nSleeper" if tractor == &"tractor_kifaru" else "Nyati\nSleeper"
		tile.pressed.connect(show_hauler.bind(tractor))
		row.add_child(tile)
	_showroom(column)
	swatch.custom_minimum_size.y = 5
	column.add_child(swatch)
	_label(column, details, 23, Color.WHITE)
	_label(column, equipment, 17, Color("#ccdae5"))
	_label(column, status, 16, Color("#ffc97d"))
	for button in [buy, finish, drive]:
		button.custom_minimum_size.y = 42
		column.add_child(button)
	buy.pressed.connect(_trade)
	finish.pressed.connect(_finish)
	drive.pressed.connect(hide)
	var library := Button.new()
	library.text = "Open music folder   /   Add your MP3 or Ogg files"
	library.pressed.connect(func() -> void:
		DirAccess.make_dir_recursive_absolute("user://TruckRadio")
		OS.shell_open(ProjectSettings.globalize_path("user://TruckRadio")))
	column.add_child(library)
	popup_hide.connect(func() -> void:
		chosen.emit(selected)
		queue_free())
	select_model(id)
	popup_centered()
	tabs[CarSpec.TRUCKS.find(id)].grab_focus()


func select_model(id: StringName) -> void:
	selected = id
	buy.visible = true
	pending = false
	var spec := CarSpec.of(id)
	var owned := profile.fleet.has(id)
	var credit := profile.truck_balance()
	balance.text = "TRUCK SHOP     /     Garage %d of 3     /     KSh %.2fM available" % [profile.fleet.size(), credit / 1e6]
	for i in tabs.size():
		var truck := CarSpec.TRUCKS[i]
		tabs[i].text = "%s\n%s" % [CarSpec.of(truck).display_name,
			"In garage" if profile.fleet.has(truck) else "KSh %.2fM" % (CarSpec.PRICES[truck] / 1e6)]
		tabs[i].set_pressed_no_signal(truck == id)
	details.text = CarSpec.TRIMS[id]
	equipment.text = "%d hp    /    %d Nm    /    %d gears    /    9 tonnes\n%s" % [
		int(String(id).get_slice("_", 1)), roundi(spec.torque_curve[1].y), spec.gears.size(),
		"Navigation and rear camera" if id == &"city_180" else "Navigation and local audio    •    K play / pause    Shift+K next"]
	drive.text = "Select " + spec.display_name + " and return"
	var finish_index: int = profile.fleet.get(id, 0)
	swatch.color = CarSpec.trim_colour(id, finish_index)
	_display(spec.model, spec.paint)
	buy.disabled = not owned and credit < CarSpec.PRICES[id]
	buy.text = ("Trade in" if owned else "Buy") + "    KSh %.2fM" % (CarSpec.PRICES[id] / 1e6)
	finish.visible = owned
	if owned:
		finish.text = "Change upholstery colour    /    " + CarSpec.FINISHES[profile.fleet[id]]
	status.text = "Trade in a truck to free up funds." if buy.disabled else "Free test drives    •    Full trade-in value"


func _trade() -> void:
	if not pending:
		pending = true
		buy.text = "Confirm   ·   " + buy.text
		return
	_apply(-1 if profile.fleet.has(selected) else 0)


func _finish() -> void:
	_apply((profile.fleet[selected] + 1) % CarSpec.FINISHES.size())


func _apply(value: int) -> void:
	var saved := profile.change_truck(selected, value)
	select_model(selected)
	if not saved:
		status.text = "Could not save. Your garage is unchanged."



## The preview renders once per selection and is released when the shop closes.
func _showroom(column: VBoxContainer) -> void:
	studio.own_world_3d = true
	studio.size = Vector2i(1440, 480)
	studio.msaa_3d = Viewport.MSAA_2X
	add_child(studio)
	var image := TextureRect.new()
	image.texture = studio.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.custom_minimum_size = Vector2(720, 240)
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


func _display(kind: StringName, colour: Color, trailer: StringName = &"") -> void:
	if model != null and model.name == kind:
		return
	if model != null:
		model.free()
	model = (load(VehicleKinds.DIR.path_join("%s.glb" % kind)) as PackedScene).instantiate()
	model.name = kind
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
				mesh.set_surface_override_material(surface, paint)
	studio.render_target_update_mode = SubViewport.UPDATE_ONCE
