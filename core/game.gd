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
var country: CountryMap ## opened with Tab in the open world
var lake: LakeSession ## the walk and the boats, at the places by the lake
var busy: bool = false ## true while changing screens

var _shade: ColorRect
var _picture: TextureRect ## of the place the player travels to, while it loads
var _sign: Label ## tells of the road ahead
var _way: StringName = &"" ## of Journeys, the one the player is about to take
var _loading: Label
var _news: String = "" ## about the journey, shown for a while
var _news_left: float = 0.0
var _offered: int = 0 ## instance id of the ride or drive whose menus have the map of the country
var _next: StringName = &"" ## of Journeys, the way of the journey that leaves this place
var _led: RouteGuidance ## the one that has been told where the journey goes on
var _mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE ## before the map of the country was opened
var _build_ms: Dictionary[StringName, float] = {} ## how long each screen took to build last time


func _ready() -> void:
	if SmokeTest.wanted():
		add_child.call_deferred(SmokeTest.new(self))
	# The window's own cross and Alt+F4 must leave the same way as the Quit button does.
	if threaded_drawing():
		get_tree().auto_accept_quit = false
	get_tree().node_added.connect(_hold_still)
	_original_limit = Engine.max_fps
	if profile_path != PlayerProfile.DEFAULT_PATH and graphics_path == "user://graphics.json":
		graphics_path = ""
	_apply_graphics(GraphicsSettings.load_from(graphics_path))
	_build_fade()
	country = CountryMap.new()
	country.name = "CountryMap"
	country.chosen.connect(_on_place_chosen)
	country.cleared.connect(_end_trip)
	country.closed.connect(_on_country_closed)
	country.local_requested.connect(func() -> void:
		country.close()
		_rides().call(&"open_map"))
	add_child(country)
	profile = PlayerProfile.load_from(profile_path)
	# Names drawn for the rivals are kept from the start.
	if profile.names.fresh and not profile.path.is_empty():
		profile.save_to(profile.path)
	_change(&"garage", _open_menu)


## Watches for the end of a road that leads to another place.
func _process(_delta: float) -> void:
	if lake != null and not busy:
		profile.place = lake.place
	_way = &""
	if profile != null and profile.mode == PlayerProfile.EXPLORE and not busy and garage == null:
		var ride: RigidBody3D = session.bike if session != null else (drive.car if drive != null else null)
		var map: RideMap = session.map if session != null else (drive.map if drive != null else null)
		if lake != null and lake.parked.riding:
			ride = lake.parked.body()
			map = lake.parked.map
		if ride != null:
			_way = Journeys.ahead(map.info.id, map.node.to_local(ride.global_position), ride.linear_velocity)
			if _way != &"" and _next != &"" and Journeys.WAYS[_next]["end"] == Journeys.WAYS[_way]["end"]:
				_way = _next # the way of the journey, where two leave by one road
			if _way != &"" and Journeys.leaves(_way, map.node.to_local(ride.global_position), map.info.half_size):
				travel(_way)
				_way = &""
	_look_ahead()
	if drive != null:
		drive.way_ahead = _way != &""
	elif lake != null and lake.parked != null and lake.parked.session is DriveSession:
		(lake.parked.session as DriveSession).way_ahead = _way != &""
	_news_left -= _delta
	var rides: Node3D = _rides() if profile != null else null
	if rides != null and rides.get_instance_id() != _offered:
		_offered = rides.get_instance_id()
		_offer_country(rides)
	_follow_trip()
	_sign.visible = _way != &"" or _news_left > 0.0
	_sign.text = _news
	if _way != &"":
		_sign.text = "%s, %d km\nGo on to travel there, or turn round to stay" % [Journeys.WAYS[_way]["road"], Journeys.WAYS[_way]["km"]]


