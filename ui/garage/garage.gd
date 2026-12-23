class_name Garage
extends Node3D
## The workshop screen where a player chooses and customizes a bike. Add it to the tree, then call
## open(). It edits a copy of the profile's build and writes each change back to the profile; the
## file is saved on Ride and Back, and only when the profile came from a file (profile.path).

signal ride_requested(build: BikeBuild)
signal closed

## Quiet time before the model is rebuilt, so scrolling through options does not stutter.
const PREVIEW_DELAY: float = 0.18
const CHANGE_DELAY: float = 0.06
const CACHED_MODELS: int = 3 ## built bikes kept, so hovering back and forth is instant
const HISTORY_LIMIT: int = 50
const LIFT: float = 0.11 ## how far the stand holds the wheels off the floor
const HERO_YAW: float = -122.0 ## degrees; three quarter view of the exhaust side
const SIDE_YAW: float = -90.0
const FOV: float = 34.0

var profile: PlayerProfile
var build: BikeBuild ## the bike as chosen; previews never change it
var ui: GarageUi
var can_return: bool = true ## false when there is no ride behind this screen: Back then asks to quit

var _preview: BikeBuild
var _history: Dictionary[StringName, Array] = {} ## model id -> earlier build dictionaries
var _merge_key: String = ""

var _workshop: GarageWorkshop
var _turntable: Node3D
var _bike_root: Node3D
var _camera: Camera3D
var _visual: BikeVisual
var _shown_key: String = ""
var _shown_shape: String = ""
var _cache: Dictionary[String, BikeVisual] = {} ## oldest first
var _wait: float = -1.0

var _focus_area: StringName = &"whole"
var _user_yaw: float = 0.0
var _user_pitch: float = 0.0
var _zoom: float = 1.0
var _quiet: float = 0.0
var _clock: float = 0.0
var _dragging: bool = false
var _look_at: Vector3 = Vector3(0, 0.66, 0)
var _distance: float = 4.6
var _yaw: float = deg_to_rad(HERO_YAW)
var _pitch: float = 0.2


func _ready() -> void:
	add_pad_actions()
	_workshop = GarageWorkshop.new()
	add_child(_workshop)
	_turntable = Node3D.new()
	_turntable.name = "Turntable"
	_turntable.rotation.y = _yaw
	add_child(_turntable)
	_bike_root = Node3D.new()
	_bike_root.position.y = LIFT
	_turntable.add_child(_bike_root)
	_camera = Camera3D.new()
	_camera.fov = FOV
	add_child(_camera)
	_camera.make_current()
	ui = GarageUi.new()
	ui.garage = self
	add_child(ui)
	if profile != null:
		_start()


func open(p_profile: PlayerProfile) -> void:
	profile = p_profile
	_history.clear()
	if is_node_ready():
		_start()


func _start() -> void:
	var id: StringName = profile.selected
	if BikeCatalog.bike(id) == null:
		id = PlayerProfile.DEFAULT_BIKE
	_load_build(id)
	rebuild_now()
	_place_camera(1.0)
	ui.start()


# --- choosing and changing ---------------------------------------------------------------------

func select_bike(id: StringName) -> void:
	if BikeCatalog.bike(id) == null or (build != null and build.model_id == id):
		return
	_load_build(id)
	_queue(CHANGE_DELAY)
	ui.bike_changed()


func _load_build(id: StringName) -> void:
	build = profile.build_for(id)
	profile.selected = id
	_preview = null
	_merge_key = ""


## Empty part_id means the stock part.
func preview_part(slot: StringName, part_id: StringName) -> void:
	var next: BikeBuild = _copy(build)
	if part_id == &"":
		next.remove(slot)
	elif not next.fit(part_id):
		return
	_preview = null if next.fitted == build.fitted else next
	_queue(PREVIEW_DELAY)
	ui.refresh_numbers()


func clear_preview() -> void:
	if _preview == null:
		return
	_preview = null
	_queue(PREVIEW_DELAY)
	ui.refresh_numbers()


## The build on screen: the preview while there is one.
func shown_build() -> BikeBuild:
	return _preview if _preview != null else build


func previewing() -> bool:
	return _preview != null


