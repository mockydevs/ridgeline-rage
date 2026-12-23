class_name GarageUi
extends CanvasLayer
## The garage screen's panels. Lays out for 1920x1080 logical pixels; the project's canvas_items
## stretch scales it to the window. It shows Garage state and calls Garage actions, nothing more.

const LEFT_WIDTH: float = 570.0
const RIGHT_WIDTH: float = 450.0
const TOP: float = 104.0
const BOTTOM: float = 52.0
const INK: Color = GarageWidgets.INK
const MUTED: Color = GarageWidgets.MUTED
const ACCENT: Color = GarageWidgets.ACCENT
const PANEL := Color(0.075, 0.065, 0.058, 0.9)

const TABS: Array[String] = ["Bikes", "Parts", "Paint", "Graphics", "Number"]
const SLOT_NAMES: Dictionary = {&"tyres": "Tyres", &"wheels": "Wheels", &"suspension": "Suspension",
	&"brakes": "Brakes", &"engine": "Engine", &"exhaust": "Exhaust", &"gearing": "Gearing",
	&"handlebar": "Handlebar", &"protection": "Protection", &"luggage": "Luggage", &"seat": "Seat",
	&"front_fender": "Front fender", &"headlight": "Headlight", &"wind": "Wind guard"}
const PAINT_NAMES: Dictionary = {&"primary": "Primary", &"secondary": "Second", &"frame_color": "Frame",
	&"rim_color": "Rims", &"seat_color": "Seat"}
const SWATCHES: Dictionary = {
	"Murram red": "b03a1c", "Signal red": "d01f1f", "Sunset orange": "ee6a12", "Maize yellow": "f2b90c",
	"Lime": "8cc21a", "Acacia green": "2f6b2a", "Teal": "0f7c7a", "Sky blue": "2f8fd8",
	"Lake blue": "1c4fa8", "Night blue": "172457", "Jacaranda": "6b4bb3", "Bougainvillea": "c42a78",
	"Cloud white": "eeeae0", "Sand": "c2a374", "Silver": "8f9298", "Graphite": "46494e",
	"Coffee": "4a2b18", "Black": "141416",
}
const RATINGS: Array[String] = ["speed", "acceleration", "handling", "suspension", "braking", "toughness"]

var garage: Garage
var tab: int = 0
var slot: StringName = &"tyres"
var paint_key: StringName = &"primary"

var root: Control
var confirm: Control
var bike_buttons: Dictionary[StringName, Button] = {}
var tab_buttons: Array[Button] = []
var slot_buttons: Dictionary[StringName, Button] = {}
var option_buttons: Dictionary[StringName, Button] = {} ## part id (empty is stock) -> button
var paint_buttons: Dictionary[StringName, Button] = {}
var swatches: Array[GarageWidgets.Swatch] = []
var graphic_buttons: Dictionary[String, GarageWidgets.GraphicButton] = {}
var sliders: Array[GarageWidgets.ColourSlider] = []
var number_slider: HSlider
var undo_button: Button
var reset_button: Button
var random_button: Button
var back_button: Button
var ride_button: Button
var stock_colour_button: Button
var confirm_yes: Button
var confirm_no: Button
var rating_bars: Dictionary[String, GarageWidgets.RatingBar] = {}

var _pages: Array[ScrollContainer] = []
var _title: Label
var _subtitle: Label
var _price: Label
var _slot_grid: GridContainer
var _options: VBoxContainer
var _colour_name: Label
var _number_label: Label
var _facts: Label
var _info_title: Label
var _info: Label
var _notice: Label
var _focus_before_confirm: Control
var _confirm_title: Label
var _confirm_text: Label
var _confirm_action: Callable


func _ready() -> void:
	layer = 15
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	_build_top()
	_build_left()
	_build_right()
	_build_hints()
	_build_confirm()
	root.visible = false


func logical_size() -> Vector2:
	return root.size if root.size.y > 0.0 else Vector2(1920, 1080)


func start() -> void:
	root.visible = true
	confirm.visible = false
	bike_changed()
	show_tab(0)


