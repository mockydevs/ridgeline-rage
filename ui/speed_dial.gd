class_name SpeedDial
extends Control
## A round instrument: the speed in figures, the gear below, and the revs as an arc round them that
## ends in a red zone. Drawn in code; its size is that of the control.

const SPAN: float = 250.0 ## deg of the arc, open at the bottom
const INK := Color(1.0, 1.0, 1.0, 0.95)
const FAINT := Color(1.0, 1.0, 1.0, 0.20)
const RED := Color(1.0, 0.25, 0.16)
const SPEED_SIZE: float = 0.31 ## of the dial's width, the height of the figures
const TEXT_SIZE: float = 0.082

var speed := Label.new()
var unit := Label.new()
var gear := Label.new()
var red_from: float = 0.9 ## where the red zone starts, 0 to 1

var _revs: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit.text = "km/h"
	for label: Label in [speed, unit, gear]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", INK)
		label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(label)
	unit.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.7))


## Lays everything out for a width in pixels.
func set_width(width: float) -> void:
	custom_minimum_size = Vector2(width, width)
	size = custom_minimum_size
	for part: Array in [[speed, SPEED_SIZE, 0.43], [unit, TEXT_SIZE, 0.625], [gear, TEXT_SIZE * 1.55, 0.79]]:
		var label: Label = part[0]
		label.add_theme_font_size_override("font_size", roundi(width * float(part[1])))
		label.size = Vector2(width, width * float(part[1]) * 1.3)
		label.position = Vector2(0.0, width * float(part[2]) - label.size.y * 0.5)
	queue_redraw()


## revs: 0 to 1 over the whole arc.
func show_revs(revs: float) -> void:
	revs = clampf(revs, 0.0, 1.0)
	if absf(revs - _revs) > 0.002:
		_revs = revs
		queue_redraw()


func _draw() -> void:
	var middle: Vector2 = size * 0.5
	var far: float = size.x * 0.5
	# Darker towards the middle, so that figures can be read against a bright sky and nothing has an edge.
	for ring: int in 10:
		draw_circle(middle, far * (1.0 - ring * 0.045), Color(0.02, 0.025, 0.03, 0.055), true, -1.0, true)
	var from: float = deg_to_rad(90.0 + (360.0 - SPAN) * 0.5)
	var span: float = deg_to_rad(SPAN)
	var wide: float = far * 0.065
	var arc: float = far * 0.88
	draw_arc(middle, arc, from, from + span * red_from, 64, FAINT, wide, true)
	draw_arc(middle, arc, from + span * red_from, from + span, 24, Color(RED, 0.45), wide, true)
	if _revs > 0.003:
		draw_arc(middle, arc, from, from + span * minf(_revs, red_from), 64, INK, wide, true)
	if _revs > red_from:
		draw_arc(middle, arc, from + span * red_from, from + span * _revs, 24, RED, wide, true)
