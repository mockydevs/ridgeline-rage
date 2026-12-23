extends TestCase
## The garage with a profile made in code (empty path, so nothing is saved), or one under its own
## test folder. The real user://profile.json is never touched.

const DIR: String = "user://test_garage"


func _open(profile: PlayerProfile = null) -> Garage:
	var garage: Garage = load("res://ui/garage/garage.tscn").instantiate()
	tree.root.add_child(garage)
	garage.open(profile if profile != null else PlayerProfile.new())
	await _frames(3)
	return garage


func _close(garage: Garage) -> void:
	garage.free()
	await _frames(1)


func _frames(count: int) -> void:
	for i: int in count:
		await tree.process_frame


func _focus(garage: Garage) -> Control:
	return garage.ui.root.get_viewport().gui_get_focus_owner()


func _visual(garage: Garage) -> BikeVisual:
	for node: Node in garage.find_children("*", "Node3D", true, false):
		if node is BikeVisual:
			return node
	return null


func test_every_bike_opens_with_its_slots() -> void:
	var garage: Garage = await _open()
	check(BikeCatalog.bikes().size() == 12 and garage.ui.bike_buttons.size() == 12, "twelve bikes listed")
	for model: BikeModel in BikeCatalog.bikes():
		garage.ui.bike_buttons[model.id].pressed.emit()
		garage.rebuild_now()
		check(garage.build.model_id == model.id and garage.profile.selected == model.id, "%s chosen" % model.id)
		var chassis: MeshInstance3D = _visual(garage).get_node(^"Chassis")
		check(chassis.mesh.get_surface_count() > 0, "%s has a model" % model.id)
		for slot: StringName in BikePart.SLOTS:
			var shown: bool = garage.ui.slot_buttons[slot].visible
			check(shown != model.blocked_slots.has(slot), "%s slot %s shown=%s" % [model.id, slot, shown])
			if not shown:
				continue
			garage.ui.select_slot(slot)
			check(garage.ui.option_buttons.has(&""), "%s %s has stock" % [model.id, slot])
			for id: StringName in garage.ui.option_buttons:
				check(id == &"" or garage.build.can_fit(BikeCatalog.part(id)), "%s offers only parts that fit" % model.id)
	await _close(garage)


func test_blocked_slot_is_left_when_the_bike_changes() -> void:
	var garage: Garage = await _open()
	garage.ui.show_tab(1)
	garage.ui.select_slot(&"headlight")
	garage.select_bike(&"duma_450")
	check(garage.ui.slot == &"tyres" and not garage.ui.slot_buttons[&"headlight"].visible, "moved off the blocked slot")
	await _close(garage)


func test_preview_choose_undo_reset() -> void:
	var garage: Garage = await _open()
	var stock: Dictionary = garage.build.to_dict()
	garage.ui.show_tab(1)
	garage.ui.select_slot(&"protection")
	garage.ui.option_buttons[&"prot_fortress"].grab_focus()
	check(garage.previewing(), "focus previews")
	check(garage.shown_build().fitted.get(&"protection") == &"prot_fortress", "preview shows the part")
	check(garage.build.to_dict() == stock and garage.profile.builds.is_empty(), "preview changes nothing")
	garage.ui.option_buttons[&""].grab_focus()
	check(not garage.previewing(), "stock preview of a stock slot is no preview")
	garage.ui.option_buttons[&"prot_fortress"].mouse_entered.emit()
	check(garage.previewing(), "hover previews")
	garage.ui.option_buttons[&"prot_fortress"].mouse_exited.emit()
	check(not garage.previewing(), "leaving goes back to the focused option")

	garage.ui.option_buttons[&"prot_fortress"].pressed.emit()
	check(garage.build.fitted.get(&"protection") == &"prot_fortress", "chosen")
	check(garage.profile.build_for(&"savanna_450").fitted.get(&"protection") == &"prot_fortress", "kept in the profile")
	check(garage.ui.option_buttons[&"prot_fortress"].button_pressed, "marked as fitted")
	garage.ui.undo_button.pressed.emit()
	check(garage.build.to_dict() == stock, "undo")
	check(not garage.can_undo() and garage.ui.undo_button.disabled, "nothing more to undo")

	garage.choose_part(&"protection", &"prot_fortress")
	garage.set_number(12)
	garage.ui.reset_button.pressed.emit()
	check(garage.ui.confirm.visible and garage.build.number == 12, "reset asks first")
	garage.ui.confirm_no.pressed.emit()
	check(not garage.ui.confirm.visible and garage.build.number == 12, "kept")
	garage.ui.reset_button.pressed.emit()
	garage.ui.confirm_yes.pressed.emit()
	check(garage.build.to_dict() == stock, "reset to stock")
	garage.undo()
	check(garage.build.number == 12 and garage.build.fitted.has(&"protection"), "reset can be undone")
	await _close(garage)


