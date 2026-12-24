class_name Game
extends Node
## The whole game's flow: the garage, then a ride, and back. It owns the player's profile and
## fades between the two screens.

signal screen_changed

const SLOW_BUILD_MS: float = 100.0
const SMOOTH_FRAME_MS: float = 40.0
const SMOOTH_FRAMES: int = 5 ## in a row, before a new screen is shown
const SETTLE_MS: int = 2500 ## but never waited for longer than this

var profile_path: String = PlayerProfile.DEFAULT_PATH ## set before adding to the tree
var quit_action: Callable ## what quitting does; empty quits the program
var fade_seconds: float = 0.2

var graphics_path: String = "user://graphics.json"
var graphics: GraphicsSettings
var graphics_panel: GraphicsPanel
var names_panel: NamesPanel
var _original_limit: int
var profile: PlayerProfile
var garage: Garage
var menu: StartMenu ## the start screen, over the garage
var _from_menu: bool = false ## the garage was opened from the start screen, so Back goes there
## The ride in progress. Out of the tree while the garage is open from its pause menu.
var session: RideSession
var drive: DriveSession ## the drive in progress, when travelling by car instead
var busy: bool = false ## true while changing screens

var _shade: ColorRect
var _loading: Label
var _build_ms: Dictionary[StringName, float] = {} ## how long each screen took to build last time


func _ready() -> void:
	if SmokeTest.wanted():
		add_child.call_deferred(SmokeTest.new(self))
	_original_limit = Engine.max_fps
	if profile_path != PlayerProfile.DEFAULT_PATH and graphics_path == "user://graphics.json":
		graphics_path = ""
	_apply_graphics(GraphicsSettings.load_from(graphics_path))
	_build_fade()
	profile = PlayerProfile.load_from(profile_path)
	# Names drawn for the rivals are kept from the start.
	if profile.names.fresh and not profile.path.is_empty():
		profile.save_to(profile.path)
	_change(&"garage", _open_menu)


func quit_game() -> void:
	if not profile.path.is_empty():
		profile.save_to(profile.path)
	if quit_action.is_valid():
		quit_action.call()
	else:
		get_tree().quit()


func _on_ride_requested(build: BikeBuild) -> void:
	if busy:
		return
	profile.selected = build.model_id
	profile.store(build)
	if not profile.path.is_empty():
		profile.save_to(profile.path)
	# Each map takes its own time to build, so each has its own say on the loading message.
	_change(StringName("ride_" + profile.map), _start_ride.bind(build))


func _on_garage_requested() -> void:
	if not busy:
		_change(&"garage", _open_garage)


func _on_garage_closed() -> void:
	if busy:
		return
	if session == null and _from_menu:
		_show_menu()
	elif session == null:
		quit_game()
	else:
		_change(&"resume", _resume_ride)


## Leaves the ride for good and goes back to the start screen.
func _on_menu_requested() -> void:
	if not busy:
		_change(&"menu", _leave_ride)


func _leave_ride() -> void:
	if session != null:
		session.set_paused(false)
		session.free()
		session = null
	if drive != null:
		drive.set_paused(false)
		drive.free()
		drive = null
	_open_menu()


func _open_menu() -> void:
	_open_garage()
	_show_menu()


func _show_menu() -> void:
	_from_menu = false
	garage.can_return = false
	menu = StartMenu.new()
	menu.map_id = profile.map if profile.has_ridden_choice else MapCatalog.MAI_MAHIU
	menu.mode = profile.mode
	menu.skill = profile.rival_skill
	menu.time = profile.time
	menu.vehicle = profile.vehicle
	menu.ride_chosen.connect(_on_menu_ride)
	menu.garage_requested.connect(_on_menu_garage)
	menu.graphics_requested.connect(_show_graphics)
	menu.names_requested.connect(_show_names)
	menu.quit_requested.connect(quit_game)
	# The garage's own panels would take the focus from under the menu.
	garage.ui.root.visible = false
	add_child(menu)


func _show_graphics() -> void:
	if busy or graphics_panel != null:
		return
	menu.hide()
	graphics_panel = GraphicsPanel.new(graphics, graphics_path)
	graphics_panel.applied.connect(_apply_graphics)
	graphics_panel.closed.connect(_close_graphics)
	add_child(graphics_panel)


func _close_graphics() -> void:
	graphics_panel.hide()
	graphics_panel.queue_free()
	graphics_panel = null
	menu.show()
	menu.graphics_button.grab_focus()


func _show_names() -> void:
	if busy or names_panel != null or graphics_panel != null:
		return
	menu.hide()
	names_panel = NamesPanel.new(profile)
	names_panel.closed.connect(_close_names)
	add_child(names_panel)


func _close_names() -> void:
	names_panel.hide()
	names_panel.queue_free()
	names_panel = null
	menu.show()
	menu.names_button.grab_focus()


func _apply_graphics(options: GraphicsSettings) -> void:
	graphics = options
	graphics.apply_viewport(get_viewport())
	Engine.max_fps = graphics.limit if graphics.limit > 0 else _original_limit