func show_tab(index: int) -> void:
	tab = posmod(index, TABS.size())
	garage.clear_preview()
	for i: int in TABS.size():
		_pages[i].visible = i == tab
		tab_buttons[i].set_pressed_no_signal(i == tab)
	garage.focus_area(slot if TABS[tab] == "Parts" else &"whole")
	refresh()
	first_control().grab_focus()


## Where focus lands when a tab opens.
func first_control() -> Control:
	match TABS[tab]:
		"Bikes": return bike_buttons[garage.build.model_id]
		"Parts": return slot_buttons[slot]
		"Paint": return paint_buttons[paint_key]
		"Graphics": return graphic_buttons[garage.build.graphic]
	return number_slider


func bike_changed() -> void:
	var blocked: Array[StringName] = garage.build.model().blocked_slots
	for id: StringName in slot_buttons:
		slot_buttons[id].visible = not blocked.has(id)
	if blocked.has(slot):
		slot = &"tyres"
	_fill_options()
	refresh()


func select_slot(id: StringName) -> void:
	if not slot_buttons.has(id) or not slot_buttons[id].visible:
		return
	garage.clear_preview()
	slot = id
	_fill_options()
	garage.focus_area(slot)
	refresh()


func select_paint(key: StringName) -> void:
	paint_key = key
	refresh()


## Returns true when the event was a garage shortcut.
func handle_shortcut(event: InputEvent) -> bool:
	if not root.visible or not event.is_pressed() or event.is_echo():
		return false
	var key: InputEventKey = event as InputEventKey
	var pad: InputEventJoypadButton = event as InputEventJoypadButton
	var code: int = key.keycode if key != null else KEY_NONE
	var button: int = pad.button_index if pad != null else JOY_BUTTON_INVALID
	if event.is_action(&"ui_cancel"):
		_cancel()
		return true
	if confirm.visible:
		return false
	if code == KEY_Q or code == KEY_PAGEUP or button == JOY_BUTTON_LEFT_SHOULDER:
		show_tab(tab - 1)
	elif code == KEY_E or code == KEY_PAGEDOWN or button == JOY_BUTTON_RIGHT_SHOULDER:
		show_tab(tab + 1)
	elif (code == KEY_Z and key.ctrl_pressed) or button == JOY_BUTTON_X:
		garage.undo()
	elif code == KEY_R or button == JOY_BUTTON_Y:
		garage.randomize_colours()
	elif code == KEY_F or button == JOY_BUTTON_START:
		garage.ride()
	else:
		return false
	return true


func _cancel() -> void:
	if confirm.visible:
		close_confirm()
		return
	var focused: Control = root.get_viewport().gui_get_focus_owner()
	# One step back out of a part list before leaving the garage.
	if focused != null and option_buttons.values().has(focused):
		slot_buttons[slot].grab_focus()
	else:
		garage.close()


func open_confirm(title: String, text: String, yes: String, no: String, action: Callable) -> void:
	_confirm_title.text = title
	_confirm_text.text = text
	confirm_yes.text = yes
	confirm_no.text = no
	_confirm_action = action
	_focus_before_confirm = root.get_viewport().gui_get_focus_owner()
	confirm.visible = true
	confirm_no.grab_focus()


func close_confirm() -> void:
	confirm.visible = false
	if is_instance_valid(_focus_before_confirm) and _focus_before_confirm.is_visible_in_tree():
		_focus_before_confirm.grab_focus()
	else:
		reset_button.grab_focus()


func show_notice(text: String) -> void:
	_notice.text = text


# --- refreshing --------------------------------------------------------------------------------

