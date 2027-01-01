class_name StreetLights
extends Node3D
## The lamps along a town's streets: masts at the kerb with a lamp on an arm over the road. After dark
## the nearest few really shine, and those further off lay a painted pool of light on the road, which
## costs next to nothing.

const APART: float = 34.0 ## m between two masts along a street
const FILL_GAP: float = 56.0 ## m above which a main street gets extra masts if there is room
const MAST_RADIUS: float = 0.12
const WALK_MIN: float = 1.2 ## m left clear on a pavement beside a mast
const MAIN_KINDS: Array[String] = ["trunk", "primary", "secondary"]
const HIGH: float = 7.2 ## m from the kerb up to the lamp
const ARM: float = 1.7 ## m the lamp hangs out over the road
const SHINING: int = 10 ## lamps that are real lights at a time
const SHINES: float = 22.0
const REACHES: float = 95.0 ## m from the camera within which one may be
const SHOWN: float = 380.0 ## m the masts are seen
const KINDS: Array[String] = ["trunk", "primary", "secondary", "tertiary", "unclassified", "residential"]
const WARM := Color(1.0, 0.70, 0.38)
const COOL := Color(0.86, 0.93, 1.0) ## the newer ones
const POOL: String = "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float gives_way = 80.0; // m within which the real lamp takes over
varying vec3 tone;
void vertex() {
	tone = INSTANCE_CUSTOM.rgb;
	float away = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
	tone *= smoothstep(gives_way * 0.75, gives_way, away) * (1.0 - smoothstep(420.0, 700.0, away));
}
void fragment() {
	float from = length(UV - 0.5) * 2.0;
	ALBEDO = tone * pow(max(1.0 - from, 0.0), 1.8) * 0.16;
}
"

var places: Array[Transform3D] = [] ## the foot of every mast, its arm towards -z
var _tones: PackedColorArray = []
var _lights: Array[SpotLight3D] = []
var _whose: PackedInt32Array = [] ## the mast each light is at, -1 for none
var _pools: MultiMeshInstance3D
var _heads: MultiMeshInstance3D
var _lamp := StandardMaterial3D.new()
var _since: float = 1.0
var _lit: bool = false


var _b_rings: Array[PackedVector2Array] = []
var _b_boxes: Array[Rect2] = []
var _b_grid: Dictionary = {} # Vector2i (16 m cell) -> Array[int]


func setup(map: CityMap) -> void:
	name = "StreetLights"
	_index_buildings(map)
	var taken: Dictionary = {} # cell of 22 m -> places in it, so that crossing streets do not crowd one corner
	var side: float = 1.0
	for street: Dictionary in map.streets():
		if not KINDS.has(String(street["kind"])) or bool(street["bridge"]):
			continue
		var cool: bool = MAIN_KINDS.has(String(street["kind"]))
		var line: Array = street["line"]
		var width: float = float(street["width"])
		var walk: float = float(street["walk"])
		var whole: float = 0.0
		for n: int in range(1, line.size()):
			whole += Vector2(line[n - 1][0], line[n - 1][1]).distance_to(Vector2(line[n][0], line[n][1]))
		# The map cuts its streets into many short pieces: each has at least the chance of one, in its middle.
		var masts: int = maxi(roundi(whole / APART), 1)
		var apart: float = whole / masts
		var due: float = apart * 0.5
		for n: int in range(1, line.size()):
			var a := Vector2(line[n - 1][0], line[n - 1][1])
			var b := Vector2(line[n][0], line[n][1])
			var long: float = a.distance_to(b)
			var along: Vector2 = (b - a) / maxf(long, 0.001)
			while due <= long:
				var middle: Vector2 = a + along * due
				due += apart
				var placed: Vector2 = _try_place(map, middle, along, side, width, walk, taken, APART * 0.62, cool)
				if placed.x < INF:
					side = -side
			due -= long
	_fill_main_gaps(map, taken)
	_build()


