extends TestCase
## Going back to the main menu from a ride on the real map, again and again.

const DIR: String = "user://test_leave"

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


func test_back_to_the_menu_and_again_three_times_leaves_nothing() -> void:
	var game: Game = await _start(_path("cycles"))
	var nodes: Array[float] = []
	var objects: Array[float] = []
	var bodies: Array[int] = []
	var memory: Array[float] = []
	for i: int in 4:
		if i % 2 == 0:
			game.menu.race_button.pressed.emit()
		else:
			game.menu.free_button.pressed.emit()
		await _settle(game)
		for step: int in 90:
			await tree.physics_frame
		var session: RideSession = game.session
		_key(game, KEY_ESCAPE)
		await tree.process_frame
		var button: Button = (session.get_node("PauseMenu") as CanvasLayer).get("menu_button")
		check(button.visible, "Main menu offered")
		button.pressed.emit()
		await _settle(game)
		check(game.menu != null and game.session == null and not tree.paused and not is_instance_valid(session),
				"back at the start screen, round %d" % i)
		for frame: int in 10:
			await tree.process_frame
			await tree.physics_frame
		nodes.append(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		objects.append(Performance.get_monitor(Performance.OBJECT_COUNT))
		bodies.append(PhysicsServer3D.get_process_info(PhysicsServer3D.INFO_ACTIVE_OBJECTS))
		memory.append(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	print("  nodes %s, objects %s, bodies %s, MB %s" % [nodes, objects, bodies, memory])
	# Rounds 1 and 3 are both races after a ride, 0 and 2 too: the first warms the caches.
	check(nodes[3] == nodes[1] and nodes[2] == nodes[1], "nodes grew: %s" % str(nodes))
	check(objects[3] - objects[1] < 40.0, "objects grew: %s" % str(objects))
	check(bodies[3] <= bodies[1], "bodies grew: %s" % str(bodies))
	check(memory[3] - memory[1] < 20.0, "memory grew: %s" % str(memory))
	await _end(game)
