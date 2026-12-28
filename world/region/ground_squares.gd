class_name GroundSquares
extends Node3D
## The drawn ground of a place in the country, a kilometre square at a time. Only the squares about the camera
## are on the graphics card with all their posts and textures; the others are light meshes of the same colours.
## The heights that everything stands on, and the collision, never depend on it.

const SIDE: int = 1024 ## m, a region of Terrain3D
const NEAR: float = 800.0 ## m from the camera to a square that is wanted
const FAR: float = 1000.0 ## and to one that is let go: nothing flips to and fro at a border
const STEP: int = 16 ## m between the posts of a light mesh
const SKIRT: float = 12.0 ## m its rim hangs down, which closes the gaps to the finer ground
const PIXEL: int = 4 ## m per pixel of the colour picture

## The mean colours of RegionMap.TEXTURES, linear.
const MEAN: Array[Vector3] = [
	Vector3(0.2297, 0.1027, 0.0510), Vector3(0.1936, 0.0700, 0.0340), Vector3(0.2701, 0.1759, 0.1096), Vector3(0.1519, 0.1543, 0.0453),
	Vector3(0.3409, 0.1926, 0.0999), Vector3(0.0548, 0.0528, 0.0503), Vector3(0.4236, 0.2579, 0.1392), Vector3(0.3905, 0.2379, 0.1204),
]

var _terrain: Terrain3D
var _size: Vector2i
var _maps: Array[Image] = [] ## heights, control words, tint of the whole place
var _light: Dictionary = {} ## square -> its light mesh
var _here: Dictionary = {} ## square -> Terrain3DRegion on the graphics card
var _cut: Dictionary = {} ## square -> Workers.Job cutting it out
var _filled: bool = false


## maps: heights (RF), control words (RF) and tint (RGBA8), one pixel a metre.
func setup(terrain: Terrain3D, maps: Array[Image], material: ShaderMaterial) -> void:
	name = "GroundSquares"
	_terrain = terrain
	_maps = maps
	_size = maps[0].get_size()
	var squares: Array[Vector2i] = []
	for z: int in _size.y / SIDE:
		for x: int in _size.x / SIDE:
			squares.append(Vector2i(x, z))
	var posts: PackedFloat32Array = maps[0].get_data().to_float32_array()
	var work: Array[Callable] = []
	for square: Vector2i in squares:
		work.append(_arrays.bind(posts, _size, square))
	var made: Array = Workers.together(work)
	for n: int in squares.size():
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[n])
		var light := MeshInstance3D.new()
		light.name = "Light%d_%d" % [squares[n].x, squares[n].y]
		light.mesh = mesh
		light.material_override = material
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(light)
		_light[squares[n]] = light


## The colour picture of a place from its control words.
static func picture(words: PackedInt32Array, size: Vector2i) -> Image:
	var across: int = size.x / PIXEL
	var work: Array[Callable] = []
	var rows: int = size.y / PIXEL
	for first: int in range(0, rows, 64):
		work.append(func() -> PackedByteArray:
			var part: PackedByteArray = []
			part.resize(across * (mini(first + 64, rows) - first) * 3)
			var k: int = 0
			for j: int in range(first, mini(first + 64, rows)):
				var i: int = (j * PIXEL + 1) * size.x + 1
				for x: int in across:
					var word: int = words[i]
					var mean: Vector3 = MEAN[(word >> 27) & 7].lerp(MEAN[(word >> 22) & 7], ((word >> 14) & 255) / 255.0)
					# As roots: eight bits are too few for dark colours in linear light.
					part[k] = int(sqrt(mean.x) * 255.0)
					part[k + 1] = int(sqrt(mean.y) * 255.0)
					part[k + 2] = int(sqrt(mean.z) * 255.0)
					k += 3
					i += PIXEL
			return part)
	var bytes: PackedByteArray = []
	for part: PackedByteArray in Workers.together(work):
		bytes.append_array(part)
	var image: Image = Image.create_from_data(across, rows, false, Image.FORMAT_RGB8, bytes)
	image.generate_mipmaps()
	return image


