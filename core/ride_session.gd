class_name RideSession
extends Node3D
## The first playable scene: one test park, one bike, and the camera, input and HUD that go with it.
## Input is sampled once per physics step and handed to the bike before it integrates. The bike
## model is posed every frame from the physics state, interpolated between physics steps.

const SAFE_SAMPLE_SECONDS: float = 0.25 ## how often an upright, grounded spot is remembered
const SAFE_HISTORY: int = 80 ## samples kept: 20 s
const SAFE_AGE: float = 1.0 ## a respawn spot must be at least this long before the crash
const UPRIGHT_COS: float = 0.94 ## cosine of the most lean allowed relative to the ground normal
const STUCK_DISTANCE: float = 3.0 ## closer than this to the last respawn means the bike is stuck
const CRASH_RESPAWN_SECONDS: float = 4.0
const MESSAGE_SECONDS: float = 3.0
const STARTING_MODEL: StringName = &"savanna_450"
const ASSIST_NAMES: PackedStringArray = ["ARCADE", "STANDARD", "SIMULATION"]
## Heading per zone, as in RideHarness: 0 faces -Z. Zones not listed are ridden towards -Z.
const ZONE_HEADINGS: Dictionary = {&"hill": PI * 0.5, &"berm": -PI * 0.5}

var bike: Bike
var player_input: PlayerInput

var _park: TestPark
var _visual: BikeVisual
var _camera: ChaseCamera
var _hud: RideHud
var _pause_menu: PauseMenu
var _title: Label
var _hint: Label
var _controls: Label
var _assist: Bike.Assist = Bike.Assist.STANDARD
var _model_id: StringName = &""
var _current_input: RiderInput = RiderInput.new()
var _sim_time: float = 0.0
var _spots: Array[SafeSpot] = []
var _last_spot_time: float = -INF
var _respawn_origin: Vector3 = Vector3.ZERO
var _crash_started: float = -1.0
var _message_left: float = 0.0
## Visual pose at the last two physics steps: steer (rad), front and rear compression (m),
## front and rear wheel spin angle (rad). Interpolated in sync_visual.
var _pose_previous: PackedFloat32Array = PackedFloat32Array()
var _pose_current: PackedFloat32Array = PackedFloat32Array()


## One remembered place the rider was upright on the ground.
class SafeSpot extends RefCounted:
	var time: float
	var position: Vector3
	var forward: Vector3

	func _init(p_time: float, p_position: Vector3, p_forward: Vector3) -> void:
		time = p_time
		position = p_position
		forward = p_forward


## Pause menu. Runs while the tree is paused so it can take keyboard and gamepad input.
class PauseMenu extends CanvasLayer:
	signal resume_requested
	signal quit_requested

	var _resume: Button

	func _ready() -> void:
		layer = 20
		process_mode = Node.PROCESS_MODE_ALWAYS
		visible = false
		var dim := ColorRect.new()
		dim.color = Color(0.0, 0.0, 0.0, 0.6)
		dim.set_anchors_preset(Control.PRESET_FULL_RECT)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dim)
		var centre := CenterContainer.new()
		centre.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(centre)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 14)
		centre.add_child(column)
		var heading := Label.new()
		heading.text = "Paused"
		heading.add_theme_font_size_override("font_size", 44)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(heading)
		_resume = _button("Resume")
		_resume.pressed.connect(func() -> void: resume_requested.emit())
		column.add_child(_resume)
		var quit := _button("Quit")
		quit.pressed.connect(func() -> void: quit_requested.emit())
		column.add_child(quit)

	func open() -> void:
		visible = true
		_resume.grab_focus()

	func _unhandled_input(event: InputEvent) -> void:
		if not visible:
			return
		var key: InputEventKey = event as InputEventKey
		var pad: InputEventJoypadButton = event as InputEventJoypadButton
		var pressed: bool = (key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE) \
				or (pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START)
		if pressed:
			resume_requested.emit()
			get_viewport().set_input_as_handled()

	static func _button(text: String) -> Button:
		var button := Button.new()
		button.text = text
		button.custom_minimum_size = Vector2(280.0, 56.0)
		button.add_theme_font_size_override("font_size", 26)
		return button


func _ready() -> void:
	_park = TestPark.new()
	add_child(_park)
	_camera = ChaseCamera.new()
	add_child(_camera)
	_camera.make_current()
	player_input = PlayerInput.new()
	add_child(player_input)
	_hud = RideHud.new()
	add_child(_hud)
	_build_overlay()
	spawn_bike(BikeBuild.stock(STARTING_MODEL))


