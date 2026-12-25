class_name RoadbookPanel
extends CanvasLayer
## Compact journal overlay for The Unfinished Roadbook in the game's dark-glass menu style.
## Displays chapters (1-6), heard rumours, learned Swahili phrases, courtesy mood, and lets the
## player save margin notes or sign the blank Mombasa page.

signal closed
signal note_saved(place: StringName, text: String)
signal last_page_signed(name: String)

const ACCENT := Color("#ffb466")
const MUTED := Color("#b4c5ce")
const BG := Color("#12202a")

enum Tab { PAGES, RUMOURS, PHRASES }

var book: Roadbook
var active_tab: Tab = Tab.PAGES
var selected_index: int = 0

var back_button: Button
var tab_buttons: Array[Button] = []
var _body: VBoxContainer
var _mood_label: Label
var _note_input: LineEdit
var _sign_input: LineEdit
var _status_label: Label


func _init(p_book: Roadbook = null) -> void:
	layer = 25
	book = p_book if p_book != null else Roadbook.new()
	_build()
	_refresh()


func show_tab(tab: Tab) -> void:
	active_tab = tab
	for i: int in tab_buttons.size():
		tab_buttons[i].button_pressed = (i == int(tab))
	_refresh()


func select_page(index: int) -> void:
	var count: int = book.pages().size()
	if count == 0:
		selected_index = 0
		return
	selected_index = posmod(index, count)
	_refresh()


func mood_text() -> String:
	if book.courtesy >= 25:
		return "People along the road wave early and keep warm chai waiting."
	if book.courtesy >= 5:
		return "Word travels quietly: you ride with care."
	if book.courtesy <= -25:
		return "Mechanics raise an eyebrow when you roll in—slow down and earn it back."
	return "Just another traveller between hills, towns, and good chai."


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.03, 0.68)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720.0, 500.0)
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	style.set_corner_radius_all(12)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	centre.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	var header := HBoxContainer.new()
	col.add_child(header)
	var title_lbl := _label(book.title, 30, Color.WHITE)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_lbl)
	back_button = Button.new()
	back_button.text = "Close"
	back_button.pressed.connect(func() -> void: closed.emit())
	header.add_child(back_button)

	_mood_label = _label("", 15, MUTED)
	col.add_child(_mood_label)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	col.add_child(tabs)
	var labels: Array[String] = ["Pages", "Rumours", "Phrases"]
	for i: int in labels.size():
		var btn := Button.new()
		btn.text = labels[i]
		btn.toggle_mode = true
		btn.button_pressed = (i == 0)
		var target_tab: Tab = i as Tab
		btn.pressed.connect(func() -> void: show_tab(target_tab))
		tabs.add_child(btn)
		tab_buttons.append(btn)

	col.add_child(HSeparator.new())

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	col.add_child(_body)

	_status_label = _label("", 14, ACCENT)
	col.add_child(_status_label)


func _refresh() -> void:
	_mood_label.text = "%s  (%d/%d pages found)" % [mood_text(), book.discovered_count(), book.pages().size()]
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_note_input = null
	_sign_input = null
	match active_tab:
		Tab.PAGES:
			_render_pages()
		Tab.RUMOURS:
			_render_rumours()
		Tab.PHRASES:
			_render_phrases()


