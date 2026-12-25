class_name RaceHud
extends CanvasLayer
## The race readout: position, distance and time at the top with the riders just ahead and behind,
## each pass as it happens, the count at the start, and the result with its two buttons at the end.

signal again_requested
signal menu_requested

const GO_SECONDS: float = 1.0
const NOTE_SECONDS: float = 2.5
const ARM_SECONDS: float = 1.0 ## the buttons wait this long: a rear brake held at the line is also "accept"
const MAX_WIDTH: float = 1800.0 ## of the 1920 the screen is laid out in; long names get smaller type
const GRID_WIDTH: float = 1400.0 ## of the grid list, which has the speedometer to its right
const PLACES: PackedStringArray = ["You won!", "Second place", "Third place", "Fourth place"]

## Distances follow the main trail, including when a rival uses a shortcut.
class CourseStrip extends Control:
	const SPAN := 480.0
	const GOLD := Color("#ffda54")
	const INK := Color("#10161eef")
	var player_x: int = 0
	var rivals := PackedInt32Array()

	func update_positions(list: Array[RivalRace.Standing], start: float, finish: float) -> void:
		var changed := rivals.size() != list.size() - 1
		if changed:
			rivals.resize(maxi(0, list.size() - 1))
		for one in list:
			var fraction := clampf((one.progress - start) / maxf(1.0, finish - start), 0.0, 1.0)
			var x := roundi(SPAN * fraction) if one.time < 0.0 else int(SPAN)
			if one.rider == 0:
				changed = changed or player_x != x
				player_x = x
			else:
				changed = changed or rivals[one.rider - 1] != x
				rivals[one.rider - 1] = x
		if changed:
			queue_redraw()

	func _draw() -> void:
		var end := Vector2(SPAN, 0)
		draw_line(Vector2.ZERO, end, INK, 10.0)
		draw_line(Vector2.ZERO, end, Color("#909aa5"), 4.0)
		if player_x > 0:
			draw_line(Vector2.ZERO, Vector2(player_x, 0), GOLD, 4.0)
		for i in range(1, 4):
			draw_circle(end * (i * 0.25), 3.0, INK)
		for x in rivals:
			draw_circle(Vector2(x, -5), 6.0, INK, true, -1.0, true)
			draw_circle(Vector2(x, -5), 4.0, Color.WHITE, true, -1.0, true)
		var tip := Vector2(player_x, 1)
		var pointer := PackedVector2Array([tip, tip + Vector2(9, 14), tip + Vector2(-9, 14)])
		draw_colored_polygon(pointer, GOLD)
		pointer.append(tip)
		draw_polyline(pointer, INK, 2.0, true)
		for row in 3:
			for col in 3:
				draw_rect(Rect2(SPAN + 10 + col * 5, -7 + row * 5, 5, 5),
						Color.WHITE if (row + col) % 2 == 0 else INK)


var course := CourseStrip.new()
var guidance: Label
var _last_metre := -1
var _last_branch := -2
var status: Label
var note: Label
var count: Label
var result: Control
var grid: Label ## who is on the grid, during the count
var result_title: Label
var result_detail: Label
var again_button: Button
var menu_button: Button

var _go_left: float = 0.0
var _note_left: float = 0.0
var _notes_seen: int = 0
var _shown_for: float = 0.0


