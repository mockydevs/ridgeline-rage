class_name MaiMahiu
extends Node3D
## The Mai Mahiu escarpment: a 4 x 4 km square of the Rift Valley wall with one long trail down it.
##
## +X is east and -Z is north, one unit is one metre. The origin is at latitude -0.98394,
## longitude 36.61145, and y = 0 is 1750 m above sea level, a little below the lowest ground.
##
## One height grid with 1 m posts feeds the queries, the collision tiles and the drawn terrain,
## all split into triangles along the same diagonal. It is read from the files in map_data, which
## source/bake.js builds (heights: U.S. Geological Survey SRTM; roads: © OpenStreetMap contributors).

const DATA_DIR: String = "res://world/mai_mahiu/map_data"
const TEXTURE_DIR: String = "res://world/mai_mahiu/textures"
const SIZE: int = 4096 ## posts per side; post i sits at i - HALF metres
const HALF: int = 2048
const BASE: int = 2048
const TINT: int = 512
const TILE: int = 256 ## metres per side of one collision tile
## Tiles start this far apart, so that they overlap by a metre: a ray straight down the shared edge
## of two height maps can slip between them.
const TILE_STEP: int = 255
const TILES: int = 17
const TILES_PER_STEP: int = 6 ## collision tiles away from every line, built after loading
const SPAWN_AT: float = 10.0 ## metres along the trail

## Texture slot: name of the packed set and the metres one copy covers.
const TEXTURES: Array[Array] = [
	["hardpack", 3.2], ["murram", 3.6], ["gravel", 2.6], ["litter", 3.4],
	["rock_wall", 7.0], ["tarmac", 3.0], ["dust", 4.0], ["rock_ledge", 5.0],
]

## Places along the trail, in metres from the start.

var _heights: PackedFloat32Array = PackedFloat32Array() ## row-major, [j * SIZE + i]
var _control: PackedInt32Array = PackedInt32Array() ## Terrain3D control words, same layout
var _cover_texture: ImageTexture
var _cover: PackedByteArray = PackedByteArray() ## four bytes a post: bush cover, darkening, distance to the unpaved and paved edges
var _surface_ids: Array[StringName] = [] ## by texture slot
var _info: Dictionary = {}
var _trail: Curve3D
var _shortcuts: Array[Curve3D] = []
var _highway: Vector3 = Vector3.ZERO
var _terrain: Terrain3D
var _tiles_waiting: Array[Vector2i] = []
var _collision_source: Image
var _ground: Node3D
var _camera: Camera3D
var _plants: PlantStreamer


func _ready() -> void:
	if not _heights.is_empty():
		return
	_info = JSON.parse_string(FileAccess.get_file_as_string(DATA_DIR.path_join("map.json")))
	for id: String in _info["surfaces"]:
		_surface_ids.append(StringName(id))
	var heights: Image = _load_heights()
	_heights = heights.get_data().to_float32_array()
	var control: PackedByteArray = _unpack("control.bin", SIZE * SIZE * 4)
	_control = control.to_int32_array()
	_cover = _unpack("cover.bin", SIZE * SIZE * 4)
	_trail = _curve(_info["trail"])
	for shortcut: Dictionary in _info["shortcuts"]:
		_shortcuts.append(_curve(shortcut["points"]))
	for road: Dictionary in _info["roads"]:
		if road["kind"] == "trunk":
			var points: Array = road["points"]
			var at: Array = points[points.size() >> 1]
			_highway = Vector3(at[0], 0.0, at[1])
			break
	_build_collision(heights)
	_build_terrain(heights, control)
	_build_far()
	var scenery := MaiMahiuScenery.new()
	scenery.name = "Scenery"
	add_child(scenery)
	scenery.build(self, _info)
	_build_sky()
	_build_plants()


## What grows here is the map's own data: the game's plants, placed by this map's rules.
## Bares some circles of ground (x, z, radius), as where people stand about all day.
func clear_ground(circles: PackedVector3Array) -> void:
	if _plants != null:
		_plants.clear_ground(circles)


