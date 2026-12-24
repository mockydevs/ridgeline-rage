class_name BeastModel
extends Node3D
## A hippo or a Nile crocodile as it is met in the lake: made from rings along the body, painted by
## vertex. The jaw opens; a crocodile's tail swings. Faces -z, the water line at y = 0.

## Rings from nose to tail: z, y of the middle, half width, half height.
const HIPPO: Array[Array] = [
	[-2.02, -0.10, 0.02, 0.02], [-2.00, -0.08, 0.25, 0.16], [-1.86, -0.06, 0.33, 0.22], [-1.66, -0.03, 0.29, 0.21],
	[-1.42, 0.02, 0.23, 0.21], [-1.20, 0.04, 0.27, 0.27], [-0.98, -0.02, 0.33, 0.34], [-0.70, -0.14, 0.45, 0.45],
	[-0.30, -0.26, 0.60, 0.58], [0.20, -0.30, 0.68, 0.64], [0.75, -0.30, 0.70, 0.65], [1.20, -0.30, 0.62, 0.60],
	[1.50, -0.32, 0.42, 0.46], [1.66, -0.32, 0.16, 0.24], [1.72, -0.30, 0.02, 0.02]]
const CROCODILE: Array[Array] = [
	[-2.05, -0.02, 0.02, 0.01], [-2.03, -0.02, 0.09, 0.04], [-1.92, -0.01, 0.11, 0.05], [-1.62, -0.01, 0.10, 0.05],
	[-1.40, 0.00, 0.14, 0.07], [-1.22, 0.02, 0.20, 0.11], [-1.00, 0.00, 0.21, 0.13], [-0.80, -0.03, 0.20, 0.14],
	[-0.40, -0.05, 0.31, 0.18], [0.10, -0.06, 0.36, 0.20], [0.55, -0.06, 0.30, 0.18], [0.85, -0.05, 0.19, 0.15]]
const TAIL: Array[Array] = [
	[0.80, -0.05, 0.20, 0.15], [1.20, -0.05, 0.14, 0.14], [1.60, -0.04, 0.09, 0.13], [2.00, -0.03, 0.05, 0.11],
	[2.35, -0.02, 0.03, 0.08], [2.55, -0.02, 0.01, 0.02]]
const ROUND: int = 28
const FINER: int = 4 ## rings between two of those above

static var _grains: Dictionary = {}

var kind: StringName
var jaw: Node3D
var tail: Node3D
var _swim: float = 0.0


