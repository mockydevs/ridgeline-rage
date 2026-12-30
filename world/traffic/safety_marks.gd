class_name SafetyMarks
extends RefCounted
## The red and yellow boards at the back of lorries and trailers and the tape along their sides, as
## Kenya asks of them. They throw a headlight back to where it comes from, as the real ones do, and
## do not glow by themselves. A matatu has the broken yellow band of public transport. One mesh for each kind, laid over its model.

const RED := Color(0.62, 0.012, 0.012) ## linear
const YELLOW := Color(0.85, 0.48, 0.015)
const WHITE := Color(0.75, 0.75, 0.72)
const STRIPE: float = 0.16 ## m, along the board
const TAPE: float = 0.055 ## m high
const DASH: float = 0.45 ## m of tape, and half as much bare
const BAND: float = 0.15 ## m: a matatu's yellow band, by law
const SEEN_TO: float = 220.0 ## m

## kind -> back: [z, middle height, height, half width], side: [x, height, from z, to z] or nothing.
## Measured on the models; each lies a finger's breadth proud of what it is stuck to.
const TABLE: Dictionary = {
	&"trailer_box": {"back": [2.615, 0.60, 0.20, 1.05], "side": [1.265, 1.40, -9.6, 2.5]},
	&"trailer_cold": {"back": [2.615, 0.60, 0.20, 1.05], "side": [1.265, 1.39, -9.4, 2.5]},
	&"trailer_curtain": {"back": [2.615, 0.60, 0.20, 1.05], "side": [1.265, 1.40, -9.6, 2.5]},
	&"trailer_flat": {"back": [2.615, 0.60, 0.20, 1.05], "side": [1.265, 1.30, -9.6, 2.5]},
	&"trailer_covered": {"back": [2.615, 0.60, 0.20, 1.05], "side": [1.265, 1.30, -9.6, 2.5]},
	&"trailer_tank": {"back": [2.615, 0.60, 0.20, 1.05], "side": []},
	&"box_truck": {"back": [3.61, 1.36, 0.16, 1.12], "side": [1.255, 1.20, -0.8, 3.5]},
	&"box_truck_beba": {"back": [3.61, 1.36, 0.16, 1.12], "side": [1.255, 1.20, -0.8, 3.5]},
	&"box_truck_rift": {"back": [3.61, 1.36, 0.16, 1.12], "side": [1.255, 1.20, -0.8, 3.5]},
	&"tipper": {"back": [4.56, 1.52, 0.18, 0.95], "side": [1.215, 1.50, -0.6, 4.2]},
}
## A matatu's band: the middle height on the sides, between the wheels under the lettering, the side as [z, x] from front to back, and the
## pieces at the back as [from x, to x, z], between the number plate and the lamps.
const BANDS: Dictionary = {
	&"matatu_new": {"height": 0.64, "side": [[-1.32, 0.985], [-0.57, 0.985], [0.51, 0.982], [1.36, 0.978]],
			"back_height": 1.03, "back": [[0.33, 0.57, 2.66]]},
}
const SHADER: String = "
shader_type spatial;
render_mode cull_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
}
void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// Back to the lamp it came from: bright only for an eye close beside that lamp.
	float back = LIGHT_IS_DIRECTIONAL ? 0.0 : pow(clamp(dot(VIEW, LIGHT), 0.0, 1.0), 60.0);
	DIFFUSE_LIGHT += facing * ATTENUATION * LIGHT_COLOR * (1.0 / PI + back * 3.0);
}
"

static var _meshes: Dictionary = {}
static var _material: ShaderMaterial


## The marks of a kind, or null for one that carries none.
static func of(id: StringName) -> MeshInstance3D:
	if not TABLE.has(id) and not BANDS.has(id):
		return null
	if not _meshes.has(id):
		_meshes[id] = _build(TABLE[id]) if TABLE.has(id) else _band(BANDS[id])
	var node := MeshInstance3D.new()
	node.name = "Marks"
	node.mesh = _meshes[id]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = SEEN_TO
	return node


static func _look() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = Shader.new()
		_material.shader.code = SHADER
	return _material


static func _band(row: Dictionary) -> ArrayMesh:
	var into := SurfaceTool.new()
	into.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line := Curve2D.new() # z along x, how far out along y
	for point: Array in row["side"]:
		line.add_point(Vector2(point[0], point[1]))
	var low: float = row["height"] - BAND * 0.5
	for side: float in [-1.0, 1.0]:
		var s: float = 0.1
		while s + DASH <= line.get_baked_length() - 0.1:
			# In short pieces, so that it lies along the curve of the side.
			for k: int in 3:
				var a: Vector2 = line.sample_baked(s + DASH * k / 3.0)
				var b: Vector2 = line.sample_baked(s + DASH * (k + 1) / 3.0)
				_fan(into, PackedVector3Array([Vector3(a.y * side, low, a.x), Vector3(b.y * side, low, b.x),
						Vector3(b.y * side, low + BAND, b.x), Vector3(a.y * side, low + BAND, a.x)]), Vector3.RIGHT * side, YELLOW)
			s += DASH * 1.5
		var foot: float = row["back_height"] - BAND * 0.5
		for piece: Array in row["back"]:
			_fan(into, PackedVector3Array([Vector3(piece[0] * side, foot, piece[2]), Vector3(piece[1] * side, foot, piece[2]),
					Vector3(piece[1] * side, foot + BAND, piece[2]), Vector3(piece[0] * side, foot + BAND, piece[2])]), Vector3.BACK, YELLOW)
	into.set_material(_look())
	return into.commit()


static func _build(row: Dictionary) -> ArrayMesh:
	var into := SurfaceTool.new()
	into.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back: Array = row["back"]
	var high: float = back[2]
	for side: float in [-1.0, 1.0]:
		# Stripes that fall away to the outside, tiled so that none lies over another.
		var end := PackedVector2Array([Vector2(0, 0), Vector2(back[3], 0), Vector2(back[3], high), Vector2(0, high)])
		for i: int in ceili((back[3] + high) / STRIPE):
			var x: float = i * STRIPE
			var stripe := PackedVector2Array([Vector2(x, 0), Vector2(x + STRIPE, 0), Vector2(x + STRIPE - high, high), Vector2(x - high, high)])
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(stripe, end):
				var corners := PackedVector3Array()
				for p: Vector2 in piece:
					corners.append(Vector3(p.x * side, back[1] - high * 0.5 + p.y, back[0]))
				_fan(into, corners, Vector3.BACK, RED if i % 2 == 0 else YELLOW)
	var tape: Array = row["side"]
	if not tape.is_empty():
		for side: float in [-1.0, 1.0]:
			var z: float = tape[2]
			while z + DASH <= tape[3]:
				var corners := PackedVector3Array()
				for p: Vector2 in [Vector2(z, 0), Vector2(z + DASH, 0), Vector2(z + DASH, TAPE), Vector2(z, TAPE)]:
					corners.append(Vector3(tape[0] * side, tape[1] - TAPE * 0.5 + p.y, p.x))
				_fan(into, corners, Vector3.RIGHT * side, WHITE)
				z += DASH * 1.5
	into.set_material(_look())
	return into.commit()


static func _fan(into: SurfaceTool, corners: PackedVector3Array, normal: Vector3, colour: Color) -> void:
	for i: int in range(1, corners.size() - 1):
		for corner: Vector3 in [corners[0], corners[i], corners[i + 1]]:
			into.set_normal(normal)
			into.set_color(colour)
			into.add_vertex(corner)