## Gets the place beyond the end of this road ready while the player still drives towards it.
func _look_ahead() -> void:
	if busy:
		return
	var to: StringName = Journeys.WAYS[_way]["to"] if _way != &"" else &""
	if to != &"" and to != profile.place and MapCatalog.info(to) != null and MapCatalog.info(to).region:
		RegionWork.expect(to)
	elif to == &"":
		RegionWork.let_go()


## What the player rides or drives, a RideSession or DriveSession; null when they came on foot.
func _rides() -> Node3D:
	if session != null:
		return session
	if drive != null:
		return drive
	return lake.parked.session if lake != null and lake.parked != null else null


## The map of Kenya, over the ride or drive that is going on.
func open_country() -> void:
	if busy or garage != null or country.is_open or profile == null or profile.mode != PlayerProfile.EXPLORE:
		return
	if session == null and drive == null and lake == null:
		return
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	var rides: Node3D = _rides()
	country.has_local = rides != null and rides.get(&"map_screen") != null and (lake == null or lake.parked.riding)
	var at: Vector3 = rides.call(&"_player_at") if rides != null else Vector3.ZERO
	country.open(profile.place, profile.trip_to, profile.trip_mode, Journeys.side_of(profile.place, at))


func _on_country_closed() -> void:
	get_tree().paused = false
	Input.mouse_mode = _mouse


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_TAB or get_tree().paused or busy:
		return
	if profile != null and profile.mode == PlayerProfile.EXPLORE:
		open_country()
	elif _rides() != null:
		_rides().call(&"open_map")
	get_viewport().set_input_as_handled()


## Puts the map of the country into the pause menu and the map of a place.
func _offer_country(world: Node3D) -> void:
	if profile.mode != PlayerProfile.EXPLORE:
		return
	var menu_: RideSession.PauseMenu = world.get(&"_pause_menu")
	menu_.map_requested.connect(func() -> void:
		world.call(&"set_paused", false)
		open_country())
	var local: MapScreen = world.get(&"map_screen")
	if local != null:
		local.country_requested.connect(func() -> void:
			local.close()
			open_country())


func _on_place_chosen(to: StringName, mode: Route.Mode) -> void:
	country.close()
	profile.trip_to = to
	profile.trip_mode = mode
	_led = null
	_tell(MapText.fmt(&"country_set", [Journeys.title(to)]))
	if not profile.path.is_empty():
		profile.save_to(profile.path)


func _end_trip() -> void:
	_next = &""
	profile.trip_to = &""
	if _led != null:
		_led.clear()
	_led = null


func _tell(news: String) -> void:
	_news = news
	_news_left = 6.0


## Leads on in every place the journey passes, until the player is there.
func _follow_trip() -> void:
	if profile == null or profile.trip_to == &"" or profile.mode != PlayerProfile.EXPLORE or busy or garage != null:
		return
	if lake != null and lake.place == profile.trip_to and Journeys.by_boat(lake.place):
		_arrived()
		return
	var rides: Node3D = _rides()
	var guidance: RouteGuidance = rides.get(&"guidance") if rides != null else null
	if guidance == null:
		return
	if guidance != _led:
		_lead(rides, guidance)
	elif guidance.has_destination:
		if profile.trip_mode != guidance.mode: # changed on the map of the place
			profile.trip_mode = guidance.mode
			_led = null
	elif guidance.status == &"arrived" and profile.place == profile.trip_to:
		_arrived()
	elif guidance.status != &"arrived" and not Journeys.by_boat(profile.trip_to):
		_next = &""
		profile.trip_to = &"" # cleared on the map of the place


func _arrived() -> void:
	_next = &""
	_tell(MapText.fmt(&"country_arrived", [Journeys.title(profile.trip_to)]))
	profile.trip_to = &""
	_led = null