func test_rating_changes_point_the_right_way() -> void:
	var garage: Garage = await _open()
	garage.ui.show_tab(1)
	garage.ui.select_slot(&"protection")
	var bars: Dictionary = garage.ui.rating_bars
	check(bars["toughness"].change == 0.0 and bars["toughness"].change_text() == "", "no change shown at first")
	garage.preview_part(&"protection", &"prot_fortress")
	check(bars["toughness"].change > 0.0 and bars["toughness"].change_text().begins_with("\u25b2"), "armour is tougher")
	check(bars["acceleration"].change < 0.0 and bars["acceleration"].change_text().begins_with("\u25bc"), "and slower away")
	garage.choose_part(&"protection", &"prot_fortress")
	check(bars["toughness"].change == 0.0, "no change once chosen")
	garage.preview_part(&"protection", &"")
	check(bars["toughness"].change < 0.0 and bars["acceleration"].change > 0.0, "removing it reverses both")
	await _close(garage)


func test_facts_describe_the_tyres() -> void:
	var build: BikeBuild = BikeBuild.stock(&"savanna_450")
	var plain: String = GarageUi.facts(build.effective_spec(), build.effective_spec())
	build.fit(&"tyre_bogbiter")
	var muddy: String = GarageUi.facts(BikeBuild.stock(&"savanna_450").effective_spec(), build.effective_spec())
	check(plain.contains("Weight: ") and plain.contains("hp") and plain.contains("km/h") and plain.contains("mm"), plain)
	var best: String = muddy.get_slice("Best on: ", 1).get_slice("\n", 0)
	var worst: String = muddy.get_slice("Worst on: ", 1).get_slice("\n", 0)
	check(best.contains("mud"), "mud tyres are best in mud: " + muddy)
	check(worst.contains("rock") or worst.contains("hardpack"), "and worst on hard ground: " + muddy)


func test_model_rebuilds_only_for_a_new_look_and_after_a_pause() -> void:
	var garage: Garage = await _open()
	var first: BikeVisual = _visual(garage)
	garage.choose_part(&"brakes", &"brake_sintered")
	garage.rebuild_now()
	check(_visual(garage) == first, "pads change no shape")
	garage.preview_part(&"protection", &"prot_fortress")
	check(_visual(garage) == first, "not rebuilt at once")
	garage._process(0.05)
	check(_visual(garage) == first, "still waiting")
	garage._process(0.3)
	var armoured: BikeVisual = _visual(garage)
	check(armoured != first, "rebuilt after the pause")
	garage.clear_preview()
	garage._process(0.3)
	check(_visual(garage) == first, "the earlier model is reused")
	await _close(garage)


