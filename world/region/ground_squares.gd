class_name GroundSquares
extends Node3D
## The drawn ground of a place in the country, a kilometre square at a time. Only the squares about the camera
## are on the graphics card with all their posts and textures; the others are light meshes of the same colours.
## The heights that everything stands on, and the collision, never depend on it.
##
## Terrain3D sends all of its regions anew whenever one comes or goes, which is felt as a hitch. So it is given a
## few once and never learns that they change: the pictures of a square go straight into the layer of another, and
## the shader's table of which square is on which layer is written here.

const SIDE: int = 1024 ## m, a region of Terrain3D
const HELD: int = 9 ## squares on the graphics card, always as many: another number of them has all of it sent anew
const SLACK: float = 200.0 ## m that a square has to be nearer than one that is held: nothing flips to and fro at a border
const STEP: int = 16 ## m between the posts of a light mesh
const TABLE: int = 32 ## squares across Terrain3D's grid
const SKIRT: float = 12.0 ## m its rim hangs down at least, which closes the gaps to the finer ground
const REACH: Array[int] = [48, 96, 150] ## m: where the ground is steep the rim hangs down by all that it falls or rises over this far
const APRON: int = 64 ## m that the rim reaches out under the finer ground, which far off ends short of the square
const PIXEL: int = 4 ## m per pixel of the colour picture

## The mean colours of RegionMap.TEXTURES, linear.
const MEAN: Array[Vector3] = [
	Vector3(0.2297, 0.1027, 0.0510), Vector3(0.1936, 0.0700, 0.0340), Vector3(0.2701, 0.1759, 0.1096), Vector3(0.1519, 0.1543, 0.0453),
	Vector3(0.3409, 0.1926, 0.0999), Vector3(0.0548, 0.0528, 0.0503), Vector3(0.4236, 0.2579, 0.1392), Vector3(0.3905, 0.2379, 0.1204),
	Vector3(0.6200, 0.4300, 0.2700), # the sand of a dry river
]

var _terrain: Terrain3D
var _size: Vector2i
var _maps: Array[Image] = [] ## heights, control words, tint of the whole place
var _range: Vector2 ## the lowest and the highest ground
var _light: Dictionary = {} ## square -> its light mesh
var _here: Dictionary = {} ## square -> its layer on the graphics card
var _layers: Array[RID] = [] ## the heights, control words and tints of all layers
var _cut: Workers.Job ## cutting out the pictures of the square that comes
var _comes: Vector2i
var _into: int = -1 ## the layer it goes into, -1 while none is free
var _sent: int = 0 ## how many of its pictures are there


## The slow part, for any core: {meshes: square -> arrays, colours, tint, range}.
static func prepared(posts: PackedFloat32Array, words: PackedInt32Array, tint: Image, size: Vector2i) -> Dictionary:
	var squares: Array[Vector2i] = []
	var work: Array[Callable] = []
	for z: int in size.y / SIDE:
		for x: int in size.x / SIDE:
			squares.append(Vector2i(x, z))
			work.append(_arrays.bind(posts, size, Vector2i(x, z)))
	var made: Array = Workers.reckoned(work, true)
	var meshes: Dictionary = {}
	for n: int in squares.size():
		meshes[squares[n]] = made[n]
	var small: Image = tint.duplicate()
	small.resize(size.x / PIXEL, size.y / PIXEL, Image.INTERPOLATE_BILINEAR)
	small.generate_mipmaps()
	var least: float = INF
	var most: float = -INF
	for n: int in range(0, posts.size(), 16):
		least = minf(least, posts[n])
		most = maxf(most, posts[n])
	return {"meshes": meshes, "colours": picture(words, size), "tint": small, "range": Vector2(least - 30.0, most + 30.0)}


