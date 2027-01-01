class_name RideSession
extends Node3D
## One ride: a map, one bike, and the camera, input and HUD that go with it.
## Input is sampled once per physics step and handed to the bike before it integrates. The bike
## model is posed every frame from the physics state, interpolated between physics steps.
## Game starts it with a profile and a build; without them it rides stock bikes on its own.

signal garage_requested
signal quit_requested ## unheard when the session runs alone, which then quits by itself
signal menu_requested ## back to the start screen; the pause menu offers it only when heard

const BIKE_HALF := Vector2(0.42, 1.05) ## m: half of what a bike and its rider take up on the road
const SAFE_SAMPLE_SECONDS: float = 0.25 ## how often an upright, grounded spot is remembered
const SAFE_HISTORY: int = 80 ## samples kept: 20 s
const SAFE_AGE: float = 1.0 ## a respawn spot must be at least this long before the crash
const UPRIGHT_COS: float = 0.94 ## cosine of the most lean allowed relative to the ground normal
const STUCK_DISTANCE: float = 3.0 ## closer than this to the last respawn means the bike is stuck
const CRASH_RESPAWN_SECONDS: float = 4.0 ## for a ride whose rider cannot get up again
## A rider who can get up does: these bound the wait before the session gives in and respawns.
const CRASH_LIMIT_SECONDS: float = 14.0
const REST_AFTER: float = 0.8 ## s before a thrown rider may be judged to have stopped
const REST_BY: float = 5.0 ## s after which they get up however they are twitching
const RUN_REACH: float = 35.0 ## m, further than this to the bike is not worth running
const STAND_SLOPE: float = 0.906 ## cosine of the steepest ground a bike is picked up on, 25 degrees
const EAGER: float = 0.3 ## of throttle or steering, newly given, hurries the remount
const MESSAGE_SECONDS: float = 3.0
const STARTING_MODEL: StringName = &"savanna_450"
const RESPAWN_BACK: float = 4.0 ## m of trail behind where the rider got to
const RESPAWN_FURTHER: float = 10.0 ## m more for each respawn that got nowhere
const NEAR_TRAIL: float = 30.0 ## m: closer than this to the trail, respawns and recoveries use it
const EDGE: float = 4.0 ## m inside the map's edge at which the rider is brought back
const FALLEN: float = 15.0 ## m under the ground
const ASSIST_NAMES: PackedStringArray = ["ARCADE", "STANDARD", "SIMULATION"]
## Heading per zone, as in RideHarness: 0 faces -Z. Zones not listed are ridden towards -Z.
const ZONE_HEADINGS: Dictionary = {&"hill": PI * 0.5, &"berm": -PI * 0.5}
## Parts other people make. Each is used only when its script is in the project.
const LOOK_LEAN_GAIN: float = 0.25 ## share of lean angle turned into corner look-ahead
const LOOK_YAW_MAX: float = 0.18 ## rad most camera look-into-corner
const LOOK_RATE: float = 4.0 ## 1/s smoothing for corner look-ahead
const RUMBLE_MOST: float = 0.018 ## m of chase-camera rumble at high speed on the roughest ground
const LANDING_SHAKE_V: float = 0.08 ## m vertical impulse on a full landing thump
const LANDING_SHAKE_H: float = 0.04
const LANDING_MIN_AIR: float = 0.15 ## s airborne before touchdown shakes the camera
const SURFACE_ROUGHNESS: Dictionary = {
	&"tarmac": 0.0,
	&"hardpack": 0.25, &"dry_rock": 0.25, &"wet_rock": 0.25,
	&"dry_murram": 0.55, &"wet_murram": 0.55, &"snow": 0.55,
	&"grass": 0.65, &"mud": 0.65,
	&"loose_dirt": 0.85, &"gravel": 0.85,
}
const RIDER_PATH: String = "res://rider/rider_figure.gd"
const AUDIO_PATH: String = "res://audio/bike_audio.gd"
const EFFECTS_PATH: String = "res://vfx/bike_effects.gd"

enum Crash { NONE, THROWN, RECOVERING }

var bike: Bike
var crash_stage: Crash = Crash.NONE
var player_input: PlayerInput
var profile: PlayerProfile ## set before adding to the tree; null rides stock bikes and saves nothing
var start_build: BikeBuild ## set before adding to the tree; null is the stock starting bike
var build: BikeBuild ## the bike being ridden
var rider_script: Script = _optional(RIDER_PATH)
var audio_script: Script = _optional(AUDIO_PATH)
var effects_script: Script = _optional(EFFECTS_PATH)
var start_map: StringName = MapCatalog.TEST_PARK ## set before adding to the tree
var start_time: StringName = TimeOfDay.DAY ## set before adding to the tree; see TimeOfDay
var start_mode: StringName = &"free" ## "race" rides against a rival, on a map with a trail
var rival_skill: StringName = &"normal"
var catch_up: bool = false ## the rivals' small help to whoever is far behind, on in the game
var off: OffBike ## the player off the bike, in a free ride
var map: RideMap
var tricks: RideTricks
var shooting: ShootingRange ## in the test park
var weather: RideWeather ## null where another session has the world
var ambience: WorldAmbience
var jobs: RideJobs ## people with something to be carried; null in a race
var story := StoryBook.new() ## what has been seen and heard on the way
var town: CountryTown ## null where nobody lives beside the road
var park: ParkDress ## null where no wild animals live
var tracker: TrailTracker ## progress down the trail; null on a map without one
var race: RivalRace ## null in a free ride
var race_seed: int = RivalRace.SEED ## set before the race is made: the luck of its riders