func _render_pages() -> void:
	var all_pages: Array[Dictionary] = book.pages()
	if all_pages.is_empty():
		_body.add_child(_label("No roadbook pages loaded.", 16, MUTED))
		return
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 8)
	var prev_btn := Button.new()
	prev_btn.text = "< Prev"
	prev_btn.pressed.connect(func() -> void: select_page(selected_index - 1))
	nav.add_child(prev_btn)
	var next_btn := Button.new()
	next_btn.text = "Next >"
	next_btn.pressed.connect(func() -> void: select_page(selected_index + 1))
	nav.add_child(next_btn)
	_body.add_child(nav)

	var page: Dictionary = all_pages[clampi(selected_index, 0, all_pages.size() - 1)]
	var place := StringName(page.get("place", ""))
	var found: bool = book.is_discovered(place)
	_body.add_child(_label("Page %d — %s" % [int(page.get("page", selected_index + 1)), String(page.get("title", ""))], 22, ACCENT))
	if found:
		_body.add_child(_wrapped(String(page.get("everyday_hook", "")), 15, Color.WHITE))
		_body.add_child(_wrapped("\"%s\"" % String(page.get("wonder_note", "")), 15, MUTED))
		_body.add_child(_wrapped(String(page.get("completion_prompt", "")), 14, ACCENT))
	else:
		_body.add_child(_wrapped("Unvisited. Hint: %s" % String(page.get("unlock_hint", "")), 15, MUTED))

	var note_row := HBoxContainer.new()
	note_row.add_theme_constant_override("separation", 8)
	_note_input = LineEdit.new()
	_note_input.placeholder_text = "Write a short margin note..."
	_note_input.text = book.note_for(place)
	_note_input.max_length = Roadbook.MAX_NOTE_LEN
	_note_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note_row.add_child(_note_input)
	var save_btn := Button.new()
	save_btn.text = "Save note"
	save_btn.pressed.connect(func() -> void:
		if book.add_note(place, _note_input.text):
			_status_label.text = "Saved note for %s." % String(place).capitalize()
			note_saved.emit(place, book.note_for(place))
		else:
			_status_label.text = "Write a line first.")
	note_row.add_child(save_btn)
	_body.add_child(note_row)

	if place == &"mombasa":
		var sign_row := HBoxContainer.new()
		sign_row.add_theme_constant_override("separation", 8)
		_sign_input = LineEdit.new()
		_sign_input.placeholder_text = "Who was with you when you stopped hurrying?"
		_sign_input.text = book.signed_by
		_sign_input.max_length = Roadbook.MAX_NAME_LEN
		_sign_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sign_row.add_child(_sign_input)
		var sign_btn := Button.new()
		sign_btn.text = "Sign page"
		sign_btn.pressed.connect(func() -> void:
			if book.sign_last_page(_sign_input.text):
				_status_label.text = "Last page signed: %s." % book.signed_by
				last_page_signed.emit(book.signed_by)
				_refresh())
		sign_row.add_child(sign_btn)
		_body.add_child(sign_row)


func _render_rumours() -> void:
	if book.heard_rumours.is_empty():
		_body.add_child(_wrapped("No rumours overheard yet. Stop by a stall or pier and talk.", 15, MUTED))
		return
	var shown: int = 0
	for page: Dictionary in book.pages():
		var place := StringName(page.get("place", ""))
		for r: Dictionary in book.rumours_for(place):
			if book.heard_rumours.has(StringName(r.get("id", ""))):
				_body.add_child(_wrapped("[%s] %s: %s" % [String(place).capitalize(), String(r.get("speaker", "")), String(r.get("line", ""))], 14, Color.WHITE))
				shown += 1
	if shown == 0:
		_body.add_child(_wrapped("Heard %d road rumour(s) from other stops." % book.heard_rumours.size(), 15, MUTED))


func _render_phrases() -> void:
	for entry: Dictionary in book.phrases():
		var w := StringName(entry.get("word", ""))
		var learned: bool = book.learned_phrases.has(w)
		var label_word: String = String(w).replace("_", " ").capitalize()
		var line: String = "%s — %s (%s)" % [label_word, String(entry.get("english", "")), String(entry.get("context", ""))] if learned \
				else "%s — hear it on the road first." % label_word
		_body.add_child(_wrapped(line, 14, Color.WHITE if learned else MUTED))


static func _label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


static func _wrapped(text: String, font_size: int, color: Color) -> Label:
	var lbl := _label(text, font_size, color)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return lbl
