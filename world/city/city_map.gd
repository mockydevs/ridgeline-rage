class_name CityMap
extends Node3D
## A piece of a real city from world/cities: smoothed land, streets, pavements with kerbs, and the
## footprints of its buildings as data. Made by world/city/source/bake_city.js.
##
## Metres from the middle of the piece, x to the east and z to the south. The land is one sheet of
## triangles; pavements are slabs laid on it, KERB high. Buildings are drawn by whoever has the kits;
## show_blocks() stands plain boxes in their place.

const CITIES: String = "res://world/cities"
const TEXTURES: String = "res://world/mai_mahiu/textures"
const APRON: float = 12.0 ## times as far out as the land reaches
const KERB: float = 0.12 ## m the pavements stand over the road
const FLOOR: float = 3.2 ## m, of the plain boxes
const PLINTH: float = 0.4 ## m the ground floor stands over the highest corner, at least a step
## Channels of the fields picture: signed distance to the edge, below zero inside.
enum Field { ROAD, GREEN, YARD, WALK }

var id: StringName
var _place: Dictionary = {}
var _info: Dictionary = {}
var _heights: PackedFloat32Array = [] ## row-major, _columns to a row
var _columns: int = 0
var _step: float = 8.0
var _half: float = 512.0
var _fields: PackedByteArray = []
var _field_size: int = 0
var _field_step: float = 0.5
var _field_far: float = 4.0
var _material: ShaderMaterial
var _ground: Node3D


func _init(p_id: StringName) -> void:
	id = p_id
	name = String(p_id).to_pascal_case()


func _ready() -> void:
	if not _heights.is_empty():
		return
	_place = _read("city.json")
	_info = _read("map_data/city_map.json")
	_columns = int(_info["columns"])
	_step = _info["step"]
	_half = float(_info["land"]) * 0.5
	_heights = PackedFloat32Array(_info["heights"])
	var picture := Image.new()
	var error: Error = picture.load_png_from_buffer(FileAccess.get_file_as_bytes(_path("map_data/fields.bin")))
	assert(error == OK, "fields.bin of %s is missing or damaged; is Git LFS installed?" % id)
	picture.convert(Image.FORMAT_RGBA8)
	_fields = picture.get_data()
	_field_size = int(_info["fields"]["size"])
	_field_step = _info["fields"]["step"]
	_field_far = _info["fields"]["far"]
	_material = _ground_material(ImageTexture.create_from_image(picture))
	_ground = Node3D.new()
	_ground.name = "Ground"
	add_child(_ground)
	_build_land()
	_build_pavements()
	_build_dashes()
	_build_apron()
	RegionMap.build_sky(self, _place["look"])


func _path(file: String) -> String:
	return CITIES.path_join(id).path_join(file)


func _read(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_path(file)))


# Public queries, all in world space.

## Height of what one stands on out of doors: road, ground or pavement.
func height_at(world_position: Vector3) -> float:
	var local: Vector3 = to_local(world_position)
	return _land(local.x, local.z) + (KERB if _on_pavement(local) else 0.0) + global_position.y


func normal_at(world_position: Vector3) -> Vector3:
	var local: Vector3 = to_local(world_position)
	var x: float = floorf((local.x + _half) / _step) * _step - _half
	var z: float = floorf((local.z + _half) / _step) * _step - _half
	# Two points on the same triangle as this one, so the slope is that of the triangle.
	var lower: bool = local.z - z > local.x - x
	var near: float = _land(x, z)
	var far: float = _land(x + _step, z + _step)
	var other: float = _land(x, z + _step) if lower else _land(x + _step, z)
	var dx: float = far - other if lower else other - near
	var dz: float = other - near if lower else far - other
	return (global_basis * Vector3(-dx, _step, -dz)).normalized()


