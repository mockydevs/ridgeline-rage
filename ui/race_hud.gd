class_name RaceHud
extends CanvasLayer
## The race readout: distance, gap, position and time at the top, the count at the start, and the
## result with its two buttons at the end.

signal again_requested
signal menu_requested

const GO_SECONDS: float = 1.0
const ARM_SECONDS: float = 1.0 ## the buttons wait this long: a rear brake held at the line is also "accept"

var status: Label
var count: Label
var result: Control
var result_title: Label
var result_detail: Label
var again_button: Button
var menu_button: Button

var _go_left: float = 0.0
var _counting: bool = false
var _shown_for: float = 0.0


func _ready() -> void:
	layer = 12
	Garage.add_pad_actions()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	status = _label(32)
	status.set_anchors_preset(Control.PRESET_CENTER_TOP)
	status.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status.offset_top = 16.0
	root.add_child(status)
	count = _label(160)
	count.set_anchors_preset(Control.PRESET_CENTER)
	count.grow_horizontal = Control.GROW_DIRECTION_BOTH
	count.grow_vertical = Control.GROW_DIRECTION_BOTH
	count.offset_top = -200.0
	count.offset_bottom = -200.0
	count.visible = false
	root.add_child(count)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(centre)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.0, 0.0, 0.0, 0.7)
	box.set_corner_radius_all(10)
	box.set_content_margin_all(32.0)
	panel.add_theme_stylebox_override("panel", box)
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	result_title = _label(48)
	column.add_child(result_title)
	result_detail = _label(28)
	column.add_child(result_detail)
	again_button = RideSession.PauseMenu._button("Again")
	again_button.pressed.connect(func() -> void: again_requested.emit())
	column.add_child(again_button)
	menu_button = RideSession.PauseMenu._button("Menu")
	menu_button.pressed.connect(func() -> void: menu_requested.emit())
	column.add_child(menu_button)
	result = panel
	result.visible = false


## Shows the race as it stands. Called every frame.
func show_race(race: RivalRace, delta: float) -> void:
	var counting: bool = race.state == RivalRace.State.COUNTDOWN
	if counting:
		count.text = str(ceili(race.countdown))
		_go_left = GO_SECONDS
	else:
		_go_left = maxf(_go_left - delta, 0.0)
		count.text = "GO!"
	count.visible = counting or _go_left > 0.0
	var gap: float = race.gap()
	var apart: String = "level" if absf(gap) < 0.05 else "%.1f s %s" % [absf(gap), "behind" if gap > 0.0 else "ahead"]
	status.text = "Position %d/2     Gap %s     To go %s     Time %s" % [race.position_now(), apart,
			distance_text(race.to_go()),
			time_text(race.player_time if race.player_time >= 0.0 else race.clock)]
	var done: bool = race.state == RivalRace.State.DONE
	if not done:
		result.visible = false
		_shown_for = 0.0
		return
	result.visible = true
	result_title.text = "You won!" if race.position_now() == 1 else "Second place"
	var mine: String = "You     " + time_text(race.player_time)
	var theirs: String = "Rival   " + (time_text(race.rival_time) if race.rival_time >= 0.0 else "still riding")
	result_detail.text = mine + "\n" + theirs
	var before: float = _shown_for
	_shown_for += delta
	again_button.disabled = _shown_for < ARM_SECONDS
	menu_button.disabled = _shown_for < ARM_SECONDS
	if before < ARM_SECONDS and _shown_for >= ARM_SECONDS:
		again_button.grab_focus()


static func time_text(seconds: float) -> String:
	var tenths: int = roundi(seconds * 10.0)
	@warning_ignore("integer_division")
	return "%d:%02d.%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


static func distance_text(metres: float) -> String:
	return "%.1f km" % (metres / 1000.0) if metres >= 1000.0 else "%d m" % roundi(metres)


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