func _build_plants() -> void:
	var planting := MapPlanting.new()
	var lines: Array = []
	var curves: Array[Curve3D] = [_trail]
	curves.append_array(_shortcuts)
	var recorded: Array = [_info["trail"]]
	for shortcut: Dictionary in _info["shortcuts"]:
		recorded.append(shortcut["points"])
	for n: int in curves.size():
		var baked: PackedVector3Array = curves[n].get_baked_points()
		var line: Array = recorded[n]
		var points: PackedVector3Array = []
		var half: PackedFloat32Array = []
		# Every other point: 2 m chords stay within a few centimetres of the tightest bend.
		for i: int in range(0, baked.size() + 1, 2):
			var at: int = mini(i, baked.size() - 1)
			points.append(baked[at])
			half.append(line[roundi(float(at) / maxi(baked.size() - 1, 1) * (line.size() - 1))][3])
		lines.append({"points": points, "half": half, "sight": true})
	for road: Dictionary in _info["roads"]:
		if road["kind"] != "rail":
			continue
		var points: PackedVector3Array = []
		for point: Array in road["points"]:
			points.append(Vector3(point[0], 0.0, point[1]))
		var half: PackedFloat32Array = []
		half.resize(points.size())
		half.fill(3.2)
		lines.append({"points": points, "half": half})
	var jumps_at: Array = []
	for jump: Dictionary in _info["jumps"]:
		jumps_at.append([0, float(jump["s"])])
	planting.setup({"heights": _heights, "cover": _cover, "control": _control, "surfaces": _info["surfaces"],
			"lines": lines, "jumps": jumps_at,
			"rules": _planting_rules()})
	_plants = PlantStreamer.new()
	_plants.name = "Plants"
	_plants.setup(planting)
	add_child(_plants)
	if DisplayServer.get_name() != "headless":
		# Out to where the far canopy takes over; the rest streams in within a second or two.
		_plants.prime(spawn_transform().origin, 300.0)


static func _planting_rules() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA_DIR.path_join("planting.json")))


## The trees, bush, rocks and grass, planted around cameras and bikes.
func plants() -> PlantStreamer:
	return _plants


## The drawn terrain follows whichever camera is looking. Collision and queries never depend on it.
func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != _camera and camera != null and _terrain != null:
		_camera = camera
		_terrain.set_camera(camera)
		_terrain.set_clipmap_target(camera)


# Public queries, all in world space.

## Height of the ground under a world position, on the same triangles as the collision.
func height_at(world_position: Vector3) -> float:
	var local: Vector3 = to_local(world_position)
	return _local_height(local.x, local.z) + global_position.y


func normal_at(world_position: Vector3) -> Vector3:
	var local: Vector3 = to_local(world_position)
	var gx: float = clampf(local.x + HALF, 0.0, SIZE - 1)
	var gz: float = clampf(local.z + HALF, 0.0, SIZE - 1)
	var x: int = mini(int(gx), SIZE - 2)
	var z: int = mini(int(gz), SIZE - 2)
	var i: int = z * SIZE + x
	var dx: float
	var dz: float
	if gx - x >= gz - z:
		dx = _heights[i + 1] - _heights[i]
		dz = _heights[i + SIZE + 1] - _heights[i + 1]
	else:
		dx = _heights[i + SIZE + 1] - _heights[i + SIZE]
		dz = _heights[i + SIZE] - _heights[i]
	return (global_basis * Vector3(-dx, 1.0, -dz)).normalized()


func surface_at(world_position: Vector3) -> SurfaceSpec:
	var word: int = _control[_nearest(to_local(world_position))]
	var slot: int = (word >> 22) & 31 if (word >> 14) & 255 > 127 else (word >> 27) & 31
	# The control map carries a trail's material past its edge, for drawing; off the edge is grass.
	var past: float = _cover[_nearest(to_local(world_position)) * 4 + 2] / 32.0 - 4.0
	if past > 0.3 and past < 1.25 and _surface_ids[slot] != &"tarmac":
		return Surfaces.get_surface(&"grass")
	return Surfaces.get_surface(_surface_ids[slot])


## Every road as {kind, points: [[x, z], ...]}, the form RoadNet.build() takes. Treat it as read-only.
func roads() -> Array:
	return _info["roads"]


## How much of the ground here is under bush, 0 to 1. Zero on roads, the railway and the trails
## with 1.5 m each side. The same map colours the ground, so plants placed by it will agree.
func bush_cover(at: Vector3) -> float:
	return _cover[_nearest(to_local(at)) * 4] / 255.0