func _index_buildings(map: CityMap) -> void:
	_b_rings.clear()
	_b_boxes.clear()
	_b_grid.clear()
	var buildings: Array = map.buildings()
	for i: int in buildings.size():
		var ring: PackedVector2Array = []
		var box: Rect2
		for c: Array in buildings[i]["shape"]:
			var pt := Vector2(c[0], c[1])
			ring.append(pt)
			box = Rect2(pt, Vector2.ZERO) if ring.size() == 1 else box.expand(pt)
		_b_rings.append(ring)
		_b_boxes.append(box)
		var grown: Rect2 = box.grow(1.0)
		for cx: int in range(floori(grown.position.x / 16.0), floori(grown.end.x / 16.0) + 1):
			for cz: int in range(floori(grown.position.y / 16.0), floori(grown.end.y / 16.0) + 1):
				_b_grid.get_or_add(Vector2i(cx, cz), []).append(i)


func _in_building(at: Vector2, margin: float) -> bool:
	var cell := Vector2i(floori(at.x / 16.0), floori(at.y / 16.0))
	for i: int in _b_grid.get(cell, []):
		if not _b_boxes[i].grow(margin).has_point(at):
			continue
		var ring: PackedVector2Array = _b_rings[i]
		if Geometry2D.is_point_in_polygon(at, ring):
			return true
		for k: int in ring.size():
			if Geometry2D.get_closest_point_to_segment(at, ring[k], ring[(k + 1) % ring.size()]).distance_to(at) < margin:
				return true
	return false


func _pavement_ok(map: CityMap, at: Vector2, across: Vector2) -> bool:
	var spot := Vector3(at.x, 0.0, at.y)
	if not map.on_pavement(spot):
		return true
	# Probe both the street normal and its perpendicular so crossing-street pavements stay clear too.
	for axis: Vector2 in [across, across.orthogonal()]:
		var best: float = 0.0
		for dir: Vector2 in [axis, -axis]:
			var dist: float = MAST_RADIUS
			while dist < 6.0:
				var next_d: float = dist + 0.1
				var pt: Vector2 = at + dir * next_d
				var p3 := Vector3(pt.x, 0.0, pt.y)
				if map.road_clearance(p3) <= 0.0 or map.street_clearance(p3) >= 0.0 or _in_building(pt, 0.02):
					break
				dist = next_d
			best = maxf(best, maxf(dist - MAST_RADIUS, 0.0))
		if best < WALK_MIN + 0.15:
			return false
	return map.road_clearance(spot) - map.street_clearance(spot) >= WALK_MIN + MAST_RADIUS * 2.0 + 0.2


func _offsets(width: float, walk: float) -> PackedFloat32Array:
	if walk >= 1.65:
		return PackedFloat32Array([width * 0.5 + 0.25, width * 0.5 + walk + 0.28, width * 0.5 + walk + 0.55])
	if walk > 0.0:
		return PackedFloat32Array([width * 0.5 + walk + 0.28, width * 0.5 + walk + 0.55])
	return PackedFloat32Array([width * 0.5 + 0.35, width * 0.5 + 0.85, width * 0.5 + 1.4])


func _try_place(map: CityMap, middle: Vector2, along: Vector2, side: float, width: float, walk: float, taken: Dictionary, min_apart: float, cool: bool) -> Vector2:
	for way: float in [side, -side]:
		var across: Vector2 = along.orthogonal() * way
		for out: float in _offsets(width, walk):
			var at: Vector2 = middle + across * out
			if not _free(map, at, across, taken, min_apart):
				continue
			var foot := Vector3(at.x, 0.0, at.y)
			foot.y = map.height_at(map.global_transform * foot) - map.global_position.y
			places.append(Transform3D(Basis.looking_at(Vector3(-across.x, 0.0, -across.y)), foot))
			_tones.append(COOL if cool else WARM)
			return at
	return Vector2.INF