func test_paint_graphics_number_and_random() -> void:
	var garage: Garage = await _open()
	garage.ui.show_tab(2)
	garage.ui.paint_buttons[&"rim_color"].pressed.emit()
	garage.ui.swatches[1].pressed.emit()
	check(garage.build.paint[&"rim_color"].to_html(false) == "d01f1f" and garage.ui.swatches[1].chosen, "swatch")
	for value: float in [0.1, 0.2, 0.3]:
		garage.ui.sliders[0].value = value
	check_near(garage.build.paint[&"rim_color"].h, 0.3, 0.01, "slider sets the hue")
	garage.undo()
	check(garage.build.paint[&"rim_color"].to_html(false) == "d01f1f", "a slider drag is one undo step")
	garage.ui.stock_colour_button.pressed.emit()
	check(not garage.build.paint.has(&"rim_color"), "stock colour")

	garage.ui.show_tab(3)
	for graphic: String in BikeBuild.GRAPHICS:
		garage.ui.graphic_buttons[graphic].pressed.emit()
		check(garage.build.graphic == graphic and garage.build.effective_look().graphic == graphic, graphic)
	garage.ui.show_tab(4)
	garage.set_number(5000)
	check(garage.build.number == 999, "clamped high")
	garage.set_number(-3)
	check(garage.build.number == 0, "clamped low")
	garage.ui.number_slider.value = 77
	check(garage.build.number == 77, "slider")

	var before: Dictionary = garage.build.to_dict()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	garage.randomize_colours(rng)
	check(garage.build.paint.size() == 5, "all five colours")
	check(garage.build.paint[&"primary"] != garage.build.paint[&"secondary"], "two different body colours")
	check(garage.build.number == 77 and garage.build.graphic == before["graphic"], "nothing but colours")
	garage.undo()
	check(garage.build.to_dict() == before, "one undo step")
	await _close(garage)


func test_ride_and_back_save_the_chosen_build() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = DIR.path_join("ride.json")
	DirAccess.remove_absolute(path)
	var garage: Garage = await _open(PlayerProfile.load_from(path))
	var rides: Array[BikeBuild] = []
	var closes: Array[int] = []
	garage.ride_requested.connect(func(build: BikeBuild) -> void: rides.append(build))
	garage.closed.connect(func() -> void: closes.append(1))
	garage.select_bike(&"nyati_650")
	garage.set_number(21)
	garage.preview_part(&"tyres", &"tyre_bogbiter")
	garage.ui.ride_button.pressed.emit()
	check(rides.size() == 1 and rides[0].model_id == &"nyati_650" and rides[0].number == 21, "ride signal")
	check(rides[0].fitted.is_empty(), "a preview is not ridden")
	var saved: PlayerProfile = PlayerProfile.load_from(path)
	check(saved.selected == &"nyati_650" and saved.build_for(&"nyati_650").number == 21, "saved on ride")
	garage.set_number(22)
	garage.ui.back_button.pressed.emit()
	check(closes.size() == 1 and PlayerProfile.load_from(path).build_for(&"nyati_650").number == 22, "saved on back")
	await _close(garage)


func _focusable(garage: Garage) -> Array[Control]:
	var list: Array[Control] = []
	for node: Node in garage.ui.root.find_children("*", "Control", true, false):
		var control: Control = node
		if control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree():
			list.append(control)
	return list


## Everything reachable by moving focus from start. Sliders keep left and right for themselves.
func _reachable(start: Control, keyboard: bool) -> Dictionary:
	var seen: Dictionary = {start: true}
	var queue: Array[Control] = [start]
	while not queue.is_empty():
		var from: Control = queue.pop_back()
		var next: Array = [from.find_valid_focus_neighbor(SIDE_TOP), from.find_valid_focus_neighbor(SIDE_BOTTOM)]
		if not from is Slider:
			next.append_array([from.find_valid_focus_neighbor(SIDE_LEFT), from.find_valid_focus_neighbor(SIDE_RIGHT)])
		if keyboard:
			next.append_array([from.find_next_valid_focus(), from.find_prev_valid_focus()])
		for to: Control in next:
			if to != null and not seen.has(to):
				seen[to] = true
				queue.append(to)
	return seen