var over: RideMap ## a map that stands in the world already, set before adding to the tree; null, it makes its own

var _park: Node3D: ## the map's node
	get:
		return map.node
var _race_hud: RaceHud
var _traffic: Traffic ## the road vehicles, or null
var traffic_share: float = 1.0 ## of a free ride; a race has fewer
var guidance: RouteGuidance ## null in a race and on a map without roads
var guidance_hud: GuidanceHud
var map_screen: MapScreen
var _ride_time: float = 0.0
var points: RoadPoints ## for riding well through traffic; null in a race and on a map without roads
var _stuck_count: int = 0
var _respawned_at: float = -INF ## progress of the last respawn on the trail
var _visual: BikeVisual
var _rider: Node3D
var _audio: Node3D
var _effects: Node3D
var _crash_target: Node3D ## what the camera follows while the rider lies on the ground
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
var _stand: Transform3D ## the ground pose the fallen bike is being stood up on
var _lying: Transform3D
var _upright: Transform3D
var _asking: bool = false ## throttle or steering was already held
var _message_left: float = 0.0
var _look_yaw: float = 0.0
var _landing_shake: float = 0.0
var _shake_time: float = 0.0
var _was_air_time: float = 0.0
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
	signal garage_requested
	signal quit_requested
	signal menu_requested
	signal roadbook_requested
	signal job_requested
	signal map_requested ## of the map of Kenya; offered only when heard

	var roadbook_button: Button
	var job_button: Button ## shown where there are jobs
	var _resume: Button
	var menu_button: Button
	var garage_button: Button
	var map_button: Button
	var quit_button: Button

	func _ready() -> void:
		layer = 20
		Garage.add_pad_actions()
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
		map_button = _button("Map of Kenya")
		map_button.pressed.connect(func() -> void: map_requested.emit())
		column.add_child(map_button)
		garage_button = _button("Garage")
		garage_button.pressed.connect(func() -> void: garage_requested.emit())
		column.add_child(garage_button)
		job_button = _button("Go to a job")
		job_button.pressed.connect(func() -> void: job_requested.emit())
		column.add_child(job_button)
		roadbook_button = _button("Roadbook")
		roadbook_button.pressed.connect(func() -> void: roadbook_requested.emit())
		column.add_child(roadbook_button)
		quit_button = _button("Quit")
		quit_button.pressed.connect(func() -> void: quit_requested.emit())
		column.add_child(quit_button)
		menu_button = _button("Main menu")
		menu_button.pressed.connect(func() -> void: menu_requested.emit())
		column.add_child(menu_button)

	func open() -> void:
		visible = true
		map_button.visible = not map_requested.get_connections().is_empty()
		_resume.grab_focus()

	## The story so far, in place of this menu until it is closed.
	func read(story: StoryBook) -> void:
		var panel := RoadbookPanel.new(story)
		panel.process_mode = Node.PROCESS_MODE_ALWAYS
		visible = false
		add_sibling(panel)
		panel.back_button.grab_focus()
		panel.closed.connect(func() -> void:
			panel.queue_free()
			story.keep()
			open())

	func _unhandled_input(event: InputEvent) -> void:
		if not visible:
			return
		var key: InputEventKey = event as InputEventKey
		var pad: InputEventJoypadButton = event as InputEventJoypadButton
		var pressed: bool = (key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE) \
				or (pad != null and pad.pressed and pad.button_index == JOY_BUTTON_START)
		if pressed or (event.is_pressed() and not event.is_echo() and event.is_action(&"ui_cancel")):
			resume_requested.emit()
			get_viewport().set_input_as_handled()

	static func _button(text: String) -> Button:
		var button := Button.new()
		button.text = text
		button.custom_minimum_size = Vector2(280.0, 56.0)
		button.add_theme_font_size_override("font_size", 26)
		return button


func _ready() -> void:
	map = over if over != null else RideMap.new(start_map)
	# On return from the garage Terrain3D reads its saved camera during tree entry.
	# The camera must already be in the tree for its global transform to be valid.
	_camera = ChaseCamera.new()
	add_child(_camera)
	_camera.make_current()
	if over == null:
		add_child(map.node)
		if map.node is CityMap and (map.node as CityMap).is_big():
			(map.node as CityMap).show_blocks()
		TimeOfDay.apply(map.node, start_time)
		park = ParkDress.put_on(map)
		if park != null:
			park.watch(_seen_by_animals)
			park.life.strikes.connect(_mauled)
	player_input = PlayerInput.new()
	add_child(player_input)
	_hud = RideHud.new()
	add_child(_hud)
	_build_overlay()
	tricks = RideTricks.new()
	add_child(tricks)
	off = OffBike.new(self)
	add_child(off)
	_crash_target = Node3D.new()
	_crash_target.name = "CrashTarget"
	_crash_target.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_crash_target)
	if profile != null:
		_assist = profile.assist as Bike.Assist
	spawn_bike(start_build if start_build != null else BikeBuild.stock(STARTING_MODEL))
	if map.has_trail():
		_prepare_trail()
	# Cars and lorries on maps with roads; fewer of them in a race.
	if profile != null and not profile.path.is_empty():
		story.open()
	if over == null:
		_add_air()
	if map.info.id == MapCatalog.TEST_PARK and start_mode != &"race":
		shooting = ShootingRange.new(self)
		add_child(shooting)
	var page: String = story.arrive(map.info.id)
	if start_mode != &"race":
		if not page.is_empty() and over == null: # else the place on foot has said so
			_flash("New page in your roadbook: “%s”" % page)
		jobs = RideJobs.new(self, story)
		add_child(jobs)
	var traffic: Traffic = Traffic.for_map(map, 0.5 if start_mode == &"race" else traffic_share, 1, start_mode == &"race")
	if traffic != null:
		add_child(traffic)
		_traffic = traffic
		traffic.wildlife = park.life if park != null else null
		if start_mode != &"race":
			points = RoadPoints.new(traffic)
			points.name = "Points"
			add_child(points)
			if profile != null:
				points.best = profile.best_run
				points.banked.connect(func(_gained: int) -> void: profile.best_run = maxi(profile.best_run, points.best))
		if race != null:
			race.traffic = traffic
	if start_mode != &"race":
		if over == null:
			town = CountryTown.put_on(map, traffic)
		if town != null:
			town.life.vehicles = func() -> Array: return [_traffic, bike, not off.active]
		_setup_navigation()