## maps: heights (RF), control words (RF) and tint (RGBA8), one pixel a metre.
func setup(terrain: Terrain3D, maps: Array[Image], material: ShaderMaterial, made: Dictionary) -> void:
	name = "GroundSquares"
	_terrain = terrain
	_maps = maps
	_size = maps[0].get_size()
	_range = made["range"]
	for square: Vector2i in made["meshes"]:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made["meshes"][square])
		var light := MeshInstance3D.new()
		light.name = "Light%d_%d" % [square.x, square.y]
		light.mesh = mesh
		light.material_override = material
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(light)
		_light[square] = light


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
					var mean: Vector3 = MEAN[(word >> 27) & 31].lerp(MEAN[(word >> 22) & 31], ((word >> 14) & 255) / 255.0)
					# As roots: eight bits are too few for dark colours in linear light.
					part[k] = int(sqrt(mean.x) * 255.0)
					part[k + 1] = int(sqrt(mean.y) * 255.0)
					part[k + 2] = int(sqrt(mean.z) * 255.0)
					k += 3
					i += PIXEL
			return part)
	var bytes: PackedByteArray = []
	for part: PackedByteArray in Workers.reckoned(work, true):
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
			if rim:
				vertices.append(_hem(posts, size, x, z, Vector2i(int(i == count + 1) - int(i == 0), int(j == count + 1) - int(j == 0))))
			else:
				vertices.append(Vector3(x - size.x * 0.5, posts[z * size.x + x], z - size.y * 0.5))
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


## The end of the rim beside an edge post: out under the neighbour's ground, or hanging down where the place ends.
static func _hem(posts: PackedFloat32Array, size: Vector2i, x: int, z: int, way: Vector2i) -> Vector3:
	var out: Vector2i = Vector2i(x, z) + way * APRON
	if out != out.clamp(Vector2i.ZERO, size - Vector2i.ONE):
		return Vector3(x - size.x * 0.5, posts[z * size.x + x] - _rim(posts, size, x, z), z - size.y * 0.5)
	return Vector3(out.x - size.x * 0.5, posts[out.y * size.x + out.x] - SKIRT, out.y - size.y * 0.5)


## How far the rim hangs down there. The finer ground of the neighbour ends a coarse step short of it.
static func _rim(posts: PackedFloat32Array, size: Vector2i, x: int, z: int) -> float:
	var here: float = posts[z * size.x + x]
	var most: float = 0.0
	for reach: int in REACH:
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var near: Vector2i = way * reach
			most = maxf(most, absf(posts[clampi(z + near.y, 0, size.y - 1) * size.x + clampi(x + near.x, 0, size.x - 1)] - here))
	return SKIRT + most


## Metres over the ground from a point to a square, 0 inside.
func _away(at: Vector3, square: Vector2i) -> float:
	var low: Vector2 = Vector2(square * SIDE) - Vector2(_size) * 0.5
	var p := Vector2(at.x, at.z)
	return p.distance_to(p.clamp(low, low + Vector2.ONE * SIDE))


## Has the nearest squares about this point on the graphics card: one more each time, cut out on another core
## before, or all of them at once where the camera would stand on a light mesh.
func look_from(at: Vector3) -> void:
	var held: int = mini(HELD, _light.size())
	if _here.is_empty():
		_begin(at, held)
		return
	if not _here.has(_under(at)):
		_fill(at, held)
		return
	if _cut != null:
		_go_on(at)
		return
	var nearest: Vector2i = Vector2i.ZERO
	var least: float = INF
	var most: float = -1.0
	for square: Vector2i in _light:
		var away: float = _away(at, square)
		if _here.has(square):
			most = maxf(most, away)
		elif away < least:
			least = away
			nearest = square
	if least > most - SLACK:
		return
	_comes = nearest
	_into = -1
	_sent = 0
	_cut = Workers.begin(_pictures.bind(_maps, nearest))


