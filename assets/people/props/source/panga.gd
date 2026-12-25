extends SceneTree
## Makes assets/people/props/panga.glb, the long farm knife, from nothing but the code here:
##   godot --headless --path . --script assets/people/props/source/panga.gd
## The middle of the grip is at the origin, the blade points along +Y and cuts towards -Z.

const NAME: String = "panga.glb" ## in the folder over this one
const SIZE: int = 512
## Along the blade: how far up, where its back is, where its edge is, in m.
const BLADE: Array[Vector3] = [Vector3(0.060, 0.013, -0.013), Vector3(0.10, 0.015, -0.017), Vector3(0.18, 0.017, -0.022), Vector3(0.28, 0.019, -0.030),
	Vector3(0.38, 0.020, -0.040), Vector3(0.45, 0.017, -0.046), Vector3(0.49, 0.006, -0.045), Vector3(0.512, -0.012, -0.038), Vector3(0.520, -0.026, -0.030)]
const STEPS: int = 5 ## pieces between two of them
const THICK: float = 0.0032 ## m, at the back
const GROUND: float = 0.007 ## m, the part that is sharpened
## Along the handle: how far up, half as thick, half as deep.
const GRIP: Array[Vector3] = [Vector3(-0.072, 0.0105, 0.015), Vector3(-0.066, 0.0135, 0.0205), Vector3(-0.050, 0.0125, 0.0185), Vector3(-0.020, 0.0110, 0.0145), Vector3(0.010, 0.0120, 0.0160),
	Vector3(0.040, 0.0112, 0.0145), Vector3(0.066, 0.0105, 0.0155), Vector3(0.070, 0.0085, 0.0135)]
const ROUND: int = 14