func test_every_control_can_be_reached() -> void:
	var garage: Garage = await _open()
	garage.set_number(9) # so Undo is live
	for tab: int in GarageUi.TABS.size():
		garage.ui.show_tab(tab)
		await _frames(2)
		var all: Array[Control] = _focusable(garage)
		check(all.size() > 10, "controls on tab %d" % tab)
		for keyboard: bool in [true, false]:
			var seen: Dictionary = _reachable(_focus(garage), keyboard)
			for control: Control in all:
				check(seen.has(control), "%s cannot reach %s '%s' on %s" % ["keyboard" if keyboard else "gamepad",
						control.get_class(), control.get("text"), GarageUi.TABS[tab]])
			# And there is a way back to the tabs and to Ride from anywhere.
			for control: Control in all:
				check(_reachable(control, keyboard).has(garage.ui.ride_button), "stuck on %s" % control.get("text"))
	await _close(garage)


func _pad(garage: Garage, button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		garage.get_viewport().push_input(event)


func _key(garage: Garage, code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		garage.get_viewport().push_input(event)


func test_gamepad_and_keyboard_events() -> void:
	var garage: Garage = await _open()
	var closes: Array[int] = []
	garage.closed.connect(func() -> void: closes.append(1))
	check(_focus(garage) == garage.ui.bike_buttons[&"savanna_450"], "starts on the current bike")
	_pad(garage, JOY_BUTTON_DPAD_DOWN)
	check(_focus(garage) == garage.ui.bike_buttons[&"duma_450"], "d-pad moves down the list")
	_pad(garage, JOY_BUTTON_A)
	check(garage.build.model_id == &"duma_450", "A chooses")
	_key(garage, KEY_UP)
	_key(garage, KEY_ENTER)
	check(garage.build.model_id == &"savanna_450", "arrows and Enter choose")
	_pad(garage, JOY_BUTTON_RIGHT_SHOULDER)
	check(garage.ui.tab == 1 and _focus(garage) == garage.ui.slot_buttons[&"tyres"], "RB to parts")
	await _frames(2)
	garage.ui.option_buttons[&"tyre_bogbiter"].grab_focus()
	_pad(garage, JOY_BUTTON_A)
	check(garage.build.fitted.get(&"tyres") == &"tyre_bogbiter", "A fits the part")
	_pad(garage, JOY_BUTTON_X)
	check(garage.build.fitted.is_empty(), "X undoes")
	_pad(garage, JOY_BUTTON_B)
	check(closes.is_empty() and _focus(garage) == garage.ui.slot_buttons[&"tyres"], "B leaves the part list first")
	_key(garage, KEY_E)
	check(garage.ui.tab == 2, "E next tab")
	_key(garage, KEY_Q)
	_pad(garage, JOY_BUTTON_LEFT_SHOULDER)
	check(garage.ui.tab == 0, "back to bikes")
	_pad(garage, JOY_BUTTON_Y)
	check(garage.build.paint.size() == 5, "Y randomizes")
	garage.ui.reset_button.grab_focus()
	_pad(garage, JOY_BUTTON_A)
	check(garage.ui.confirm.visible and _focus(garage) == garage.ui.confirm_no, "confirm takes focus")
	_pad(garage, JOY_BUTTON_DPAD_DOWN)
	_pad(garage, JOY_BUTTON_DPAD_RIGHT)
	check(_focus(garage) == garage.ui.confirm_yes, "focus stays in the dialog")
	_pad(garage, JOY_BUTTON_B)
	check(not garage.ui.confirm.visible and garage.build.paint.size() == 5 and closes.is_empty(), "B cancels it")
	_pad(garage, JOY_BUTTON_B)
	check(closes.size() == 1, "B leaves the garage")
	await _close(garage)


func test_nothing_overlaps_or_leaves_the_screen() -> void:
	var garage: Garage = await _open()
	garage.select_bike(&"tsavo_1000") # the longest name and most parts
	for tab: int in GarageUi.TABS.size():
		garage.ui.show_tab(tab)
		if tab == 1:
			garage.ui.select_slot(&"tyres")
			garage.preview_part(&"tyres", &"tyre_bogbiter")
		await _frames(3)
		var screen := Rect2(Vector2.ZERO, garage.ui.logical_size())
		var panels: Array[Control] = []
		for node: Node in garage.ui.root.get_children():
			if node is PanelContainer:
				panels.append(node)
		check(panels.size() == 5, "five panels")
		for i: int in panels.size():
			check(screen.grow(0.5).encloses(panels[i].get_global_rect()),
					"panel %d off screen on tab %d: %s in %s" % [i, tab, panels[i].get_global_rect(), screen])
			for j: int in range(i + 1, panels.size()):
				check(not panels[i].get_global_rect().intersects(panels[j].get_global_rect()),
						"panels %d and %d overlap on tab %d" % [i, j, tab])
		var all: Array[Control] = _focusable(garage)
		for i: int in all.size():
			check(all[i].size.x >= all[i].get_combined_minimum_size().x - 0.5, "squeezed %s" % all[i].get("text"))
			for j: int in range(i + 1, all.size()):
				check(not all[i].get_global_rect().intersects(all[j].get_global_rect()),
						"%s overlaps %s" % [all[i].get("text"), all[j].get("text")])
	await _close(garage)


func test_no_leak_after_many_bike_switches() -> void:
	var before: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var garage: Garage = await _open()
	var models: Array[BikeModel] = BikeCatalog.bikes()
	for i: int in 6:
		garage.select_bike(models[i].id)
		garage.rebuild_now()
	await _frames(3)
	var settled: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for i: int in 24:
		garage.select_bike(models[(i + 6) % models.size()].id)
		garage.rebuild_now()
	# Back on the same bike and tab as when settled.
	garage.select_bike(models[5].id)
	garage.rebuild_now()
	await _frames(3)
	var after: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(after <= settled, "nodes grew from %d to %d" % [settled, after])
	await _close(garage)
	await _frames(3)
	var gone: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(gone <= before, "%d nodes before the garage, %d after closing it" % [before, gone])


## A model that can change colours in place, as BikeVisual will.
class RepaintingVisual extends BikeVisual:
	var repaints: Array[BikeLook] = []

	func repaint(look: BikeLook) -> void:
		repaints.append(look)


class RepaintingGarage extends Garage:
	func _new_visual() -> BikeVisual:
		return RepaintingVisual.new()


func test_colour_changes_repaint_without_a_rebuild() -> void:
	var garage := RepaintingGarage.new()
	tree.root.add_child(garage)
	garage.open(PlayerProfile.new())
	await _frames(2)
	var model: RepaintingVisual = _visual(garage)
	garage.set_paint(&"primary", Color.html("336699"))
	check(_visual(garage) == model and model.repaints.size() == 1, "paint repaints at once")
	check(model.repaints.back().primary.to_html(false) == "336699", "with the new colour")
	garage.set_graphic("chevron")
	garage.set_number(8)
	check(_visual(garage) == model and model.repaints.size() == 3, "graphic and number too")
	check(model.repaints.back().graphic == "chevron" and model.repaints.back().number == 8, "latest look")
	garage.undo()
	check(model.repaints.size() == 4 and model.repaints.back().number != 8, "undo repaints")
	garage.choose_part(&"protection", &"prot_fortress")
	garage.rebuild_now()
	check(_visual(garage) != model, "a new shape is still a rebuild")
	await _close(garage)


func test_back_without_a_ride_asks_before_quitting() -> void:
	var garage: Garage = await _open()
	garage.can_return = false
	var closes: Array[int] = []
	garage.closed.connect(func() -> void: closes.append(1))
	garage.ui.back_button.pressed.emit()
	check(garage.ui.confirm.visible and closes.is_empty(), "asks first")
	check(_focus(garage) == garage.ui.confirm_no, "staying is the default")
	_pad(garage, JOY_BUTTON_B)
	check(not garage.ui.confirm.visible and closes.is_empty(), "B stays")
	garage.ui.back_button.pressed.emit()
	garage.ui.confirm_yes.pressed.emit()
	check(closes.size() == 1, "yes quits")
	# The reset question still has its own words and action.
	garage.set_number(3)
	garage.ui.reset_button.pressed.emit()
	garage.ui.confirm_yes.pressed.emit()
	check(garage.build.number != 3 and closes.size() == 1, "reset, not quit")
	await _close(garage)