## The way to a destination, as in the car.
func _setup_navigation() -> void:
	var net: RoadNet = NavNet.for_map(map, _traffic)
	if net == null:
		return
	guidance = RouteGuidance.new(net)
	if map.node is RegionMap:
		guidance.sights = (map.node as RegionMap).sights()
	MapText.recall()
	guidance_hud = GuidanceHud.new()
	guidance_hud.name = "GuidanceHud"
	guidance_hud.setup(map.info.half_extent, map.node is CityMap, guidance)
	add_child(guidance_hud)
	map_screen = MapScreen.new()
	map_screen.name = "MapScreen"
	map_screen.clock_fn = func() -> float: return _ride_time
	map_screen.setup(map, guidance)
	map_screen.picture_ready.connect(guidance_hud.set_map_texture)
	map_screen.closed.connect(_on_map_closed)
	map_screen.language_changed.connect(guidance_hud.retell)
	add_child(map_screen)


func open_map() -> void:
	if map_screen == null or _pause_menu.visible:
		return
	get_tree().paused = true
	guidance_hud.visible = false
	map_screen.open(_player_at(), _player_forward())
	off.hold_mouse()


func _on_map_closed() -> void:
	guidance_hud.visible = true
	if not _pause_menu.visible:
		get_tree().paused = false
	off.hold_mouse()


func _player_at() -> Vector3:
	return off.foot.walker.global_position if off.active else bike.global_position


func _player_forward() -> Vector3:
	var forward: Vector3 = -(off.foot.walker.global_basis.z if off.active else bike.global_basis.z)
	forward.y = 0.0
	return forward.normalized() if forward.length_squared() > 0.01 else Vector3.FORWARD


## The way on the small map. Somebody on foot is not led: lanes and turns are for vehicles.
func _guide(delta: float) -> void:
	if guidance == null or bike == null:
		return
	_ride_time += delta
	if not off.active and not bike.is_crashed:
		guidance.update(bike.global_position, _player_forward(), _ride_time)
	guidance_hud.update_view(_player_at(), _player_forward(), guidance, _ride_time)


## The weather and the sounds of the place.
func _add_air() -> void:
	weather = RideWeather.new(map.node, &"rift", hash([Time.get_date_string_from_system(), map.info.id]))
	add_child(weather)
	ambience = WorldAmbience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	var lines: Array = []
	if map.node.has_method(&"roads"):
		for road: Dictionary in map.node.call(&"roads"):
			lines.append(road["points"])
	ambience.setup(lines, [], map.info.half_extent)


func _prepare_trail() -> void:
	if start_mode != &"race":
		tracker = TrailTracker.new(map)
		tracker.anywhere = true
		tracker.locate(bike.global_position)
		return
	race = RivalRace.new()
	race.name = "Race"
	add_child(race)
	race.catch_up = catch_up
	race.player_foot = _player_foot
	race.race_seed = race_seed
	race.traffic = _traffic
	race.fighting = true
	race.setup(map, bike, build, rival_skill)
	for one: Rival in race.rivals:
		Fighter.attach(one.bike, one.figure())
	tracker = race.tracker
	_race_hud = RaceHud.new()
	_race_hud.name = "RaceHud"
	add_child(_race_hud)
	_race_hud.mark_finish(map, race)
	_race_hud.again_requested.connect(restart_race)
	_race_hud.menu_requested.connect(func() -> void:
		if menu_requested.get_connections().is_empty():
			_quit()
		else:
			menu_requested.emit())
	_title.offset_top = 112.0
	_hint.offset_top = 160.0
	_controls.text = "F1: all controls   Backspace / Back: reset   L: lights   Z / C: indicate   Esc / Start: pause"
	restart_race()


func _end_race() -> void:
	for node: Node in [race, _race_hud]:
		remove_child(node)
		node.queue_free()
	race = null
	_race_hud = null


## Every rider back to the start of the race.
func restart_race() -> void:
	if race == null:
		return
	_stuck_count = 0
	_respawned_at = -INF
	race.restart()
	_place(race.player_start())
	bike.freeze = true