func refresh() -> void:
	if garage.build == null:
		return
	var build: BikeBuild = garage.build
	var model: BikeModel = build.model()
	_title.text = model.display_name
	_subtitle.text = "%s  \u00b7  Tier %d of 5" % [model.category.capitalize(), model.tier]
	undo_button.disabled = not garage.can_undo()
	for id: StringName in bike_buttons:
		bike_buttons[id].set_pressed_no_signal(id == build.model_id)
		(bike_buttons[id].get_meta(&"mark") as Label).text = "\u2713 " if id == build.model_id else ""
	for id: StringName in slot_buttons:
		slot_buttons[id].set_pressed_no_signal(id == slot)
		slot_buttons[id].text = ("\u25cf " if build.fitted.has(id) else "") + str(SLOT_NAMES[id])
	for id: StringName in option_buttons:
		var fitted: bool = build.fitted.get(slot, &"") == id
		option_buttons[id].set_pressed_no_signal(fitted)
		(option_buttons[id].get_meta(&"mark") as Label).text = "\u2713 " if fitted else ""
	_refresh_paint()
	var look: BikeLook = build.effective_look()
	for graphic: String in graphic_buttons:
		var choice: GarageWidgets.GraphicButton = graphic_buttons[graphic]
		var chosen: bool = build.graphic == graphic
		choice.set_pressed_no_signal(chosen)
		choice.text = ("\u2713 " if chosen else "") + ("Stock" if graphic.is_empty() else graphic.capitalize())
		choice.primary = look.primary
		choice.secondary = look.secondary
		choice.queue_redraw()
	_number_label.text = str(build.number) if build.number > 0 else "No number"
	number_slider.set_value_no_signal(build.number)
	refresh_numbers()


## Ratings, facts and price: the parts of the screen a preview changes.
func refresh_numbers() -> void:
	var build: BikeBuild = garage.build
	var shown: BikeBuild = garage.shown_build()
	var base: Dictionary = build.ratings()
	var next: Dictionary = shown.ratings() if garage.previewing() else base
	for name: String in RATINGS:
		rating_bars[name].set_values(base[name], next[name] - base[name])
	_facts.text = facts(build.effective_spec(), shown.effective_spec())
	var extra: int = shown.price() - build.model().price
	_price.text = "%s coins%s, free for now" % [money(shown.price()),
			" (parts %s)" % money(extra) if extra > 0 else ""]
	var focused: StringName = _previewed_id()
	var part: BikePart = BikeCatalog.part(focused)
	if TABS[tab] != "Parts":
		_info_title.text = "About this bike"
		_info.text = build.model().description
	elif part != null:
		_info_title.text = part.display_name
		_info.text = "%s\n%s coins, free for now" % [part.description, money(part.price)]
	else:
		_info_title.text = "Stock " + str(SLOT_NAMES[slot]).to_lower()
		_info.text = "What the bike comes with."


func _previewed_id() -> StringName:
	if garage.previewing():
		return garage.shown_build().fitted.get(slot, &"")
	return garage.build.fitted.get(slot, &"")


static func money(amount: int) -> String:
	var text: String = str(amount)
	var at: int = text.length() - 3
	while at > 0:
		text = text.insert(at, ",")
		at -= 3
	return text


## Plain facts about the bike; a value that a preview changes also shows what it was.
static func facts(spec: BikeSpec, shown: BikeSpec) -> String:
	var lines: PackedStringArray = []
	lines.append(_fact("Weight", "%d kg" % roundi(shown.bike_mass), "%d kg" % roundi(spec.bike_mass)))
	lines.append(_fact("Power", "%d hp" % roundi(horsepower(shown)), "%d hp" % roundi(horsepower(spec))))
	lines.append(_fact("Top gear", _top_gear(shown), _top_gear(spec)))
	lines.append(_fact("Travel", _travel(shown), _travel(spec)))
	var ground: Array = ground_types(shown)
	if ground.is_empty():
		lines.append("Tyre grip: even on all ground")
	else:
		lines.append("Best on: " + ground[0])
		lines.append("Worst on: " + ground[1])
	return "\n".join(lines)


static func _fact(name: String, now: String, was: String) -> String:
	return "%s: %s%s" % [name, now, "" if now == was else "  (now %s)" % was]


static func horsepower(spec: BikeSpec) -> float:
	var best: float = 0.0
	for point: Vector2 in spec.torque_curve:
		best = maxf(best, point.x * point.y * TAU / 60.0)
	return best / 745.7


static func _top_gear(spec: BikeSpec) -> String:
	var gears: int = spec.overall_ratios.size()
	if gears == 0:
		return "none"
	var speed: float = spec.redline_rpm / spec.overall_ratios[gears - 1] * TAU / 60.0 * spec.rear_radius * 3.6
	return "%s, %d km/h" % ["single gear" if gears == 1 else "gear %d" % gears, roundi(speed)]


static func _travel(spec: BikeSpec) -> String:
	return "%d / %d mm" % [roundi(spec.front_travel * 1000.0), roundi(spec.rear_travel * 1000.0)]


