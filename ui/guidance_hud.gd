class_name GuidanceHud
extends CanvasLayer
## Driving navigation readout matching DriveHud's dark translucent rounded style:
## low on the left, a small round rotating map (heading up) with the active route drawn on it,
## plus a next-turn arrow card with metres, distance and time left.

const BASE_MAP_SIZE: float = 208.0
const BASE_MARGIN: float = 16.0
const BASE_BOTTOM_CLEAR: float = 68.0 ## clean gap above DriveSession's one-line controls hint
const BASE_CARD_W: float = 240.0
const CITY_VIEW_RADIUS_M: float = 210.0
const COUNTRY_VIEW_RADIUS_M: float = 420.0
const CAR_CENTER_DROP: float = 0.22 ## shifts the car dot down for more look-ahead inside the circle
const ARRIVED_SHOW_S: float = 4.0

const ROUTE_COLOR := Color("#ff9d3b")
const ROUTE_CASING := Color("#241104")
const GOAL_COLOR := Color("#ff5a3c")
const STOP_COLOR := Color("#ffb466")
const PANEL_BG := Color(0.0, 0.0, 0.0, 0.62)

const ROUND_MAP_SHADER: String = """
shader_type canvas_item;

uniform sampler2D map_tex : filter_linear_mipmap, repeat_disable;
uniform vec2 car_xz = vec2(0.0);
uniform vec2 fwd_xz = vec2(0.0, -1.0);
uniform float half_extent = 1024.0;
uniform float view_radius = 240.0;
uniform float car_drop = 0.22;
uniform vec4 bg_color : source_color = vec4(0.10, 0.14, 0.16, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 1.0, 1.0, 0.28);
uniform float has_texture = 0.0;

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0; // -1..1
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float aa = 1.0 - smoothstep(0.96, 1.0, r);
	vec2 right_xz = vec2(-fwd_xz.y, fwd_xz.x);
	vec2 rel = p - vec2(0.0, car_drop);
	vec2 world_xz = car_xz + right_xz * (rel.x * view_radius) + fwd_xz * (-rel.y * view_radius);
	vec2 map_uv = (world_xz + vec2(half_extent)) / (half_extent * 2.0);
	vec3 col = bg_color.rgb;
	if (has_texture > 0.5 && map_uv.x >= 0.0 && map_uv.x <= 1.0 && map_uv.y >= 0.0 && map_uv.y <= 1.0) {
		col = texture(map_tex, map_uv).rgb;
	}
	// Subtle dark edge vignette inside the rim for legibility day and night.
	col *= mix(1.0, 0.72, smoothstep(0.72, 0.96, r));
	float rim = smoothstep(0.92, 0.95, r) * (1.0 - smoothstep(0.97, 1.0, r));
	col = mix(col, rim_color.rgb, rim * rim_color.a);
	COLOR = vec4(col, aa * 0.95);
}
"""

var map_half_extent: float = 1024.0
var view_radius_m: float = COUNTRY_VIEW_RADIUS_M
var map_texture: ImageTexture = null
var car_pos: Vector3 = Vector3.ZERO
var car_forward: Vector3 = Vector3.FORWARD
var guidance: RouteGuidance = null

var minimap_box: Control
var turn_card: PanelContainer
var turn_arrow: TurnArrow
var turn_distance_label: Label
var turn_text_label: Label
var eta_label: Label
var beyond_label: Label ## the end of a journey that leads on from here
var beyond: String = "" ## its name; empty when the destination is in this place
var beyond_km: int = 0
var hint_chip: Label

var _root: Control
var _holder: HBoxContainer
var _map_rect: ColorRect
var _map_mat: ShaderMaterial
var _overlay: MinimapOverlay
var _base_font: Dictionary = {}
var _scale: float = 1.0
var _circle_poly: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	layer = 10
	_build()
	get_viewport().size_changed.connect(_apply_scale)
	_apply_scale()


