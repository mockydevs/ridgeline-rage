class_name PlantLibrary
extends RefCounted
## Every plant and rock: meshes per level, materials, distances and collision shapes.
## The assets are built by assets/plants/source/build.py.

const FOLDER: String = "res://assets/plants/"
const LEVELS: Array[String] = ["near", "mid", "far"]
const MAX_PUSHERS: int = 4

static var _meta: Dictionary = {}
static var _order: Array[StringName] = []
static var _info: Dictionary = {}
static var _materials: Dictionary = {}


static func kinds() -> Array[StringName]:
	_load_meta()
	return _order.duplicate()


## Keys: kind, category (tree, shrub, grass, ground, wood, crop, rock), meshes (near, mid, far),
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
	}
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


static func material_for(name: String) -> ShaderMaterial:
	return _material(name)


static func _wind_materials() -> Array[ShaderMaterial]:
	return [_material("foliage"), _material("grass"), _material("solid"), _material("far"),
			_material("grassfar")]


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
		"grassfar":
			material.shader = load("res://world/plants/plant_foliage.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_far.png"))
			material.set_shader_parameter(&"occlusion_strength", 0.0)
			material.set_shader_parameter(&"translucency", 0.4)
			material.set_shader_parameter(&"soil_height", 0.22)
			material.set_shader_parameter(&"shrink_range", Vector2(68.0, 97.0))
			material.set_shader_parameter(&"coverage_boost", 0.5)
		"far":
			material.shader = load("res://world/plants/plant_foliage.gdshader")
			material.set_shader_parameter(&"albedo_texture", load(FOLDER + "tex_far.png"))
			# Occlusion is already painted into the far cards.
			material.set_shader_parameter(&"occlusion_strength", 0.0)
			material.set_shader_parameter(&"translucency", 0.4)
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
