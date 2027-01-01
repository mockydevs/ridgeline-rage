class_name PlantLibrary
extends RefCounted
## Every plant and rock: meshes per level, materials, distances and collision shapes.
## The assets are built by assets/plants/source/build.py.

const FOLDER: String = "res://assets/plants/"
const LEVELS: Array[String] = ["near", "mid", "far"]
const MAX_PUSHERS: int = 4
const FAR_TILES: int = 88 ## of tex_far.png; SLOTS in plant_billboard.gdshader

static var _meta: Dictionary = {}
static var _order: Array[StringName] = []
static var _info: Dictionary = {}
static var _materials: Dictionary = {}
static var _card: ArrayMesh
static var _shadows: Dictionary = {}
static var _crowns: Dictionary = {}
static var _variants: Dictionary = {} # [material name, level range] -> ShaderMaterial
static var _ranged: Dictionary = {} # [mesh, level range] -> ArrayMesh


static func kinds() -> Array[StringName]:
	_load_meta()
	return _order.duplicate()


## Keys: kind, category (tree, shrub, bush, grass, ground, wood, crop, rock), billboard (empty when
## the far level is plain geometry), meshes (near, mid, far),
## distances (metres at which each level ends), collision {type, shape, offset},
## density (suggested plants per 100 m2), height, radius (metres), triangles (per level).
static func scene_info(kind: StringName) -> Dictionary:
	_load_meta()
	if _info.has(kind):
		return _info[kind]
	if not _meta.has(kind):
		push_error("PlantLibrary: unknown kind %s" % kind)
		return {}
	var meta: Dictionary = _meta[kind]
	var scene: Node = (load(FOLDER + String(kind) + ".glb") as PackedScene).instantiate()
	var meshes: Array[Mesh] = []
	for level: String in LEVELS:
		var node: MeshInstance3D = scene.find_child(level, true, false) as MeshInstance3D
		var mesh: ArrayMesh = node.mesh as ArrayMesh
		for surface: int in mesh.get_surface_count():
			var source: Material = mesh.surface_get_material(surface)
			if source is ShaderMaterial:
				continue
			mesh.surface_set_material(surface, _material(source.resource_name))
		meshes.append(mesh)
	scene.free()
	var distances: Array[float] = []
	var triangles: Array[int] = []
	for i: int in 3:
		distances.append(float(meta["distances"][i]))
		triangles.append(int(meta["triangles"][i]))
	var info: Dictionary = {
		"kind": kind,
		"category": StringName(meta["category"]),
		"meshes": meshes,
		"distances": distances,
		"triangles": triangles,
		"density": float(meta["density"]),
		"height": float(meta["height"]),
		"radius": float(meta["radius"]),
		"collision": _collision(meta["collision"], meshes[1]),
		"billboard": meta.get("billboard", {}),
	}
	if not info["billboard"].is_empty():
		# The card turns in the shader, so it needs room in every direction.
		var board: Dictionary = meta["billboard"]
		var reach: float = maxf(float(board["half"]), float(board["radius"])) * 1.5
		(meshes[2] as ArrayMesh).custom_aabb = AABB(Vector3(-reach, -1.0, -reach),
				Vector3(reach * 2.0, float(board["high"]) + 2.0, reach * 2.0))
	_info[kind] = info
	return info


## strength 1 is a steady breeze, 0 is still air.
static func set_wind(direction: Vector2, strength: float) -> void:
	for material: ShaderMaterial in _wind_materials():
		material.set_shader_parameter(&"wind_direction", direction)
		material.set_shader_parameter(&"wind_strength", strength)


## Up to four (x, y, z, radius) spheres that soft plants bend away from.
static func set_pushers(pushers: PackedVector4Array) -> void:
	var list: PackedVector4Array = pushers.duplicate()
	list.resize(MAX_PUSHERS)
	for material: ShaderMaterial in _wind_materials():
		material.set_shader_parameter(&"pushers", list)


## The bush country seen from above, for the terrain to wear beyond the far cards:
## albedo_height (colour, canopy height in alpha as a share of height_metres), normal_roughness,
## a second tile of the same kind (albedo_height_b, normal_roughness_b) to mix in by large-scale
## noise and turned, so the repeat does not show, tile_metres, height_metres and colour (its average, as stored in the texture).
static func canopy() -> Dictionary:
	var json: JSON = load(FOLDER + "plants.json")
	var data: Dictionary = json.data["canopy"]
	var colour: Array = data["colour"]
	return {
		"albedo_height": load(FOLDER + "tex_canopy.png"),
		"normal_roughness": load(FOLDER + "tex_canopy_normal.png"),
		"albedo_height_b": load(FOLDER + "tex_canopy_b.png"),
		"normal_roughness_b": load(FOLDER + "tex_canopy_b_normal.png"),
		"tile_metres": float(data["tile_metres"]),
		"height_metres": float(data["height_metres"]),
		"colour": Color(colour[0], colour[1], colour[2]),
	}


