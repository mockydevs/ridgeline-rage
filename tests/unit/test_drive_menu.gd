extends TestCase
## Choosing what to travel in on the start screen, what is remembered, and going into a drive and out
## of it again without leaving anything behind.

const DIR: String = "user://test_drive_menu"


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
	game.quit_action = func() -> void: pass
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


## Moves the focus one way until it is on the wanted control, or gives up.
func _walk(game: Game, to: Control, move: Callable, most: int = 8) -> void:
	for i: int in most:
		if _focus(game) == to:
			return
		move.call()
	check(_focus(game) == to, "focus never reached %s, stayed on %s" % [to, _focus(game)])


func test_keyboard_chooses_the_saloon_and_drives() -> void:
	var path: String = _path("keys")
	var game: Game = await _start(path)
	var menu: StartMenu = game.menu
	check(menu.vehicle == PlayerProfile.MOTORBIKE and menu.race_button.visible, "the motorbike is offered first")
	_walk(game, menu.vehicle_buttons[menu.vehicle], func() -> void:
		var on: Control = _focus(game)
		_key(game, KEY_LEFT if on in menu.vehicle_buttons.values() else KEY_DOWN))
	_walk(game, menu.vehicle_buttons[&"saloon"], _key.bind(game, KEY_RIGHT))
	_key(game, KEY_ENTER)
	check(menu.vehicle == &"saloon" and menu.free_button.text == "Drive", "saloon: the one way on is Drive")
	check(not menu.race_button.visible and not menu.skill_buttons[&"hard"].is_visible_in_tree()
			and menu.garage_button.visible and menu.garage_button.text == "Garage", "cars use the shared garage")
	_walk(game, menu.free_button, _key.bind(game, KEY_DOWN))
	_key(game, KEY_ENTER)
	await _settle(game)
	check(game.drive != null and game.session == null and game.menu == null and game.garage == null, "driving")
	check(game.drive.car.spec.id == &"saloon" and game.drive.map.node is MaiMahiu, "the saloon on Mai Mahiu")
	check(PlayerProfile.load_from(path).vehicle == &"saloon", "remembered")
	await _end(game)


func test_gamepad_chooses_the_pickup_and_the_bike_again() -> void:
	var path: String = _path("pad")
	var game: Game = await _start(path)
	var menu: StartMenu = game.menu
	_walk(game, menu.vehicle_buttons[menu.vehicle], func() -> void:
		var on: Control = _focus(game)
		_pad(game, JOY_BUTTON_DPAD_LEFT if on in menu.vehicle_buttons.values() else JOY_BUTTON_DPAD_DOWN))
	_walk(game, menu.vehicle_buttons[&"pickup"], _pad.bind(game, JOY_BUTTON_DPAD_RIGHT))
	_pad(game, JOY_BUTTON_A)
	_walk(game, menu.free_button, _pad.bind(game, JOY_BUTTON_DPAD_DOWN))
	_pad(game, JOY_BUTTON_A)
	await _settle(game)
	check(game.drive != null and game.drive.car.spec.id == &"pickup", "in the pickup")
	await _end(game)

	game = await _start(path)
	menu = game.menu
	check(menu.vehicle == &"pickup" and menu.free_button.text == "Drive" and _focus(game) == menu.free_button,
			"the pickup is still chosen")
	menu.vehicle_buttons[PlayerProfile.MOTORBIKE].pressed.emit()
	check(menu.race_button.visible and menu.garage_button.visible and menu.free_button.text == "Free ride",
			"the bike's choices are back")
	menu.free_button.pressed.emit()
	await _settle(game)
	check(game.session != null and game.drive == null, "riding")
	check(PlayerProfile.load_from(path).vehicle == PlayerProfile.MOTORBIKE, "and that is remembered")
	await _end(game)


func test_old_and_damaged_profiles_take_the_motorbike() -> void:
	var path: String = _path("old")
	for text: String in ['{"version": 1, "selected": "nyati_650", "map": "test_park", "mode": "race", "builds": {}}',
			'{"version": 1, "vehicle": "hovercraft", "builds": {}}', '{"version": 1, "vehicle": 3, "builds": {}}',
			'{"version": 1, "vehicle": ["pickup"], "builds": {}}']:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var profile: PlayerProfile = PlayerProfile.load_from(path)
		check(profile.vehicle == PlayerProfile.MOTORBIKE, "%s gave %s" % [text, profile.vehicle])
	var old: PlayerProfile = PlayerProfile.load_from(path)
	old.vehicle = &"pickup"
	old.has_ridden_choice = true
	old.save_to(path)
	check(PlayerProfile.load_from(path).vehicle == &"pickup", "kept through a save")


func _nodes() -> float:
	return Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