func build(p_kind: StringName) -> void:
	kind = p_kind
	var hippo: bool = kind == &"hippo"
	var hide := StandardMaterial3D.new()
	hide.vertex_color_use_as_albedo = true
	hide.vertex_color_is_srgb = true
	hide.roughness = 0.38 if hippo else 0.5
	hide.metallic_specular = 0.5 if hippo else 0.3
	_grain(hide, hippo)
	hide.cull_mode = BaseMaterial3D.CULL_DISABLED
	var top: Color = Color(0.27, 0.21, 0.21) if hippo else Color(0.20, 0.21, 0.13)
	var under: Color = Color(0.55, 0.38, 0.35) if hippo else Color(0.55, 0.52, 0.36)
	var tool := _tool()
	_rings(tool, HIPPO if hippo else CROCODILE, top, under)
	if hippo:
		for side: float in [-1.0, 1.0]:
			_ball(tool, Vector3(side * 0.19, 0.27, -1.28), Vector3(0.075, 0.075, 0.085), top * 1.1)
			_ball(tool, Vector3(side * 0.225, 0.29, -1.32), Vector3(0.035, 0.035, 0.035), Color(0.03, 0.02, 0.02))
			_ball(tool, Vector3(side * 0.20, 0.29, -1.02), Vector3(0.050, 0.085, 0.028), top * 1.25)
			_ball(tool, Vector3(side * 0.205, 0.295, -1.043), Vector3(0.030, 0.055, 0.015), under)
			_ball(tool, Vector3(side * 0.14, 0.15, -1.88), Vector3(0.05, 0.04, 0.06), top * 0.6)
	else:
		for side: float in [-1.0, 1.0]:
			_ball(tool, Vector3(side * 0.095, 0.12, -1.20), Vector3(0.05, 0.05, 0.07), top * 1.15)
			_ball(tool, Vector3(side * 0.12, 0.135, -1.22), Vector3(0.026, 0.028, 0.03), Color(0.65, 0.55, 0.10))
			_ball(tool, Vector3(side * 0.05, 0.035, -1.95), Vector3(0.028, 0.022, 0.035), top * 0.8)
			# Two rows of scales along the back, and teeth outside the lips.
			for i: int in 11:
				_spike(tool, Vector3(side * 0.10, 0.10 + 0.035 * sin(PI * i / 11.0), -0.62 + i * 0.14), 0.05, 0.055, top * 0.75)
			for i: int in 9:
				_spike(tool, Vector3(side * (0.095 + 0.004 * i), -0.03, -1.95 + i * 0.08), 0.016, -0.04, Color(0.85, 0.82, 0.70))
	_part(self, tool, hide)
	jaw = Node3D.new()
	jaw.position = Vector3(0.0, -0.10, -1.20) if hippo else Vector3(0.0, -0.05, -1.18)
	add_child(jaw)
	var chin := _tool()
	if hippo:
		_rings(chin, [[-0.78, -0.10, 0.02, 0.02], [-0.76, -0.10, 0.22, 0.08], [-0.55, -0.12, 0.29, 0.11], [-0.25, -0.12, 0.23, 0.12],
				[0.0, -0.10, 0.18, 0.10], [0.05, -0.10, 0.02, 0.02]], Color(0.62, 0.33, 0.32), under)
		for side: float in [-1.0, 1.0]:
			_spike(chin, Vector3(side * 0.17, -0.05, -0.66), 0.04, 0.22, Color(0.86, 0.82, 0.68))
			_spike(chin, Vector3(side * 0.06, -0.05, -0.70), 0.03, 0.14, Color(0.86, 0.82, 0.68))
	else:
		_rings(chin, [[-0.84, -0.03, 0.01, 0.01], [-0.82, -0.03, 0.075, 0.025], [-0.45, -0.03, 0.085, 0.03], [-0.1, -0.03, 0.15, 0.05],
				[0.1, -0.03, 0.17, 0.06]], Color(0.66, 0.50, 0.38), under)
		for side: float in [-1.0, 1.0]:
			for i: int in 8:
				_spike(chin, Vector3(side * 0.07, -0.01, -0.78 + i * 0.09), 0.016, 0.045, Color(0.85, 0.82, 0.70))
	_part(jaw, chin, hide)
	if not hippo:
		tail = Node3D.new()
		tail.position.z = 0.8
		add_child(tail)
		var back := _tool()
		var moved: Array = TAIL.map(func(ring: Array) -> Array: return [ring[0] - 0.8, ring[1], ring[2], ring[3]])
		_rings(back, moved, top, under)
		for i: int in 12:
			_spike(back, Vector3(0.0, 0.10 - 0.004 * i, 0.05 + i * 0.13), 0.05, 0.085, top * 0.75)
		_part(tail, back, hide)


## open: 0 to 1; speed in m/s, for the tail.
func move(delta: float, open: float, speed: float) -> void:
	jaw.rotation.x = -open * (1.15 if kind == &"hippo" else 0.65)
	if tail != null:
		_swim += delta * (1.5 + speed * 2.2)
		tail.rotation.y = sin(_swim) * minf(0.12 + speed * 0.09, 0.55)


static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _part(to: Node3D, tool: SurfaceTool, material: Material) -> void:
	tool.index()
	tool.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.mesh = tool.commit()
	mesh.material_override = material
	to.add_child(mesh)