## The player sits on it again: it goes on from exactly where it was parked. from: the view until now.
func take_bike_back(stand: Transform3D, from: Transform3D) -> void:
	bike.freeze = false
	bike.set_rider_collision(true)
	bike.reset_to(stand)
	_pose_previous = _pose_now()
	_pose_current = _pose_previous
	_camera.target = bike
	_camera.snap()
	_camera.glide(from)
	sync_visual()
	if "engine_off" in _audio:
		_audio.set("engine_off", false)


## Replaces the bike with one built from build. The new bike keeps the position and heading of
## the old one; on the first spawn it starts at the park's spawn point.
func spawn_bike(p_build: BikeBuild) -> void:
	var carry: Transform3D = map.spawn_transform()
	if bike != null:
		off.drop()
		carry = _ground_pose(bike.global_position, -bike.global_basis.z)
		_drop_extras()
		bike.queue_free()
		bike = null
		_visual = null

	build = p_build
	var spec: BikeSpec = build.effective_spec()
	_model_id = build.model_id
	bike = Bike.new()
	bike.name = "Bike"
	bike.setup(spec)
	bike.ground = map.node
	bike.input = _current_input
	bike.assist = _assist
	add_child(bike)

	_visual = BikeVisual.new()
	_visual.name = "Visual"
	# The visual is placed by hand from the interpolated bike transform in sync_visual.
	_visual.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# Out of the bike's own space, or the engine smooths it once more and draws it behind its rider.
	_visual.top_level = true
	bike.add_child(_visual)
	_visual.player_lamps = true
	_visual.build(spec, build.effective_look())

	_camera.target = bike
	_hud.set_spec(spec)
	_add_extras(build.effective_look())
	PadRumble.watch(Fighter.attach(bike, _rider as RiderFigure))
	_place(carry)
	if jobs != null:
		jobs.new_bike()
	if race != null:
		race.set_player(bike)


## Takes the session up again after the garage: the profile's bike and assist, where it was left.
func resume(p_profile: PlayerProfile) -> void:
	# A ragdoll or a run cannot be picked up where it was left: get the rider back on.
	if crash_stage != Crash.NONE:
		respawn()
	off.drop()
	_camera.make_current()
	_assist = p_profile.assist as Bike.Assist
	bike.assist = _assist
	var wanted: BikeBuild = p_profile.build_for(p_profile.selected)
	if wanted != null and wanted.to_dict() != build.to_dict():
		spawn_bike(wanted)
		# A different bike half way down is not the same race, and the rival's is chosen to match it.
		if race != null:
			_end_race()
			_prepare_trail()
	_dress_rider()


## Puts the bike back on the ground: at the last safe spot, or at the spawn point when there is
## none or the bike has not left its last respawn point. Near a trail it is put on the trail
## instead, facing down it, where the rider had got to.
func respawn() -> void:
	if bike == null or (race != null and race.holding()):
		return
	if tracker != null and _respawn_on_trail():
		return
	var reference: float = _crash_started if _crash_started >= 0.0 else _sim_time
	var spot: SafeSpot = _spot_before(reference - SAFE_AGE)
	var stuck: bool = bike.global_position.distance_to(_respawn_origin) <= STUCK_DISTANCE
	if spot == null or stuck:
		_place(map.spawn_transform())
	else:
		_place(_ground_pose(spot.position, spot.forward))


## False when the rider is out in the country on a free ride and has somewhere safe to go back to.
func _respawn_on_trail() -> bool:
	var at: Vector3 = bike.global_position
	var lost: bool = not map.inside(at, EDGE) or at.y < map.height_at(at) - FALLEN
	if race == null and not lost and tracker.distance(at) > NEAR_TRAIL:
		var reference: float = _crash_started if _crash_started >= 0.0 else _sim_time
		var spot: SafeSpot = _spot_before(reference - SAFE_AGE)
		if spot != null and at.distance_to(_respawn_origin) > STUCK_DISTANCE:
			return false
		tracker.locate(at)
	# Coming back to the same place again means there is no riding on from there: go further back.
	var line: RacingLine = tracker.line()
	var here: float = tracker.along - RESPAWN_BACK
	var again: bool = absf(tracker.along - _respawned_at) <= STUCK_DISTANCE
	_stuck_count = _stuck_count + 1 if again else 0
	here = maxf(here - RESPAWN_FURTHER * _stuck_count, 1.0)
	_place(_ground_pose(line.point_at(here), line.direction_at(here)))
	_respawned_at = here
	tracker.along = here
	if tracker.branch < 0:
		tracker.progress = here
	return true


## Puts the bike on the ground in zone index (order of the map's zones()), facing a sensible way.
func teleport_zone(index: int) -> void:
	if race != null:
		_flash("No zones during a race")
		return
	var zones: Array[StringName] = map.zones()
	if bike == null or index < 0 or index >= zones.size():
		return
	var zone: StringName = zones[index]
	var at: Vector3 = map.zone_center(zone)
	var heading: float = ZONE_HEADINGS.get(zone, 0.0)
	var forward := Vector3(sin(heading), 0.0, -cos(heading))
	if tracker != null:
		tracker.locate(at)
		if tracker.distance(at) < 10.0:
			# On the trail: face down it.
			forward = tracker.main.direction_at(tracker.progress)
		elif map.surface_at(at).id == &"tarmac":
			forward = _along_road(at)
	_place(_ground_pose(at, forward))
	_flash(String(zone).replace("_", " ").capitalize())