## Upright on the start of the trail, nose along it.
func spawn_transform() -> Transform3D:
	var here: Vector3 = _trail.sample_baked(SPAWN_AT)
	var ahead: Vector3 = _trail.sample_baked(SPAWN_AT + 4.0)
	var yaw: float = atan2(-(ahead.x - here.x), -(ahead.z - here.z))
	here.y = _local_height(here.x, here.z)
	return global_transform * Transform3D(Basis(Vector3.UP, yaw), here)


func zones() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign((_info["zones"] as Dictionary).keys())
	result.append(&"highway")
	return result


func zone_center(zone: StringName) -> Vector3:
	var at: Vector3
	if zone == &"highway":
		at = _highway
	elif (_info["zones"] as Dictionary).has(String(zone)):
		at = _trail.sample_baked(_info["zones"][String(zone)])
	else:
		push_warning("Unknown zone '%s'" % zone)
		return spawn_transform().origin
	at.y = _local_height(at.x, at.z)
	return to_global(at)


## The main line from the rim to the finish. Treat it as read-only.
func trail() -> Curve3D:
	return _in_world(_trail)


## Shorter, harder lines that leave the trail and rejoin it. Treat them as read-only.
func shortcuts() -> Array[Curve3D]:
	var result: Array[Curve3D] = []
	for curve: Curve3D in _shortcuts:
		result.append(_in_world(curve))
	return result


## Metres along the trail of the point of it nearest to a world position.
func trail_progress(at: Vector3) -> float:
	return _trail.get_closest_offset(to_local(at))


## Half the rideable width of the trail at a distance along it.
func trail_half_width(offset: float) -> float:
	var points: Array = _info["trail"]
	var index: int = clampi(roundi(offset / _trail.get_baked_length() * (points.size() - 1)), 0, points.size() - 1)
	return points[index][3]


## Where the jumps' lips are, as metres along the trail.
func jumps() -> PackedFloat32Array:
	var result: PackedFloat32Array = []
	for jump: Dictionary in _info["jumps"]:
		result.append(float(jump["s"]))
	return result


## The bush cover as a picture, one texel a metre, for shaders.
func cover_texture() -> ImageTexture:
	if _cover_texture != null:
		return _cover_texture
	var image: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGBA8, _cover)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _nearest(local: Vector3) -> int:
	return clampi(roundi(local.z + HALF), 0, SIZE - 1) * SIZE + clampi(roundi(local.x + HALF), 0, SIZE - 1)


func _local_height(local_x: float, local_z: float) -> float:
	return height_in(_heights, local_x, local_z)


## A copy of the ground that another thread can read without touching this node.
func ground() -> Callable:
	var heights: PackedFloat32Array = _heights
	return func(at: Vector3) -> float: return MaiMahiu.height_in(heights, at.x, at.z)


static func height_in(heights: PackedFloat32Array, local_x: float, local_z: float) -> float:
	var gx: float = clampf(local_x + HALF, 0.0, SIZE - 1)
	var gz: float = clampf(local_z + HALF, 0.0, SIZE - 1)
	var x: int = mini(int(gx), SIZE - 2)
	var z: int = mini(int(gz), SIZE - 2)
	var fx: float = gx - x
	var fz: float = gz - z
	var i: int = z * SIZE + x
	var near: float = heights[i]
	var far: float = heights[i + SIZE + 1]
	if fx >= fz:
		var east: float = heights[i + 1]
		return near + (east - near) * fx + (far - east) * fz
	var south: float = heights[i + SIZE]
	return near + (far - south) * fx + (south - near) * fz


func _in_world(curve: Curve3D) -> Curve3D:
	if global_transform.is_equal_approx(Transform3D.IDENTITY):
		return curve
	var moved := Curve3D.new()
	moved.bake_interval = curve.bake_interval
	for i: int in curve.point_count:
		moved.add_point(global_transform * curve.get_point_position(i))
	return moved


static func _curve(points: Array) -> Curve3D:
	var curve := Curve3D.new()
	curve.bake_interval = 1.0
	for point: Array in points:
		curve.add_point(Vector3(point[0], point[1], point[2]))
	return curve


static func _unpack(file: String, size: int) -> PackedByteArray:
	var packed: PackedByteArray = FileAccess.get_file_as_bytes(DATA_DIR.path_join(file))
	var data: PackedByteArray = packed.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	assert(data.size() == size, "%s is missing or damaged; is Git LFS installed?" % file)
	return data