## What a tree casts from farther away: one small lump for each part of its crown where there are leaves,
## and its trunk. Solid, so it is far cheaper than the leaves, and it still has the tree's own outline.
static func crown_shadow(kind: StringName) -> ArrayMesh:
	if _crowns.has(kind):
		return _crowns[kind]
	var info: Dictionary = scene_info(kind)
	var mesh: Mesh = (info["meshes"] as Array[Mesh])[1]
	var size: float = maxf(float(info["billboard"]["radius"]) * 0.36, 0.4)
	var lumps: Dictionary = {} # cell -> [how many, sum of places, lowest, highest]
	var bottom: float = INF
	for index: int in mesh.get_surface_count():
		var paint: ShaderMaterial = mesh.surface_get_material(index) as ShaderMaterial
		if paint == null or paint == _material("solid"):
			continue
		for at: Vector3 in mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var cell: Vector3i = Vector3i((at / size).floor())
			var lump: Array = lumps.get(cell, [0, Vector3.ZERO, at, at])
			lumps[cell] = [lump[0] + 1, lump[1] + at, (lump[2] as Vector3).min(at), (lump[3] as Vector3).max(at)]
			bottom = minf(bottom, at.y)
	if lumps.is_empty():
		return shadow_mesh(kind, 0.38)
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell: Vector3i in lumps:
		var lump: Array = lumps[cell]
		var centre: Vector3 = lump[1] / float(lump[0])
		var reach: Vector3 = ((lump[3] - lump[2]) * 0.5).max(Vector3.ONE * size * 0.2)
		for side: int in 8:
			var x: Vector3 = Vector3(reach.x if side & 1 else -reach.x, 0.0, 0.0)
			var y: Vector3 = Vector3(0.0, reach.y if side & 2 else -reach.y, 0.0)
			var z: Vector3 = Vector3(0.0, 0.0, reach.z if side & 4 else -reach.z)
			var outward: bool = (x.x > 0.0) == ((y.y > 0.0) == (z.z > 0.0))
			surface.add_vertex(centre + x)
			surface.add_vertex(centre + (z if outward else y))
			surface.add_vertex(centre + (y if outward else z))
	var thick: float = float(info["height"]) * 0.014
	var top: float = lerpf(bottom, float(info["height"]), 0.4)
	for side: int in 3:
		var a: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * side / 3.0) * thick
		var b: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * (side + 1) / 3.0) * thick
		surface.add_vertex(a)
		surface.add_vertex(Vector3(0.0, top, 0.0))
		surface.add_vertex(b)
	var made: ArrayMesh = surface.commit()
	_crowns[kind] = made
	return made


## One square, 0 to 1 in UV, for the merged far cards.
## from: where the lump starts, as a share of the plant's height.
static func shadow_mesh(kind: StringName, from: float = 0.0) -> ArrayMesh:
	if _shadows.has(kind):
		return _shadows[kind]
	var box: Dictionary = scene_info(kind)["billboard"]
	var high: float = box["high"]
	var low: float = maxf(float(box["low"]), high * from)
	var radius: float = float(box["radius"]) * 0.72
	var sides: int = 8
	var rings: Array[Vector2] = [Vector2(0.0, 0.4), Vector2(0.3, 0.95), Vector2(0.62, 1.0), Vector2(0.9, 0.0)]
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var point: Callable = func(ring: int, side: int) -> Vector3:
		# Lumpy, so that the shadow has no smooth round edge.
		var reach: float = radius * rings[ring].y * (0.8 + 0.4 * fposmod((side % sides) * 0.618 + ring * 0.37, 1.0))
		var angle: float = TAU * side / sides
		return Vector3(cos(angle) * reach, lerpf(maxf(low, 0.0), high, rings[ring].x), sin(angle) * reach)
	for ring: int in rings.size() - 1:
		for side: int in sides:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				surface.add_vertex(point.call(ring + corner.y, side + corner.x))
	var mesh: ArrayMesh = surface.commit()
	_shadows[kind] = mesh
	return mesh


static func card_mesh() -> ArrayMesh:
	if _card != null:
		return _card
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 1, 0), Vector3(1, 1, 0),
			Vector3(-1, 0, 0), Vector3(1, 0, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1),
			Vector2(1, -1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2])
	_card = ArrayMesh.new()
	_card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_card.surface_set_material(0, _material("far"))
	return _card


static func _set_boxes(material: ShaderMaterial) -> void:
	_load_meta()
	var boxes: PackedVector4Array = PackedVector4Array()
	var extras: PackedVector4Array = PackedVector4Array()
	boxes.resize(FAR_TILES)
	extras.resize(FAR_TILES)
	for kind: StringName in _order:
		var board: Dictionary = _meta[kind].get("billboard", {})
		if board.is_empty():
			continue
		var slot: int = int(board["slot"])
		boxes[slot] = Vector4(board["half"], board["low"], board["high"], board["radius"])
		var more: Array = board.get("more", [])
		var first: int = 0 if more.is_empty() else int(more[0]["slot"])
		extras[slot] = Vector4(board["shrink"][0], board["shrink"][1], board["soil"], first)
		for other: Dictionary in more:
			var index: int = int(other["slot"])
			boxes[index] = Vector4(other["half"], other["low"], other["high"], other["radius"])
			extras[index] = Vector4(board["shrink"][0], board["shrink"][1], board["soil"], 0.0)
	material.set_shader_parameter(&"boxes", boxes)
	material.set_shader_parameter(&"extras", extras)