## [best, worst] ground names for the fitted tyres, or empty when they have no favourite.
static func ground_types(spec: BikeSpec) -> Array:
	var low: float = INF
	var high: float = -INF
	for surface: StringName in BikeBuild.SURFACES:
		low = minf(low, spec.surface_grip.get(surface, 1.0))
		high = maxf(high, spec.surface_grip.get(surface, 1.0))
	if high - low < 0.01:
		return []
	var best: PackedStringArray = []
	var worst: PackedStringArray = []
	for surface: StringName in BikeBuild.SURFACES:
		var grip: float = spec.surface_grip.get(surface, 1.0)
		var label: String = String(surface).replace("_", " ")
		if grip > high - 0.01 and best.size() < 2:
			best.append(label)
		if grip < low + 0.01 and worst.size() < 2:
			worst.append(label)
	return [", ".join(best), ", ".join(worst)]


func _refresh_paint() -> void:
	var look: BikeLook = garage.build.effective_look()
	var colour: Color = look.get(paint_key)
	for key: StringName in paint_buttons:
		paint_buttons[key].set_pressed_no_signal(key == paint_key)
	var named: String = "Custom #" + colour.to_html(false)
	for chip: GarageWidgets.Swatch in swatches:
		chip.chosen = chip.colour.to_html(false) == colour.to_html(false)
		if chip.chosen:
			named = chip.tooltip_text
		chip.queue_redraw()
	if not garage.build.paint.has(paint_key):
		named = "Stock colour"
	_colour_name.text = "%s: %s" % [PAINT_NAMES[paint_key], named]
	# Grey has no hue, so the sliders are only moved when they no longer describe the colour.
	if _slider_colour().to_html(false) != colour.to_html(false):
		sliders[0].set_value_no_signal(colour.h)
		sliders[1].set_value_no_signal(colour.s)
		sliders[2].set_value_no_signal(colour.v)
	var hues: Array[Color] = []
	for i: int in 7:
		hues.append(Color.from_hsv(i / 6.0, 0.9, 0.95))
	sliders[0].set_gradient(hues)
	sliders[1].set_gradient([Color.from_hsv(sliders[0].value, 0.0, sliders[2].value),
			Color.from_hsv(sliders[0].value, 1.0, sliders[2].value)])
	sliders[2].set_gradient([Color.BLACK, Color.from_hsv(sliders[0].value, sliders[1].value, 1.0)])


func _slider_colour() -> Color:
	return Color.from_hsv(sliders[0].value, sliders[1].value, sliders[2].value)


# --- building ----------------------------------------------------------------------------------

func _build_top() -> void:
	# Two small panels, so the workshop sign shows between them.
	var left: PanelContainer = _panel(root, Control.PRESET_TOP_LEFT)
	left.custom_minimum_size = Vector2(LEFT_WIDTH, TOP - 8.0)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -2)
	left.add_child(names)
	_title = _label(names, "", 34, INK)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 18)
	names.add_child(line)
	_subtitle = _label(line, "", 21, MUTED)
	_price = _label(line, "", 21, ACCENT)
	var panel: PanelContainer = _panel(root, Control.PRESET_TOP_RIGHT)
	panel.custom_minimum_size.y = TOP - 8.0
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	_notice = _label(row, "", 21, GarageWidgets.LOSS)
	undo_button = _button(row, "Undo", 110)
	undo_button.pressed.connect(func() -> void: garage.undo())
	reset_button = _button(row, "Reset to stock", 190)
	reset_button.pressed.connect(func() -> void:
		open_confirm("Reset this bike to stock?",
				"Parts, paint, graphics and number go back to how it was built.\nYou can still undo.",
				"Reset", "Keep my bike", garage.reset_to_stock))
	random_button = _button(row, "Random colours", 210)
	random_button.pressed.connect(func() -> void: garage.randomize_colours())
	back_button = _button(row, "Back", 100)
	back_button.pressed.connect(func() -> void: garage.close())
	ride_button = _button(row, "RIDE  \u25b6", 190)
	ride_button.add_theme_font_size_override("font_size", 32)
	ride_button.add_theme_color_override("font_color", Color(0.1, 0.07, 0.02))
	ride_button.add_theme_color_override("font_hover_color", Color(0.1, 0.07, 0.02))
	ride_button.add_theme_color_override("font_focus_color", Color(0.1, 0.07, 0.02))
	ride_button.add_theme_color_override("font_pressed_color", Color(0.1, 0.07, 0.02))
	ride_button.add_theme_stylebox_override("normal", _box(ACCENT))
	ride_button.add_theme_stylebox_override("hover", _box(ACCENT.lightened(0.25)))
	ride_button.add_theme_stylebox_override("pressed", _box(ACCENT.darkened(0.15)))
	var outline: StyleBoxFlat = _box(Color.TRANSPARENT, Color.WHITE, 4)
	outline.expand_margin_left = 5
	outline.expand_margin_right = 5
	outline.expand_margin_top = 5
	outline.expand_margin_bottom = 5
	ride_button.add_theme_stylebox_override("focus", outline)
	ride_button.pressed.connect(func() -> void: garage.ride())