## The 2 m grid doubled, with the exact 1 m blocks along the trail and roads laid over it.
func _load_heights() -> Image:
	var image: Image = Image.create_from_data(BASE, BASE, false, Image.FORMAT_RF,
			_unpack("base.bin", BASE * BASE * 4))
	image.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	var packed: PackedByteArray = FileAccess.get_file_as_bytes(DATA_DIR.path_join("patches.bin"))
	var block: int = _info["block"]
	var bytes: int = block * block * 4
	var data: PackedByteArray = packed.decompress_dynamic(1 << 26, FileAccess.COMPRESSION_DEFLATE)
	var count: int = data.decode_u32(0)
	@warning_ignore("integer_division")
	var columns: int = SIZE / block
	for n: int in count:
		var id: int = data.decode_u32(4 + n * 4)
		var start: int = 4 + count * 4 + n * bytes
		var patch: Image = Image.create_from_data(block, block, false, Image.FORMAT_RF,
				data.slice(start, start + bytes))
		@warning_ignore("integer_division")
		image.blit_rect(patch, Rect2i(0, 0, block, block), Vector2i(id % columns, id / columns) * block)
	return image


## Collision under every line a bike is meant to follow is built at once; the rest of the square,
## a few tiles each physics step, within half a second.
func _build_collision(heights: Image) -> void:
	# The last tiles reach past the grid: its edge posts are repeated out to them.
	var reach: int = (TILES - 1) * TILE_STEP + TILE + 1
	_collision_source = Image.create_empty(reach, reach, false, Image.FORMAT_RF)
	_collision_source.blit_rect(heights, Rect2i(0, 0, SIZE, SIZE), Vector2i.ZERO)
	var last_row: Image = heights.get_region(Rect2i(0, SIZE - 1, SIZE, 1))
	for row: int in range(SIZE, reach):
		_collision_source.blit_rect(last_row, Rect2i(0, 0, SIZE, 1), Vector2i(0, row))
	var last_column: Image = _collision_source.get_region(Rect2i(SIZE - 1, 0, 1, reach))
	for column: int in range(SIZE, reach):
		_collision_source.blit_rect(last_column, Rect2i(0, 0, 1, reach), Vector2i(column, 0))
	_ground = Node3D.new()
	_ground.name = "Ground"
	add_child(_ground)
	var wanted: Dictionary = {}
	var lines: Array[Curve3D] = [_trail]
	lines.append_array(_shortcuts)
	for line: Curve3D in lines:
		for point: Vector3 in line.get_baked_points():
			for corner: Vector2 in [Vector2(-60, -60), Vector2(60, -60), Vector2(-60, 60), Vector2(60, 60)]:
				wanted[_tile_of(point.x + corner.x, point.z + corner.y)] = true
	wanted[_tile_of(_highway.x, _highway.z)] = true
	for tz: int in TILES:
		for tx: int in TILES:
			var tile := Vector2i(tx, tz)
			if wanted.has(tile):
				_add_tile(tile)
			else:
				_tiles_waiting.append(tile)


static func _tile_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x + HALF) / TILE_STEP), 0, TILES - 1), clampi(int((z + HALF) / TILE_STEP), 0, TILES - 1))


## Builds whatever collision is still to come, for those who cannot wait for it.
func finish_collision() -> void:
	for tile: Vector2i in _tiles_waiting:
		_add_tile(tile)
	_tiles_waiting.clear()
	_collision_source = null


func _physics_process(_delta: float) -> void:
	if _tiles_waiting.is_empty():
		set_physics_process(false)
		_collision_source = null
		return
	for n: int in mini(TILES_PER_STEP, _tiles_waiting.size()):
		_add_tile(_tiles_waiting.pop_back())


func _add_tile(tile: Vector2i) -> void:
	# A HeightMapShape3D splits its cells along the other diagonal from the drawn terrain.
	# Turned a quarter turn, with its posts turned back to match, the two agree.
	var region: Image = _collision_source.get_region(Rect2i(tile * TILE_STEP, Vector2i(TILE + 1, TILE + 1)))
	region.rotate_90(CLOCKWISE)
	var shape := HeightMapShape3D.new()
	shape.map_width = TILE + 1
	shape.map_depth = TILE + 1
	shape.map_data = region.get_data().to_float32_array()
	var collider := CollisionShape3D.new()
	collider.name = "Collider"
	collider.shape = shape
	# A body per tile: one body for all would be rebuilt with every tile it gained.
	var body := StaticBody3D.new()
	body.name = "Tile_%d_%d" % [tile.x, tile.y]
	body.collision_layer = 1
	body.collision_mask = 0
	# Exactly a quarter turn: rounding would open a hair's gap between tiles.
	body.transform = Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)),
			Vector3(-HALF + tile.x * TILE_STEP + TILE * 0.5, 0.0, -HALF + tile.y * TILE_STEP + TILE * 0.5))
	body.add_child(collider)
	_ground.add_child(body)