func _fill_main_gaps(map: CityMap, taken: Dictionary) -> void:
	for street: Dictionary in map.streets():
		if not MAIN_KINDS.has(String(street["kind"])) or bool(street["bridge"]):
			continue
		var line: Array = street["line"]
		var width: float = float(street["width"])
		var walk: float = float(street["walk"])
		var max_off: float = width * 0.5 + 4.5
		var seg_pts: Array[Vector2] = []
		var seg_cum := PackedFloat32Array()
		var cum: float = 0.0
		for i: int in line.size():
			var pt := Vector2(line[i][0], line[i][1])
			if i > 0:
				cum += seg_pts[-1].distance_to(pt)
			seg_pts.append(pt)
			seg_cum.append(cum)
		if cum < FILL_GAP:
			continue
		var marks := PackedFloat32Array()
		for i: int in range(1, seg_pts.size()):
			var a: Vector2 = seg_pts[i - 1]
			var b: Vector2 = seg_pts[i]
			if a.distance_to(b) < 0.01:
				continue
			var box := Rect2(a, Vector2.ZERO).expand(b).grow(max_off)
			for cx: int in range(floori(box.position.x / 22.0), floori(box.end.x / 22.0) + 1):
				for cz: int in range(floori(box.position.y / 22.0), floori(box.end.y / 22.0) + 1):
					for lp: Vector2 in taken.get(Vector2i(cx, cz), []):
						var cp: Vector2 = Geometry2D.get_closest_point_to_segment(lp, a, b)
						if cp.distance_to(lp) <= max_off:
							marks.append(seg_cum[i - 1] + a.distance_to(cp))
		marks.sort()
		var prev: float = 0.0
		var spans: Array[Vector2] = []
		for m: float in marks:
			if m - prev > FILL_GAP:
				spans.append(Vector2(prev, m))
			prev = m
		if cum - prev > FILL_GAP:
			spans.append(Vector2(prev, cum))
		for sp: Vector2 in spans:
			var count: int = maxi(ceili((sp.y - sp.x) / 48.0) - 1, 1)
			for k: int in count:
				var base_d: float = lerpf(sp.x, sp.y, float(k + 1) / float(count + 1))
				var placed: bool = false
				for nudge: float in [0.0, 4.0, -4.0, 8.0, -8.0, 12.0, -12.0]:
					var d: float = clampf(base_d + nudge, 1.0, maxf(cum - 1.0, 1.0))
					var info: Array = _sample_line(seg_pts, seg_cum, d)
					if _try_place(map, info[0], info[1], 1.0 if k % 2 == 0 else -1.0, width, walk, taken, 10.0, true).x < INF:
						placed = true
						break
				if not placed:
					continue


static func _sample_line(pts: Array[Vector2], cum: PackedFloat32Array, d: float) -> Array:
	for i: int in range(1, pts.size()):
		if d <= cum[i]:
			var l: float = maxf(cum[i] - cum[i - 1], 0.001)
			var t: float = clampf((d - cum[i - 1]) / l, 0.0, 1.0)
			return [pts[i - 1].lerp(pts[i], t), (pts[i] - pts[i - 1]) / l]
	var last_dir: Vector2 = (pts[-1] - pts[-2]).normalized() if pts.size() >= 2 else Vector2.RIGHT
	return [pts[-1], last_dir]


func light_up(on: bool) -> void:
	_lit = on
	if on:
		_since = 1.0
	_lamp.emission_enabled = on
	_pools.visible = on
	set_process(on)
	for light: SpotLight3D in _lights:
		light.visible = on and light.visible


func _free(map: CityMap, at: Vector2, across: Vector2, taken: Dictionary, min_apart: float) -> bool:
	if maxf(absf(at.x), absf(at.y)) > map.extent().x * 0.5 - 2.0:
		return false # the streets go on beyond the land
	var spot := Vector3(at.x, 0.0, at.y)
	if map.road_clearance(spot) < 0.15 or map.water_depth(map.global_transform * spot) > 0.0:
		return false
	if map.keep_clear().in_the_way(at, MAST_RADIUS):
		return false
	if _in_building(at, MAST_RADIUS + 0.08):
		return false
	if not _pavement_ok(map, at, across):
		return false
	var cell := Vector2i((at / 22.0).floor())
	for x: int in range(-1, 2):
		for z: int in range(-1, 2):
			for other: Vector2 in taken.get(cell + Vector2i(x, z), []):
				if other.distance_to(at) < min_apart:
					return false
	taken.get_or_add(cell, []).append(at)
	return true