func _ready() -> void:
	layer = 12
	Garage.add_pad_actions()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	status = _label(30)
	status.set_anchors_preset(Control.PRESET_CENTER_TOP)
	status.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status.offset_top = 16.0
	root.add_child(status)
	course.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(course)
	course.set_anchors_preset(Control.PRESET_CENTER_TOP)
	course.offset_left = -CourseStrip.SPAN * 0.5
	course.offset_right = CourseStrip.SPAN * 0.5
	course.offset_top = 120.0
	course.offset_bottom = 140.0
	guidance = _label(26)
	guidance.set_anchors_preset(Control.PRESET_CENTER_TOP)
	guidance.grow_horizontal = Control.GROW_DIRECTION_BOTH
	guidance.offset_top = 142.0
	guidance.visible = false
	root.add_child(guidance)
	note = _label(32)
	note.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	note.set_anchors_preset(Control.PRESET_CENTER_TOP)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.offset_top = 208.0
	note.visible = false
	root.add_child(note)
	count = _label(160)
	count.set_anchors_preset(Control.PRESET_CENTER)
	count.grow_horizontal = Control.GROW_DIRECTION_BOTH
	count.grow_vertical = Control.GROW_DIRECTION_BOTH
	count.offset_top = -200.0
	count.offset_bottom = -200.0
	count.visible = false
	root.add_child(count)

	grid = _label(30)
	grid.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	grid.position = Vector2(16.0, 580.0)
	var roster := StyleBoxFlat.new()
	roster.bg_color = Color(0, 0, 0, 0.68)
	roster.set_corner_radius_all(10)
	roster.set_content_margin_all(14)
	grid.add_theme_stylebox_override("normal", roster)
	grid.visible = false
	root.add_child(grid)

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