func _build_terrain(heights: Image, control: PackedByteArray) -> void:
	var terrain: Terrain3D = Terrain3D.new()
	terrain.name = "Terrain"
	terrain.region_size = Terrain3D.SIZE_1024
	terrain.collision_mode = Terrain3DCollision.DISABLED
	terrain.mesh_size = 48
	terrain.mesh_lods = 7
	terrain.free_editor_textures = false
	terrain.assets = _assets()
	terrain.material = _material()
	add_child(terrain)
	_terrain = terrain
	# Without this it complains until a camera exists.
	terrain.set_clipmap_target(self)

	var words: Image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, control)
	var tint: Image = Image.create_from_data(TINT, TINT, false, Image.FORMAT_RGBA8,
			_unpack("tint.bin", TINT * TINT * 4))
	tint.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	var images: Array[Image] = [heights, words, tint]
	terrain.data.import_images(images, Vector3(-HALF, 0.0, -HALF), 0.0, 1.0)
	var valley: Array = _planting_rules()["valley_floor"]["height"]
	MaiMahiuScenery.paint_cover(terrain.material, cover_texture(), Vector2(valley[0], valley[1]))


func _assets() -> Terrain3DAssets:
	var assets := Terrain3DAssets.new()
	for slot: int in TEXTURES.size():
		var texture := Terrain3DTextureAsset.new()
		texture.name = TEXTURES[slot][0]
		texture.id = slot
		texture.albedo_texture = load(TEXTURE_DIR.path_join("%s_albedo.webp" % texture.name))
		texture.normal_texture = load(TEXTURE_DIR.path_join("%s_normal.webp" % texture.name))
		texture.uv_scale = 1.0 / float(TEXTURES[slot][1])
		texture.detiling_rotation = 0.0 if texture.name == "rock_wall" else 0.2
		texture.detiling_shift = 0.1
		texture.normal_depth = 1.1
		assets.set_texture_asset(slot, texture)
	return assets


func _material() -> Terrain3DMaterial:
	var material := Terrain3DMaterial.new()
	material.world_background = Terrain3DMaterial.NONE
	material.auto_shader_enabled = false
	material.dual_scaling_enabled = false
	material.macro_variation_enabled = true
	material.projection_enabled = true
	material.set_shader_param(&"blend_sharpness", 0.45)
	material.set_shader_param(&"macro_variation1", Color(1.0, 0.93, 0.86))
	material.set_shader_param(&"macro_variation2", Color(0.86, 0.87, 0.9))
	return material


