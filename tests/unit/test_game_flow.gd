extends TestCase
## The whole game from the main scene, always with a profile under its own test folder.

const DIR: String = "user://test_game"

var _quits: Array[int] = []


func _path(name: String) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = DIR.path_join(name + ".json")
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	return path


func _start(path: String) -> Game:
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	game.profile_path = path
	game.fade_seconds = 0.0
	game.quit_action = func() -> void: _quits.append(1)
	tree.root.add_child(game)
	await _settle(game)
	return game


func _settle(game: Game) -> void:
	while game.busy:
		await tree.process_frame
	await tree.physics_frame


func _end(game: Game) -> void:
	game.free()
	tree.paused = false
	await tree.process_frame
	await tree.physics_frame


func _push(game: Game, event: InputEvent) -> void:
	game.get_viewport().push_input(event)


func _pad(game: Game, button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		_push(game, event)


func _key(game: Game, code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		_push(game, event)


func _check_one_camera(game: Game, what: String) -> void:
	var cameras: Array[Node] = game.find_children("*", "Camera3D", true, false)
	check(cameras.size() == 1, "%s: %d cameras" % [what, cameras.size()])
	check(cameras.size() == 1 and game.get_viewport().get_camera_3d() == cameras[0], what + ": camera is current")


func _ridden_look(session: RideSession) -> BikeLook:
	return session.bike.get_node("Visual").get("_look")


func _ride_from_garage(game: Game) -> void:
	game.garage.ui.ride_button.pressed.emit()
	await _settle(game)


func _garage_from_ride(game: Game) -> void:
	game.session.set_paused(true)
	(game.session.get_node("PauseMenu") as CanvasLayer).get("garage_button").pressed.emit()
	await _settle(game)


func test_first_launch_opens_the_garage_on_the_savanna() -> void:
	var game: Game = await _start(_path("first"))
	check(game.garage != null and game.session == null, "starts in the garage")
	check(game.garage.build.model_id == &"savanna_450", "Savanna selected")
	check(not game.garage.can_return, "no ride to go back to")
	_check_one_camera(game, "garage")
	await _end(game)


func test_the_ride_uses_the_customized_bike() -> void:
	var path: String = _path("custom")
	var game: Game = await _start(path)
	game.garage.select_bike(&"nyati_650")
	game.garage.choose_part(&"tyres", &"tyre_bogbiter")
	game.garage.choose_part(&"protection", &"prot_fortress")
	game.garage.set_paint(&"primary", Color.html("336699"))
	game.garage.set_number(46)
	await _ride_from_garage(game)
	check(game.garage == null and game.session != null, "riding")
	_check_one_camera(game, "ride")
	var spec: BikeSpec = game.session.bike.spec
	var stock: BikeSpec = BikeCatalog.bike(&"nyati_650").spec
	check(spec.wheelbase == stock.wheelbase, "the chosen model")
	check(spec.bike_mass > stock.bike_mass + 5.0, "armour weighs on the ridden bike")
	check(spec.surface_grip.get(&"mud", 1.0) > stock.surface_grip.get(&"mud", 1.0), "mud tyres grip the ridden bike")
	var look: BikeLook = _ridden_look(game.session)
	check(look.primary.to_html(false) == "336699" and look.number == 46 and look.protection == "full", "and its look")
	check(PlayerProfile.load_from(path).selected == &"nyati_650", "saved when the ride starts")
	await _end(game)


func test_garage_and_ride_five_times_without_leaks() -> void:
	var before: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var game: Game = await _start(_path("cycles"))
	var settled: float = 0.0
	for i: int in 5:
		await _ride_from_garage(game)
		_check_one_camera(game, "ride %d" % i)
		await _garage_from_ride(game)
		check(game.garage != null and game.garage.can_return and not tree.paused, "garage %d" % i)
		check(not game.session.is_inside_tree(), "the ride waits outside the tree")
		_check_one_camera(game, "garage %d" % i)
		if i == 0:
			settled = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	await tree.physics_frame
	var after: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(after == settled, "nodes went from %d to %d" % [settled, after])
	await _end(game)
	var gone: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(gone <= before, "%d nodes before, %d after the game is gone" % [before, gone])


func test_back_returns_to_the_same_ride_with_the_bike_as_it_is_now() -> void:
	var game: Game = await _start(_path("back"))
	await _ride_from_garage(game)
	var session: RideSession = game.session
	var bike: Bike = session.bike
	await _garage_from_ride(game)
	game.garage.ui.back_button.pressed.emit()
	await _settle(game)
	check(game.session == session and session.bike == bike and session.is_inside_tree(), "nothing changed: same bike")
	check(not tree.paused and _quits.is_empty(), "riding again")
	_check_one_camera(game, "back")
	await _garage_from_ride(game)
	game.garage.set_number(77)
	game.garage.ui.back_button.pressed.emit()
	await _settle(game)
	check(game.session == session and _ridden_look(session).number == 77, "the change is on the bike")
	await _end(game)


func test_choices_survive_a_restart_and_bike_keys_use_saved_builds() -> void:
	var path: String = _path("restart")
	var game: Game = await _start(path)
	var models: Array[BikeModel] = BikeCatalog.bikes()
	var here: int = 0
	for i: int in models.size():
		if models[i].id == &"savanna_450":
			here = i
	var neighbour: StringName = models[(here + 1) % models.size()].id
	game.garage.select_bike(neighbour)
	game.garage.set_number(31)
	game.garage.select_bike(&"savanna_450")
	game.garage.set_number(12)
	await _ride_from_garage(game)
	_key(game, KEY_N)
	check(game.session.build.model_id == neighbour and _ridden_look(game.session).number == 31, "N rides the saved build")
	_key(game, KEY_P)
	check(_ridden_look(game.session).number == 12, "P too")
	_pad(game, JOY_BUTTON_DPAD_RIGHT)
	_key(game, KEY_T)
	check(game.session.bike.assist == Bike.Assist.SIMULATION, "assist stepped on")
	await _end(game)

	game = await _start(path)
	check(game.garage.build.model_id == neighbour and game.garage.build.number == 31, "bike and build remembered")
	await _ride_from_garage(game)
	check(game.session.bike.assist == Bike.Assist.SIMULATION, "assist remembered")
	await _end(game)


func test_pause_menu_by_keyboard_and_gamepad() -> void:
	_quits.clear()
	var game: Game = await _start(_path("pause"))
	await _ride_from_garage(game)
	var menu: CanvasLayer = game.session.get_node("PauseMenu")

	_key(game, KEY_ESCAPE)
	await tree.process_frame
	check(tree.paused and menu.visible, "Esc pauses")
	_key(game, KEY_ENTER)
	check(not tree.paused and not menu.visible, "Resume has focus")
	_pad(game, JOY_BUTTON_START)
	await tree.process_frame
	check(tree.paused, "Start pauses")
	_pad(game, JOY_BUTTON_B)
	check(not tree.paused, "B resumes")

	_pad(game, JOY_BUTTON_START)
	await tree.process_frame
	_pad(game, JOY_BUTTON_DPAD_DOWN)
	_pad(game, JOY_BUTTON_A)
	await _settle(game)
	check(game.garage != null, "gamepad reaches Garage")
	_pad(game, JOY_BUTTON_B)
	await _settle(game)
	check(game.garage == null and game.session.is_inside_tree(), "B in the garage goes back to the ride")

	_key(game, KEY_ESCAPE)
	await tree.process_frame
	for down: int in 6:
		if not game.session._pause_menu.quit_button.has_focus():
			_key(game, KEY_DOWN)
	_key(game, KEY_ENTER)
	check(_quits.size() == 1, "keyboard reaches Quit")
	await _end(game)


func test_quit_from_the_garage_asks_first() -> void:
	_quits.clear()
	var game: Game = await _start(_path("quit"))
	game.garage.ui.back_button.pressed.emit()
	check(game.garage.ui.confirm.visible and _quits.is_empty(), "asks")
	game.garage.ui.confirm_yes.pressed.emit()
	check(_quits.size() == 1, "quits")
	await _end(game)


## Crashes the ridden bike and waits for the rider to reach the wanted stage of getting over it.
func _crash_to(game: Game, stage: RideSession.Crash) -> void:
	game.session.bike.is_crashed = true
	for step: int in 1200:
		await tree.physics_frame
		if game.session.crash_stage == stage:
			return
	check(false, "the crash never reached stage %d" % stage)


func test_garage_and_bike_switches_in_the_middle_of_a_crash_leak_nothing() -> void:
	var before: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var game: Game = await _start(_path("crash_cycles"))
	await _ride_from_garage(game)
	await _garage_from_ride(game)
	var settled: float = 0.0
	for i: int in 4:
		await _ride_from_garage(game)
		var stage: RideSession.Crash = RideSession.Crash.THROWN if i % 2 == 0 else RideSession.Crash.RECOVERING
		await _crash_to(game, stage)
		await _garage_from_ride(game)
		game.garage.ui.back_button.pressed.emit()
		await _settle(game)
		check(game.session.crash_stage == RideSession.Crash.NONE and not game.session.bike.is_crashed
				and not game.session.bike.freeze, "back from the garage riding, round %d" % i)
		await _crash_to(game, stage)
		# Away to the next bike and back again with the rider still down.
		_key(game, KEY_N)
		await tree.physics_frame
		_key(game, KEY_P)
		await tree.physics_frame
		check(game.session.crash_stage == RideSession.Crash.NONE and game.session.get_node_or_null("Rider") != null,
				"a fresh rider on the bike, round %d" % i)
		await _garage_from_ride(game)
		_check_one_camera(game, "crash round %d" % i)
		for frame: int in 3:
			await tree.physics_frame
		if i == 0:
			settled = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var after: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(after == settled, "nodes went from %d to %d" % [settled, after])
	await _end(game)
	var gone: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(gone <= before, "%d nodes before, %d after the game is gone" % [before, gone])


# --- parts other people make, stood in for ------------------------------------------------------

class Calls extends Node3D:
	var calls: Array[String] = []
	var bike: Bike

	func count(name: String) -> int:
		return calls.count(name)


class StubRider extends Calls:
	func setup(p_bike: Bike, visual: BikeVisual) -> void:
		bike = p_bike
		calls.append("setup" if visual != null else "setup without a visual")

	func update_pose(_delta: float) -> void:
		calls.append("pose")

	func on_crash() -> void:
		calls.append("crash")

	func on_respawn() -> void:
		calls.append("respawn")

	func get_ragdoll_position() -> Vector3:
		return bike.global_position + Vector3(3, 0, 0)


class StubAudio extends Calls:
	func setup(p_bike: Bike, look: BikeLook) -> void:
		bike = p_bike
		calls.append("setup" if look != null else "setup without a look")


class StubEffects extends Calls:
	func setup(p_bike: Bike, ground: Object, look: BikeLook) -> void:
		bike = p_bike
		calls.append("setup" if ground != null and ground.has_method("surface_at") and look != null else "bad setup")

	func clear() -> void:
		calls.append("clear")


func test_rider_sound_and_effects_follow_the_bike() -> void:
	var session := RideSession.new()
	session.rider_script = StubRider
	session.audio_script = StubAudio
	session.effects_script = StubEffects
	tree.root.add_child(session)
	await tree.physics_frame
	var rider: StubRider = session.get_node("Rider")
	var audio: StubAudio = session.get_node("Audio")
	var effects: StubEffects = session.get_node("Effects")
	check(rider.count("setup") == 1 and audio.count("setup") == 1 and effects.count("setup") == 1, "set up")
	check(rider.bike == session.bike and effects.bike == session.bike, "for this bike")

	var posed: int = rider.count("pose")
	await tree.process_frame
	await tree.process_frame
	check(rider.count("pose") > posed, "posed every frame")

	var camera: ChaseCamera
	for child: Node in session.get_children():
		if child is ChaseCamera:
			camera = child
	session.bike.is_crashed = true
	await tree.physics_frame
	await tree.physics_frame
	await tree.process_frame
	await tree.process_frame
	check(rider.count("crash") == 1, "told of the crash once")
	check(camera.target != session.bike, "camera leaves the bike")
	check(camera.target.global_position.distance_to(rider.get_ragdoll_position()) < 0.3, "and follows the rider")
	var respawns: int = rider.count("respawn")
	var clears: int = effects.count("clear")
	session.respawn()
	check(rider.count("respawn") == respawns + 1 and effects.count("clear") == clears + 1, "respawn resets both")
	check(camera.target == session.bike, "camera back on the bike")

	await tree.physics_frame
	var nodes: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for model: BikeModel in BikeCatalog.bikes().slice(0, 4):
		session.spawn_bike(BikeBuild.for_model(model))
		await tree.physics_frame
		await tree.physics_frame
	check(not is_instance_valid(rider) and not is_instance_valid(audio) and not is_instance_valid(effects), "old ones freed")
	check((session.get_node("Rider") as StubRider).bike == session.bike, "new rider on the new bike")
	check(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) == nodes, "no leaks")
	session.free()
	await tree.physics_frame


func test_missing_parts_are_simply_absent() -> void:
	var session := RideSession.new()
	session.rider_script = null
	session.audio_script = null
	session.effects_script = null
	tree.root.add_child(session)
	await tree.physics_frame
	session.bike.is_crashed = true
	await tree.physics_frame
	session.respawn()
	check(session.get_node_or_null("Rider") == null and not session.bike.is_crashed, "rides without them")
	session.free()
	await tree.physics_frame


func test_closing_the_window_keeps_the_place() -> void:
	var path: String = _path("closing")
	var game: Game = await _start(path)
	game.profile.place = &"mbita"
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(PlayerProfile.load_from(path).place == &"mbita", "where the player was last: %s" % PlayerProfile.load_from(path).place)
	await _end(game)

func test_drawing_has_its_own_thread() -> void:
	check(int(ProjectSettings.get_setting("rendering/driver/threads/thread_model")) == 2, "pictures are made beside the game's own work")
	# Without a screen there is nothing to clean up on the wrong thread: an ordinary way out, with its exit code.
	check(not Game.threaded_drawing() and tree.auto_accept_quit, "tests and the smoke test end as they always did")


func test_grouped_meshes_are_not_smoothed() -> void:
	var game: Game = await _start(_path("still"))
	var plain := MultiMeshInstance3D.new()
	game.add_child(plain)
	check(plain.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "the engine leaves them alone")
	var own := MultiMeshInstance3D.new()
	own.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	game.add_child(own)
	check(own.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_ON, "unless they ask for it")
	var car := Node3D.new()
	game.add_child(car)
	check(car.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_INHERIT, "what moves is still smoothed")
	await _end(game)