func choose_part(slot: StringName, part_id: StringName) -> void:
	var next: BikeBuild = _copy(build)
	if part_id == &"":
		next.remove(slot)
	elif not next.fit(part_id):
		return
	_commit(next)


## Repeated changes with the same merge key (a slider being dragged) are one undo step.
func set_paint(key: StringName, colour: Color, merge: bool = false) -> void:
	if not BikeBuild.PAINT_KEYS.has(key):
		return
	var next: BikeBuild = _copy(build)
	next.paint[key] = Color(colour, 1.0)
	_commit(next, "paint " + String(key) if merge else "")


func clear_paint(key: StringName) -> void:
	var next: BikeBuild = _copy(build)
	next.paint.erase(key)
	_commit(next)


func set_graphic(graphic: String) -> void:
	var next: BikeBuild = _copy(build)
	next.graphic = graphic if BikeBuild.GRAPHICS.has(graphic) else ""
	_commit(next)


func set_number(number: int, merge: bool = false) -> void:
	var next: BikeBuild = _copy(build)
	next.number = clampi(number, 0, BikeBuild.MAX_NUMBER)
	_commit(next, "number" if merge else "")


func randomize_colours(rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var next: BikeBuild = _copy(build)
	var names: Array = GarageUi.SWATCHES.keys()
	var main: int = rng.randi_range(0, names.size() - 1)
	# A second body colour that differs, and quiet frame, rim and seat so it still looks built.
	var second: int = (main + rng.randi_range(1, names.size() - 1)) % names.size()
	var dark: Array[String] = ["171719", "2b2d31", "55585e", "8f9298", "3a2417"]
	next.paint[&"primary"] = Color.html(GarageUi.SWATCHES[names[main]])
	next.paint[&"secondary"] = Color.html(GarageUi.SWATCHES[names[second]])
	next.paint[&"frame_color"] = Color.html(dark[rng.randi_range(0, dark.size() - 1)])
	next.paint[&"rim_color"] = Color.html(dark[rng.randi_range(0, dark.size() - 1)])
	next.paint[&"seat_color"] = Color.html(dark[rng.randi_range(0, 1)])
	_commit(next)


func reset_to_stock() -> void:
	_commit(BikeBuild.stock(build.model_id))


func can_undo() -> bool:
	return build != null and not _history.get(build.model_id, []).is_empty()


func undo() -> void:
	if not can_undo():
		return
	var steps: Array = _history[build.model_id]
	build = BikeBuild.from_dict(steps.pop_back())
	profile.store(build)
	_preview = null
	_merge_key = ""
	_queue(CHANGE_DELAY)
	ui.refresh()


func _commit(next: BikeBuild, merge_key: String = "") -> void:
	var before: Dictionary = build.to_dict()
	_preview = null
	if next.to_dict() != before:
		var steps: Array = _history.get_or_add(build.model_id, [])
		if merge_key.is_empty() or merge_key != _merge_key or steps.is_empty():
			steps.append(before)
			if steps.size() > HISTORY_LIMIT:
				steps.pop_front()
		_merge_key = merge_key
		build = next
		profile.store(build)
	_queue(CHANGE_DELAY)
	ui.refresh()


func ride() -> void:
	_save()
	ride_requested.emit(_copy(build))


func close() -> void:
	if can_return:
		_leave()
	else:
		ui.open_confirm("Quit game?", "Your garage is saved.", "Quit", "Stay", _leave)


func _leave() -> void:
	_save()
	closed.emit()


func _save() -> void:
	if profile != null and not profile.path.is_empty() and not profile.save_to(profile.path):
		ui.show_notice("Could not save your garage")


static func _copy(source: BikeBuild) -> BikeBuild:
	return BikeBuild.from_dict(source.to_dict())


# --- model -------------------------------------------------------------------------------------

## Only what changes the shape or colour; parts that change numbers alone never cause a rebuild.
static func model_key(spec: BikeSpec, look: BikeLook, shape_only: bool = false) -> String:
	var values: Array = [spec.wheelbase, spec.front_radius, spec.rear_radius, spec.front_travel]
	for property: Dictionary in look.get_property_list():
		var name: StringName = property["name"]
		if shape_only and (BikeBuild.PAINT_KEYS.has(name) or name == &"graphic" or name == &"number"):
			continue
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			values.append(look.get(property["name"]))
	return var_to_str(values)


func _queue(delay: float) -> void:
	# A colour-only change costs next to nothing when the model can repaint itself.
	if _can_repaint(shown_build().effective_spec(), shown_build().effective_look()):
		rebuild_now()
	else:
		_wait = delay


func _can_repaint(spec: BikeSpec, look: BikeLook) -> bool:
	return _visual != null and _visual.has_method(&"repaint") and model_key(spec, look, true) == _shown_shape


func _new_visual() -> BikeVisual:
	return BikeVisual.new()


## Shows the current build or preview at once instead of waiting for the debounce.
func rebuild_now() -> void:
	_wait = -1.0
	if build == null:
		return
	var spec: BikeSpec = shown_build().effective_spec()
	var look: BikeLook = shown_build().effective_look()
	var key: String = model_key(spec, look)
	if key == _shown_key:
		return
	if not _cache.has(key) and _can_repaint(spec, look):
		_cache.erase(_shown_key)
		_visual.call(&"repaint", look)
		_cache[key] = _visual
		_shown_key = key
		return
	if _visual != null:
		_bike_root.remove_child(_visual)
	var next: BikeVisual = _cache.get(key)
	_cache.erase(key)
	if next == null:
		next = _new_visual()
		next.build(spec, look)
		next.set_dirt(0.04)
	_cache[key] = next
	_visual = next
	_shown_key = key
	_shown_shape = model_key(spec, look, true)
	_bike_root.add_child(next)
	while _cache.size() > CACHED_MODELS:
		var oldest: String = _cache.keys()[0]
		_cache[oldest].free()
		_cache.erase(oldest)
	_workshop.fit_stand(_turntable, next, LIFT)


func _notification(what: int) -> void:
	# Quitting from the garage must not lose the changes.
	if what == NOTIFICATION_WM_CLOSE_REQUEST and ui != null:
		_save()
	# Cached models that are not in the tree would otherwise outlive the screen.
	if what == NOTIFICATION_PREDELETE:
		for key: String in _cache:
			var model: BikeVisual = _cache[key]
			if is_instance_valid(model) and not model.is_inside_tree():
				model.free()


# --- camera and input --------------------------------------------------------------------------

## Which part of the bike the camera should look at: whole, or a BikePart slot.
func focus_area(area: StringName) -> void:
	if area == _focus_area:
		return
	_focus_area = area
	_user_yaw = 0.0
	_user_pitch = 0.0
	_zoom = 1.0


func rotate_view(yaw: float, pitch: float = 0.0) -> void:
	_user_yaw += yaw
	_user_pitch = clampf(_user_pitch + pitch, -0.15, 0.55)
	_quiet = 0.0


func zoom_view(factor: float) -> void:
	_zoom = clampf(_zoom * factor, 0.6, 1.35)
	_quiet = 0.0


## The view wanted for the focus area: point on the bike, distance, yaw (deg) and pitch (rad).
func _wanted_view() -> Array:
	var spec: BikeSpec = shown_build().effective_spec()
	var half: float = spec.wheelbase * 0.5
	var seat: Vector3 = _visual.seat_transform().origin if _visual != null else Vector3(0, 0.95, 0.2)
	var bars: Vector3 = _visual.grip_transform(true).origin if _visual != null else Vector3(0.35, 1.1, -0.4)
	var engine := Vector3(0, spec.rear_radius + 0.12, 0.05)
	match _focus_area:
		&"tyres", &"wheels": return [Vector3(0, spec.front_radius + 0.05, -half), 2.7, -112.0, 0.12]
		&"suspension": return [Vector3(0, 0.66, -half * 0.45), 3.5, -100.0, 0.1]
		&"brakes": return [Vector3(0, spec.front_radius, -half), 2.2, -68.0, 0.12]
		&"engine": return [engine, 2.4, SIDE_YAW, 0.14]
		&"gearing": return [Vector3(0, spec.rear_radius + 0.05, half * 0.6), 2.5, 92.0, 0.12]
		&"exhaust": return [Vector3(0, spec.rear_radius + 0.25, half * 0.55), 2.8, -68.0, 0.16]
		&"handlebar": return [Vector3(0, bars.y, bars.z), 2.3, -135.0, 0.42]
		&"protection": return [Vector3(0, spec.rear_radius + 0.08, -0.12), 2.8, -115.0, 0.06]
		&"luggage": return [Vector3(0, seat.y - 0.08, half * 0.8), 2.8, -62.0, 0.28]
		&"seat": return [seat, 2.6, -80.0, 0.38]
		&"front_fender": return [Vector3(0, spec.front_radius * 2.0 + 0.1, -half), 2.6, -122.0, 0.22]
		&"headlight", &"wind": return [Vector3(0, bars.y - 0.05, -half * 0.7), 2.6, -148.0, 0.14]
	return [Vector3(0, 0.62, 0), 4.7, HERO_YAW, 0.17]


func _place_camera(weight: float) -> void:
	if build == null:
		return
	var view: Array = _wanted_view()
	var turn: float = deg_to_rad(view[2]) + _user_yaw
	if _focus_area != &"whole":
		turn += sin(_clock * 0.35) * 0.07
	_yaw = lerp_angle(_yaw, turn, weight)
	_turntable.rotation.y = _yaw
	var point: Vector3 = view[0] + Vector3(0, LIFT, 0)
	_look_at = _look_at.lerp(Basis(Vector3.UP, _yaw) * point, weight)
	_distance = lerpf(_distance, view[1] * (1.0 if _focus_area == &"whole" else 1.35) * _zoom, weight)
	_pitch = lerpf(_pitch, clampf(view[3] + _user_pitch, 0.02, 0.8), weight)
	var back := Vector3(0, sin(_pitch), cos(_pitch))
	_camera.position = _look_at + back * _distance
	_camera.basis = Basis(Vector3.RIGHT, -_pitch)
	# The side panels differ in width, so the bike sits in the middle of what is left between them.
	var size: Vector2 = ui.logical_size()
	var shift: float = (GarageUi.LEFT_WIDTH - GarageUi.RIGHT_WIDTH) * 0.5
	_camera.h_offset = -shift / size.y * 2.0 * _distance * tan(deg_to_rad(FOV) * 0.5)


func _process(delta: float) -> void:
	if build == null:
		return
	_clock += delta
	_quiet += delta
	if _wait >= 0.0:
		_wait -= delta
		if _wait < 0.0:
			rebuild_now()
	var turn := Input.get_vector(&"garage_left", &"garage_right", &"garage_up", &"garage_down")
	for pad: int in Input.get_connected_joypads():
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if stick.length() > 0.2:
			turn += stick
		var trigger: float = Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT)
		if absf(trigger) > 0.1:
			zoom_view(1.0 + trigger * delta)
	if turn.length() > 0.01:
		rotate_view(turn.x * delta * 2.2, turn.y * delta * 0.8)
	# A slow turn while nobody is steering the view.
	if _focus_area == &"whole" and _quiet > 4.0:
		_user_yaw += delta * 0.12
	_place_camera(1.0 - exp(-delta * 5.0))


func _unhandled_input(event: InputEvent) -> void:
	if build == null:
		return
	if event is InputEventMouseButton:
		var button: InputEventMouseButton = event
		if button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_view(0.92)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_view(1.09)
		return
	if event is InputEventMouseMotion:
		if _dragging and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			rotate_view(event.relative.x * 0.008, event.relative.y * 0.004)
		return
	if ui.handle_shortcut(event):
		get_viewport().set_input_as_handled()


## Godot's UI actions have no face buttons by default here, and view keys need names.
static func add_pad_actions() -> void:
	for pair: Array in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		var event := InputEventJoypadButton.new()
		event.button_index = pair[1]
		event.device = -1
		if not InputMap.action_has_event(pair[0], event):
			InputMap.action_add_event(pair[0], event)
	var keys: Dictionary = {&"garage_left": KEY_A, &"garage_right": KEY_D, &"garage_up": KEY_W, &"garage_down": KEY_S}
	for action: StringName in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = keys[action]
			InputMap.action_add_event(action, key)