func setup(half_extent: float, is_city: bool, p_guidance: RouteGuidance) -> void:
	map_half_extent = maxf(half_extent, 1.0)
	view_radius_m = CITY_VIEW_RADIUS_M if is_city else COUNTRY_VIEW_RADIUS_M
	guidance = p_guidance
	if _map_mat != null:
		_map_mat.set_shader_parameter(&"half_extent", map_half_extent)
		_map_mat.set_shader_parameter(&"view_radius", view_radius_m)


func set_map_texture(tex: ImageTexture) -> void:
	map_texture = tex
	if _map_mat != null:
		_map_mat.set_shader_parameter(&"map_tex", tex)
		_map_mat.set_shader_parameter(&"has_texture", 1.0 if tex != null else 0.0)


## Converts a world XZ point to minimap local coordinates (0..size) with straight-ahead UP.
static func world_to_minimap(world_xz: Vector2, p_car_xz: Vector2, p_fwd_xz: Vector2,
		diameter_px: float, p_view_radius_m: float, p_car_drop: float = CAR_CENTER_DROP) -> Vector2:
	var fwd: Vector2 = p_fwd_xz.normalized() if p_fwd_xz.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	var right := Vector2(-fwd.y, fwd.x)
	var rel: Vector2 = world_xz - p_car_xz
	var px_per_m: float = (diameter_px * 0.5) / maxf(p_view_radius_m, 1.0)
	var car_screen := Vector2(diameter_px * 0.5, diameter_px * 0.5 * (1.0 + p_car_drop))
	return car_screen + Vector2(rel.dot(right) * px_per_m, -rel.dot(fwd) * px_per_m)


## Direction on the round minimap pointing toward world North (0, -1).
static func north_screen_dir(p_fwd_xz: Vector2) -> Vector2:
	var fwd: Vector2 = p_fwd_xz.normalized() if p_fwd_xz.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	return Vector2(-fwd.x, fwd.y)


