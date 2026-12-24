extends TestCase
## Pausing a drive, leaving it, and nothing left behind.

const DIR: String = "user://test_drive_leave"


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


func _nodes() -> float:
	return Performance.get_monitor(Performance.OBJECT_NODE_COUNT)


func test_leaving_at_once_and_after_ten_seconds_frees_everything() -> void:
	var game: Game = await _start(_path("leave"))
	var before: float = _nodes()
	for seconds: float in [0.0, 10.0]:
		game.menu.vehicle_buttons[&"saloon"].pressed.emit()
		game.menu.free_button.pressed.emit()
		await _settle(game)
		var drive: DriveSession = game.drive
		var parts: Array = [drive, drive.car, drive.audio, drive.traffic, drive.map.node]
		if seconds > 0.0:
			Input.action_press(&"drive_throttle", 0.4)
			Input.action_press(&"drive_horn")
			for i: int in roundi(seconds * 120.0):
				await tree.physics_frame
			Input.action_release(&"drive_throttle")
			Input.action_release(&"drive_horn")
		_pad(game, JOY_BUTTON_START)
		await tree.process_frame
		var pause: CanvasLayer = drive.get_node("PauseMenu")
		check(tree.paused and pause.visible, "Start pauses the drive")
		check(not (pause.get("garage_button") as Button).visible, "no garage in a drive")
		(pause.get("menu_button") as Button).pressed.emit()
		await _settle(game)
		check(game.drive == null and game.menu != null and not tree.paused, "back at the start screen")
		check(parts.all(func(part: Variant) -> bool: return not is_instance_valid(part)),
				"after %.0f s something of the drive is still there" % seconds)
		for i: int in 5:
			await tree.process_frame
		check(_nodes() == before, "after %.0f s: %d nodes, %d before" % [seconds, _nodes(), before])
	await _end(game)


func test_escape_pauses_and_resumes_a_drive() -> void:
	var game: Game = await _start(_path("pause"))
	game.menu.vehicle_buttons[&"pickup"].pressed.emit()
	game.menu.free_button.pressed.emit()
	await _settle(game)
	_key(game, KEY_ESCAPE)
	await tree.process_frame
	check(tree.paused, "Esc pauses")
	_key(game, KEY_ENTER)
	check(not tree.paused, "Resume has the focus")
	await _end(game)