## Replaces the bike with one built from build. The new bike keeps the position and heading of
## the old one; on the first spawn it starts at the park's spawn point.
func spawn_bike(build: BikeBuild) -> void:
	var carry: Transform3D = _park.spawn_transform()
	if bike != null:
		carry = _ground_pose(bike.global_position, -bike.global_basis.z)
		bike.queue_free()
		bike = null
		_visual = null

	var spec: BikeSpec = build.effective_spec()
	_model_id = build.model_id
	bike = Bike.new()
	bike.name = "Bike"
	bike.setup(spec)
	bike.ground = _park
	bike.input = _current_input
	bike.assist = _assist
	add_child(bike)

	_visual = BikeVisual.new()
	_visual.name = "Visual"
	# The visual is placed by hand from the interpolated bike transform in sync_visual.
	_visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	bike.add_child(_visual)
	_visual.build(spec, build.effective_look())

	_camera.target = bike
	_hud.set_spec(spec)
	_place(carry)


## Puts the bike back on the ground: at the last safe spot, or at the spawn point when there is
## none or the bike has not left its last respawn point.
func respawn() -> void:
	if bike == null:
		return
	var reference: float = _crash_started if _crash_started >= 0.0 else _sim_time
	var spot: SafeSpot = _spot_before(reference - SAFE_AGE)
	var stuck: bool = bike.global_position.distance_to(_respawn_origin) <= STUCK_DISTANCE
	if spot == null or stuck:
		_place(_park.spawn_transform())
	else:
		_place(_ground_pose(spot.position, spot.forward))


## Puts the bike on the ground in zone index (order of TestPark.zones()), facing a sensible way.
func teleport_zone(index: int) -> void:
	var zones: Array[StringName] = _park.zones()
	if bike == null or index < 0 or index >= zones.size():
		return
	var zone: StringName = zones[index]
	var at: Vector3 = _park.to_global(_park.zone_center(zone))
	var heading: float = ZONE_HEADINGS.get(zone, 0.0)
	_place(_ground_pose(at, Vector3(sin(heading), 0.0, -cos(heading))))
	_flash(String(zone).replace("_", " ").capitalize())


func set_paused(value: bool) -> void:
	get_tree().paused = value
	if value:
		_pause_menu.open()
	else:
		_pause_menu.visible = false


## Poses the visual at the bike's interpolated transform. Called every frame from _process.
func sync_visual() -> void:
	if bike == null or _visual == null:
		return
	var t: float = Engine.get_physics_interpolation_fraction()
	_visual.global_transform = bike.get_global_transform_interpolated()
	var prev: PackedFloat32Array = _pose_previous
	var cur: PackedFloat32Array = _pose_current
	_visual.pose(lerpf(prev[0], cur[0], t), lerpf(prev[1], cur[1], t), lerpf(prev[2], cur[2], t),
			lerp_angle(prev[3], cur[3], t), lerp_angle(prev[4], cur[4], t))


func _physics_process(delta: float) -> void:
	_sim_time += delta
	if bike == null:
		return
	_pose_previous = _pose_current
	_pose_current = _pose_now()
	# Sampled once, before this step's integration reads it.
	_current_input = player_input.sample(delta)
	bike.input = _current_input
	if _current_input.reset:
		respawn()
	_track_crash()
	_record_safe_spot()


func _process(delta: float) -> void:
	sync_visual()
	if bike == null:
		return
	_hud.show_state(bike.get_state(), _current_input.throttle, _current_input.front_brake, _surface_id())
	_hint.visible = bike.is_crashed
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_title.visible = false


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		var code: int = key.keycode
		if code == KEY_N:
			_cycle_bike(1)
		elif code == KEY_P:
			_cycle_bike(-1)
		elif code == KEY_T:
			_cycle_assist()
		elif code == KEY_ESCAPE:
			set_paused(true)
		elif code >= KEY_1 and code <= KEY_7:
			teleport_zone(code - KEY_1)
		else:
			return
		get_viewport().set_input_as_handled()
		return
	var pad: InputEventJoypadButton = event as InputEventJoypadButton
	if pad != null and pad.pressed:
		if pad.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			_cycle_bike(1)
		elif pad.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_cycle_bike(-1)
		elif pad.button_index == JOY_BUTTON_START:
			set_paused(true)
		else:
			return
		get_viewport().set_input_as_handled()