func update_view(p_car_pos: Vector3, p_car_forward: Vector3, p_guidance: RouteGuidance, now_s: float) -> void:
	car_pos = p_car_pos
	car_forward = p_car_forward
	guidance = p_guidance

	var flat_fwd := Vector2(car_forward.x, car_forward.z)
	if flat_fwd.length_squared() < 0.0001:
		flat_fwd = Vector2(0.0, -1.0)
	else:
		flat_fwd = flat_fwd.normalized()

	if _map_mat != null:
		_map_mat.set_shader_parameter(&"car_xz", Vector2(car_pos.x, car_pos.z))
		_map_mat.set_shader_parameter(&"fwd_xz", flat_fwd)
	if _overlay != null:
		_overlay.queue_redraw()

	if turn_card == null:
		return

	if guidance == null:
		turn_card.visible = false
		return

	if guidance.status == &"arrived" and (now_s - guidance.arrived_at_s) <= ARRIVED_SHOW_S:
		turn_card.visible = true
		turn_arrow.set_turn(Route.TurnKind.ARRIVE, false)
		turn_distance_label.text = MapText.t(&"status_arrived")
		turn_text_label.text = ""
		eta_label.text = ""
		return

	if not guidance.has_route():
		turn_card.visible = false
		return

	turn_card.visible = true
	beyond_label.visible = not beyond.is_empty()
	if beyond_label.visible:
		beyond_label.text = MapText.fmt(&"country_left", [beyond, beyond_km])
	var prog: Route.Progress = guidance.progress
	if guidance.status == &"rerouting":
		turn_arrow.set_turn(Route.TurnKind.U_TURN, true)
		turn_distance_label.text = "..."
		turn_text_label.text = MapText.t(&"status_rerouting")
		eta_label.text = MapText.fmt(&"eta_left", [
			MapText.distance(prog.remaining_distance if prog != null else guidance.route.length),
			MapText.duration(prog.remaining_time_s if prog != null else guidance.route.time_s),
		])
		return

	if prog != null and prog.wrong_way:
		turn_arrow.set_turn(Route.TurnKind.U_TURN, false)
		turn_distance_label.text = MapText.t(&"status_wrong_way")
		turn_text_label.text = MapText.t(&"turn_u_turn")
		eta_label.text = MapText.fmt(&"eta_left", [
			MapText.distance(prog.remaining_distance),
			MapText.duration(prog.remaining_time_s),
		])
		return

	var next_turn: Route.Turn = prog.next_turn if prog != null else guidance.route.next_turn_after(0.0)
	var dist_to_turn: float = prog.distance_to_next_turn if prog != null else (next_turn.distance if next_turn != null else 0.0)
	var is_stop: bool = next_turn != null and next_turn.stop_index >= 0
	turn_arrow.set_turn(next_turn.kind if next_turn != null else Route.TurnKind.STRAIGHT, is_stop)
	turn_distance_label.text = MapText.distance(dist_to_turn)
	turn_text_label.text = MapText.turn_label(next_turn)
	if not beyond.is_empty() and next_turn != null and next_turn.kind == Route.TurnKind.ARRIVE and not is_stop:
		turn_text_label.text = MapText.fmt(&"country_on_to", [beyond])
	var rem_d: float = prog.remaining_distance if prog != null else guidance.route.length
	var rem_t: float = prog.remaining_time_s if prog != null else guidance.route.time_s
	eta_label.text = MapText.fmt(&"eta_left", [MapText.distance(rem_d), MapText.duration(rem_t)])


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_holder = HBoxContainer.new()
	_holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_holder.add_theme_constant_override("separation", 12)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_holder)

	# Round rotating map container.
	var map_col := VBoxContainer.new()
	map_col.add_theme_constant_override("separation", 4)
	map_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(map_col)

	minimap_box = Control.new()
	minimap_box.name = "RoundMinimap"
	minimap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_box.custom_minimum_size = Vector2(BASE_MAP_SIZE, BASE_MAP_SIZE)
	map_col.add_child(minimap_box)

	var shader := Shader.new()
	shader.code = ROUND_MAP_SHADER
	_map_mat = ShaderMaterial.new()
	_map_mat.shader = shader
	_map_mat.set_shader_parameter(&"half_extent", map_half_extent)
	_map_mat.set_shader_parameter(&"view_radius", view_radius_m)
	_map_mat.set_shader_parameter(&"car_drop", CAR_CENTER_DROP)
	_map_mat.set_shader_parameter(&"has_texture", 1.0 if map_texture != null else 0.0)
	if map_texture != null:
		_map_mat.set_shader_parameter(&"map_tex", map_texture)

	_map_rect = ColorRect.new()
	_map_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_rect.material = _map_mat
	minimap_box.add_child(_map_rect)

	_overlay = MinimapOverlay.new(self)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_box.add_child(_overlay)

	hint_chip = _label(15, Color(1.0, 1.0, 1.0, 0.78))
	retell()
	hint_chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_col.add_child(hint_chip)

	# Next-turn & ETA card (DriveHud's dark translucent rounded box).
	turn_card = PanelContainer.new()
	turn_card.name = "TurnCard"
	turn_card.size_flags_vertical = Control.SIZE_SHRINK_END
	var box := StyleBoxFlat.new()
	box.bg_color = PANEL_BG
	box.set_corner_radius_all(10)
	box.content_margin_left = 14.0
	box.content_margin_right = 16.0
	box.content_margin_top = 10.0
	box.content_margin_bottom = 10.0
	turn_card.add_theme_stylebox_override("panel", box)
	turn_card.visible = false
	_holder.add_child(turn_card)

	var card_col := VBoxContainer.new()
	card_col.add_theme_constant_override("separation", 4)
	turn_card.add_child(card_col)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	card_col.add_child(top_row)

	turn_arrow = TurnArrow.new()
	turn_arrow.custom_minimum_size = Vector2(44.0, 44.0)
	top_row.add_child(turn_arrow)

	turn_distance_label = _label(34, Color.WHITE)
	turn_distance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_row.add_child(turn_distance_label)

	turn_text_label = _label(20, Color("#ffb466"))
	card_col.add_child(turn_text_label)

	eta_label = _label(20, Color(0.92, 0.94, 0.96))
	card_col.add_child(eta_label)

	beyond_label = _label(18, Color("#b4c5ce"))
	beyond_label.visible = false
	card_col.add_child(beyond_label)

	_circle_poly.clear()
	for i: int in 24:
		var a: float = TAU * float(i) / 24.0
		_circle_poly.append(Vector2(cos(a), sin(a)))