## The level direction in which the road from a point on it runs furthest.
func _along_road(at: Vector3) -> Vector3:
	var best := Vector3.FORWARD
	var longest: int = -1
	for step: int in 32:
		var way := Vector3(sin(TAU * step / 32.0), 0.0, -cos(TAU * step / 32.0))
		var run: int = 0
		while run < 40 and map.surface_at(at + way * (run + 1.0)).id == &"tarmac":
			run += 1
		if run > longest:
			longest = run
			best = way
	return best


func set_paused(value: bool) -> void:
	if value and map_screen != null and map_screen.is_open:
		map_screen.close()
	get_tree().paused = value
	if guidance_hud != null:
		guidance_hud.visible = not value
	off.hold_mouse()
	if value:
		_pause_menu.garage_button.visible = not garage_requested.get_connections().is_empty()
		_pause_menu.menu_button.visible = not menu_requested.get_connections().is_empty()
		_pause_menu.job_button.visible = jobs != null and not jobs.jobs().is_empty()
		_pause_menu.open()
	else:
		_pause_menu.visible = false


## Poses the visual at the bike's interpolated transform. Called every frame from _process.
func sync_visual() -> void:
	if bike == null or _visual == null:
		return
	if off.active:
		off.place_bike()
		return
	if crash_stage == Crash.RECOVERING:
		# The bike is held and moved by hand, so there is nothing to interpolate.
		var lift: float = _rider.call(&"get_bike_lift")
		bike.global_transform = _lying.interpolate_with(_upright, lift)
		_visual.global_transform = bike.global_transform
		return
	var t: float = Engine.get_physics_interpolation_fraction()
	_visual.global_transform = tricks.turn(bike.get_global_transform_interpolated())
	var prev: PackedFloat32Array = _pose_previous
	var cur: PackedFloat32Array = _pose_current
	_visual.pose(lerpf(prev[0], cur[0], t) + tricks.bar_turn(), lerpf(prev[1], cur[1], t), lerpf(prev[2], cur[2], t),
			lerp_angle(prev[3], cur[3], t), lerp_angle(prev[4], cur[4], t))


func _physics_process(delta: float) -> void:
	_sim_time += delta
	if bike == null:
		return
	if off.active:
		_current_input = RiderInput.new()
		bike.input = _current_input
		off.step(delta)
		return
	if shooting != null and shooting.armed():
		shooting.give_back()
	if points != null:
		if bike.is_crashed:
			points.lose()
		points.step(delta, bike.global_transform, bike.linear_velocity, BIKE_HALF, bike.body_contacts > 0, false)
	_pose_previous = _pose_current
	_pose_current = _pose_now()
	# Sampled once, before this step's integration reads it.
	_current_input = player_input.sample(delta)
	if race != null and race.holding():
		var waiting := RiderInput.new()
		waiting.take_lamps(_current_input)
		_current_input = waiting
	elif race != null and race.state == RivalRace.State.DONE:
		# Over the line, or out of time: the rider stops, whatever is still held.
		var stop := RiderInput.new()
		stop.front_brake = 0.4
		stop.rear_brake = 0.6
		stop.steer = _current_input.steer
		stop.take_lamps(_current_input)
		_current_input = stop
	var held: bool = _current_input.trick
	var way: Vector2 = _current_input.trick_way
	tricks.take(_current_input, bike)
	tricks.step(delta, bike, held, way)
	if jobs != null:
		jobs.step(delta)
	bike.input = _current_input
	if off.asked(_current_input) and off.step_off():
		return
	if not map.inside(bike.global_position, EDGE) or bike.global_position.y < map.height_at(bike.global_position) - FALLEN:
		respawn()
	elif _current_input.reset:
		respawn()
	elif crash_stage == Crash.RECOVERING:
		_watch_impatience()
	_track_crash()
	_record_safe_spot()
	# A race moves its own tracker.
	if race == null and tracker != null and not bike.is_crashed:
		tracker.update(bike.global_position)


func _process(delta: float) -> void:
	_guide(delta)
	if off.active:
		off.follow(delta)
		_fade_message(delta)
		return
	sync_visual()
	_update_extras(delta)
	_update_camera_feel(delta)
	if bike == null:
		return
	if jobs != null:
		jobs.follow(delta)
	if _race_hud != null:
		_race_hud.show_race(race, delta, _hud.help_panel.get_rect().end.y)
	_hud.show_state(bike.get_state(), _current_input.throttle, _current_input.front_brake, _surface_id())
	_hud.show_lamps(_visual.lights)
	tricks.show(delta)
	_hint.visible = bike.is_crashed
	_fade_message(delta)
	_hint.text = "Backspace / Back to skip" if crash_stage == Crash.RECOVERING else "Backspace / Back to get up"