## Sets the way through this place: to the road that goes on, or to the middle of it when this is the place.
func _lead(rides: Node3D, guidance: RouteGuidance) -> void:
	_led = guidance
	var map: RideMap = rides.get(&"map")
	var to: StringName = Journeys.HARBOUR if Journeys.by_boat(profile.trip_to) else profile.trip_to
	var at: Vector3 = map.spawn_transform().origin
	if Journeys.GOALS.has(to):
		at = map.node.to_global(Vector3(Journeys.GOALS[to].x, 0.0, Journeys.GOALS[to].y))
	_next = &""
	var hud: GuidanceHud = rides.get(&"guidance_hud")
	hud.beyond = ""
	if profile.place != to:
		var ways: Array[StringName] = Journeys.plan(profile.place, to, Journeys.side_of(profile.place, rides.call(&"_player_at")), profile.trip_mode)
		if ways.is_empty():
			return
		_next = ways[0]
		hud.beyond = Journeys.title(profile.trip_to)
		hud.beyond_km = Journeys.km_of(ways)
		at = Journeys.exit(map, _next)
	elif to != profile.trip_to:
		guidance.clear()
		_tell(MapText.fmt(&"country_take_boat", [Journeys.title(profile.trip_to)]))
		return
	guidance.clear()
	guidance.mode = profile.trip_mode
	var from: Vector3 = rides.call(&"_player_at")
	var found: bool = guidance.set_destination_at(at, from, rides.call(&"_player_forward"), -1.0)
	if found and rides is DriveSession and (rides as DriveSession).face_shorter(guidance):
		found = guidance.set_destination_at(at, rides.call(&"_player_at"), rides.call(&"_player_forward"), -1.0)
	if profile.place == to and (not found or guidance.route.length < 60.0):
		guidance.clear()
		_arrived()


## Takes the player to the place at the other end of a way, on what they ride or drive.
func travel(way: StringName) -> void:
	if busy:
		return
	var km: int = Journeys.WAYS[way]["km"]
	# Where the journey would only turn round at the edge and leave again, it goes on.
	while profile.trip_to != &"" and Journeys.WAYS[way]["to"] != profile.trip_to:
		var by: StringName = Journeys.WAYS[way]["by"]
		var ways: Array[StringName] = CountryMap.ways(Journeys.WAYS[way]["to"], profile.trip_to, Journeys.side_at(by), profile.trip_mode)
		if ways.is_empty() or Journeys.WAYS[ways[0]]["end"] != Journeys.WAYS[by]["end"]:
			break
		way = ways[0]
		km += int(Journeys.WAYS[way]["km"])
	_next = &""
	_led = null
	var to: StringName = Journeys.WAYS[way]["to"]
	var words: String = "%s\n%d km on" % [Journeys.title(to), km]
	if to == profile.place:
		_change(&"journey", _come_in.bind(Journeys.WAYS[way]["by"]), words)
		return
	profile.place = to
	if not profile.path.is_empty():
		profile.save_to(profile.path)
	_change(&"journey", _arrive.bind(Journeys.WAYS[way]["by"]), words)


## Comes back into the same place by another of its roads.
func _come_in(by: StringName) -> void:
	var rides: Node3D = _rides()
	var pose: Array[Vector3] = Journeys.arrival(rides.get(&"map"), by)
	rides.call(&"arrive", pose[0], pose[1])


func _arrive(by: StringName) -> void:
	_leave_world()
	if by != &"":
		var end: Vector2 = Journeys.WAYS[by]["end"]
		RegionMap.comes_in = end - Journeys.outward(end) * Journeys.INWARD
	_enter(by)
	RegionMap.comes_in = Vector2.INF


func _enter(by: StringName) -> void:
	if garage != null:
		_close_garage()
	if Journeys.by_the_lake(profile.place):
		_start_lake()
		if by != &"" and lake.parked.session != null:
			var road: Array[Vector3] = Journeys.arrival(lake.parked.map, by)
			lake.ride_in(road[0], road[1])
		return
	var pose: Array[Vector3] = []
	if profile.vehicle == PlayerProfile.MOTORBIKE:
		_start_ride(profile.build_for(profile.selected))
		if by != &"":
			pose = Journeys.arrival(session.map, by)
			session.arrive(pose[0], pose[1])
	else:
		_start_drive()
		if by != &"":
			pose = Journeys.arrival(drive.map, by)
			drive.arrive(pose[0], pose[1])