func _build_left() -> void:
	var panel: PanelContainer = _panel(root, Control.PRESET_LEFT_WIDE)
	panel.offset_right = LEFT_WIDTH
	panel.offset_top = TOP
	panel.offset_bottom = -BOTTOM
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	column.add_child(row)
	for i: int in TABS.size():
		var button: Button = _button(row, TABS[i], 0)
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(show_tab.bind(i))
		tab_buttons.append(button)
	for i: int in TABS.size():
		var page := ScrollContainer.new()
		page.follow_focus = true
		page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(page)
		var margin := MarginContainer.new()
		margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Room for the focus outline, which is drawn around each control.
		for side: String in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + side, 5)
		page.add_child(margin)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 6)
		margin.add_child(content)
		_pages.append(page)
		call("_fill_" + TABS[i].to_lower(), content)


func _fill_bikes(content: VBoxContainer) -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var button: Button = _row(content, model.display_name,
				"%s  \u00b7  Tier %d" % [model.category.capitalize(), model.tier], money(model.price), 60)
		button.pressed.connect(func() -> void: garage.select_bike(model.id))
		bike_buttons[model.id] = button
	var note: Label = _label(content, "Everything is free for now. Prices are for later.", 20, MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _fill_parts(content: VBoxContainer) -> void:
	_slot_grid = GridContainer.new()
	_slot_grid.columns = 3
	_slot_grid.add_theme_constant_override("h_separation", 6)
	_slot_grid.add_theme_constant_override("v_separation", 6)
	content.add_child(_slot_grid)
	for id: StringName in BikePart.SLOTS:
		var button: Button = _button(_slot_grid, SLOT_NAMES[id], 0)
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 21)
		button.pressed.connect(select_slot.bind(id))
		slot_buttons[id] = button
	content.add_child(HSeparator.new())
	_options = VBoxContainer.new()
	_options.add_theme_constant_override("separation", 6)
	content.add_child(_options)


func _fill_options() -> void:
	for child: Node in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	option_buttons.clear()
	var list: Array[BikePart] = BikeCatalog.parts(slot).filter(garage.build.can_fit)
	_add_option(&"", "Stock", "Free")
	for part: BikePart in list:
		_add_option(part.id, part.display_name, money(part.price))


func _add_option(id: StringName, text: String, price: String) -> void:
	var button: Button = _row(_options, text, "", price, 54)
	var part_slot: StringName = slot
	button.pressed.connect(func() -> void: garage.choose_part(part_slot, id))
	button.focus_entered.connect(func() -> void: garage.preview_part(part_slot, id))
	button.mouse_entered.connect(func() -> void: garage.preview_part(part_slot, id))
	button.mouse_exited.connect(_settle_preview)
	button.focus_exited.connect(_settle_preview, CONNECT_DEFERRED)
	option_buttons[id] = button


## After the pointer or focus leaves an option, preview whatever option still has focus.
func _settle_preview() -> void:
	if not is_inside_tree():
		return
	var focused: Control = root.get_viewport().gui_get_focus_owner()
	for id: StringName in option_buttons:
		if option_buttons[id] == focused:
			garage.preview_part(slot, id)
			return
	garage.clear_preview()