func _build() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.42, 0.43, 0.43)
	steel.metallic = 0.6
	steel.roughness = 0.55
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tube(tool, Vector3.ZERO, Vector3.UP * HIGH, 0.085, 0.05)
	_tube(tool, Vector3.ZERO, Vector3.UP * 0.9, 0.12, 0.12)
	_tube(tool, Vector3.UP * (HIGH - 0.05), Vector3(0.0, HIGH + 0.22, -ARM), 0.04, 0.035)
	var hood := BoxMesh.new()
	hood.size = Vector3(0.24, 0.09, 0.62)
	tool.append_from(hood, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, HIGH + 0.24, -ARM - 0.2)))
	tool.set_material(steel)
	add_child(_many("Masts", tool.commit(), true, SHOWN))
	var glass := BoxMesh.new()
	glass.size = Vector3(0.19, 0.03, 0.46)
	_lamp.albedo_color = Color(0.8, 0.8, 0.78)
	_lamp.vertex_color_use_as_albedo = true
	_lamp.emission = Color.WHITE
	_lamp.emission_energy_multiplier = 6.0
	_lamp.emission_enabled = false
	var bulb := SurfaceTool.new()
	bulb.append_from(glass, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, HIGH + 0.185, -ARM - 0.2)))
	bulb.set_material(_lamp)
	_heads = _many("Lamps", bulb.commit(), false, 1400.0)
	add_child(_heads)
	var shader := Shader.new()
	shader.code = POOL
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.render_priority = 1
	var disc := PlaneMesh.new()
	disc.size = Vector2(26.0, 26.0)
	disc.material = paint
	_pools = _many("Pools", disc, false, 700.0, Vector3(0.0, 0.22, -ARM - 0.2))
	add_child(_pools)
	for n: int in SHINING:
		var light := SpotLight3D.new()
		light.name = "Shines%d" % n
		light.spot_range = 24.0
		light.spot_angle = 74.0
		light.spot_attenuation = 1.1
		light.spot_angle_attenuation = 0.55
		light.light_specular = 0.6
		light.visible = false
		add_child(light)
		_lights.append(light)
		_whose.append(-1)
	# Something to run into.
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	body.collision_mask = 0
	var round_ := CylinderShape3D.new()
	round_.radius = 0.11
	round_.height = 4.0
	for place: Transform3D in places:
		var collider := CollisionShape3D.new()
		collider.shape = round_
		collider.position = place.origin + Vector3.UP * 2.0
		body.add_child(collider)
	add_child(body)
	light_up(false)


func _many(title: String, mesh: Mesh, shadows: bool, seen: float, off: Vector3 = Vector3.ZERO) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = title == "Pools"
	many.use_colors = title == "Lamps"
	many.mesh = mesh
	many.instance_count = places.size()
	for n: int in places.size():
		many.set_instance_transform(n, places[n].translated_local(off))
		if many.use_custom_data:
			many.set_instance_custom_data(n, _tones[n].srgb_to_linear())
		if many.use_colors:
			many.set_instance_color(n, _tones[n])
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = many
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _tube(tool: SurfaceTool, from: Vector3, to: Vector3, thick: float, thin: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = thick
	mesh.top_radius = thin
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 8
	mesh.rings = 0
	var up: Vector3 = (to - from).normalized()
	var side: Vector3 = up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	tool.append_from(mesh, 0, Transform3D(Basis(side, up, side.cross(up)), (from + to) * 0.5))


## The real lights go to the masts nearest to the camera, and fade in and out at the edge of their reach.
func _process(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or places.is_empty():
		return
	var eye: Vector3 = to_local(camera.global_position) - camera.global_basis.z * 22.0
	_since += delta
	if _since > 0.2:
		_since = 0.0
		_choose(eye)
	for n: int in _lights.size():
		var mast: int = _whose[n]
		if mast < 0:
			continue
		var away: float = places[mast].origin.distance_to(eye)
		_lights[n].light_energy = SHINES * (1.0 - smoothstep(REACHES * 0.7, REACHES, away))


func _choose(eye: Vector3) -> void:
	var near: Array[Vector2] = [] # distance, mast
	for n: int in places.size():
		var away: float = places[n].origin.distance_squared_to(eye)
		if away < REACHES * REACHES:
			near.append(Vector2(away, n))
	near.sort()
	var wanted: Dictionary = {}
	for n: int in mini(near.size(), SHINING):
		wanted[int(near[n].y)] = true
	var idle: Array[int] = []
	for n: int in _lights.size():
		if wanted.has(_whose[n]):
			wanted.erase(_whose[n])
		else:
			idle.append(n)
	for mast: int in wanted:
		var n: int = idle.pop_back()
		_whose[n] = mast
		_lights[n].transform = places[mast].translated_local(Vector3(0.0, HIGH + 0.1, -ARM - 0.2)) * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
		_lights[n].light_color = _tones[mast]
		_lights[n].visible = true
	for n: int in idle:
		_whose[n] = -1
		_lights[n].visible = false
