class_name FarMountain
extends MeshInstance3D
## Kilimanjaro, as it stands on the horizon of the plains north of it: beyond the camera's reach and beyond the land
## that is drawn, so it is a shape of its own, from the heights everyone knows: Kibo with its crater 5,895 m, jagged
## Mawenzi 5,149 m to the east, the long shoulder of Shira to the west.

const ROUND: int = 220
const RINGS: int = 90
const REACH: float = 34000.0 ## m from the summit to where the plains begin
const EARTH: float = 14650000.0 ## m: twice the earth's radius, a little more for the air that bends the light
## [m from the summit, m above the sea]
const SLOPE: Array[Vector2] = [Vector2(0, 5700), Vector2(700, 5720), Vector2(1150, 5880), Vector2(1700, 5560), Vector2(2600, 5060),
	Vector2(4200, 4640), Vector2(6500, 4220), Vector2(9000, 3680), Vector2(12000, 2960), Vector2(16000, 2080), Vector2(21000, 1560),
	Vector2(27000, 1260), Vector2(34000, 1080)]


## "mountain" of the place's look: {at: [x, z] of the summit, air: how much haze lies before the snow, lens: how much
## larger it is drawn, for a wide picture makes everything far off look smaller than it does to the eye}.
static func put_on(map: Node3D, look: Dictionary, zero: float) -> void:
	if not look.has("mountain"):
		return
	var at: Array = look["mountain"]["at"]
	var made := FarMountain.new()
	made.name = "FarMountain"
	var middle := Vector3(at[0], 0.0, at[1])
	made.mesh = _shape(middle, zero, float(look["mountain"].get("lens", 1.0)))
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Never left out for being too far off.
	made.custom_aabb = AABB(Vector3(-9000.0, -2000.0, -9000.0), Vector3(18000.0, 8000.0, 18000.0))
	var paint := ShaderMaterial.new()
	paint.shader = load("res://world/region/far_mountain.gdshader")
	var grain := FastNoiseLite.new()
	grain.frequency = 0.012
	var noise := NoiseTexture2D.new()
	noise.noise = grain
	noise.seamless = true
	noise.generate_mipmaps = true
	paint.set_shader_parameter(&"noise_texture", noise)
	var haze: Array = look["haze"]["colour"]
	paint.set_shader_parameter(&"haze", Color(haze[0], haze[1], haze[2]))
	var way: Array = look["sun"]["towards"]
	paint.set_shader_parameter(&"sun_way", Vector3(way[0], way[1], way[2]))
	var light: Array = look["sun"]["colour"]
	paint.set_shader_parameter(&"sun_colour", Vector3(light[0], light[1], light[2]))
	paint.set_shader_parameter(&"thickest", Vector2(0.99, float(look["mountain"].get("air", 0.42))))
	made.material_override = paint
	map.add_child(made)


## m above the sea, x east and z south of the summit.
static func height(x: float, z: float) -> float:
	var away: float = Vector2(x, z).length()
	var round_it: float = atan2(z, x)
	# Valleys run down it on every side, deeper where it is steep.
	var folds: float = sin(round_it * 9.0 + 1.3) * 0.5 + sin(round_it * 17.0 + away * 0.0004) * 0.35 + sin(round_it * 31.0) * 0.2
	var along: float = away * (1.0 + 0.035 * folds * smoothstep(1200.0, 5000.0, away))
	var high: float = SLOPE[-1].y
	for i: int in SLOPE.size() - 1:
		if along < SLOPE[i + 1].x:
			high = lerpf(SLOPE[i].y, SLOPE[i + 1].y, smoothstep(SLOPE[i].x, SLOPE[i + 1].x, along) * 0.35
					+ 0.65 * inverse_lerp(SLOPE[i].x, SLOPE[i + 1].x, along))
			break
	# The rim stands higher on the south side.
	if away < 2000.0:
		high += 60.0 * sin(round_it) * smoothstep(300.0, 1100.0, away)
	var tooth: float = Vector2((x - 10800.0) * 1.15, z - 2600.0).length()
	var jag: float = 1.0 + 0.16 * sin(x * 0.006) + 0.12 * sin(x * 0.0137 + z * 0.004)
	high = maxf(high, 5149.0 - 640.0 * pow(tooth / 1000.0, 0.72) * jag) if tooth < 6000.0 else high
	var shoulder: float = Vector2((x + 12500.0) * 0.8, z - 700.0).length()
	return maxf(high, 3930.0 - 0.000021 * shoulder * shoulder) if shoulder < 9000.0 else high


static func _shape(middle: Vector3, zero: float, lens: float) -> ArrayMesh:
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var spots: PackedVector2Array = []
	var heights: PackedVector2Array = [] # in full: as a colour it would have eight bits, and the haze steps
	var indices: PackedInt32Array = []
	for ring: int in RINGS + 1:
		var away: float = REACH * pow(float(ring) / RINGS, 1.7)
		for side: int in ROUND:
			var turn: float = TAU * side / ROUND
			var x: float = cos(turn) * away
			var z: float = sin(turn) * away
			var high: float = height(x, z)
			var far: float = Vector2(middle.x + x, middle.z + z).length()
			vertices.append(middle + Vector3(x * lens, (high - zero - far * far / EARTH) * lens, z * lens))
			normals.append(Vector3(height(x - 90.0, z) - height(x + 90.0, z), 180.0, height(x, z - 90.0) - height(x, z + 90.0)).normalized())
			spots.append(Vector2(x, z))
			heights.append(Vector2(high, 0.0))
			if ring < RINGS:
				var a: int = ring * ROUND + side
				var b: int = ring * ROUND + (side + 1) % ROUND
				indices.append_array([a, b, a + ROUND, b, b + ROUND, a + ROUND])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = spots
	arrays[Mesh.ARRAY_TEX_UV2] = heights
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