func _fade_message(delta: float) -> void:
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_title.visible = false


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo:
		var code: int = key.keycode
		if map_screen != null and map_screen.is_open:
			return
		if off.active and code != KEY_ESCAPE and code != KEY_M:
			return
		if code == KEY_N:
			_cycle_bike(1)
		elif code == KEY_P:
			_cycle_bike(-1)
		elif code == KEY_T:
			_cycle_assist()
		elif code == KEY_M:
			open_map()
		elif code == KEY_ESCAPE:
			set_paused(true)
		elif code >= KEY_1 and code <= KEY_9:
			teleport_zone(code - KEY_1)
		elif code == KEY_0:
			teleport_zone(9)
		else:
			return
		get_viewport().set_input_as_handled()
		return
	var pad: InputEventJoypadButton = event as InputEventJoypadButton
	if pad != null and pad.pressed:
		if map_screen != null and map_screen.is_open:
			return
		if off.active and pad.button_index != JOY_BUTTON_START:
			return
		# The shoulder buttons attack, so changing bikes is on the D-pad.
		if pad.button_index == JOY_BUTTON_DPAD_RIGHT:
			_cycle_bike(1)
		elif pad.button_index == JOY_BUTTON_DPAD_LEFT:
			_cycle_bike(-1)
		elif pad.button_index == JOY_BUTTON_START:
			set_paused(true)
		else:
			return
		get_viewport().set_input_as_handled()


func _cycle_bike(step: int) -> void:
	if race != null:
		_flash("No changing bikes during a race")
		return
	var models: Array[BikeModel] = BikeCatalog.bikes()
	if models.is_empty():
		return
	var index: int = posmod(_current_model_index(models) + step, models.size())
	var model: BikeModel = models[index]
	if profile == null:
		spawn_bike(BikeBuild.for_model(model))
	else:
		profile.selected = model.id
		spawn_bike(profile.build_for(model.id))
		_save_profile()
	_flash("%s  -  %s" % [model.display_name, model.category.capitalize()])


func _cycle_assist() -> void:
	_assist = ((int(_assist) + 1) % 3) as Bike.Assist
	if bike != null:
		bike.assist = _assist
	_flash("Assist: " + ASSIST_NAMES[int(_assist)])
	if profile != null:
		profile.assist = int(_assist)
		_save_profile()


func _current_model_index(models: Array[BikeModel]) -> int:
	for i: int in models.size():
		if models[i].id == _model_id:
			return i
	return 0


## Remembers when the crash happened and takes the rider through it: thrown, at rest, up, back
## on the bike. Anything that goes wrong on the way ends in an ordinary respawn.
func _track_crash() -> void:
	if not bike.is_crashed:
		_crash_started = -1.0
		return
	if _crash_started < 0.0:
		_crash_started = _sim_time
		_begin_crash_view()
		return
	var waited: float = _sim_time - _crash_started
	if crash_stage == Crash.NONE:
		if waited >= CRASH_RESPAWN_SECONDS:
			respawn()
	elif waited >= CRASH_LIMIT_SECONDS:
		respawn()
	elif crash_stage == Crash.THROWN and waited >= REST_AFTER:
		var still: bool = _rider.call(&"is_at_rest") and bike.linear_velocity.length() < 0.8
		if (still or waited >= REST_BY) and not _start_recovery():
			respawn()


## Stands the bike where it can be picked up and sends the rider to it. False if nowhere will do.
func _start_recovery() -> bool:
	var spot: Variant = _find_stand()
	if spot == null:
		return false
	_stand = spot
	_lying = bike.global_transform
	bike.freeze = true
	# The loaded height and pitch are the bike's own business: ask it, then lay it down again.
	bike.reset_to(_stand)
	_upright = bike.global_transform
	bike.is_crashed = true
	bike.global_transform = _lying
	_pose_previous = _pose_now()
	_pose_current = _pose_previous
	_visual.pose(0.0, bike.front_wheel.compression, bike.rear_wheel.compression, 0.0, 0.0)
	_asking = _wants_to_go()
	crash_stage = Crash.RECOVERING
	_rider.call(&"recover_to_bike", _upright)
	return true


## A ground pose near the fallen bike that is flat enough, clear, and reachable on foot; else null.
func _find_stand() -> Variant:
	var from: Vector3 = _rider.call(&"get_ragdoll_position")
	var at: Vector3 = bike.global_position
	if from.distance_to(at) > RUN_REACH or map.normal_at(at).y < STAND_SLOPE:
		return null
	var forward: Vector3 = -bike.global_basis.z
	if Vector2(forward.x, forward.z).length() < 0.3:
		forward = -_crash_target.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	# By a trail the bike is picked up pointing down it, however it came to rest.
	if tracker != null and tracker.distance(at) <= map.half_width(tracker.progress) + 1.5:
		forward = tracker.line().direction_at(tracker.along)
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for ring: int in 3:
		for step: int in (1 if ring == 0 else 8):
			var round_: float = TAU * step / 8.0
			var pose: Transform3D = _ground_pose(at + Vector3(cos(round_), 0.0, sin(round_)) * 1.3 * ring, forward)
			if _can_stand(space, pose) and _can_walk(space, from, pose * Vector3(-0.62, 0.0, 0.12)) \
					and not _fell_off_trail(pose.origin):
				return pose
	return null


## Just off the trail is down the bank below it, with no riding back up: a respawn is better there.
func _fell_off_trail(at: Vector3) -> bool:
	if tracker == null:
		return false
	var off: float = tracker.distance(at)
	return off < NEAR_TRAIL and off > map.half_width(tracker.progress) + 1.5


