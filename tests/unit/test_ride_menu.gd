extends TestCase
## The start screen: choosing by keyboard and pad, what is remembered, and going between it and
## rides without leaving anything behind.

const DIR: String = "user://test_menu"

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


func _key(game: Game, code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		game.get_viewport().push_input(event)


func _pad(game: Game, button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		game.get_viewport().push_input(event)


func _focus(game: Game) -> Control:
	return game.get_viewport().gui_get_focus_owner()


func test_keyboard_chooses_the_map_and_free_ride() -> void:
	var path: String = _path("keys")
	var game: Game = await _start(path)
	var menu: StartMenu = game.menu
	check(menu != null and game.session == null and not game.garage.ui.root.visible, "opens on the start screen")
	check(menu.map_id == MapCatalog.MAI_MAHIU and _focus(game) == menu.explore_button, "exploring is offered first, from Mai Mahiu")
	for i: int in 5:
		if _focus(game) != menu.free_button:
			_key(game, KEY_DOWN)
	check(_focus(game) == menu.free_button, "down past all choices to the quick ride")
	check(menu.map_buttons[MapCatalog.MAI_MAHIU].text == "Mai Mahiu escarpment"
			and menu.map_buttons[MapCatalog.TEST_PARK].text == "Test park", "named")

	# Up past the skills to the maps, then across to the test park.
	_key(game, KEY_UP)
	_key(game, KEY_UP)
	for i: int in menu.map_buttons.size():
		if _focus(game) != menu.map_buttons[MapCatalog.TEST_PARK]:
			_key(game, KEY_RIGHT)
	_key(game, KEY_ENTER)
	check(menu.map_id == MapCatalog.TEST_PARK, "chosen by keys: %s" % menu.map_id)
	check(menu.race_button.disabled and menu.skill_buttons[&"hard"].disabled, "no race on the test park")
	for i: int in 3:
		if _focus(game) != menu.free_button:
			_key(game, KEY_DOWN)
	check(_focus(game) == menu.free_button, "down to Free ride")
	_key(game, KEY_ENTER)
	await _settle(game)
	check(game.session != null and game.menu == null and game.garage == null, "riding")
	check(game.session.map.node is TestPark and game.session.race == null, "a free ride in the park")
	var saved: PlayerProfile = PlayerProfile.load_from(path)
	check(saved.map == MapCatalog.TEST_PARK and saved.mode == &"free", "remembered")
	await _end(game)


func test_gamepad_chooses_a_hard_race_and_it_is_remembered() -> void:
	var path: String = _path("pad")
	var game: Game = await _start(path)
	var menu: StartMenu = game.menu
	for i: int in 5:
		if _focus(game) != menu.free_button:
			_pad(game, JOY_BUTTON_DPAD_DOWN)
	_pad(game, JOY_BUTTON_DPAD_UP)
	for i: int in 3:
		if _focus(game) != menu.skill_buttons[&"hard"]:
			_pad(game, JOY_BUTTON_DPAD_RIGHT)
	_pad(game, JOY_BUTTON_A)
	check(menu.skill == &"hard", "hard: %s" % menu.skill)
	for i: int in 3:
		if _focus(game) != menu.race_button:
			_pad(game, JOY_BUTTON_DPAD_DOWN)
	check(_focus(game) == menu.race_button, "down to the race")
	_pad(game, JOY_BUTTON_A)
	await _settle(game)
	var session: RideSession = game.session
	check(session != null and session.map.node is MaiMahiu and session.race != null, "racing on Mai Mahiu")
	check(session.race.skill_name == &"hard" and session.race.rival.driver.skill > 0.8, "against the hard one")
	await _end(game)

	game = await _start(path)
	check(game.menu.map_id == MapCatalog.MAI_MAHIU and game.menu.skill == &"hard", "choice kept")
	check(_focus(game) == game.menu.race_button, "and ready to race again")
	await _end(game)


func test_pause_garage_and_quit_on_the_real_map() -> void:
	_quits.clear()
	var game: Game = await _start(_path("pause"))
	game.menu.free_button.pressed.emit()
	await _settle(game)
	var session: RideSession = game.session
	var at: Vector3 = session.bike.global_position
	var camera: Camera3D = session.get_viewport().get_camera_3d()
	_key(game, KEY_ESCAPE)
	await tree.process_frame
	check(tree.paused, "paused")
	(session.get_node("PauseMenu") as CanvasLayer).get("garage_button").pressed.emit()
	await _settle(game)
	check(game.garage != null and game.menu == null and game.garage.ui.root.visible, "the garage, not the start screen")
	session.map.node.tree_entered.connect(func() -> void:
		check(camera.is_inside_tree(), "terrain can read the camera transform on return")
	, CONNECT_ONE_SHOT)
	game.garage.ui.back_button.pressed.emit()
	await _settle(game)
	check(game.session == session and session.bike.global_position.distance_to(at) < 3.0, "the same ride")
	for i: int in 60:
		await tree.physics_frame
	check(session.bike.front_wheel.contact and not session.bike.is_crashed, "the ground is still there")
	_pad(game, JOY_BUTTON_START)
	await tree.process_frame
	(session.get_node("PauseMenu") as CanvasLayer).get("quit_button").pressed.emit()
	check(_quits.size() == 1, "quit")
	await _end(game)


func test_back_from_the_garage_returns_to_the_start_screen() -> void:
	_quits.clear()
	var game: Game = await _start(_path("garage_back"))
	game.menu.garage_button.pressed.emit()
	await tree.process_frame
	check(game.menu == null and game.garage.ui.root.visible, "in the garage")
	_pad(game, JOY_BUTTON_B)
	await _settle(game)
	check(game.menu != null and not game.garage.ui.root.visible and _quits.is_empty(), "back at the start screen")
	await _end(game)


func test_old_and_damaged_profiles_load() -> void:
	var path: String = _path("old")
	# As written before maps could be chosen.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version": 1, "selected": "nyati_650", "assist": 2, "rider": {"jersey": "00ff00"}, "builds": {}}')
	file.close()
	var game: Game = await _start(path)
	check(game.profile.selected == &"nyati_650" and game.profile.assist == 2 and game.profile.rider.get("jersey") == "00ff00",
			"nothing lost")
	check(game.menu.map_id == MapCatalog.MAI_MAHIU and game.menu.mode == PlayerProfile.EXPLORE and game.menu.skill == &"normal", "offered")
	await _end(game)

	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version": 1, "map": "atlantis", "mode": 7, "rival_skill": "godlike", "builds": {}}')
	file.close()
	var profile: PlayerProfile = PlayerProfile.load_from(path)
	check(profile.map == MapCatalog.TEST_PARK and profile.mode == &"free" and profile.rival_skill == &"normal", "junk is ignored")


func test_a_race_is_shown_only_once_the_picture_has_settled() -> void:
	var game: Game = await _start(_path("settle"))
	game.menu.race_button.pressed.emit()
	while game.session == null:
		await tree.process_frame
	var built: int = Time.get_ticks_msec()
	var frames: int = 0
	while game.busy:
		await tree.process_frame
		frames += 1
	check(frames >= 5 or Time.get_ticks_msec() - built >= 2500, "shown after %d frames" % frames)
	check(game.session.race.countdown > RivalRace.COUNT_SECONDS - 0.05,
			"the whole countdown is seen: %.2f s left" % game.session.race.countdown)
	await _end(game)


func test_start_menu_falls_back_on_unlisted_map_id() -> void:
	var unlisted: StringName = &"nonexistent_or_unlisted"
	for entry: MapCatalog.Info in MapCatalog.every():
		if not entry.listed:
			unlisted = entry.id
			break
	var menu := StartMenu.new()
	menu.map_id = unlisted
	tree.root.add_child(menu)
	check(menu.map_id == MapCatalog.MAI_MAHIU, "unlisted map id falls back safely")
	menu.free()