func _exit_tree() -> void:
	Engine.max_fps = _original_limit


func _keep_choice() -> void:
	profile.map = menu.map_id
	profile.mode = menu.mode
	profile.rival_skill = menu.skill
	profile.time = menu.time
	profile.vehicle = menu.vehicle
	profile.has_ridden_choice = true
	if not profile.path.is_empty():
		profile.save_to(profile.path)


func _on_menu_ride() -> void:
	if busy:
		return
	_keep_choice()
	if profile.vehicle == PlayerProfile.MOTORBIKE:
		garage.ui.ride_button.pressed.emit()
	else:
		start_drive()


## Sets off in the profile's car, from the start screen.
func start_drive() -> void:
	_change(StringName("drive_" + profile.map), _start_drive)


func _start_drive() -> void:
	_close_garage()
	if session != null:
		session.free()
		session = null
	drive = DriveSession.new()
	drive.name = "Drive"
	drive.profile = profile
	drive.car_id = profile.vehicle
	drive.start_map = profile.map
	drive.start_time = profile.time
	drive.menu_requested.connect(_on_menu_requested)
	drive.quit_requested.connect(quit_game)
	add_child(drive)
	graphics.apply_map(drive.map.node)
	if graphics.adaptive or graphics.show_stats:
		drive.add_child(GraphicsMonitor.new(graphics))


func _on_menu_garage() -> void:
	if busy:
		return
	_keep_choice()
	_close_menu()
	_from_menu = true
	garage.can_return = true
	garage.ui.root.visible = true
	garage.ui.show_tab(0)


func _close_menu() -> void:
	if menu != null:
		remove_child(menu)
		menu.queue_free()
		menu = null


## Fades to black, lets `build` swap the screens, and fades back in.
func _change(screen: StringName, build: Callable) -> void:
	busy = true
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	await _fade_to(1.0)
	# Building blocks the program, so the label has to be on screen before it starts.
	_loading.visible = _build_ms.get(screen, INF) > SLOW_BUILD_MS
	await get_tree().process_frame
	await get_tree().process_frame
	var started: int = Time.get_ticks_msec()
	build.call()
	_build_ms[screen] = Time.get_ticks_msec() - started
	await _settle()
	_loading.visible = false
	await _fade_to(0.0)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy = false
	screen_changed.emit()


## The first frames of a new screen stutter while the graphics card takes everything in: they stay
## behind the black. A race starts counting once it can be seen.
func _settle() -> void:
	var started: int = Time.get_ticks_msec()
	var smooth: int = 0
	var last: int = started
	await get_tree().process_frame
	while smooth < SMOOTH_FRAMES and Time.get_ticks_msec() - started < SETTLE_MS:
		await get_tree().process_frame
		var now: int = Time.get_ticks_msec()
		smooth = smooth + 1 if now - last < SMOOTH_FRAME_MS else 0
		last = now
	if session != null and session.is_inside_tree() and session.race != null and session.race.holding():
		session.race.countdown = RivalRace.COUNT_SECONDS


func _fade_to(alpha: float) -> void:
	if fade_seconds <= 0.0:
		_shade.modulate.a = alpha
		return
	var tween: Tween = create_tween()
	# The ride may still be paused while it fades away.
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(_shade, "modulate:a", alpha, fade_seconds)
	await tween.finished


func _open_garage() -> void:
	if session != null:
		session.set_paused(false)
		remove_child(session)
	garage = preload("res://ui/garage/garage.tscn").instantiate()
	garage.can_return = session != null
	garage.ride_requested.connect(_on_ride_requested)
	garage.closed.connect(_on_garage_closed)
	add_child(garage)
	garage.open(profile)


func _close_garage() -> void:
	_close_menu()
	_from_menu = false
	remove_child(garage)
	garage.queue_free()
	garage = null


func _start_ride(build: BikeBuild) -> void:
	_close_garage()
	if session != null:
		session.free()
	session = RideSession.new()
	session.name = "Ride"
	session.profile = profile
	session.start_build = build
	session.start_map = profile.map
	session.start_mode = profile.mode
	session.rival_skill = profile.rival_skill
	session.start_time = profile.time
	session.catch_up = true
	session.menu_requested.connect(_on_menu_requested)
	session.garage_requested.connect(_on_garage_requested)
	session.quit_requested.connect(quit_game)
	add_child(session)
	graphics.apply_map(session.map.node)
	if graphics.adaptive or graphics.show_stats:
		session.add_child(GraphicsMonitor.new(graphics))


## Back from the garage without pressing Ride: the same ride, on the bike as it is now.
func _resume_ride() -> void:
	_close_garage()
	add_child(session)
	session.resume(profile)


func _notification(what: int) -> void:
	# A suspended ride is outside the tree and would otherwise outlive the game.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(session) and not session.is_inside_tree():
		session.free()


func _build_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_shade = ColorRect.new()
	_shade.color = Color.BLACK
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_shade)
	_loading = Label.new()
	_loading.text = "Loading"
	_loading.visible = false
	_loading.add_theme_font_size_override("font_size", 34)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_loading)
