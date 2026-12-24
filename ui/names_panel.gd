class_name NamesPanel
extends CanvasLayer
## Who is who in a race. Edits a private draft; only Apply writes it to the profile. Every name can
## be chosen by stepping through lists, so that a gamepad is enough; typing is there for those who
## want it.

signal closed

const ACCENT := Color("#ffb466")
const MUTED := Color("#b4c5ce")
const ALL: String = "All communities"
const PARTS: Array[StringName] = [&"first", &"last", &"nickname"]
const HINTS: Array[String] = ["First name", "Last name", "Nickname"]


## The controls of one rider. Row 0 is the player.
class Row extends RefCounted:
	var id: StringName ## the rival's, or &"" for the player
	var character: RivalCharacter ## null for the player
	var body: String = "man"
	var fields: Dictionary[StringName, LineEdit] = {}
	var previous: Dictionary[StringName, Button] = {}
	var next: Dictionary[StringName, Button] = {}
	var community: String = "" ## to browse names from; empty for all. Never saved.
	var from_button: Button
	var from_previous: Button
	var from_next: Button
	var random_button: Button


var rows: Array[Row] = []
var draft: CastNames
var rng := RandomNumberGenerator.new()
var random_all_button: Button
var defaults_button: Button
var back_button: Button
var apply_button: Button
var message: Label
var _profile: PlayerProfile


func _init(profile: PlayerProfile) -> void:
	layer = 25
	_profile = profile
	draft = profile.names.copy()
	rng.randomize()
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.02, 0.03, 0.64)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", GraphicsPanel._box(Color("#12202a"), 34))
	centre.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	GraphicsPanel._label(column, "Rider and names", 42, Color.WHITE)
	GraphicsPanel._label(column, "Step through the lists with the arrows, or type any name.", 21, MUTED)

	var body: String = "woman" if profile.rider.get("body") is String and profile.rider["body"] == "woman" else "man"
	_add_row(column, null, body)
	var number: int = 1
	for character: RivalCharacter in RivalCharacter.roster():
		column.add_child(HSeparator.new())
		_add_row(column, character, character.body, number)
		number += 1

	column.add_child(HSeparator.new())
	message = GraphicsPanel._label(column, " ", 22, ACCENT)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	random_all_button = GraphicsPanel._button(actions, "Random for all rivals")
	random_all_button.pressed.connect(random_rivals)
	defaults_button = GraphicsPanel._button(actions, "Defaults")
	defaults_button.pressed.connect(defaults)
	back_button = GraphicsPanel._button(actions, "Cancel")
	back_button.pressed.connect(func() -> void: closed.emit())
	apply_button = GraphicsPanel._button(actions, "Apply")
	apply_button.add_theme_stylebox_override("normal", GraphicsPanel._box(Color("#a24c17"), 10))
	apply_button.pressed.connect(apply)
	_show()


func _ready() -> void:
	rows[0].next[&"first"].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


## The draft's name of a row, as it stands: empty parts and all.
func name_in(row: int) -> CharacterName:
	var one: Row = rows[row]
	if one.character == null:
		return draft.player
	if not draft.rivals.has(one.id):
		draft.rivals[one.id] = CastNames.classic(one.character)
	return draft.rivals[one.id]


## One place along the list of a part, from where the name is now. A typed name that is on no list
## goes to the list's first or last. Last names another rider goes by are stepped over.
func step(row: int, part: StringName, direction: int) -> void:
	var one: Row = rows[row]
	var name: CharacterName = name_in(row)
	var list := PackedStringArray([""])
	if part == &"nickname":
		list.append_array(PackedStringArray(NameData.NICKNAMES))
	else:
		list.append_array(NameData.choices(part, one.community, one.body))
	var at: int = list.find(name.get(part))
	if at < 0:
		at = 0
	var taken: PackedStringArray = draft.taken(one.id)
	for i: int in list.size():
		at = posmod(at + direction, list.size())
		var changed: CharacterName = name.copy()
		changed.set(part, list[at])
		if not taken.has(CharacterName.key(changed.short())):
			break
	name.set(part, list[at])
	_show()


## Steps "Names from" through All communities and each community.
func step_community(row: int, direction: int) -> void:
	var one: Row = rows[row]
	var list := PackedStringArray([""])
	list.append_array(NameData.communities())
	one.community = list[posmod(list.find(one.community) + direction, list.size())]
	_show()


func random_name(row: int) -> void:
	var one: Row = rows[row]
	var made: CharacterName = CharacterName.random(rng, one.body, one.community, draft.taken(one.id))
	var name: CharacterName = name_in(row)
	name.first = made.first
	name.last = made.last
	_show()


func random_rivals() -> void:
	# Cleared first, so that the names being replaced do not stand in the way of the new ones.
	for i: int in range(1, rows.size()):
		var name: CharacterName = name_in(i)
		name.first = ""
		name.last = ""
	for i: int in range(1, rows.size()):
		draft.draw(rows[i].character, rng)
	_show()


