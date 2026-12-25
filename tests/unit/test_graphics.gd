extends TestCase

const FILE: String = "user://test_graphics_options.json"


func test_invalid_settings_preserve_defaults() -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string('{"quality":"broken","fps":30.5,"adaptive":1,"stats":"yes"}')
	file.close()
	var options := GraphicsSettings.load_from(FILE)
	check(options.preset == GraphicsSettings.Preset.HIGH, "unknown preset falls back to original quality")
	check(options.limit == 0 and not options.adaptive and not options.show_stats, "invalid types rejected")
	DirAccess.remove_absolute(FILE)


func test_save_reload_and_replace() -> void:
	var options := GraphicsSettings.new()
	options.limit = 90
	options.preset = GraphicsSettings.Preset.MEDIUM
	options.adaptive = true
	check(options.save_to(FILE) == OK, "settings saved")
	var saved := GraphicsSettings.load_from(FILE)
	check(saved.preset == options.preset and saved.limit == 90 and saved.adaptive, "settings reloaded")
	saved.limit = 30
	saved.show_stats = true
	check(saved.save_to(FILE) == OK, "replace existing settings")
	var changed := GraphicsSettings.load_from(FILE)
	check(changed.limit == 30 and changed.show_stats, "updated file is readable")
	DirAccess.remove_absolute(FILE)


func test_adaptive_ignores_missing_gpu_and_single_stalls() -> void:
	var budget := GraphicsBudget.new(100, 0)
	for i: int in 60:
		budget.sample(0.0)
		budget.sample(NAN)
		budget.sample(500.0)
		budget.sample(32.0)
		budget.sample(12.0)
	check(budget.scale == 100, "no softening with invalid samples or a single spike")
	for i: int in 40:
		budget.sample(21.0)
	check_between(budget.scale, 65, 95, "sustained GPU overload steps down gradually")
	var lowered: int = budget.scale
	for i: int in 30:
		budget.sample(15.0)
	check(budget.scale == lowered, "stable within budget without oscillation")


func test_adaptive_respects_limit_and_preset() -> void:
	var slow := GraphicsBudget.new(85, 30)
	var fast := GraphicsBudget.new(85, 90)
	for i: int in 180:
		slow.sample(18.0)
		fast.sample(18.0)
	check(slow.scale == 85 and fast.scale == 60, "same GPU cost fits 30 Hz and exceeds 90 Hz")
	for i: int in 180:
		fast.sample(4.0)
	check(fast.scale == 85, "recovers only to chosen quality")


func test_map_and_viewport_presets_preserve_simulation() -> void:
	var viewport := SubViewport.new()
	share(viewport)
	var options := GraphicsSettings.new()
	var physics: int = Engine.physics_ticks_per_second
	for i: int in GraphicsSettings.TITLES.size():
		var map := Node3D.new()
		share(map)
		var sun := DirectionalLight3D.new()
		sun.name = "Sun"
		sun.directional_shadow_max_distance = 300.0
		sun.light_energy = 0.13
		map.add_child(sun)
		options.preset = i
		options.apply_viewport(viewport)
		options.apply_map(map)
		check_near(sun.light_energy, 0.13, 0.001, "night lighting preserved")
		if i < GraphicsSettings.Preset.HIGH:
			check(sun.directional_shadow_max_distance < 300.0, "reduced shadow reach")
			check(viewport.scaling_3d_scale < 1.0, "lower pixel load")
		else:
			check_near(sun.directional_shadow_max_distance, 300.0, 0.01, "original reach")
			check_near(viewport.scaling_3d_scale, 1.0, 0.001, "native resolution")
	check(viewport.msaa_3d == Viewport.MSAA_2X, "ultra edge smoothing")
	check(Engine.physics_ticks_per_second == physics, "no simulation changes")


func test_open_cancel_apply_and_ride() -> void:
	var game := Game.new()
	game.fade_seconds = 0.0
	game.profile_path = ""
	game.graphics_path = ""
	var original: int = Engine.max_fps
	tree.root.add_child(game)
	while game.busy:
		await tree.process_frame
	game.menu.graphics_button.pressed.emit()
	var panel: GraphicsPanel = game.graphics_panel
	check(panel != null and not game.menu.visible, "menu hidden while editing")
	panel.quality[0].button_pressed = true
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	tree.root.push_input(escape)
	escape.pressed = false
	tree.root.push_input(escape)
	check(game.graphics_panel == null, "Escape closes graphics")
	if game.graphics_panel != null:
		panel.back_button.pressed.emit()
	check(game.graphics.preset == GraphicsSettings.Preset.HIGH, "cancel discards edits")
	check(game.menu.visible and game.menu.graphics_button.has_focus(), "focus returns to graphics")
	await tree.process_frame
	game.menu.graphics_button.pressed.emit()
	panel = game.graphics_panel
	panel.quality[1].button_pressed = true
	panel.caps[2].button_pressed = true
	panel.stats.button_pressed = true
	panel.adaptive.button_pressed = true
	panel.apply_button.pressed.emit()
	check(Engine.max_fps == 60, "frame limit applied")
	check_near(tree.root.scaling_3d_scale, 0.85, 0.001, "applied to 3D only")
	game.menu.map_buttons[MapCatalog.TEST_PARK].pressed.emit()
	game.menu.free_button.pressed.emit()
	while game.busy:
		await tree.process_frame
	var ride: RideSession = game.session
	var sun := ride.map.node.get_node("Sun") as DirectionalLight3D
	check(sun.directional_shadow_max_distance < 150.0, "new ride uses reduced shadows")
	ride.garage_requested.emit()
	while game.busy:
		await tree.process_frame
	check_near(tree.root.scaling_3d_scale, 0.85, 0.001, "garage uses static resolution")
	game.garage.closed.emit()
	while game.busy:
		await tree.process_frame
	check(ride == game.session and ride.is_inside_tree(), "same session restored")
	# Allow the restored session's deferred work and audio to settle before teardown.
	await physics_steps(5)
	game.free()
	tree.paused = false
	GraphicsSettings.new().apply_viewport(tree.root)
	check(Engine.max_fps == original, "previous frame cap restored")
	await tree.process_frame
	await tree.physics_frame


func test_panel_clamps_out_of_range_options() -> void:
	var bad := GraphicsSettings.new()
	bad.preset = 99
	bad.limit = 777
	var panel := GraphicsPanel.new(bad, "")
	tree.root.add_child(panel)
	check(panel.quality[panel.quality.size() - 1].button_pressed, "out-of-range preset clamped")
	check(panel.caps[0].button_pressed, "unknown frame limit falls back to first cap")
	panel.free()