## Looks only: the country beyond the square, out to the far side of the valley.
func _build_far() -> void:
	var far: Dictionary = _info["far"]
	var width: int = far["width"]
	var depth: int = far["depth"]
	var posts: PackedByteArray = _unpack("far.bin", width * depth * 2)
	var xs: PackedFloat32Array = _far_lines(-21500.0, 7800.0)
	var zs: PackedFloat32Array = _far_lines(-13500.0, 13500.0)
	var columns: int = xs.size()
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var indices: PackedInt32Array = []
	vertices.resize(columns * zs.size())
	normals.resize(vertices.size())
	for j: int in zs.size():
		for i: int in columns:
			var x: float = xs[i]
			var z: float = zs[j]
			var outside: float = maxf(maxf(-HALF - x, x - (HALF - 1)), maxf(-HALF - z, z - (HALF - 1)))
			var fx: float = clampf((x - float(far["x"])) / float(far["step"]), 0.0, width - 1.001)
			var fz: float = clampf((z - float(far["z"])) / float(far["step"]), 0.0, depth - 1.001)
			var at: int = (int(fz) * width + int(fx)) * 2
			var u: float = fx - int(fx)
			var v: float = fz - int(fz)
			var h00: float = posts.decode_s16(at) * 0.25
			var h10: float = posts.decode_s16(at + 2) * 0.25
			var h01: float = posts.decode_s16(at + width * 2) * 0.25
			var h11: float = posts.decode_s16(at + width * 2 + 2) * 0.25
			var y: float = lerpf(lerpf(h00, h10, u), lerpf(h01, h11, u), v)
			if outside <= 0.5:
				# Under the near terrain, hiding the join.
				y = _local_height(x, z) - (6.0 if outside < -1.0 else 0.6)
			elif outside < 300.0:
				y = lerpf(_local_height(x, z), y, outside / 300.0)
			vertices[j * columns + i] = Vector3(x, y, z)
	for j: int in zs.size():
		for i: int in columns:
			var k: int = j * columns + i
			var east: Vector3 = vertices[k + (1 if i < columns - 1 else 0)] - vertices[k - (1 if i > 0 else 0)]
			var south: Vector3 = vertices[k + (columns if j < zs.size() - 1 else 0)] - vertices[k - (columns if j > 0 else 0)]
			normals[k] = south.cross(east).normalized()
	var inner: float = HALF - 40.0
	for j: int in zs.size() - 1:
		for i: int in columns - 1:
			if xs[i] >= -inner and xs[i + 1] <= inner and zs[j] >= -inner and zs[j + 1] <= inner:
				continue
			var a: int = j * columns + i
			indices.append_array([a, a + 1, a + columns, a + 1, a + columns + 1, a + columns])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = "FarCountry"
	instance.mesh = mesh
	var shader: ShaderMaterial = ShaderMaterial.new()
	shader.shader = load("res://world/mai_mahiu/far_country.gdshader")
	var canopy: Dictionary = PlantLibrary.canopy()
	shader.set_shader_parameter(&"canopy", canopy["albedo_height"])
	shader.set_shader_parameter(&"canopy_tint", MaiMahiuScenery.CANOPY_TINT)
	shader.set_shader_parameter(&"cover_map", cover_texture())
	instance.material_override = shader
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Grid lines for the far mesh: 32 m apart round the square, wider further out.
static func _far_lines(low: float, high: float) -> PackedFloat32Array:
	var lines: PackedFloat32Array = [-HALF, HALF - 1]
	for i: int in range(1, 128):
		lines.append(-HALF + i * 32.0)
	var step: float = 40.0
	var at: float = -HALF
	while at > low:
		at -= step
		lines.append(at)
		step = minf(step * 1.09, 450.0)
	step = 40.0
	at = HALF - 1
	while at < high:
		at += step
		lines.append(at)
		step = minf(step * 1.09, 450.0)
	lines.sort()
	return lines


## Late afternoon in the Rift Valley: a low warm sun from the west, clear air close by and soft
## blue-grey haze from about 2 km.
func _build_sky() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.40, 0.68)
	sky_material.sky_horizon_color = Color(0.66, 0.72, 0.80)
	sky_material.sky_curve = 0.12
	sky_material.sky_cover = preload("res://world/mai_mahiu/clouds.png")
	sky_material.ground_horizon_color = Color(0.62, 0.68, 0.78)
	# As bright as earth in the sun: all shade gets its light from below out of this.
	sky_material.ground_bottom_color = Color(0.57, 0.50, 0.42)
	sky_material.sun_angle_max = 7.0
	sky_material.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.95
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 6.0
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color(0.55, 0.63, 0.76)
	environment.fog_depth_begin = 1500.0
	environment.fog_depth_end = 30000.0
	environment.fog_depth_curve = 0.65
	environment.fog_density = 0.9
	environment.fog_sun_scatter = 0.1
	environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.name = "Sky"
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.basis = Basis.looking_at(Vector3(0.88, -0.38, -0.3).normalized())
	sun.light_color = Color(1.0, 0.85, 0.64)
	sun.light_energy = 1.85
	sun.shadow_enabled = true
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 300.0
	sun.directional_shadow_blend_splits = true
	add_child(sun)
	# The disc in the sky is its own light: giving the real sun a size would soften every shadow at a
	# cost in frame time.
	var disc := DirectionalLight3D.new()
	disc.name = "SunDisc"
	disc.basis = sun.basis
	disc.light_color = sun.light_color
	disc.light_energy = 4.0
	disc.light_angular_distance = 0.9
	disc.sky_mode = DirectionalLight3D.SKY_MODE_SKY_ONLY
	add_child(disc)
