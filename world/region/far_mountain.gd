class_name FarMountain
extends MeshInstance3D
## Kilimanjaro, as it stands on the horizon of the plains north of it: beyond the camera's reach and beyond the land
## that is drawn, so it is a shape of its own, in its true heights (made by world/region/source/mountain.js).

const ROUND: int = 320
const RINGS: int = 130
const REACH: float = 34000.0 ## m from the summit to where the plains begin
const EARTH: float = 14650000.0 ## m: twice the earth's radius, a little more for the air that bends the light
const HIDDEN: float = 9000.0 ## m beyond the summit from which its far side is left out: nobody sees it
const HEIGHTS: String = "res://world/region/kilimanjaro.bin" ## gzipped rows from north to south, two bytes each
const CELL: float = 100.0 ## m between two heights
const ACROSS: int = 681

static var _heights: PackedByteArray = []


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
	paint.set_shader_parameter(&"relief", _relief())
	var haze: Array = look["haze"]["colour"]
	paint.set_shader_parameter(&"haze", Color(haze[0], haze[1], haze[2]))
	var way: Array = look["sun"]["towards"]
	paint.set_shader_parameter(&"sun_way", Vector3(way[0], way[1], way[2]))
	var light: Array = look["sun"]["colour"]
	paint.set_shader_parameter(&"sun_colour", Vector3(light[0], light[1], light[2]))
	paint.set_shader_parameter(&"thickest", Vector2(0.99, float(look["mountain"].get("air", 0.42))))
	made.material_override = paint
	map.add_child(made)


## m above the sea, x east and z south of the middle of the crater.
static func height(x: float, z: float) -> float:
	if _heights.is_empty():
		_heights = FileAccess.get_file_as_bytes(HEIGHTS).decompress(ACROSS * ACROSS * 2, FileAccess.COMPRESSION_GZIP)
	var column: float = clampf((x + REACH) / CELL, 0.0, ACROSS - 1.001)
	var row: float = clampf((z + REACH) / CELL, 0.0, ACROSS - 1.001)
	var at: int = (int(row) * ACROSS + int(column)) * 2
	var below: int = at + ACROSS * 2
	return lerpf(lerpf(_heights.decode_s16(at), _heights.decode_s16(at + 2), fmod(column, 1.0)),
			lerpf(_heights.decode_s16(below), _heights.decode_s16(below + 2), fmod(column, 1.0)), fmod(row, 1.0))


## The same heights for the shader, which lights every ridge by them however few triangles there are.
static func _relief() -> ImageTexture:
	height(0.0, 0.0)
	var values: PackedFloat32Array = []
	values.resize(ACROSS * ACROSS)
	for i: int in values.size():
		values[i] = _heights.decode_s16(i * 2)
	var image := Image.create_from_data(ACROSS, ACROSS, false, Image.FORMAT_RF, values.to_byte_array())
	image.convert(Image.FORMAT_RH) # every card can filter these
	return ImageTexture.create_from_image(image)


static func _shape(middle: Vector3, zero: float, lens: float) -> ArrayMesh:
	var vertices: PackedVector3Array = []
	var spots: PackedVector2Array = []
	var heights: PackedVector2Array = [] # in full: as a colour it would have eight bits, and the haze steps
	var indices: PackedInt32Array = []
	var behind: Vector2 = Vector2(middle.x, middle.z).normalized()
	for ring: int in RINGS + 1:
		var away: float = REACH * pow(float(ring) / RINGS, 1.35)
		for side: int in ROUND:
			var turn: float = TAU * side / ROUND
			var x: float = cos(turn) * away
			var z: float = sin(turn) * away
			# Its outer foot sinks under the plain: drawn larger than it is, it would reach over those who look at it.
			var high: float = height(x, z)
			var sunk: float = 900.0 * smoothstep(19000.0, 31000.0, away)
			var far: float = Vector2(middle.x + x, middle.z + z).length()
			vertices.append(middle + Vector3(x * lens, (high - sunk - zero - far * far / EARTH) * lens, z * lens))
			spots.append(Vector2(x, z))
			heights.append(Vector2(high, 0.0))
			if ring < RINGS and Vector2(x, z).dot(behind) < HIDDEN:
				var a: int = ring * ROUND + side
				var b: int = ring * ROUND + (side + 1) % ROUND
				indices.append_array([a, a + ROUND, b, b, a + ROUND, b + ROUND])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = spots
	arrays[Mesh.ARRAY_TEX_UV2] = heights
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