## Folds for a hippo, scales for a crocodile, laid on from all sides.
static func _grain(hide: StandardMaterial3D, hippo: bool) -> void:
	var key: String = "hippo" if hippo else "crocodile"
	if not _grains.has(key):
		var noise := FastNoiseLite.new()
		noise.seed = 5
		if hippo:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
			noise.frequency = 0.012
		else:
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			noise.cellular_jitter = 0.55
			noise.frequency = 0.05
			noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		var bumps := NoiseTexture2D.new()
		bumps.noise = noise
		bumps.seamless = true
		bumps.as_normal_map = true
		bumps.bump_strength = 5.0 if hippo else 9.0
		var tones := NoiseTexture2D.new()
		tones.noise = noise
		tones.seamless = true
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.72, 0.68, 0.66) if hippo else Color(0.45, 0.45, 0.42))
		ramp.set_color(1, Color(1.12, 1.08, 1.06) if hippo else Color(1.25, 1.22, 1.1))
		tones.color_ramp = ramp
		_grains[key] = [bumps, tones]
	hide.uv1_triplanar = true
	hide.uv1_scale = Vector3.ONE * (0.9 if hippo else 1.5)
	hide.normal_enabled = true
	hide.normal_texture = _grains[key][0]
	hide.normal_scale = 0.8
	hide.albedo_texture = _grains[key][1]


## The rings with more between them, on a smooth line.
static func _finer(rings: Array) -> Array:
	var result: Array = []
	for i: int in rings.size() - 1:
		for n: int in FINER:
			var ring: Array = []
			for k: int in 4:
				var value: float = cubic_interpolate(rings[i][k], rings[i + 1][k], rings[maxi(i - 1, 0)][k], rings[mini(i + 2, rings.size() - 1)][k], float(n) / FINER)
				ring.append(value if k < 2 else maxf(value, 0.005))
			result.append(ring)
	result.append(rings[-1])
	return result


static func _rings(tool: SurfaceTool, rings: Array, top: Color, under: Color) -> void:
	rings = _finer(rings)
	tool.set_smooth_group(0)
	for i: int in rings.size() - 1:
		for k: int in ROUND:
			var corners: Array[Vector3] = []
			var colours: Array[Color] = []
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var ring: Array = rings[i + pick.x]
				var a: float = (k + pick.y) % ROUND * TAU / ROUND
				corners.append(Vector3(sin(a) * float(ring[2]), float(ring[1]) + cos(a) * float(ring[3]), ring[0]))
				colours.append(under.lerp(top, smoothstep(-0.55, 0.15, cos(a))))
			for n: int in [0, 1, 2, 0, 2, 3]:
				tool.set_color(colours[n])
				tool.add_vertex(corners[n])


static func _ball(tool: SurfaceTool, at: Vector3, size: Vector3, colour: Color) -> void:
	var rings: Array = []
	for i: int in 7:
		var a: float = PI * i / 6.0
		rings.append([at.z - cos(a) * size.z, sin(a)])
	for i: int in 6:
		for k: int in 8:
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var a: float = (k + pick.y) * TAU / 8.0
				var ring: Array = rings[i + pick.x]
				tool.set_color(colour)
				tool.add_vertex(Vector3(at.x + sin(a) * size.x * float(ring[1]), at.y + cos(a) * size.y * float(ring[1]), ring[0]))


static func _spike(tool: SurfaceTool, at: Vector3, wide: float, high: float, colour: Color) -> void:
	var tip: Vector3 = at + Vector3(0.0, high, 0.0)
	var base: Array[Vector3] = [at + Vector3(-wide * 0.4, 0, -wide), at + Vector3(wide * 0.4, 0, -wide), at + Vector3(wide * 0.4, 0, wide), at + Vector3(-wide * 0.4, 0, wide)]
	for i: int in 4:
		for corner: Vector3 in [base[i], base[(i + 1) % 4], tip]:
			tool.set_color(colour)
			tool.add_vertex(corner)