func _start_lake() -> void:
	lake = LakeSession.new()
	lake.name = "Lake"
	lake.place = profile.place
	if profile.rider.get("body") is String and profile.rider["body"] == "woman":
		lake.plays = "woman"
	lake.menu_requested.connect(_on_menu_requested)
	lake.quit_requested.connect(quit_game)
	add_child(lake)
	_offer_country(lake)
	lake.park(ParkedRide.of(profile))
	if graphics.adaptive or graphics.show_stats:
		lake.add_child(GraphicsMonitor.new(graphics))


## Out into the open world, where the player was last.
func _on_menu_explore() -> void:
	if busy:
		return
	_keep_choice()
	_explore()


func _explore() -> void:
	if profile.place == &"":
		profile.place = Journeys.START
	_change(StringName("explore_" + profile.place), _arrive.bind(&""), Journeys.title(profile.place))


## The map to ride or drive on.
func _ground() -> StringName:
	return profile.place if profile.mode == PlayerProfile.EXPLORE else profile.map


func quit_game() -> void:
	_save()
	if quit_action.is_valid():
		quit_action.call()
	else:
		end_program(get_tree(), 0)


## Whether the pictures are made on a thread of their own: "thread_model" of the project's settings.
static func threaded_drawing() -> bool:
	return not RenderingServer.is_on_render_thread() and DisplayServer.get_name() != "headless"


## Grouped meshes stand still, or whoever moves their parts does so in every frame: nothing for the engine to smooth between
## two physics steps. And it must not: Godot 4.8 writes what it smooths in them from the main thread, which fails when the
## drawing has a thread of its own, and then their places are lost. One that is to be smoothed after all says so itself.
static func _hold_still(node: Node) -> void:
	if node is MultiMeshInstance3D and node.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_INHERIT:
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Ends the program. Whatever is to be kept must have been saved before.
static func end_program(tree: SceneTree, code: int) -> void:
	if code == 0 and threaded_drawing():
		# With drawing on its own thread, Godot 4.8's clean-up frees the graphics device from the wrong one: an
		# error every time and now and then a crash, even in an empty project. So we end our own process and leave
		# the clean-up to the system. A failure still goes the ordinary way, the only one that carries its exit code.
		AudioServer.set_bus_mute(0, true)
		if OS.kill(OS.get_process_id()) == OK:
			return
	tree.quit(code)


func _save() -> void:
	if lake != null:
		lake.keep()
	if profile != null and not profile.path.is_empty():
		profile.save_to(profile.path)


func _on_ride_requested(build: BikeBuild) -> void:
	if busy:
		return
	profile.selected = build.model_id
	profile.store(build)
	if not profile.path.is_empty():
		profile.save_to(profile.path)
	if profile.mode == PlayerProfile.EXPLORE:
		_explore()
		return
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
	_leave_world()
	_open_menu()


func _leave_world() -> void:
	if lake != null:
		lake.set_paused(false)
		lake.free()
		lake = null
	if session != null:
		# Out of the tree while the garage is open from its pause.
		if session.is_inside_tree():
			session.set_paused(false)
		session.free()
		session = null
	if drive != null:
		drive.set_paused(false)
		drive.free()
		drive = null


func _open_menu() -> void:
	_open_garage()
	_show_menu()


func _show_menu() -> void:
	_from_menu = false
	garage.can_return = false
	menu = StartMenu.new()
	menu.map_id = profile.map if profile.has_ridden_choice else MapCatalog.MAI_MAHIU
	menu.mode = profile.mode if profile.has_ridden_choice else PlayerProfile.EXPLORE
	menu.skill = profile.rival_skill
	menu.time = profile.time
	menu.profile = profile
	menu.vehicle = profile.vehicle
	menu.traffic = profile.traffic
	if profile.place != &"":
		menu.place = profile.place
	menu.explore_chosen.connect(_on_menu_explore)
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
	RegionWork.forget()
	get_tree().node_added.disconnect(_hold_still)


