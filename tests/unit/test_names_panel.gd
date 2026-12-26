extends TestCase
## The names screen from the start menu, worked with a gamepad alone.

const DIR: String = "user://test_names_panel"


func _start(name: String) -> Game:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = DIR.path_join(name + ".json")
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	game.profile_path = path
	game.fade_seconds = 0.0
	game.quit_action = func() -> void: pass
	tree.root.add_child(game)
	while game.busy:
		await tree.process_frame
	await tree.process_frame
	return game


func _end(game: Game) -> void:
	game.free()
	tree.paused = false
	await tree.process_frame
	await tree.physics_frame


func _pad(game: Game, button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		game.get_viewport().push_input(event)


func _focus(game: Game) -> Control:
	return game.get_viewport().gui_get_focus_owner()


func _open(game: Game) -> NamesPanel:
	for i: int in 8:
		if _focus(game) != game.menu.names_button:
			_pad(game, JOY_BUTTON_DPAD_DOWN)
	check(_focus(game) == game.menu.names_button, "down to Rider and names")
	_pad(game, JOY_BUTTON_A)
	await tree.process_frame
	await tree.process_frame
	return game.names_panel


func _press(game: Game, control: Control) -> void:
	control.grab_focus()
	_pad(game, JOY_BUTTON_A)


func test_new_names_are_saved_at_the_first_start() -> void:
	var game: Game = await _start("first")
	var saved: PlayerProfile = PlayerProfile.load_from(game.profile_path)
	for character: RivalCharacter in RivalCharacter.roster():
		check(saved.names.of(character).full() == game.profile.names.of(character).full(), "kept")
	check(not saved.names.fresh, "nothing left to draw")
	await _end(game)


func test_the_pad_reaches_everything_and_leaves_every_field() -> void:
	var game: Game = await _start("reach")
	var panel: NamesPanel = await _open(game)
	check(panel != null and not game.menu.visible and panel.is_ancestor_of(_focus(game)), "open, with the focus")
	var wanted: Array[Control] = []
	for node: Node in panel.find_children("*", "Control", true, false):
		if (node is Button or node is LineEdit) and (node as Control).focus_mode == Control.FOCUS_ALL:
			wanted.append(node)
	check(wanted.size() == 4 * 13 + 4, "%d controls" % wanted.size())
	var found: Array[Control] = [_focus(game)]
	var next: int = 0
	while next < found.size():
		var from: Control = found[next]
		next += 1
		var leads: bool = false
		for way: JoyButton in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			from.grab_focus()
			_pad(game, way)
			var to: Control = _focus(game)
			if to != from and to != null:
				leads = true
				check(panel.is_ancestor_of(to), "the focus stays on the screen")
				if to not in found:
					found.append(to)
		check(leads, "a way on from %s %s" % [from.get_class(), from.get_path()])
	for control: Control in wanted:
		check(control in found, "not reached: %s" % control.get_path())
	await _end(game)


func test_choosing_by_pad_and_apply() -> void:
	var game: Game = await _start("apply")
	var panel: NamesPanel = await _open(game)
	check(panel.rows[0].fields[&"first"].text == "" and panel.rows[2].fields[&"nickname"].text == "Radi", "as saved")
	# The player's name from the lists: a community, then a step along each part.
	while panel.rows[0].from_button.text != "Luo":
		_press(game, panel.rows[0].from_next)
	_press(game, panel.rows[0].next[&"first"])
	_press(game, panel.rows[0].next[&"last"])
	_press(game, panel.rows[0].next[&"nickname"])
	var first: String = panel.rows[0].fields[&"first"].text
	var last: String = panel.rows[0].fields[&"last"].text
	check(first in NameData.choices(&"first", "Luo", "man") and last in NameData.COMMUNITIES["Luo"]["men"], first + " " + last)
	check(panel.rows[0].fields[&"nickname"].text == NameData.NICKNAMES[0], "a nickname")
	_press(game, panel.rows[0].previous[&"last"])
	check(panel.rows[0].fields[&"last"].text == "", "and back to none")
	_press(game, panel.rows[0].next[&"last"])
	# Random within one community, for one rival.
	while panel.rows[2].from_button.text != "Turkana":
		_press(game, panel.rows[2].from_previous)
	_press(game, panel.rows[2].random_button)
	check(panel.rows[2].fields[&"last"].text in NameData.COMMUNITIES["Turkana"]["women"]
			and panel.rows[2].fields[&"nickname"].text == "Radi", panel.rows[2].fields[&"last"].text)
	var old: String = panel.rows[1].fields[&"first"].text + panel.rows[1].fields[&"last"].text
	var changed: bool = false
	for i: int in 3:
		_press(game, panel.random_all_button)
		changed = changed or panel.rows[1].fields[&"first"].text + panel.rows[1].fields[&"last"].text != old
	check(changed and panel.draft.clash() == "", "all rivals anew")
	var wanted: String = panel.draft.rivals[&"polepole"].full()
	_press(game, panel.apply_button)
	await tree.process_frame
	check(game.names_panel == null and game.menu.visible and _focus(game) == game.menu.names_button, "back to the menu")
	var saved: PlayerProfile = PlayerProfile.load_from(game.profile_path)
	check(saved.names.player.first == first and saved.names.player.last == last, saved.names.player.full())
	check(saved.names.rivals[&"polepole"].full() == wanted, "rival saved: %s" % wanted)
	await _end(game)


func test_cancel_defaults_and_bad_input() -> void:
	var game: Game = await _start("cancel")
	var before: String = JSON.stringify(game.profile.names.to_dict())
	var panel: NamesPanel = await _open(game)
	_press(game, panel.defaults_button)
	check(panel.rows[1].fields[&"first"].text == "" and panel.rows[1].fields[&"nickname"].text == "Polepole", "defaults")
	_pad(game, JOY_BUTTON_B)
	await tree.process_frame
	check(game.names_panel == null and JSON.stringify(game.profile.names.to_dict()) == before, "nothing changed")

	panel = await _open(game)
	# Two alike are not taken, nor stepped on to.
	panel.rows[0].fields[&"last"].text = panel.rows[1].fields[&"last"].text
	_press(game, panel.apply_button)
	check(game.names_panel == panel and panel.message.text.contains("called"), panel.message.text)
	check(JSON.stringify(game.profile.names.to_dict()) == before, "not applied")
	panel.rows[0].fields[&"last"].text = "[b]%Otieno\u202e"
	panel.rows[1].fields[&"first"].text = ""
	panel.rows[1].fields[&"last"].text = " %% "
	panel.rows[1].fields[&"nickname"].text = ""
	panel.rows[2].fields[&"last"].text = "Zuhura"
	# The names were drawn by lot, and Otieno is among them: this rival must not have it too.
	panel.rows[3].fields[&"last"].text = "Baraka"
	_press(game, panel.apply_button)
	await tree.process_frame
	var names: CastNames = game.profile.names
	check(game.names_panel == null and names.player.last == "Otieno", "cleaned: %s" % names.player.full())
	check(names.rivals[&"polepole"].full() == "Polepole", "empty goes back to the default")
	await _end(game)


func test_stepping_never_lands_on_a_name_in_use() -> void:
	var profile := PlayerProfile.new()
	profile.names.rivals[&"polepole"] = CharacterName.make("", "Abdi")
	var panel := NamesPanel.new(profile)
	panel.rows[0].community = "Somali"
	var seen: PackedStringArray = []
	for i: int in 12:
		panel.step(0, &"last", 1)
		seen.append(panel.name_in(0).last)
	check(not seen.has("Abdi") and seen.has("Aden") and seen.has("Warsame"), "%s" % [seen])
	panel.free()


func test_the_screen_fits_with_the_longest_names() -> void:
	var game: Game = await _start("wide")
	var panel: NamesPanel = await _open(game)
	for row: NamesPanel.Row in panel.rows:
		for part: StringName in NamesPanel.PARTS:
			row.fields[part].text = "W".repeat(20)
	await tree.process_frame
	var size: Vector2 = (panel.apply_button.get_parent().get_parent().get_parent() as Control).get_combined_minimum_size()
	check(size.x <= 1920.0 and size.y <= 1080.0, "needs %s" % size)
	check(game.menu.quit_button.get_parent_control().get_combined_minimum_size().y <= 1080.0, "the start menu fits")
	await _end(game)