func _fill_paint(content: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	content.add_child(row)
	for key: StringName in BikeBuild.PAINT_KEYS:
		var button: Button = _button(row, PAINT_NAMES[key], 0)
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(select_paint.bind(key))
		paint_buttons[key] = button
	_colour_name = _label(content, "", 24, INK)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	content.add_child(grid)
	for name: String in SWATCHES:
		var chip := GarageWidgets.Swatch.new(Color.html(SWATCHES[name]), name)
		chip.custom_minimum_size = Vector2(79, 62)
		chip.pressed.connect(func() -> void: garage.set_paint(paint_key, chip.colour))
		grid.add_child(chip)
		swatches.append(chip)
	_label(content, "Mix your own", 24, INK)
	for name: String in ["Hue", "Strength", "Brightness"]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		content.add_child(line)
		var label: Label = _label(line, name, 22, MUTED)
		label.custom_minimum_size.x = 130
		var slider := GarageWidgets.ColourSlider.new()
		slider.value_changed.connect(func(_value: float) -> void:
			garage.set_paint(paint_key, _slider_colour(), true))
		line.add_child(slider)
		sliders.append(slider)
	stock_colour_button = _button(content, "Use stock colour", 0)
	stock_colour_button.pressed.connect(func() -> void: garage.clear_paint(paint_key))


func _fill_graphics(content: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	content.add_child(grid)
	var choices: Array[String] = [""]
	choices.append_array(BikeBuild.GRAPHICS)
	for graphic: String in choices:
		var button := GarageWidgets.GraphicButton.new(graphic)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state: String in ["normal", "hover", "pressed"]:
			var style: StyleBoxFlat = root.theme.get_stylebox(state, "Button").duplicate()
			style.content_margin_bottom = 8
			style.content_margin_top = 92
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(func() -> void: garage.set_graphic(graphic))
		grid.add_child(button)
		graphic_buttons[graphic] = button


func _fill_number(content: VBoxContainer) -> void:
	_label(content, "Race number", 24, MUTED)
	_number_label = _label(content, "", 96, INK)
	_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number_slider = HSlider.new()
	number_slider.max_value = BikeBuild.MAX_NUMBER
	number_slider.custom_minimum_size = Vector2(0, 44)
	number_slider.value_changed.connect(func(value: float) -> void: garage.set_number(roundi(value), true))
	content.add_child(number_slider)
	for amounts: Array in [[-100, -10, -1, 1, 10, 100]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		content.add_child(row)
		for amount: int in amounts:
			var button: Button = _button(row, "%+d" % amount, 0)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.pressed.connect(func() -> void: garage.set_number(garage.build.number + amount))
		# Six narrow buttons in a line: the automatic search misses some of them.
		for i: int in row.get_child_count():
			var step: Button = row.get_child(i)
			step.focus_neighbor_left = step.get_path_to(row.get_child(maxi(i - 1, 0)))
			step.focus_neighbor_right = step.get_path_to(row.get_child(mini(i + 1, row.get_child_count() - 1)))
	var clear: Button = _button(content, "No number", 0)
	clear.pressed.connect(func() -> void: garage.set_number(0))
	_label(content, "Zero leaves the plate blank.", 20, MUTED)


func _build_right() -> void:
	var panel: PanelContainer = _panel(root, Control.PRESET_TOP_RIGHT)
	panel.offset_left = -RIGHT_WIDTH
	panel.custom_minimum_size.x = RIGHT_WIDTH
	panel.offset_top = TOP
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.clip_contents = true
	panel.add_child(column)
	for name: String in RATINGS:
		var bar := GarageWidgets.RatingBar.new(name.capitalize())
		column.add_child(bar)
		rating_bars[name] = bar
	column.add_child(HSeparator.new())
	_facts = _label(column, "", 21, INK)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(HSeparator.new())
	_info_title = _label(column, "", 25, ACCENT)
	_info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info = _label(column, "", 21, MUTED)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART




func _build_hints() -> void:
	var panel: PanelContainer = _panel(root, Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -BOTTOM + 6.0
	var text: Label = _label(panel, "Arrows / D-pad: move    Enter / A: choose    Q E / LB RB: tabs    "
			+ "WASD / right stick / drag: turn    Wheel / triggers: zoom    Ctrl+Z / X: undo    "
			+ "R / Y: colours    F / Start: ride    Esc / B: back", 19, MUTED)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _build_confirm() -> void:
	confirm = ColorRect.new()
	(confirm as ColorRect).color = Color(0, 0, 0, 0.65)
	confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm.visible = false
	root.add_child(confirm)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm.add_child(centre)
	var panel := PanelContainer.new()
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	_confirm_title = _label(column, "", 34, INK)
	_confirm_text = _label(column, "", 22, MUTED)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(row)
	confirm_no = _button(row, "Keep my bike", 220)
	confirm_no.pressed.connect(close_confirm)
	confirm_yes = _button(row, "Reset", 180)
	confirm_yes.pressed.connect(func() -> void:
		close_confirm()
		_confirm_action.call())
	# Focus must not wander behind the dialog.
	for pair: Array in [[confirm_no, confirm_yes], [confirm_yes, confirm_no]]:
		var from: Button = pair[0]
		var other: NodePath = from.get_path_to(pair[1])
		from.focus_neighbor_left = other
		from.focus_neighbor_right = other
		from.focus_neighbor_top = from.get_path_to(from)
		from.focus_neighbor_bottom = from.get_path_to(from)
		from.focus_next = other
		from.focus_previous = other


func _panel(parent: Control, preset: Control.LayoutPreset) -> PanelContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	if preset == Control.PRESET_BOTTOM_WIDE:
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		panel.add_theme_stylebox_override("panel", _box(PANEL))
	elif preset == Control.PRESET_TOP_RIGHT:
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return panel


func _label(parent: Node, text: String, size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _button(parent: Node, text: String, width: float) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 48)
	parent.add_child(button)
	return button


## A list entry: a tick and name on the left, price on the right, an optional second line.
func _row(parent: Node, name: String, detail: String, price: String, height: float) -> Button:
	var button: Button = _button(parent, "", 0)
	button.custom_minimum_size.y = height
	button.toggle_mode = true
	var line := HBoxContainer.new()
	line.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 14
	line.offset_right = -14
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 0)
	button.add_child(line)
	var mark: Label = _label(line, "", 24, ACCENT)
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.add_theme_constant_override("separation", -4)
	line.add_child(names)
	var title: Label = _label(names, name, 24, INK)
	title.clip_text = true
	if not detail.is_empty():
		_label(names, detail, 20, MUTED)
	var cost: Label = _label(line, price, 22, MUTED)
	cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	button.set_meta(&"mark", mark)
	return button


static func _box(fill: Color, border: Color = Color.TRANSPARENT, width: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(6)
	box.content_margin_left = 10
	box.content_margin_right = 10
	if fill.a == 0.0:
		box.draw_center = false
	return box


static func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 23
	theme.set_stylebox("normal", "Button", _box(Color(1, 1, 1, 0.08)))
	theme.set_stylebox("hover", "Button", _box(Color(1, 1, 1, 0.17)))
	theme.set_stylebox("pressed", "Button", _box(Color(0.42, 0.29, 0.08, 0.95), Color(ACCENT, 0.7), 1))
	theme.set_stylebox("hover_pressed", "Button", _box(Color(0.5, 0.35, 0.1, 0.95), Color(ACCENT, 0.7), 1))
	theme.set_stylebox("disabled", "Button", _box(Color(1, 1, 1, 0.03)))
	var focus: StyleBoxFlat = _box(Color.TRANSPARENT, ACCENT, 3)
	focus.set_expand_margin_all(3)
	theme.set_stylebox("focus", "Button", focus)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", INK)
	theme.set_color("font_disabled_color", "Button", Color(INK, 0.35))
	var panel: StyleBoxFlat = _box(PANEL)
	panel.set_content_margin_all(12)
	panel.set_corner_radius_all(10)
	theme.set_stylebox("panel", "PanelContainer", panel)
	var track: StyleBoxFlat = _box(Color(1, 1, 1, 0.18))
	track.set_content_margin_all(5)
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", _box(Color(ACCENT, 0.7)))
	theme.set_stylebox("grabber_area_highlight", "HSlider", _box(ACCENT))
	theme.set_stylebox("focus", "HSlider", focus)
	return theme