## These non-colliding flags leave with the race HUD, including on a return to free riding.
func mark_finish(map: RideMap, race: RivalRace) -> void:
	var image := Image.create(8, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		for x in 8:
			var colour := Color("#151824") if (x + y) % 2 == 0 else Color.WHITE
			image.set_pixel(x, y, Color("#ffbd29") if x == 0 or x == 7 else colour)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_texture = ImageTexture.create_from_image(image)
	cloth.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var panel := QuadMesh.new()
	panel.size = Vector2(1.2, 2.4)
	panel.material = cloth
	var post := CylinderMesh.new()
	post.top_radius = 0.04
	post.bottom_radius = 0.07
	post.radial_segments = 8
	post.height = 4.4
	var center := race.line.point_at(race.finish_at)
	var forward := race.line.direction_at(race.finish_at)
	var right := forward.cross(Vector3.UP)
	for side in [-1.0, 1.0]:
		var base: Vector3 = center + right * side * (map.half_width(race.finish_at) + 0.8)
		base.y = map.height_at(base)
		var pole := MeshInstance3D.new()
		pole.mesh = post
		pole.position = base + Vector3.UP * 1.8
		add_child(pole)
		var flag := MeshInstance3D.new()
		flag.mesh = panel
		flag.transform = Transform3D(Basis(right, Vector3.UP, -forward),
				Vector3.UP + right * side * 0.6)
		pole.add_child(flag)


## Shows the race as it stands. Called every frame.
func show_race(race: RivalRace, delta: float, controls_bottom: float = 0.0) -> void:
	var counting: bool = race.state == RivalRace.State.COUNTDOWN
	if counting:
		count.text = str(ceili(race.countdown))
		_go_left = GO_SECONDS
		_note_left = 0.0
		_notes_seen = race.note_count
	else:
		_go_left = maxf(_go_left - delta, 0.0)
		count.text = "GO!"
	count.visible = counting or _go_left > 0.0
	grid.visible = counting
	if counting:
		grid.position.y = maxf(580.0, controls_bottom + 16.0)
		var riders: PackedStringArray = ["On the grid"]
		for i: int in race.times.size():
			riders.append(race.full_name_of(i))
		var said: String = RivalTalk.on_grid(race)
		if not said.is_empty():
			riders.append("\n" + said)
		grid.text = "\n".join(riders)
		_fit(grid, 30, GRID_WIDTH)

	if race.note_count != _notes_seen:
		_notes_seen = race.note_count
		note.text = race.note
		_note_left = NOTE_SECONDS
	_note_left = maxf(_note_left - delta, 0.0)
	var done: bool = race.state == RivalRace.State.DONE
	note.visible = _note_left > 0.0 and not done

	var list: Array[RivalRace.Standing] = race.standings()
	course.visible = not counting and not done
	if course.visible:
		course.update_positions(list, race.start_at, race.finish_at)
	if course.visible:
		var tracker := race.tracker
		var metre := floori(tracker.along)
		if metre != _last_metre or tracker.branch != _last_branch:
			_last_metre = metre
			_last_branch = tracker.branch
			var end := race.finish_at if tracker.branch < 0 else tracker.line().length
			guidance.text = route_note(tracker.line(), metre, end, tracker.branch >= 0)
	else:
		_last_branch = -2
	guidance.visible = course.visible and not guidance.text.is_empty()
	var place: int = 1
	for i: int in list.size():
		if list[i].rider == 0:
			place = i + 1
	var near: PackedStringArray = []
	for step: int in [-1, 1]:
		var at: int = place - 1 + step
		if at < 0 or at >= list.size():
			continue
		var gap: float = race.gap_to(list[at].rider)
		var apart: String = "level" if absf(gap) < 0.05 else "%.1f s" % absf(gap)
		near.append("%s: %s %s" % ["Ahead" if step < 0 else "Behind", list[at].shown_name, apart])
	status.text = "Position %d/%d     To go %s     Time %s\n%s" % [place, list.size(),
			distance_text(race.to_go()), time_text(race.player_time if race.player_time >= 0.0 else race.clock),
			"     ".join(near)]
	_fit(status, 30, MAX_WIDTH)

	if not done:
		result.visible = false
		_shown_for = 0.0
		return
	result.visible = true
	result_title.text = "You did not finish" if race.player_time < 0.0 \
			else (PLACES[place - 1] if place <= PLACES.size() else "Place %d" % place)
	result_detail.text = "\n".join(result_rows(race))
	var said: String = RivalTalk.at_end(race)
	if not said.is_empty():
		result_detail.text += "\n\n" + said
	_fit(result_detail, 28, MAX_WIDTH)
	var before: float = _shown_for
	_shown_for += delta
	again_button.disabled = _shown_for < ARM_SECONDS
	menu_button.disabled = _shown_for < ARM_SECONDS
	if before < ARM_SECONDS and _shown_for >= ARM_SECONDS:
		again_button.grab_focus()


## Compare headings across 18 m, stopping at the end of the current route.
static func route_note(line: RacingLine, at: float, end: float, shortcut: bool) -> String:
	if end - at <= 35.0:
		return "Rejoin trail" if shortcut else "Finish ahead"
	for ahead in range(0, 61, 5):
		var start := at + ahead
		if start + 18.0 > end:
			break
		var turn := rad_to_deg(angle_difference(line.heading_at(start), line.heading_at(start + 18.0)))
		if absf(turn) < 32.0:
			continue
		var side := "Right" if turn > 0.0 else "Left"
		return "%s bend   %d m" % [side, ahead + 9] if ahead > 5 else "%s bend" % side
	return "Shortcut" if shortcut else ""


## The result list, a line a rider in order.
static func result_rows(race: RivalRace) -> PackedStringArray:
	var rows: PackedStringArray = []
	var winner_time := -1.0
	for one: RivalRace.Standing in race.standings():
		var how: String
		if one.time >= 0.0:
			how = time_text(one.time)
			if winner_time < 0.0:
				winner_time = one.time
			else:
				how += "   +%.2f s" % (one.time - winner_time)
		else:
			how = "%s, %s to go" % ["did not finish" if race.timed_out() else "still riding",
					distance_text(maxf(race.finish_at - one.progress, 0.0))]
		rows.append("%d.  %s     %s" % [rows.size() + 1, race.full_name_of(one.rider), how])
	return rows


## The largest type, up to `size`, at which every line of the label fits `width`.
static func _fit(label: Label, size: int, width: float) -> void:
	var font: Font = label.get_theme_font("font")
	var wide: float = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	if wide > width:
		size = maxi(12, floori(size * width / wide) - 1)
	if label.get_theme_font_size("font_size") != size:
		label.add_theme_font_size_override("font_size", size)


static func time_text(seconds: float) -> String:
	var tenths: int = roundi(maxf(seconds, 0.0) * 10.0)
	@warning_ignore("integer_division")
	return "%d:%02d.%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


static func distance_text(metres: float) -> String:
	var m: float = maxf(metres, 0.0)
	return "%.1f km" % (m / 1000.0) if m >= 1000.0 else "%d m" % roundi(m)


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