var _tool := SurfaceTool.new()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blade()
	_grip()
	for up: float in [-0.045, 0.0, 0.045]:
		for side: float in [-1.0, 1.0]:
			_rivet(up, side)
	_tool.generate_normals()
	_tool.index()
	_tool.generate_tangents()
	var mesh: ArrayMesh = _tool.commit()
	mesh.surface_set_material(0, _look())
	var shown := MeshInstance3D.new()
	shown.name = "Panga"
	shown.mesh = mesh
	var top := Node3D.new()
	top.name = "PangaScene"
	top.add_child(shown)
	shown.owner = top
	var out := GLTFDocument.new()
	var state := GLTFState.new()
	out.append_from_scene(top, state)
	print("triangles %d, box %s, saved %d" % [mesh.surface_get_array_index_len(0) / 3, mesh.get_aabb(), out.write_to_filesystem(state, (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join(NAME))])
	top.free()
	quit()


static func _between(line: Array[Vector3], at: float) -> Vector3:
	var n: int = clampi(int(at), 0, line.size() - 2)
	return line[n].cubic_interpolate(line[n + 1], line[maxi(n - 1, 0)], line[mini(n + 2, line.size() - 1)], at - n)


## Corners in the order they are seen from outside; `out` says which way that is.
func _face(corners: Array[Vector3], marks: Array[Vector2], out: Vector3, group: int) -> void:
	_tool.set_smooth_group(group)
	for n: int in range(1, corners.size() - 1):
		var order: Array[int] = [0, n, n + 1]
		if (corners[n] - corners[0]).cross(corners[n + 1] - corners[0]).dot(out) > 0.0:
			order = [0, n + 1, n]
		for i: int in order:
			_tool.set_uv(marks[i])
			_tool.add_vertex(corners[i])


## The left half of the picture is steel: up the blade from the bottom, the edge on its left.
static func _steel(up: float, z: float) -> Vector2:
	return Vector2(clampf((z + 0.050) / 0.075, 0.0, 1.0) * 0.48 + 0.01, 1.0 - clampf((up - 0.05) / 0.48, 0.0, 1.0) * 0.98 - 0.01)


func _blade() -> void:
	var count: int = (BLADE.size() - 1) * STEPS
	for n: int in count:
		var a: Vector3 = _between(BLADE, float(n) / STEPS)
		var b: Vector3 = _between(BLADE, float(n + 1) / STEPS)
		for side: float in [-1.0, 1.0]:
			# From the back to where the grinding begins, and from there to the edge.
			var rows: Array = []
			for s: Vector3 in [a, b]:
				var ground: float = minf(s.z + GROUND, lerpf(s.y, s.z, 0.5))
				var half: float = THICK * 0.5 * (1.0 - 0.35 * (s.x - 0.06) / 0.46)
				rows.append([Vector3(side * half, s.x, s.y), Vector3(side * half * 0.8, s.x, ground), Vector3(0.0, s.x, s.z)])
			for part: int in 2:
				var ring: Array[Vector3] = [rows[0][part], rows[1][part], rows[1][part + 1], rows[0][part + 1]]
				var marks: Array[Vector2] = []
				for p: Vector3 in ring:
					marks.append(_steel(p.y, p.z))
				_face(ring, marks, Vector3(side, 0.0, 0.0), 1 + part)
		var half_a: float = THICK * 0.5 * (1.0 - 0.35 * (a.x - 0.06) / 0.46)
		var half_b: float = THICK * 0.5 * (1.0 - 0.35 * (b.x - 0.06) / 0.46)
		var back: Array[Vector3] = [Vector3(-half_a, a.x, a.y), Vector3(-half_b, b.x, b.y), Vector3(half_b, b.x, b.y), Vector3(half_a, a.x, a.y)]
		var worn: Array[Vector2] = [_steel(a.x, a.y), _steel(b.x, b.y), _steel(b.x, b.y), _steel(a.x, a.y)]
		_face(back, worn, Vector3(0.0, (a.y - b.y) / maxf(b.x - a.x, 0.001), 1.0), 3)
	var tip: Vector3 = BLADE[-1]
	var half: float = THICK * 0.5 * 0.65
	_face([Vector3(-half, tip.x, tip.y), Vector3(half, tip.x, tip.y), Vector3(0.0, tip.x, tip.z)], [_steel(tip.x, tip.y), _steel(tip.x, tip.y), _steel(tip.x, tip.z)], Vector3.UP, 3)


## A rounded box, thicker where the palm lies and at the end, so that it does not slip away.
static func _round(s: Vector3, n: int) -> Vector3:
	var angle: float = TAU * n / ROUND
	return Vector3(signf(cos(angle)) * pow(absf(cos(angle)), 0.75) * s.y, s.x, signf(sin(angle)) * pow(absf(sin(angle)), 0.75) * s.z)


func _grip() -> void:
	var count: int = (GRIP.size() - 1) * 2
	for level: int in count:
		var a: Vector3 = _between(GRIP, level * 0.5)
		var b: Vector3 = _between(GRIP, (level + 1) * 0.5)
		for n: int in ROUND:
			var ring: Array[Vector3] = [_round(a, n), _round(b, n), _round(b, n + 1), _round(a, n + 1)]
			var marks: Array[Vector2] = []
			for k: int in 4:
				marks.append(Vector2(0.52 + 0.46 * (n + int(k > 1)) / float(ROUND), 0.99 - 0.80 * (ring[k].y + 0.072) / 0.142))
			_face(ring, marks, (ring[0] + ring[2]) * Vector3(1.0, 0.0, 1.0), 4)
	for end: Array in [[GRIP[0], Vector3.DOWN], [GRIP[-1], Vector3.UP]]:
		var ring: Array[Vector3] = []
		var marks: Array[Vector2] = []
		for n: int in ROUND:
			ring.append(_round(end[0], n))
			marks.append(Vector2(0.75 + ring[n].x * 6.0, 0.10 + ring[n].z * 3.0))
		_face(ring, marks, end[1], 5)


func _rivet(up: float, side: float) -> void:
	var out: float = _between(GRIP, 3.5).y + 0.0016
	var middle := Vector3(side * out, up, 0.0)
	var ring: Array[Vector3] = []
	var low: Array[Vector3] = []
	var marks: Array[Vector2] = []
	for n: int in 8:
		var angle: float = TAU * n / 8.0
		ring.append(middle + Vector3(0.0, cos(angle), sin(angle)) * 0.0032)
		low.append(middle + Vector3(-side * 0.004, cos(angle) * 0.0042, sin(angle) * 0.0042))
		marks.append(Vector2(0.30, 0.5) + Vector2(cos(angle), sin(angle)) * 0.02)
	_face(ring, marks, Vector3(side, 0.0, 0.0), 6)
	for n: int in 8:
		var m: int = (n + 1) % 8
		_face([ring[n], ring[m], low[m], low[n]], [marks[n], marks[m], marks[m], marks[n]], ring[n] + ring[m] - middle * 2.0, 6)


## Worn steel with a bright edge and spots of rust; dark wood with its grain, darker where hands were.
static func _look() -> StandardMaterial3D:
	var colour := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var shine := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8) # roughness in green, metal in blue
	var noise := FastNoiseLite.new()
	noise.seed = 12
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var fine := FastNoiseLite.new()
	fine.seed = 5
	fine.frequency = 0.05
	for y: int in SIZE:
		for x: int in SIZE:
			var rough: float
			var metal: float
			var paint: Color
			if x < SIZE / 2:
				var z: float = (float(x) / SIZE - 0.01) / 0.48 * 0.075 - 0.050
				var up: float = (0.99 - float(y) / SIZE) / 0.98 * 0.48 + 0.05
				var edge: float = 0.0
				for n: int in BLADE.size() - 1:
					if up >= BLADE[n].x and up <= BLADE[n + 1].x:
						edge = lerpf(BLADE[n].z, BLADE[n + 1].z, (up - BLADE[n].x) / (BLADE[n + 1].x - BLADE[n].x))
				var sharp: float = 1.0 - smoothstep(0.004, 0.008, z - edge + 0.0015 * fine.get_noise_2d(0.0, y))
				# Scratches run along the edge, from the stone it is sharpened with.
				var worn: float = noise.get_noise_2d(x * 1.5, y)
				var scratch: float = fine.get_noise_2d(x * 9.0, y * 0.35)
				var rust: float = smoothstep(0.12, 0.62, scratch * 0.10 + noise.get_noise_2d(x + 700.0, y + 90.0)) * (1.0 - sharp)
				paint = Color(0.44, 0.44, 0.45).lerp(Color(0.31, 0.30, 0.29), clampf(0.5 + worn * 1.3, 0.0, 1.0)) * (1.0 + scratch * 0.18)
				paint = paint.lerp(Color(0.70, 0.71, 0.73), sharp).lerp(Color(0.27, 0.13, 0.065), rust * 0.6)
				rough = lerpf(lerpf(0.52 + worn * 0.2, 0.25, sharp), 0.85, rust)
				metal = 1.0 - rust * 0.8
			else:
				var grain: float = noise.get_noise_2d(x * 7.0, y * 0.5)
				var hands: float = noise.get_noise_2d(x * 0.8 + 300.0, y * 0.8)
				paint = Color(0.30, 0.17, 0.085).lerp(Color(0.15, 0.08, 0.04), clampf(0.45 + grain * 1.6 + hands * 0.5, 0.0, 1.0))
				rough = 0.62 + grain * 0.15
				metal = 0.0
			colour.set_pixel(x, y, paint)
			shine.set_pixel(x, y, Color(1.0, clampf(rough, 0.05, 1.0), clampf(metal, 0.0, 1.0)))
	var look := StandardMaterial3D.new()
	look.resource_name = "panga"
	look.albedo_texture = ImageTexture.create_from_image(colour)
	var both: ImageTexture = ImageTexture.create_from_image(shine)
	look.roughness_texture = both
	look.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	look.metallic_texture = both
	look.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	look.metallic = 1.0
	look.roughness = 1.0
	return look
