class_name BeatRing
extends Control
## Shows when the next step comes: a ring that closes round a dot.

const SIZE: float = 58.0

var nearness: float = 0.0 ## 0 long to go, 1 now
var good: float = 0.0 ## fades after a step on the beat


func _init() -> void:
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _process(delta: float) -> void:
	good = maxf(good - delta * 3.0, 0.0)
	queue_redraw()


func _draw() -> void:
	var middle := Vector2(0.0, -190.0)
	var tone: Color = Color.WHITE.lerp(Color(0.4, 1.0, 0.45), good)
	draw_circle(middle, 20.0 + 10.0 * good, Color(tone, 0.85))
	draw_arc(middle, 24.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.7), 3.0, true)
	draw_arc(middle, 24.0 + (1.0 - nearness) * SIZE, 0.0, TAU, 64, Color(1.0, 0.25, 0.55, 0.25 + 0.75 * nearness), 5.0, true)