## Room for the bike and for its rider on the left of it, with both wheels on the ground.
func _can_stand(space: PhysicsDirectSpaceState3D, pose: Transform3D) -> bool:
	if pose.basis.y.y < STAND_SLOPE:
		return false
	for end: float in [-0.5, 0.5]:
		var wheel: Vector3 = pose * Vector3(0.0, 0.0, bike.spec.wheelbase * end)
		if absf(map.height_at(wheel) - wheel.y) > 0.15:
			return false
	var room := BoxShape3D.new()
	room.size = Vector3(1.5, 1.0, 2.1)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = room
	query.transform = pose * Transform3D(Basis.IDENTITY, Vector3(-0.35, 0.95, 0.0))
	query.collision_mask = 3
	query.exclude = [bike.get_rid()]
	return space.intersect_shape(query, 1).is_empty()


## Walks the straight line in metre steps: nothing in the way at knee or chest height, no drops.
func _can_walk(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var steps: int = maxi(ceili(Vector2(to.x - from.x, to.z - from.z).length()), 1)
	var last := Vector3(from.x, map.height_at(from), from.z)
	for i: int in range(1, steps + 1):
		var next: Vector3 = from.lerp(to, float(i) / steps)
		next.y = map.height_at(next)
		if absf(next.y - last.y) > 0.8:
			return false
		for height: float in [0.6, 1.3]:
			var ray := PhysicsRayQueryParameters3D.create(last + Vector3.UP * height, next + Vector3.UP * height, 3,
					[bike.get_rid()])
			if not space.intersect_ray(ray).is_empty():
				return false
		last = next
	return true


func _wants_to_go() -> bool:
	return _current_input.throttle > EAGER or absf(_current_input.steer) > EAGER


## Only a fresh touch counts: a throttle still pinned from before the crash says nothing.
func _watch_impatience() -> void:
	var wants: bool = _wants_to_go()
	if wants and not _asking:
		_rider.call(&"hurry")
	_asking = wants


## The rider is on: let the bike go from exactly where it stands.
func _on_recovered() -> void:
	if crash_stage != Crash.RECOVERING:
		return
	_let_go_of_bike()
	bike.reset_to(_stand)
	_crash_started = -1.0
	_pose_previous = _pose_now()
	_pose_current = _pose_previous
	_camera.target = bike
	sync_visual()
	_rider.call(&"on_respawn")


## Turns the chase camera slightly into corners and adds light ground rumble and landing thump.
func _update_camera_feel(delta: float) -> void:
	if _camera == null or bike == null or off.active:
		return
	var grounded: bool = bike.front_wheel.contact or bike.rear_wheel.contact
	if grounded and _was_air_time > LANDING_MIN_AIR and not bike.is_crashed:
		var strength: float = clampf((_was_air_time - LANDING_MIN_AIR) * 0.9, 0.25, 1.0)
		_landing_shake = maxf(_landing_shake, strength)
	_was_air_time = 0.0 if grounded else bike.air_time
	_landing_shake = move_toward(_landing_shake, 0.0, delta * 3.0)

	var wanted_yaw: float = 0.0
	if not bike.is_crashed and crash_stage == Crash.NONE and bike.forward_speed() > 2.0:
		wanted_yaw = clampf(-bike.lean_angle() * LOOK_LEAN_GAIN, -LOOK_YAW_MAX, LOOK_YAW_MAX)
	_look_yaw = lerpf(_look_yaw, wanted_yaw, 1.0 - exp(-LOOK_RATE * delta))
	_camera.look_yaw = _look_yaw

	var rumble: float = 0.0
	if grounded and not bike.is_crashed and crash_stage == Crash.NONE:
		var rough: float = float(SURFACE_ROUGHNESS.get(_surface_id(), 0.25))
		rumble = rough * smoothstep(3.0, 30.0, absf(bike.forward_speed())) * RUMBLE_MOST
	_shake_time += delta
	if rumble > 0.0 or _landing_shake > 0.0:
		_camera.h_offset = sin(_shake_time * 53.0) * (rumble + _landing_shake * LANDING_SHAKE_H)
		_camera.v_offset = sin(_shake_time * 41.0 + 0.7) * (rumble * 0.8 + _landing_shake * LANDING_SHAKE_V)
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0


func _let_go_of_bike() -> void:
	crash_stage = Crash.NONE
	bike.freeze = false


func _record_safe_spot() -> void:
	if bike.is_crashed or _sim_time - _last_spot_time < SAFE_SAMPLE_SECONDS or not map.inside(bike.global_position, EDGE * 3.0):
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


## Puts the player on the bike at a place, upright on the ground, as somebody who comes in from elsewhere.
func arrive(at: Vector3, heading: Vector3) -> void:
	_place(_ground_pose(at, heading))
	if town != null:
		town.gather(at)


## Resets the bike to target and starts a fresh history, so no later respawn jumps back over it.
func _place(target: Transform3D) -> void:
	if points != null:
		points.forget()
	_let_go_of_bike()
	bike.reset_to(target)
	_spots.clear()
	_last_spot_time = -INF
	_crash_started = -1.0
	_respawn_origin = bike.global_position
	_pose_previous = _pose_now()
	_pose_current = _pose_previous
	_look_yaw = 0.0
	_landing_shake = 0.0
	_shake_time = 0.0
	_was_air_time = 0.0
	_camera.look_yaw = 0.0
	_camera.h_offset = 0.0
	_camera.v_offset = 0.0
	_camera.target = bike
	_camera.snap()
	sync_visual()
	_reset_extras()


## Upright on the ground at the xz of at, with the nose along forward (projected on the ground).
func _ground_pose(at: Vector3, forward: Vector3) -> Transform3D:
	var point := Vector3(at.x, 0.0, at.z)
	point.y = map.height_at(point)
	var up: Vector3 = map.normal_at(point)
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
	# The place on foot under this ride has the first line for its own messages.
	_title.offset_top = 70.0 if over != null else 16.0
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
	_controls.text = "F1: all controls   N / P: next / previous bike   F / B: get off   L: lights   Z / C: indicate   Esc / Start: pause"
	_controls.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_controls.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_controls.offset_left = 16.0
	_controls.offset_bottom = -16.0
	root.add_child(_controls)
	KeysFade.on(_controls)

	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.resume_requested.connect(set_paused.bind(false))
	_pause_menu.garage_requested.connect(func() -> void: garage_requested.emit())
	_pause_menu.quit_requested.connect(_quit)
	_pause_menu.roadbook_requested.connect(func() -> void: _pause_menu.read(story))
	_pause_menu.job_requested.connect(go_to_job)
	_pause_menu.menu_requested.connect(func() -> void: menu_requested.emit())


## Puts the bike beside whoever waits with the next job.
func go_to_job() -> void:
	set_paused(false)
	var job: MissionDef = jobs.next_start() if jobs != null else null
	if job == null:
		return
	_place(jobs.spot_of(job))


func _quit() -> void:
	if quit_requested.get_connections().is_empty():
		Game.end_program(get_tree(), 0)
	else:
		quit_requested.emit()


func _save_profile() -> void:
	if not profile.path.is_empty() and not profile.save_to(profile.path):
		_flash("Could not save your garage")


static func _optional(path: String) -> Script:
	return load(path) as Script if ResourceLoader.exists(path) else null


## Rider, sound and ground effects for the bike just spawned. They are children of the session, not
## of the bike: a thrown rider and tyre tracks must not move with it.
func _add_extras(look: BikeLook) -> void:
	if rider_script != null:
		_rider = _add_extra(rider_script, "Rider")
		_rider.call(&"setup", bike, _visual)
		if "trick" in _rider:
			_rider.set("trick", tricks.pose)
		if _rider.has_signal(&"recovered"):
			_rider.connect(&"recovered", _on_recovered)
		_dress_rider()
	if audio_script != null:
		_audio = _add_extra(audio_script, "Audio")
		_audio.call(&"setup", bike, look)
	if effects_script != null:
		_effects = _add_extra(effects_script, "Effects")
		_effects.call(&"setup", bike, map.node, look)


func _dress_rider() -> void:
	if _rider != null and _rider.has_method(&"set_appearance"):
		var saved: Dictionary = profile.rider if profile != null else {}
		_rider.call(&"set_appearance", saved)


func _add_extra(script: Script, node_name: String) -> Node3D:
	var node: Node3D = script.new()
	node.name = node_name
	add_child(node)
	return node


func _drop_extras() -> void:
	for node: Node3D in [_rider, _audio, _effects]:
		if node != null:
			# Out of the tree at once, so it never runs against the bike that is going away.
			remove_child(node)
			node.queue_free()
	_rider = null
	crash_stage = Crash.NONE
	_audio = null
	_effects = null


## Called each frame once the visual is posed.
func _update_extras(delta: float) -> void:
	if _rider == null:
		return
	_rider.call(&"update_pose", delta)
	if _camera.target == _crash_target:
		var at: Vector3 = _rider.call(&"get_ragdoll_position")
		if crash_stage != Crash.NONE:
			# Aim at the ground under the rider, as at a bike, so the view does not jump at either end.
			at.y -= clampf(at.y - map.height_at(at), 0.0, 0.9)
		if crash_stage == Crash.RECOVERING:
			var behind: Basis = Basis.looking_at(Vector3(-_upright.basis.z.x, 0.0, -_upright.basis.z.z).normalized())
			_crash_target.global_basis = _crash_target.global_basis.orthonormalized().slerp(behind, 1.0 - exp(-1.5 * delta))
		_crash_target.global_position = at


func _begin_crash_view() -> void:
	if _rider == null:
		return
	_rider.call(&"on_crash")
	var heading: Vector3 = Vector3(-bike.global_basis.z.x, 0.0, -bike.global_basis.z.z)
	if heading.length() < 0.1:
		heading = Vector3.FORWARD
	_crash_target.global_transform = Transform3D(Basis.looking_at(heading.normalized()), _rider.call(&"get_ragdoll_position"))
	_camera.target = _crash_target
	if _rider.has_method(&"recover_to_bike"):
		crash_stage = Crash.THROWN


func _reset_extras() -> void:
	if _effects != null:
		_effects.call(&"clear")
	if _rider != null:
		_rider.call(&"on_respawn")


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## Where the player is when off the bike, for the rivals to ride round; else null.
func _player_foot() -> Variant:
	return _rider.call(&"get_ragdoll_position") if crash_stage != Crash.NONE and _rider != null else null


## What the park's animals notice: the bike, and the player when off it.
func _seen_by_animals() -> Array:
	var there: Array = [{"at": bike.global_position, "speed": bike.linear_velocity.length(), "on_foot": false}]
	if off.foot != null and off.foot.active:
		there.append({"at": off.foot.walker.global_position, "speed": off.foot.walker.velocity.length(), "on_foot": true})
	return there


## A lion has reached the player on foot.
func _mauled(at: Vector3, from: Vector3) -> void:
	if off.foot != null and off.foot.active:
		off.foot.struck(DriveSession.LION, at - from, null)
