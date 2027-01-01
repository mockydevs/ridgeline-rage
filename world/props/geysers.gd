class_name Geysers
extends Node3D
## Hot springs that spout: boiling water out of a mound of white sinter, in bursts of its own time, under a veil of steam.
## Told where by "geysers" in place.json: [x, z, m that the water jumps].

const MOUND: float = 1.5 ## m round for every metre of water
const LEAST: float = 2.4 ## m round the smallest
const BARE: float = 2.2 ## times as far round the mound nothing grows
const SHEETS: int = 3 ## crossing in the middle of a jet
const TO: float = 420.0 ## m off at which the water is no longer drawn
const RIM := Color(0.93, 0.91, 0.86)
const OCHRE := Color(0.74, 0.57, 0.34)
const CRUST := Color(0.80, 0.75, 0.66)
const ALGAE := Color(0.34, 0.37, 0.22)

static var _water: ShaderMaterial
static var _stone: ShaderMaterial


static func put_on(region: Node3D, springs: Array, ground: Callable) -> Geysers:
	if springs.is_empty():
		return null
	if _water == null:
		_water = ShaderMaterial.new()
		_water.shader = load("res://world/props/geyser.gdshader")
		_stone = ShaderMaterial.new()
		_stone.shader = load("res://world/props/sinter.gdshader")
		_stone.set_shader_parameter(&"grain", load("res://world/mai_mahiu/textures/gravel_albedo.webp"))
	var made := Geysers.new()
	made.name = "Geysers"
	var middle := Vector3(springs[0][0], 0.0, springs[0][1])
	middle.y = float(ground.call(middle))
	made.position = middle
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _jet()
	many.instance_count = springs.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var random := RandomNumberGenerator.new()
	var steam: Array = []
	for n: int in springs.size():
		var spring: Array = springs[n]
		random.seed = hash(Vector2(spring[0], spring[1]))
		var high: float = spring[2]
		_mound(st, Vector2(spring[0], spring[1]), mound_radius(high), ground, middle, random)
		var foot := Vector3(spring[0], 0.0, spring[1])
		foot.y = float(ground.call(foot)) + _rise(high) * 0.7
		many.set_instance_transform(n, Transform3D(Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3(high * 0.55 + 0.3, high, high * 0.55 + 0.3)), foot - middle))
		steam.append([spring[0], spring[1], 5.0 + high * 3.5])
	var jets := MultiMeshInstance3D.new()
	jets.name = "Water"
	jets.multimesh = many
	jets.material_override = _water
	jets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jets.visibility_range_end = TO
	made.add_child(jets)
	st.generate_normals()
	var mounds := MeshInstance3D.new()
	mounds.name = "Mounds"
	mounds.mesh = st.commit()
	mounds.material_override = _stone
	made.add_child(mounds)
	region.add_child(made)
	SteamVents.put_on(region, steam, ground)
	return made


## Hot ground where nothing grows, for MapPlanting.clearings.
static func bare(springs: Array) -> PackedVector3Array:
	var spots := PackedVector3Array()
	for spring: Array in springs:
		spots.append(Vector3(spring[0], spring[1], mound_radius(spring[2]) * BARE))
	return spots


static func mound_radius(high: float) -> float:
	return LEAST + high * MOUND


static func _rise(high: float) -> float:
	return 0.4 + high * 0.16


## Crossed sheets, 1 by 1 m, their feet at the ground.
static func _jet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n: int in SHEETS:
		var side := Vector3(cos(PI * n / SHEETS), 0.0, sin(PI * n / SHEETS)) * 0.5
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), Vector2(0, 1), Vector2(1, 1)]:
			st.set_uv(Vector2(corner.x, 1.0 - corner.y))
			st.set_normal(Vector3.UP)
			st.add_vertex(side * (corner.x * 2.0 - 1.0) + Vector3.UP * corner.y)
	return st.commit()


## Terraces that the water has laid down, white at the mouth, then ochre, then green where it runs off.
static func _mound(st: SurfaceTool, at: Vector2, radius: float, ground: Callable, middle: Vector3, random: RandomNumberGenerator) -> void:
	const AROUND: int = 22
	var high: float = (radius - LEAST) / MOUND
	var rings: Array = [[0.0, 0.45], [0.10, 0.5], [0.16, 1.0], [0.34, 0.86], [0.37, 0.62], [0.62, 0.48], [0.66, 0.26], [0.93, 0.14], [1.0, 0.05], [1.35, 0.03], [1.75, -0.3]]
	var lean: float = random.randf() * TAU
	var ragged: Array[float] = []
	for n: int in AROUND:
		ragged.append(random.randf_range(0.8, 1.16) + 0.22 * cos(TAU * n / AROUND - lean))
	var posts: Array = []
	var shades: Array = []
	for r: int in rings.size():
		var ring: Array = rings[r]
		var line := PackedVector3Array()
		var tones := PackedColorArray()
		for n: int in AROUND:
			var out := Vector2.from_angle(TAU * n / AROUND) * radius * float(ring[0]) * (ragged[n] if r > 2 else 1.0)
			var spot := Vector3(at.x + out.x, 0.0, at.y + out.y)
			spot.y = float(ground.call(spot)) + float(ring[1]) * _rise(high)
			line.append(spot - middle)
			var far: float = float(ring[0]) + random.randf_range(-0.14, 0.14)
			var tone: Color = Color(0.2, 0.3, 0.3) if r == 0 else RIM.lerp(OCHRE, smoothstep(0.35, 0.8, far) * 0.8).lerp(ALGAE, smoothstep(0.75, 1.0, far) * (1.0 - smoothstep(1.0, 1.3, far)) * 0.5)
			tones.append(Color(tone.lerp(CRUST, smoothstep(1.05, 1.5, far)), 1.0 - smoothstep(0.9, 1.7, float(ring[0]))))
		posts.append(line)
		shades.append(tones)
	for r: int in rings.size() - 1:
		for n: int in AROUND:
			var m: int = (n + 1) % AROUND
			for corner: Array in [[r, n], [r + 1, m], [r, m], [r, n], [r + 1, n], [r + 1, m]]:
				st.set_color(shades[corner[0]][corner[1]])
				st.add_vertex(posts[corner[0]][corner[1]])