func _label(base_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	_base_font[label] = base_size
	return label


func _apply_scale() -> void:
	_scale = RideHud.scale_for_height(get_viewport().get_visible_rect().size.y)
	var d: float = BASE_MAP_SIZE * _scale
	minimap_box.custom_minimum_size = Vector2(d, d)
	turn_card.custom_minimum_size = Vector2(BASE_CARD_W * _scale, 0.0)
	turn_arrow.custom_minimum_size = Vector2(44.0 * _scale, 44.0 * _scale)
	for label: Variant in _base_font:
		if is_instance_valid(label):
			(label as Label).add_theme_font_size_override("font_size", roundi(int(_base_font[label]) * _scale))
	_holder.offset_left = BASE_MARGIN * _scale
	_holder.offset_bottom = -BASE_BOTTOM_CLEAR * _scale
	if _overlay != null:
		_overlay.queue_redraw()


## The words again, after another language was chosen.
func retell() -> void:
	hint_chip.text = MapText.t(&"drive_map_hint")


## Draws route polyline, stop/goal markers, rotating north badge and player arrow inside the circle.
class MinimapOverlay extends Control:
	var hud: GuidanceHud

	const PART: int = 32 ## points of a route looked at together
	var _route: Route
	var _parts: Array = [] ## [Rect2, first point, last point] of each stretch of that route
	var _flat: PackedVector2Array = [] ## that route seen from above
	const RIM: int = 64 ## corners of the circle it is cut to
	var _rim: PackedVector2Array = []
	var _rim_for: Vector2 ## the diameter and radius that rim is for

	func _init(p_hud: GuidanceHud) -> void:
		hud = p_hud

	## The stretches of a route that come within reach of somewhere: a route may be many kilometres long,
	## and the round map shows a few hundred metres.
	func near_parts(route: Route, at: Vector2, reach: float) -> Array[Vector2i]:
		if route != _route:
			_route = route
			_parts.clear()
			var points: PackedVector3Array = route.points
			_flat.resize(points.size())
			for i: int in points.size():
				_flat[i] = Vector2(points[i].x, points[i].z)
			for first: int in range(0, points.size() - 1, PART):
				var last: int = mini(first + PART, points.size() - 1)
				var box := Rect2(points[first].x, points[first].z, 0.0, 0.0)
				for i: int in range(first + 1, last + 1):
					box = box.expand(Vector2(points[i].x, points[i].z))
				_parts.append([box, first, last])
		var shown := Rect2(at, Vector2.ZERO).grow(reach)
		var found: Array[Vector2i] = []
		for part: Array in _parts:
			if shown.intersects(part[0], true):
				found.append(Vector2i(part[1], part[2]))
		return found

	func _draw() -> void:
		if hud == null:
			return
		var d: float = minf(size.x, size.y)
		if d < 10.0:
			return
		var center := Vector2(d * 0.5, d * 0.5)
		var rad: float = d * 0.5 - 3.0 * hud._scale
		var fwd := Vector2(hud.car_forward.x, hud.car_forward.z)
		if fwd.length_squared() < 0.0001:
			fwd = Vector2(0.0, -1.0)
		var car_xz := Vector2(hud.car_pos.x, hud.car_pos.z)

		# Route polyline clipped cleanly inside the round map.
		if hud.guidance != null and hud.guidance.has_route():
			var lines: Array[PackedVector2Array] = lines_inside(hud.guidance.route, car_xz, fwd, d, hud.view_radius_m, rad - 2.0)
			for line: PackedVector2Array in lines:
				draw_polyline(line, ROUTE_CASING, 6.5 * hud._scale, true)
			for line: PackedVector2Array in lines:
				draw_polyline(line, ROUTE_COLOR, 3.8 * hud._scale, true)

			# Intermediate stops (clamped to rim if beyond the circle).
			for sp: Vector3 in hud.guidance.stops:
				var sm: Vector2 = GuidanceHud.world_to_minimap(Vector2(sp.x, sp.z), car_xz, fwd, d, hud.view_radius_m)
				var offset: Vector2 = sm - center
				if offset.length() > rad - 6.0:
					sm = center + offset.normalized() * (rad - 6.0)
				draw_circle(sm, 5.5 * hud._scale, Color.BLACK)
				draw_circle(sm, 4.0 * hud._scale, STOP_COLOR)

		# Destination pin (clamped to rim when far away so direction is always clear).
		if hud.guidance != null and hud.guidance.has_destination:
			var gm: Vector2 = GuidanceHud.world_to_minimap(
				Vector2(hud.guidance.destination.x, hud.guidance.destination.z), car_xz, fwd, d, hud.view_radius_m)
			var g_off: Vector2 = gm - center
			if g_off.length() > rad - 7.0:
				gm = center + g_off.normalized() * (rad - 7.0)
			draw_circle(gm, 7.0 * hud._scale, Color.BLACK)
			draw_circle(gm, 5.4 * hud._scale, GOAL_COLOR)
			draw_circle(gm, 2.1 * hud._scale, Color.WHITE)

		# North tick on the rim.
		var n_dir: Vector2 = GuidanceHud.north_screen_dir(fwd)
		var n_pos: Vector2 = center + n_dir * (rad - 1.0)
		draw_circle(n_pos, 9.5 * hud._scale, Color(0.06, 0.1, 0.13, 0.92))
		var font: Font = get_theme_font("font")
		var fsize: int = maxi(10, roundi(12.0 * hud._scale))
		var n_txt: String = MapText.t(&"compass_north")
		var nw: Vector2 = font.get_string_size(n_txt, HORIZONTAL_ALIGNMENT_CENTER, -1.0, fsize)
		draw_string(font, n_pos + Vector2(-nw.x * 0.5, nw.y * 0.34), n_txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, fsize, Color("#ffb466"))

		# Player car arrow (heading-up map, so straight ahead is UP).
		var car_pt := Vector2(d * 0.5, d * 0.5 * (1.0 + CAR_CENTER_DROP))
		var s: float = 9.0 * hud._scale
		var poly := PackedVector2Array([
			car_pt + Vector2(0.0, -1.3 * s),
			car_pt + Vector2(0.9 * s, 0.95 * s),
			car_pt + Vector2(0.0, 0.45 * s),
			car_pt + Vector2(-0.9 * s, 0.95 * s),
		])
		draw_colored_polygon(poly, Color.WHITE)
		poly.append(poly[0])
		draw_polyline(poly, Color(0.05, 0.08, 0.11), 1.8 * hud._scale, true)

	## What of a route shows in the round map, in its own pixels. The engine turns and cuts whole stretches at once:
	## point by point in script it was one of the dearest things in the frame.
	func lines_inside(route: Route, at: Vector2, fwd: Vector2, diameter: float, reach: float, radius: float) -> Array[PackedVector2Array]:
		if not is_equal_approx(_rim_for.x, diameter) or not is_equal_approx(_rim_for.y, radius):
			_rim_for = Vector2(diameter, radius)
			_rim.clear()
			for i: int in RIM:
				_rim.append(Vector2.ONE * diameter * 0.5 + Vector2.from_angle(TAU * i / RIM) * radius)
		var origin: Vector2 = GuidanceHud.world_to_minimap(Vector2.ZERO, at, fwd, diameter, reach)
		var to_map := Transform2D(GuidanceHud.world_to_minimap(Vector2.RIGHT, at, fwd, diameter, reach) - origin,
				GuidanceHud.world_to_minimap(Vector2.DOWN, at, fwd, diameter, reach) - origin, origin)
		var stretches: Array[PackedVector2Array] = []
		var ends: int = -1 # the last point of the stretch being gathered
		for part: Vector2i in near_parts(route, at, reach * 1.6):
			var points: PackedVector2Array = _flat.slice(part.x, part.y + 1)
			if part.x == ends:
				stretches[-1].append_array(points.slice(1))
			else:
				stretches.append(points)
			ends = part.y
		var lines: Array[PackedVector2Array] = []
		for stretch: PackedVector2Array in stretches:
			lines.append_array(Geometry2D.intersect_polyline_with_polygon(to_map * stretch, _rim))
		return lines


## Crisp vector turn arrow for the next-turn card.
class TurnArrow extends Control:
	var kind: Route.TurnKind = Route.TurnKind.STRAIGHT
	var is_stop: bool = false

	func set_turn(p_kind: Route.TurnKind, p_is_stop: bool) -> void:
		if p_kind != kind or p_is_stop != is_stop:
			kind = p_kind
			is_stop = p_is_stop
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var s: float = minf(size.x, size.y) * 0.38
		var col: Color = STOP_COLOR if is_stop else (GOAL_COLOR if kind == Route.TurnKind.ARRIVE else Color.WHITE)
		if kind == Route.TurnKind.ARRIVE or is_stop:
			draw_circle(c, s * 0.78, col)
			draw_circle(c, s * 0.34, Color(0.08, 0.12, 0.15))
			return

		var pts: PackedVector2Array = PackedVector2Array()
		var head_dir: Vector2 = Vector2.UP
		match kind:
			Route.TurnKind.SLIGHT_LEFT:
				pts = PackedVector2Array([c + Vector2(0.15 * s, s), c + Vector2(0.15 * s, 0.1 * s), c + Vector2(-0.55 * s, -0.65 * s)])
				head_dir = Vector2(-0.7, -0.7).normalized()
			Route.TurnKind.LEFT:
				pts = PackedVector2Array([c + Vector2(0.3 * s, s), c + Vector2(0.3 * s, -0.1 * s), c + Vector2(-0.75 * s, -0.1 * s)])
				head_dir = Vector2.LEFT
			Route.TurnKind.SHARP_LEFT:
				pts = PackedVector2Array([c + Vector2(0.35 * s, s), c + Vector2(0.35 * s, -0.35 * s), c + Vector2(-0.65 * s, 0.45 * s)])
				head_dir = Vector2(-0.8, 0.6).normalized()
			Route.TurnKind.SLIGHT_RIGHT:
				pts = PackedVector2Array([c + Vector2(-0.15 * s, s), c + Vector2(-0.15 * s, 0.1 * s), c + Vector2(0.55 * s, -0.65 * s)])
				head_dir = Vector2(0.7, -0.7).normalized()
			Route.TurnKind.RIGHT:
				pts = PackedVector2Array([c + Vector2(-0.3 * s, s), c + Vector2(-0.3 * s, -0.1 * s), c + Vector2(0.75 * s, -0.1 * s)])
				head_dir = Vector2.RIGHT
			Route.TurnKind.SHARP_RIGHT:
				pts = PackedVector2Array([c + Vector2(-0.35 * s, s), c + Vector2(-0.35 * s, -0.35 * s), c + Vector2(0.65 * s, 0.45 * s)])
				head_dir = Vector2(0.8, 0.6).normalized()
			Route.TurnKind.U_TURN:
				pts = PackedVector2Array([
					c + Vector2(0.45 * s, s), c + Vector2(0.45 * s, -0.3 * s),
					c + Vector2(0.0, -0.72 * s), c + Vector2(-0.45 * s, -0.3 * s),
					c + Vector2(-0.45 * s, 0.55 * s),
				])
				head_dir = Vector2.DOWN
			_:
				pts = PackedVector2Array([c + Vector2(0.0, s), c + Vector2(0.0, -0.65 * s)])
				head_dir = Vector2.UP

		var stroke_w: float = maxf(s * 0.34, 4.0)
		draw_polyline(pts, col, stroke_w, true)
		var tip: Vector2 = pts[-1] + head_dir * (s * 0.32)
		var side: Vector2 = Vector2(-head_dir.y, head_dir.x) * (s * 0.46)
		var back: Vector2 = pts[-1] - head_dir * (s * 0.25)
		draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), col)