static func material_for(name: String) -> ShaderMaterial:
	return _material(name)


## The same mesh, drawing each instance only while it is this far from the camera (see
## plant_level.gdshaderinc). level_range is begin, end and raggedness of the end in metres.
static func ranged_mesh(mesh: Mesh, level_range: Vector3, ragged_begin: float = 0.0) -> ArrayMesh:
	var key: Array = [mesh.get_instance_id(), level_range, ragged_begin]
	if _ranged.has(key):
		return _ranged[key]
	var copy: ArrayMesh = (mesh as ArrayMesh).duplicate()
	for surface: int in copy.get_surface_count():
		var base: ShaderMaterial = copy.surface_get_material(surface) as ShaderMaterial
		var variant_key: Array = [base.resource_name, level_range, ragged_begin]
		if not _variants.has(variant_key):
			var variant: ShaderMaterial = base.duplicate() as ShaderMaterial
			variant.set_shader_parameter(&"level_range", level_range)
			variant.set_shader_parameter(&"level_ragged_begin", ragged_begin)
			_variants[variant_key] = variant
		copy.surface_set_material(surface, _variants[variant_key])
	copy.custom_aabb = (mesh as ArrayMesh).custom_aabb
	_ranged[key] = copy
	return copy


## How pale dry grass is on the map that is built now, 0 to 1, and how grey-green the leaves of its bushes and trees.
static func bleach(share: float, olive: float = 0.0) -> void:
	for name: String in ["foliage", "leafy", "far"]:
		_material(name).set_shader_parameter(&"olive", olive)
	for key: Array in _variants:
		if key[0] in ["foliage", "leafy", "far"]:
			(_variants[key] as ShaderMaterial).set_shader_parameter(&"olive", olive)
	for name: String in ["grass", "far"]:
		_material(name).set_shader_parameter(&"bleached", share)
	for key: Array in _variants:
		if key[0] in ["grass", "far"]:
			(_variants[key] as ShaderMaterial).set_shader_parameter(&"bleached", share)


static func _wind_materials() -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = [_material("foliage"), _material("leafy"), _material("grass"),
			_material("solid")]
	for key: Array in _variants:
		if key[0] in ["foliage", "leafy", "grass", "solid"]:
			materials.append(_variants[key])
	return materials


static func _load_meta() -> void:
	if not _meta.is_empty():
		return
	var json: JSON = load(FOLDER + "plants.json")
	for entry: Dictionary in json.data["kinds"]:
		var kind: StringName = StringName(entry["kind"])
		_meta[kind] = entry
		_order.append(kind)


static func _material(name: String) -> ShaderMaterial:
	if _materials.has(name):
		return _materials[name]
	var material: ShaderMaterial = ShaderMaterial.new()
	match name:
		"solid":
			material.shader = load("res://world/plants/plant_solid.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_solid.png"))
			material.set_shader_parameter(&"normal_texture", load(FOLDER + "tex_solid_normal.png"))
		"rock":
			material.shader = load("res://world/plants/rock.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_rock.png"))
			material.set_shader_parameter(&"normal_texture", load(FOLDER + "tex_rock_normal.png"))
		"grass":
			material.shader = load("res://world/plants/plant_foliage.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_leaves.png"))
			material.set_shader_parameter(&"occlusion_strength", 0.7)
			# Hair-thin blades lose more to mipmapping than leaves do.
			material.set_shader_parameter(&"coverage_boost", 0.75)
			material.set_shader_parameter(&"translucency", 0.4)
			material.set_shader_parameter(&"soil_height", 0.22)
		"leafy":
			material.shader = load("res://world/plants/plant_foliage.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_leaves.png"))
			material.set_shader_parameter(&"edge_fade", 1.0)
			material.set_shader_parameter(&"coverage_boost", 0.42)
		"far":
			material.shader = load("res://world/plants/plant_billboard.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_far.png"))
			# Occlusion is already painted into the far cards.
			material.set_shader_parameter(&"occlusion_strength", 0.0)
			_set_boxes(material)
		_:
			material.shader = load("res://world/plants/plant_foliage.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_leaves.png"))
	material.resource_name = name
	_materials[name] = material
	return material


static func _collision(meta: Dictionary, mesh: Mesh) -> Dictionary:
	var type: StringName = StringName(meta["type"])
	var shape: Shape3D = null
	var offset: Vector3 = Vector3.ZERO
	match type:
		&"cylinder":
			var cylinder: CylinderShape3D = CylinderShape3D.new()
			cylinder.radius = float(meta["radius"])
			cylinder.height = float(meta["height"])
			offset = Vector3(0.0, cylinder.height * 0.5, 0.0)
			shape = cylinder
		&"convex":
			shape = mesh.create_convex_shape(true, false)
		&"trimesh":
			shape = mesh.create_trimesh_shape()
	return {"type": type, "shape": shape, "offset": offset}