## One step a frame: the furthest square leaves the table, the pictures go over, the new one enters the table.
func _go_on(at: Vector3) -> void:
	if not _cut.is_done():
		return
	if _into < 0:
		var furthest: Vector2i = _here.keys()[0]
		for square: Vector2i in _here:
			if _away(at, square) > _away(at, furthest):
				furthest = square
		_into = _here[furthest]
		_here.erase(furthest)
		(_light[furthest] as Node3D).visible = true
		_write_table()
	elif _sent < _layers.size():
		RenderingServer.texture_2d_update(_layers[_sent], _cut.result()[_sent], _into)
		_sent += 1
	else:
		_here[_comes] = _into
		(_light[_comes] as Node3D).visible = false
		_write_table()
		_cut = null


## The square a point is in, or the nearest one to it.
func _under(at: Vector3) -> Vector2i:
	return Vector2i(((Vector2(at.x, at.z) + Vector2(_size) * 0.5) / SIDE).floor()).clamp(Vector2i.ZERO, _size / SIDE - Vector2i.ONE)


func _nearest(at: Vector3, count: int) -> Array:
	var squares: Array = _light.keys()
	squares.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _away(at, a) < _away(at, b))
	return squares.slice(0, count)


## The first squares: Terrain3D makes the layers for them.
func _begin(at: Vector3, held: int) -> void:
	var wanted: Array = _nearest(at, held)
	var data: Terrain3DData = _terrain.data
	var made: Array = Workers.together(_cuts(wanted))
	for n: int in held:
		var region := Terrain3DRegion.new()
		region.region_size = SIDE
		region.location = _location(wanted[n])
		region.height_map = made[n][0]
		region.control_map = made[n][1]
		region.color_map = made[n][2]
		region.height_range = _range # of all squares: what is outside it may not be drawn
		data.add_region(region, false)
	data.update_maps()
	for n: int in held:
		_here[wanted[n]] = data.get_region_id(_location(wanted[n]))
		(_light[wanted[n]] as Node3D).visible = false
	_layers = [data.get_height_maps_rid(), data.get_control_maps_rid(), data.get_color_maps_rid()]


## All that is wanted at once, after a jump.
func _fill(at: Vector3, held: int) -> void:
	if _cut != null:
		_cut.result()
		_cut = null
	var wanted: Array = _nearest(at, held)
	var free: Array = range(held)
	for square: Vector2i in _here.keys():
		if wanted.has(square):
			free.erase(_here[square])
		else:
			_here.erase(square)
			(_light[square] as Node3D).visible = true
	var missing: Array = wanted.filter(func(square: Vector2i) -> bool: return not _here.has(square))
	var made: Array = Workers.together(_cuts(missing))
	for n: int in missing.size():
		for kind: int in _layers.size():
			RenderingServer.texture_2d_update(_layers[kind], made[n][kind], free[n])
		_here[missing[n]] = free[n]
		(_light[missing[n]] as Node3D).visible = false
	_write_table()


## Tells the shader which square is on which layer.
func _write_table() -> void:
	var table: PackedInt32Array = []
	table.resize(TABLE * TABLE)
	var places: PackedVector2Array = []
	places.resize(TABLE * TABLE)
	for square: Vector2i in _here:
		var place: Vector2i = _location(square) + Vector2i.ONE * TABLE / 2
		table[place.y * TABLE + place.x] = int(_here[square]) + 1
		places[_here[square]] = Vector2(_location(square))
	var material: RID = _terrain.material.get_material_rid()
	RenderingServer.material_set_param(material, &"_region_map", table)
	RenderingServer.material_set_param(material, &"_region_locations", places)


## Where Terrain3D has a square on its grid.
func _location(square: Vector2i) -> Vector2i:
	return square - _size / SIDE / 2


func _cuts(squares: Array) -> Array[Callable]:
	var work: Array[Callable] = []
	for square: Vector2i in squares:
		work.append(_pictures.bind(_maps, square))
	return work


static func _pictures(maps: Array[Image], square: Vector2i) -> Array[Image]:
	var part := Rect2i(square * SIDE, Vector2i.ONE * SIDE)
	var tint: Image = maps[2].get_region(part)
	tint.generate_mipmaps()
	return [maps[0].get_region(part), maps[1].get_region(part), tint]


func _exit_tree() -> void:
	if _cut != null:
		_cut.result()
		_cut = null