## The game without any names chosen: "You", and the rivals by their nicknames.
func defaults() -> void:
	draft.player = CharacterName.new()
	for i: int in range(1, rows.size()):
		draft.rivals[rows[i].id] = CastNames.classic(rows[i].character)
	_show()


func apply() -> void:
	for i: int in rows.size():
		var name: CharacterName = name_in(i)
		for part: StringName in PARTS:
			name.set(part, CharacterName.clean(rows[i].fields[part].text))
		if rows[i].character != null and name.is_empty():
			name.nickname = rows[i].character.shown_name
	_show()
	var twice: String = draft.clash()
	if not twice.is_empty():
		message.text = "Two riders would both be called %s. Change one of them." % twice
		return
	var before: CastNames = _profile.names
	_profile.names = draft.copy()
	if not _profile.path.is_empty() and not _profile.save_to(_profile.path):
		_profile.names = before
		message.text = "Could not save the names. Check disk space and permissions."
		return
	closed.emit()


func _show() -> void:
	message.text = " "
	for i: int in rows.size():
		var one: Row = rows[i]
		var name: CharacterName = name_in(i)
		for part: StringName in PARTS:
			if one.fields[part].text != name.get(part):
				one.fields[part].text = name.get(part)
		one.from_button.text = ALL if one.community.is_empty() else one.community


func _add_row(column: VBoxContainer, character: RivalCharacter, body: String, number: int = 0) -> void:
	var row := Row.new()
	row.character = character
	row.id = character.id if character != null else &""
	row.body = body
	var index: int = rows.size()
	rows.append(row)

	var whole := HBoxContainer.new()
	whole.add_theme_constant_override("separation", 14)
	column.add_child(whole)
	var colours: Array[Color] = _colours(character)
	for i: int in 2:
		var swatch := ColorRect.new()
		swatch.color = colours[i]
		swatch.custom_minimum_size = Vector2(26.0, 80.0)
		swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swatch.tooltip_text = "Jersey" if i == 0 else "Helmet"
		whole.add_child(swatch)
	var who: Label = GraphicsPanel._label(whole, "You" if character == null else "Rival %d" % number, 28, ACCENT)
	who.custom_minimum_size.x = 120.0
	who.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 8)
	whole.add_child(lines)

	var names := HBoxContainer.new()
	names.add_theme_constant_override("separation", 6)
	lines.add_child(names)
	for p: int in PARTS.size():
		var part: StringName = PARTS[p]
		if p > 0:
			_gap(names, 22.0)
		row.previous[part] = _arrow(names, "<", step.bind(index, part, -1))
		var field := LineEdit.new()
		field.custom_minimum_size = Vector2(300.0, 52.0)
		field.max_length = CharacterName.MAX_PART
		field.placeholder_text = HINTS[p]
		field.context_menu_enabled = false
		field.add_theme_font_size_override("font_size", 25)
		field.text_changed.connect(func(text: String) -> void:
			name_in(index).set(part, CharacterName.clean(text))
			message.text = " ")
		field.focus_exited.connect(func() -> void: field.text = name_in(index).get(part))
		names.add_child(field)
		row.fields[part] = field
		row.next[part] = _arrow(names, ">", step.bind(index, part, 1))

	var from := HBoxContainer.new()
	from.add_theme_constant_override("separation", 6)
	lines.add_child(from)
	var label: Label = GraphicsPanel._label(from, "Names from", 22, MUTED)
	label.custom_minimum_size.x = 140.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.from_previous = _arrow(from, "<", step_community.bind(index, -1))
	row.from_button = GraphicsPanel._button(from, ALL)
	row.from_button.size_flags_horizontal = Control.SIZE_FILL
	row.from_button.custom_minimum_size = Vector2(300.0, 52.0)
	row.from_button.pressed.connect(step_community.bind(index, 1))
	row.from_next = _arrow(from, ">", step_community.bind(index, 1))
	_gap(from, 22.0)
	row.random_button = GraphicsPanel._button(from, "Random")
	row.random_button.size_flags_horizontal = Control.SIZE_FILL
	row.random_button.custom_minimum_size = Vector2(220.0, 52.0)
	row.random_button.pressed.connect(random_name.bind(index))


## The jersey and helmet the rider will be seen in.
func _colours(character: RivalCharacter) -> Array[Color]:
	if character == null:
		var look: RiderLook = RiderFigure.look_from(_profile.rider)
		return [look.jersey, look.helmet]
	# As the race does: a rival gives way when the player's bike is in its colour.
	var build: BikeBuild = _profile.build_for(_profile.selected)
	var mine: Color = build.effective_look().primary if build != null else Color.BLACK
	var near: bool = Vector3(mine.r - character.paint.r, mine.g - character.paint.g, mine.b - character.paint.b).length() < 0.4
	return [character.other_paint if near else character.jersey, character.helmet]


static func _arrow(parent: Control, title: String, action: Callable) -> Button:
	var button: Button = GraphicsPanel._button(parent, title)
	button.size_flags_horizontal = Control.SIZE_FILL
	button.custom_minimum_size = Vector2(52.0, 52.0)
	button.pressed.connect(action)
	return button


static func _gap(parent: Control, width: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.x = width
	parent.add_child(space)