static func _arrays(posts: PackedFloat32Array, size: Vector2i, square: Vector2i) -> Array:
	var count: int = SIDE / STEP + 1
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var indices: PackedInt32Array = []
	var corner: Vector2i = square * SIDE
	for j: int in count + 2:
		for i: int in count + 2:
			var x: int = mini(corner.x + clampi(i - 1, 0, count - 1) * STEP, size.x - 1)
			var z: int = mini(corner.y + clampi(j - 1, 0, count - 1) * STEP, size.y - 1)
			var rim: bool = i == 0 or j == 0 or i == count + 1 or j == count + 1
			vertices.append(Vector3(x - size.x * 0.5, posts[z * size.x + x] - (SKIRT if rim else 0.0), z - size.y * 0.5))
			var west: float = posts[z * size.x + maxi(x - STEP / 2, 0)]
			var east: float = posts[z * size.x + mini(x + STEP / 2, size.x - 1)]
			var north: float = posts[maxi(z - STEP / 2, 0) * size.x + x]
			var south: float = posts[mini(z + STEP / 2, size.y - 1) * size.x + x]
			normals.append(Vector3(west - east, STEP, north - south).normalized())
	for j: int in count + 1:
		for i: int in count + 1:
			var a: int = j * (count + 2) + i
			var b: int = a + count + 2
			indices.append_array([a, a + 1, b, a + 1, b + 1, b])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Metres over the ground from a point to a square, 0 inside.
func _away(at: Vector3, square: Vector2i) -> float:
	var low: Vector2 = Vector2(square * SIDE) - Vector2(_size) * 0.5
	var p := Vector2(at.x, at.z)
	return p.distance_to(p.clamp(low, low + Vector2.ONE * SIDE))


## Brings what is wanted about this point, one square a frame, or everything at once where it was never before or
## has been put far off.
func look_from(at: Vector3) -> void:
	var nearest: Vector2i = Vector2i(-1, -1)
	var least: float = NEAR
	for square: Vector2i in _light:
		var away: float = _away(at, square)
		if _here.has(square):
			if away > FAR:
				_let_go(square)
				return
		elif away < least:
			least = away
			nearest = square
	if nearest.x < 0:
		return
	if least <= 0.0 or not _filled:
		# Nobody stands on a light mesh.
		for square: Vector2i in _light:
			if not _here.has(square) and _away(at, square) < NEAR:
				_bring(square, false)
		_terrain.data.update_maps()
		_filled = true
		return
	if not _cut.has(nearest):
		_cut[nearest] = Workers.begin(_region.bind(_maps, nearest, _size))
	elif (_cut[nearest] as Workers.Job).is_done():
		_bring(nearest, true)


func _bring(square: Vector2i, show_now: bool) -> void:
	var job: Workers.Job = _cut.get(square)
	_cut.erase(square)
	var region: Terrain3DRegion = job.result() if job != null else _region(_maps, square, _size)
	_terrain.data.add_region(region, show_now)
	_here[square] = region
	(_light[square] as Node3D).visible = false


func _let_go(square: Vector2i) -> void:
	_terrain.data.remove_region(_here[square], true)
	_here.erase(square)
	(_light[square] as Node3D).visible = true


static func _region(maps: Array[Image], square: Vector2i, size: Vector2i) -> Terrain3DRegion:
	var region := Terrain3DRegion.new()
	var part := Rect2i(square * SIDE, Vector2i.ONE * SIDE)
	region.region_size = SIDE
	region.location = square - size / SIDE / 2
	region.height_map = maps[0].get_region(part)
	region.control_map = maps[1].get_region(part)
	var tint: Image = maps[2].get_region(part)
	tint.generate_mipmaps()
	region.color_map = tint
	region.calc_height_range()
	return region


func _exit_tree() -> void:
	for job: Workers.Job in _cut.values():
		job.result()
	_cut.clear()
