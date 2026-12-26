class_name StoryHud
extends CanvasLayer
## The story on the screen: one small goal line at the top left with the distance, and a plain arrow
## at the edge of the view, or over the place when it is in view. No boxes.

const EDGE: float = 44.0 ## px from the side of the view
const CLOSE: float = 7.0 ## m, nearer than which no arrow is needed

var line: Label
var arrow: Polygon2D


func _init() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	line = Label.new()
	line.position = Vector2(20.0, 50.0)
	line.add_theme_font_size_override("font_size", 20)
	line.add_theme_color_override("font_shadow_color", Color.BLACK)
	line.add_theme_constant_override("shadow_offset_x", 2)
	line.add_theme_constant_override("shadow_offset_y", 2)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(line)
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0, 14), Vector2(-11, -8), Vector2(0, -2), Vector2(11, -8)])
	arrow.color = Color(1.0, 0.87, 0.35, 0.8)
	arrow.visible = false
	add_child(arrow)


## The arrow tip points down as drawn. target: in the world.
func point_at(camera: Camera3D, target: Vector3, away: float) -> void:
	arrow.visible = camera != null and away > CLOSE
	if not arrow.visible:
		return
	var view: Vector2 = get_viewport().get_visible_rect().size
	var inner := Rect2(Vector2.ONE * EDGE, view - Vector2.ONE * EDGE * 2.0)
	var on: Vector2 = camera.unproject_position(target)
	if not camera.is_position_behind(target) and inner.has_point(on):
		arrow.position = on - Vector2(0.0, 18.0)
		arrow.rotation = 0.0
		return
	var seen: Vector3 = camera.global_transform.affine_inverse() * target
	var way := Vector2(seen.x, -seen.y)
	if seen.z > 0.0 and way.length() < absf(seen.z):
		way = Vector2(signf(way.x + 0.001), 0.0) # behind: round by a side
	way = way.normalized()
	var half: Vector2 = view * 0.5 - Vector2.ONE * EDGE
	var far: float = minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))
	arrow.position = view * 0.5 + way * far
	arrow.rotation = way.angle() - PI * 0.5