func surface_at(world_position: Vector3) -> SurfaceSpec:
	var local: Vector3 = to_local(world_position)
	if _field(local, Field.ROAD) < 0.0 or _field(local, Field.WALK) < 0.0:
		return Surfaces.get_surface(&"tarmac")
	if _field(local, Field.YARD) < 0.0:
		return Surfaces.get_surface(&"gravel")
	return Surfaces.get_surface(&"grass" if _field(local, Field.GREEN) < 0.0 else &"hardpack")


## Whether a point is on a raised pavement or on the island of a roundabout.
func on_pavement(at: Vector3) -> bool:
	return _on_pavement(to_local(at))


## On the left lane of the main street, looking along it.
func spawn_transform() -> Transform3D:
	var at := Vector2(_place["start"]["at"][0], _place["start"]["at"][1])
	var to := Vector2(_place["start"]["towards"][0], _place["start"]["towards"][1])
	var way: Vector2 = to - at
	var here := Vector3(at.x, _land(at.x, at.y), at.y)
	return global_transform * Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), here)


func zones() -> Array[StringName]:
	var result: Array[StringName] = [&"start"]
	for landmark: Dictionary in _place["landmarks"]:
		result.append(StringName(landmark["id"]))
	return result


func zone_center(zone: StringName) -> Vector3:
	for landmark: Dictionary in _place["landmarks"]:
		if landmark["id"] == String(zone):
			var at := Vector3(landmark["at"][0], 0.0, landmark["at"][1])
			at.y = _land(at.x, at.z) + (KERB if _on_pavement(at) else 0.0)
			return to_global(at)
	if zone != &"start":
		push_warning("Unknown zone '%s'" % zone)
	return spawn_transform().origin


## Known places that the map does not have: {id, at: [x, z], height, note}.
func landmarks() -> Array:
	return _place["landmarks"]


## Every street as {kind, points: [[x, z], ...]}, the form RoadNet.build() takes.
func roads() -> Array:
	var result: Array = []
	for street: Dictionary in _info["streets"]:
		result.append({"kind": street["kind"], "points": street["line"]})
	return result


## The same with everything known: kind, one (way only, along the line), round, bridge, width and walk
## (the pavement on either side) in metres, line.
func streets() -> Array:
	return _info["streets"]


## {shape: ring of [x, z], floors, known (floors are from the map), kind, seed 0 to 65535}.
func buildings() -> Array:
	return _info["buildings"]


## Where the middle of this piece is in the frame shared by all of Kenya (see region/source/country.js).
func offset() -> Vector2:
	return Vector2(_info["offset"][0], _info["offset"][1])


func extent() -> Vector2:
	return Vector2(_half, _half) * 2.0


func _on_pavement(local: Vector3) -> bool:
	return _field(local, Field.WALK) < 0.0 and _field(local, Field.ROAD) >= 0.0


func _field(local: Vector3, channel: Field) -> float:
	var gx: float = clampf((local.x + _half) / _field_step - 0.5, 0.0, _field_size - 1.001)
	var gz: float = clampf((local.z + _half) / _field_step - 0.5, 0.0, _field_size - 1.001)
	var i: int = (int(gz) * _field_size + int(gx)) * 4 + channel
	var row: int = _field_size * 4
	var near: float = lerpf(_fields[i], _fields[i + 4], gx - int(gx))
	var far: float = lerpf(_fields[i + row], _fields[i + row + 4], gx - int(gx))
	return (lerpf(near, far, gz - int(gz)) / 127.5 - 1.0) * _field_far


## The bare land, on the same triangles as are drawn.
func _land(x: float, z: float) -> float:
	var gx: float = clampf((x + _half) / _step, 0.0, _columns - 1)
	var gz: float = clampf((z + _half) / _step, 0.0, _columns - 1)
	var i: int = mini(int(gx), _columns - 2)
	var j: int = mini(int(gz), _columns - 2)
	var fx: float = gx - i
	var fz: float = gz - j
	var k: int = j * _columns + i
	var near: float = _heights[k]
	var far: float = _heights[k + _columns + 1]
	if fx >= fz:
		var east: float = _heights[k + 1]
		return near + (east - near) * fx + (far - east) * fz
	var south: float = _heights[k + _columns]
	return near + (far - south) * fx + (south - near) * fz


