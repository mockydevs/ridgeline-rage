class_name ChoiceBox
extends PanelContainer
## Who is speaking, what they say, and numbered answers for the player. For talking to people and for
## missions. It only shows: whoever owns it reads the keys and calls open() again for the next words.

## In the lower right corner, where it covers nobody who stands in the middle.
var aside: bool = false:
	set(value):
		aside = value
		set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if aside else Control.PRESET_CENTER_BOTTOM)
		grow_horizontal = Control.GROW_DIRECTION_BEGIN if aside else Control.GROW_DIRECTION_BOTH
		offset_left = -40.0 if aside else 0.0
		offset_right = offset_left
		offset_top = -90.0 if aside else -70.0
		offset_bottom = offset_top
		for label: Control in [_name, _words, _answers]:
			label.custom_minimum_size.x = 520.0 if aside else 640.0

var _name: Label
var _words: Label
var _answers: RichTextLabel


func _init() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.04, 0.05, 0.06, 0.78)
	back.set_corner_radius_all(10)
	back.set_content_margin_all(20.0)
	add_theme_stylebox_override("panel", back)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rows)
	_name = _line(rows, 24, Color(1.0, 0.87, 0.35))
	_words = _line(rows, 24, Color.WHITE)
	_answers = RichTextLabel.new()
	_answers.bbcode_enabled = true
	_answers.fit_content = true
	_answers.scroll_active = false
	_answers.add_theme_font_size_override("normal_font_size", 22)
	_answers.add_theme_color_override("default_color", Color(0.80, 0.88, 0.95))
	_answers.custom_minimum_size.x = 640.0
	_answers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(_answers)
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top = -70.0
	offset_bottom = -70.0


## answers: shown with 1, 2, 3 in front. off: which of them, from 0, cannot be picked: shown greyed.
func open(speaker: String, words: String, answers: PackedStringArray, off: PackedInt32Array = []) -> void:
	_name.text = speaker
	_name.visible = speaker != ""
	_words.text = words
	var lines: PackedStringArray = []
	for n: int in answers.size():
		var line: String = "%d   %s" % [n + 1, answers[n].replace("[", "[lb]")]
		lines.append("[color=#6b7278]%s[/color]" % line if off.has(n) else line)
	_answers.text = "\n".join(lines)
	_answers.visible = not lines.is_empty()
	visible = true
	# Wrapped words know their height only once they are laid out.
	reset_size.call_deferred()


func close() -> void:
	visible = false


static func _line(rows: Control, font_size: int, colour: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.custom_minimum_size.x = 640.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(label)
	return label
