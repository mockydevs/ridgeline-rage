class_name GarageWidgets
extends RefCounted
## Small drawn controls used by the garage screen.

const INK := Color(0.96, 0.94, 0.9)
const MUTED := Color(0.72, 0.69, 0.64)
const ACCENT := Color(1.0, 0.72, 0.2)
const GAIN := Color(0.45, 0.85, 0.45)
const LOSS := Color(1.0, 0.45, 0.35)


## One 0..10 rating. A previewed gain is a striped extension with an up mark, a loss a hollow gap
## with a down mark, so colour is never the only signal.
class RatingBar extends Control:
	var title: String = ""
	var value: float = 0.0
	var change: float = 0.0

	func _init(p_title: String) -> void:
		title = p_title
		custom_minimum_size = Vector2(0, 46)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_values(p_value: float, p_change: float) -> void:
		value = p_value
		change = p_change if absf(p_change) >= 0.05 else 0.0
		queue_redraw()

	func change_text() -> String:
		if change == 0.0:
			return ""
		return "%s %+.1f" % ["\u25b2" if change > 0.0 else "\u25bc", change]

	func _draw() -> void:
		var font: Font = get_theme_default_font()
		draw_string(font, Vector2(0, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, INK)
		draw_string(font, Vector2(0, 22), "%.1f" % (value + change), HORIZONTAL_ALIGNMENT_RIGHT, size.x, 24, INK)
		if change != 0.0:
			draw_string(font, Vector2(0, 22), change_text(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 58, 22,
					GAIN if change > 0.0 else LOSS)
		var track := Rect2(0, 30, size.x, 10)
		draw_rect(track, Color(1, 1, 1, 0.14))
		var now: float = size.x * clampf(value, 0.0, 10.0) / 10.0
		var next: float = size.x * clampf(value + change, 0.0, 10.0) / 10.0
		draw_rect(Rect2(0, 30, minf(now, next), 10), ACCENT)
		if change > 0.0:
			draw_rect(Rect2(now, 30, next - now, 10), Color(GAIN, 0.45))
			var x: float = now
			while x < next:
				draw_line(Vector2(x, 40), Vector2(minf(x + 6.0, next), 30), GAIN, 2.0)
				x += 6.0
		elif change < 0.0:
			draw_rect(Rect2(next + 1.0, 31, maxf(now - next - 2.0, 1.0), 8), LOSS, false, 2.0)


## A colour chip. The chosen one gets a tick and a thick edge.
class Swatch extends Button:
	var colour: Color
	var chosen: bool = false

	func _init(p_colour: Color, p_name: String) -> void:
		colour = p_colour
		tooltip_text = p_name
		custom_minimum_size = Vector2(72, 52)

	func _draw() -> void:
		var inner := Rect2(Vector2(6, 6), size - Vector2(12, 12))
		draw_rect(inner, colour)
		draw_rect(inner, Color(1, 1, 1, 0.35), false, 1.0)
		if chosen:
			draw_rect(inner, GarageWidgets.INK, false, 3.0)
			var ink: Color = Color.BLACK if colour.get_luminance() > 0.45 else Color.WHITE
			var c: Vector2 = size * 0.5
			draw_polyline(PackedVector2Array([c + Vector2(-11, 0), c + Vector2(-3, 8), c + Vector2(12, -8)]), ink, 4.0)


## A graphic choice drawn as it sits on a side panel, using the bike's two body colours.
class GraphicButton extends Button:
	var graphic: String
	var primary: Color = Color.ORANGE_RED
	var secondary: Color = Color.WHITE

	func _init(p_graphic: String) -> void:
		graphic = p_graphic
		custom_minimum_size = Vector2(250, 132)
		toggle_mode = true
		alignment = HORIZONTAL_ALIGNMENT_CENTER
		vertical_icon_alignment = VERTICAL_ALIGNMENT_BOTTOM

	func _draw() -> void:
		var area := Rect2(14, 12, size.x - 28, 76)
		if graphic.is_empty():
			draw_rect(area, Color(1, 1, 1, 0.1))
			draw_string(get_theme_default_font(), Vector2(area.position.x, area.get_center().y + 8),
					"as built", HORIZONTAL_ALIGNMENT_CENTER, area.size.x, 22, GarageWidgets.MUTED)
			return
		draw_rect(area, primary)
		var w: float = area.size.x
		var h: float = area.size.y
		var o: Vector2 = area.position
		match graphic:
			"stripe":
				_quad([o + Vector2(0, h * 0.62), o + Vector2(w, h * 0.22), o + Vector2(w, h * 0.45), o + Vector2(0, h * 0.85)])
			"split":
				_quad([o + Vector2(0, h * 0.4), o + Vector2(w, h * 0.8), o + Vector2(w, h), o + Vector2(0, h)])
			"fade":
				draw_polygon(PackedVector2Array([o, o + Vector2(w, 0), o + Vector2(w, h), o + Vector2(0, h)]),
						PackedColorArray([primary, secondary, secondary, primary]))
			"chevron":
				for i: int in 3:
					var x: float = w * (0.2 + i * 0.26)
					_quad([o + Vector2(x, 0), o + Vector2(x + w * 0.09, 0), o + Vector2(x - w * 0.02, h * 0.5), o + Vector2(x - w * 0.11, h * 0.5)])
					_quad([o + Vector2(x - w * 0.11, h * 0.5), o + Vector2(x - w * 0.02, h * 0.5), o + Vector2(x + w * 0.09, h), o + Vector2(x, h)])
			"beadwork":
				var colours: Array[Color] = [Color.WHITE, Color(0.05, 0.05, 0.05), secondary, Color(0.05, 0.25, 0.65), Color(0.95, 0.65, 0.05)]
				var step: float = w / 24.0
				for column: int in 24:
					for row: int in 6:
						var at := o + Vector2((column + 0.5) * step, h * 0.14 + row * h * 0.14)
						draw_circle(at, step * 0.42, colours[(absi(column % 8 - 4) + row) % 5])

	func _quad(points: Array) -> void:
		draw_colored_polygon(PackedVector2Array(points), secondary)


## A labelled slider over a colour gradient. Left and right change it; up and down move focus.
class ColourSlider extends HSlider:
	var _gradient: Array[Color] = []

	func _init() -> void:
		max_value = 1.0
		step = 0.02
		custom_minimum_size = Vector2(0, 34)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for style: String in ["slider", "grabber_area", "grabber_area_highlight"]:
			add_theme_stylebox_override(style, StyleBoxEmpty.new())

	func set_gradient(colours: Array[Color]) -> void:
		_gradient = colours
		queue_redraw()

	func _draw() -> void:
		var step_width: float = size.x / maxf(_gradient.size() - 1, 1)
		for i: int in _gradient.size() - 1:
			var x: float = i * step_width
			draw_polygon(PackedVector2Array([Vector2(x, 8), Vector2(x + step_width, 8),
					Vector2(x + step_width, size.y - 8), Vector2(x, size.y - 8)]),
					PackedColorArray([_gradient[i], _gradient[i + 1], _gradient[i + 1], _gradient[i]]))
		if has_focus():
			draw_rect(Rect2(Vector2(-4, 2), size + Vector2(8, -4)), GarageWidgets.ACCENT, false, 3.0)