func _cycle_bike(step: int) -> void:
	var models: Array[BikeModel] = BikeCatalog.bikes()
	if models.is_empty():
		return
	var index: int = posmod(_current_model_index(models) + step, models.size())
	var model: BikeModel = models[index]
	spawn_bike(BikeBuild.for_model(model))
	_flash("%s  -  %s" % [model.display_name, model.category.capitalize()])


func _cycle_assist() -> void:
	_assist = ((int(_assist) + 1) % 3) as Bike.Assist
	if bike != null:
		bike.assist = _assist
	_flash("Assist: " + ASSIST_NAMES[int(_assist)])


func _current_model_index(models: Array[BikeModel]) -> int:
	for i: int in models.size():
		if models[i].id == _model_id:
			return i
	return 0


## Remembers upright, grounded spots, and detects the crash.
func _track_crash() -> void:
	if not bike.is_crashed:
		_crash_started = -1.0
		return
	if _crash_started < 0.0:
		_crash_started = _sim_time
	elif _sim_time - _crash_started >= CRASH_RESPAWN_SECONDS:
		respawn()


func _record_safe_spot() -> void:
	if bike.is_crashed or _sim_time - _last_spot_time < SAFE_SAMPLE_SECONDS:
		return
	if not (bike.front_wheel.contact and bike.rear_wheel.contact):
		return
	var ground_normal: Vector3 = (bike.front_wheel.normal + bike.rear_wheel.normal).normalized()
	if bike.global_basis.y.dot(ground_normal) < UPRIGHT_COS:
		return
	_last_spot_time = _sim_time
	_spots.append(SafeSpot.new(_sim_time, bike.global_position, -bike.global_basis.z))
	if _spots.size() > SAFE_HISTORY:
		_spots.pop_front()


func _spot_before(time: float) -> SafeSpot:
	for i: int in range(_spots.size() - 1, -1, -1):
		if _spots[i].time <= time:
			return _spots[i]
	return null


## Resets the bike to target and starts a fresh history, so no later respawn jumps back over it.
func _place(target: Transform3D) -> void:
	bike.reset_to(target)
	_spots.clear()
	_last_spot_time = -INF
	_crash_started = -1.0
	_respawn_origin = bike.global_position
	_pose_previous = _pose_now()
	_pose_current = _pose_previous
	_camera.snap()
	sync_visual()


## Upright on the ground at the xz of at, with the nose along forward (projected on the ground).
func _ground_pose(at: Vector3, forward: Vector3) -> Transform3D:
	var point := Vector3(at.x, 0.0, at.z)
	point.y = _park.height_at(point)
	var up: Vector3 = _park.normal_at(point)
	var nose: Vector3 = (forward - up * forward.dot(up)).normalized()
	return Transform3D(Basis(nose.cross(up), up, -nose), point)


func _pose_now() -> PackedFloat32Array:
	return PackedFloat32Array([
		bike.get_state().steer * Balance.MAX_BAR,
		bike.front_wheel.compression,
		bike.rear_wheel.compression,
		bike.front_wheel.spin_angle,
		bike.rear_wheel.spin_angle,
	])


func _surface_id() -> StringName:
	return bike.rear_wheel.surface_id if bike.rear_wheel.contact else bike.front_wheel.surface_id


func _flash(text: String) -> void:
	_title.text = text
	_title.visible = true
	_message_left = MESSAGE_SECONDS


func _build_overlay() -> void:
	var overlay := CanvasLayer.new()
	overlay.name = "Overlay"
	overlay.layer = 11
	add_child(overlay)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(root)

	_title = _label(28)
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.offset_top = 16.0
	_title.visible = false
	root.add_child(_title)

	_hint = _label(28)
	_hint.text = "Backspace / Back to get up"
	_hint.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.offset_top = 64.0
	_hint.visible = false
	root.add_child(_hint)

	_controls = _label(20)
	_controls.text = "N / P: next / previous bike   T: assist level   1-7: park zones   Esc / Start: pause"
	_controls.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_controls.offset_left = 16.0
	_controls.offset_bottom = -16.0
	root.add_child(_controls)

	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.resume_requested.connect(set_paused.bind(false))
	_pause_menu.quit_requested.connect(get_tree().quit)


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