func _keep_choice() -> void:
	profile.map = menu.map_id
	profile.mode = menu.mode
	profile.rival_skill = menu.skill
	profile.time = menu.time
	profile.vehicle = menu.vehicle
	profile.traffic = menu.traffic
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
	if garage != null:
		_close_garage()
	if session != null:
		session.free()
		session = null
	drive = DriveSession.new()
	drive.name = "Drive"
	drive.profile = profile
	drive.car_id = profile.vehicle
	drive.start_map = _ground()
	drive.start_time = profile.time
	drive.traffic_share = Traffic.LEVELS[profile.traffic]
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


## Fades to black, lets `build` swap the screens, and fades back in. words: shown meanwhile, instead of "Loading".
func _change(screen: StringName, build: Callable, words: String = "") -> void:
	busy = true
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	await _fade_to(1.0)
	if not is_inside_tree():
		return
	# Building blocks the program, so the label has to be on screen before it starts.
	_loading.text = "Loading" if words.is_empty() else words
	var pic_path: String = "res://assets/journeys/%s.jpg" % profile.place
	if not words.is_empty() and ResourceLoader.exists(pic_path):
		_picture.texture = load(pic_path)
		_picture.visible = _picture.texture != null
	else:
		_picture.texture = null
		_picture.visible = false
	_loading.visible = not words.is_empty() or _build_ms.get(screen, INF) > SLOW_BUILD_MS
	await get_tree().process_frame
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var started: int = Time.get_ticks_msec()
	build.call()
	_build_ms[screen] = Time.get_ticks_msec() - started
	await _settle()
	if not is_inside_tree():
		return
	_loading.visible = false
	_picture.visible = false
	_picture.texture = null
	await _fade_to(0.0)
	if not is_inside_tree():
		return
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
	if not is_inside_tree():
		return
	while smooth < SMOOTH_FRAMES and Time.get_ticks_msec() - started < SETTLE_MS:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		var now: int = Time.get_ticks_msec()
		smooth = smooth + 1 if now - last < SMOOTH_FRAME_MS else 0
		last = now
	if session != null and session.is_inside_tree() and session.race != null and session.race.holding():
		session.race.countdown = RivalRace.COUNT_SECONDS


func _fade_to(alpha: float) -> void:
	if fade_seconds <= 0.0 or not is_inside_tree():
		_shade.modulate.a = alpha
		return
	var tween: Tween = create_tween()
	if tween == null:
		_shade.modulate.a = alpha
		return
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
	if garage != null:
		_close_garage()
	if session != null:
		session.free()
	session = RideSession.new()
	session.name = "Ride"
	session.profile = profile
	session.start_build = build
	session.start_map = _ground()
	session.start_mode = profile.mode
	session.rival_skill = profile.rival_skill
	session.start_time = profile.time
	session.traffic_share = Traffic.LEVELS[profile.traffic]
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
	# The window's own cross and Alt+F4 end the game without asking anybody.
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save()
		if not get_tree().auto_accept_quit:
			end_program.call_deferred(get_tree(), 0) # the garage hears of it after us and saves too
	# The sign is above everything, the pause menu too.
	if what == NOTIFICATION_PAUSED and _sign != null:
		_sign.visible = false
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
	_picture = TextureRect.new()
	_picture.visible = false
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.modulate = Color(0.62, 0.62, 0.62)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_picture)
	_loading = Label.new()
	_loading.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.7))
	_loading.add_theme_constant_override("outline_size", 8)
	_loading.text = "Loading"
	_loading.visible = false
	_loading.add_theme_font_size_override("font_size", 34)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_loading)
	_sign = Label.new()
	_sign.visible = false
	_sign.add_theme_font_size_override("font_size", 30)
	_sign.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.8))
	_sign.add_theme_constant_override("outline_size", 8)
	_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sign.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 150)
	_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_sign)