# Building it.

func _ground_material(fields: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://world/city/city_ground.gdshader")
	material.set_shader_parameter(&"fields", fields)
	material.set_shader_parameter(&"land", _half * 2.0)
	material.set_shader_parameter(&"reach", _field_far)
	for texture: String in ["tarmac", "dust", "gravel", "litter"]:
		material.set_shader_parameter(StringName(texture), load(TEXTURES.path_join(texture + "_albedo.webp")))
	material.set_shader_parameter(&"tarmac_normal", load(TEXTURES.path_join("tarmac_normal.webp")))
	return material


func _build_land() -> void:
	var vertices: PackedVector3Array = []
	var normals: PackedVector3Array = []
	var indices: PackedInt32Array = []
	for j: int in _columns:
		for i: int in _columns:
			var x: float = i * _step - _half
			var z: float = j * _step - _half
			vertices.append(Vector3(x, _heights[j * _columns + i], z))
			normals.append(Vector3(_land(x - _step, z) - _land(x + _step, z), 2.0 * _step,
					_land(x, z - _step) - _land(x, z + _step)).normalized())
			if i < _columns - 1 and j < _columns - 1:
				var a: int = j * _columns + i
				indices.append_array([a, a + 1, a + _columns + 1, a, a + _columns + 1, a + _columns])
	var faces: PackedVector3Array = []
	for index: int in indices:
		faces.append(vertices[index])
	_add_piece("Land", vertices, normals, indices, faces, _material)


func _build_pavements() -> void:
	var about: Dictionary = _info["pavements"]
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(_path("map_data/pavements.bin"))
	bytes = bytes.decompress(int(about["bytes"]), FileAccess.COMPRESSION_DEFLATE)
	assert(bytes.size() == int(about["bytes"]), "pavements.bin of %s is damaged" % id)
	var material: ShaderMaterial = _material.duplicate()
	material.set_shader_parameter(&"raised", true)
	var scale_by: float = 1.0 / float(about["scale"])
	var at: int = 0
	var tiles: Array = about["tiles"]
	for n: int in tiles.size():
		var vertices: PackedVector3Array = []
		var normals: PackedVector3Array = []
		for i: int in int(tiles[n][0]):
			var x: float = bytes.decode_s16(at) * scale_by
			var z: float = bytes.decode_s16(at + 2) * scale_by
			at += 4
			vertices.append(Vector3(x, _land(x, z) + KERB, z))
			normals.append(Vector3.UP)
		for i: int in int(tiles[n][1]) >> 1:
			var a := Vector3(bytes.decode_s16(at), 0.0, bytes.decode_s16(at + 2)) * scale_by
			var b := Vector3(bytes.decode_s16(at + 4), 0.0, bytes.decode_s16(at + 6)) * scale_by
			at += 8
			a.y = _land(a.x, a.z) + KERB
			b.y = _land(b.x, b.z) + KERB
			var down := Vector3(0.0, -KERB - 0.05, 0.0)
			vertices.append_array([b, a, a + down, b, a + down, b + down])
			var out := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized()
			for corner: int in 6:
				normals.append(out)
		if not vertices.is_empty():
			_add_piece("Pavement_%d" % n, vertices, normals, [], vertices, material)


func _add_piece(title: String, vertices: PackedVector3Array, normals: PackedVector3Array,
		indices: PackedInt32Array, faces: PackedVector3Array, material: Material) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var tangents: PackedFloat32Array = []
	var uvs: PackedVector2Array = []
	for vertex: Vector3 in vertices:
		tangents.append_array([1.0, 0.0, 0.0, 1.0])
		uvs.append(Vector2(vertex.x, vertex.z))
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not indices.is_empty():
		arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = title + "Mesh"
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.name = title
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(collider)
	body.add_child(instance)
	_ground.add_child(body)


## Looks only: plain country from the edge of the land out into the haze.
func _build_apron() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var last: int = _columns - 1
	var edge: Array[Vector2i] = []
	for i: int in last:
		edge.append(Vector2i(i, 0))
	for i: int in last:
		edge.append(Vector2i(last, i))
	for i: int in last:
		edge.append(Vector2i(last - i, last))
	for i: int in last:
		edge.append(Vector2i(0, last - i))
	for n: int in edge.size():
		var a: Vector2i = edge[n]
		var b: Vector2i = edge[(n + 1) % edge.size()]
		var near_a := Vector3(a.x * _step - _half, _heights[a.y * _columns + a.x], a.y * _step - _half)
		var near_b := Vector3(b.x * _step - _half, _heights[b.y * _columns + b.x], b.y * _step - _half)
		var far_a := Vector3(near_a.x * APRON, near_a.y, near_a.z * APRON)
		var far_b := Vector3(near_b.x * APRON, near_b.y, near_b.z * APRON)
		for corner: Vector3 in [near_a, far_a, near_b, near_b, far_a, far_b]:
			tool.add_vertex(corner)
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(0.42, 0.40, 0.25)
	earth.roughness = 1.0
	earth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = "Apron"
	instance.mesh = tool.commit()
	instance.material_override = earth
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## White paint down the middle of the wider streets.
func _build_dashes() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for dash: Array in _info["dashes"]:
		var along := Vector2(dash[2], dash[3]).normalized() * 1.0
		var side: Vector2 = along.orthogonal() * 0.055
		var middle := Vector2(dash[0], dash[1])
		var corners: Array[Vector3] = []
		for corner: Vector2 in [middle - along + side, middle + along + side, middle + along - side, middle - along - side]:
			corners.append(Vector3(corner.x, _land(corner.x, corner.y) + 0.012, corner.y))
		for i: int in [0, 1, 2, 0, 2, 3]:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(corners[i])
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.62, 0.61, 0.56)
	paint.roughness = 0.8
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var instance := MeshInstance3D.new()
	instance.name = "Dashes"
	instance.mesh = tool.commit()
	instance.material_override = paint
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Plain boxes with the real footprints and heights, until the building kits stand there.
func show_blocks() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for building: Dictionary in _info["buildings"]:
		var ring: PackedVector2Array = []
		var low: float = INF
		var high: float = -INF
		for corner: Array in building["shape"]:
			ring.append(Vector2(corner[0], corner[1]))
			var ground: float = _land(corner[0], corner[1])
			low = minf(low, ground)
			high = maxf(high, ground)
		var roof: float = high + PLINTH + FLOOR * float(building["floors"])
		var tone: float = 0.55 + float(building["seed"]) / 65536.0 * 0.3
		tool.set_color(Color(tone, tone * 0.95, tone * 0.86))
		for i: int in ring.size():
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % ring.size()]
			tool.set_normal(Vector3(b.y - a.y, 0.0, a.x - b.x).normalized())
			for corner: Vector3 in [Vector3(b.x, roof, b.y), Vector3(a.x, roof, a.y), Vector3(a.x, low - 0.3, a.y),
					Vector3(b.x, roof, b.y), Vector3(a.x, low - 0.3, a.y), Vector3(b.x, low - 0.3, b.y)]:
				tool.add_vertex(corner)
		tool.set_normal(Vector3.UP)
		for i: int in Geometry2D.triangulate_polygon(ring):
			tool.add_vertex(Vector3(ring[i].x, roof, ring[i].y))
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.vertex_color_is_srgb = true
	plain.cull_mode = BaseMaterial3D.CULL_DISABLED
	plain.roughness = 0.95
	var instance := MeshInstance3D.new()
	instance.name = "Blocks"
	instance.mesh = tool.commit()
	instance.material_override = plain
	add_child(instance)
	instance.create_trimesh_collision()
