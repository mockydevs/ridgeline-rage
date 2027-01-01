class_name AnimalModel
extends RefCounted
## Puts a built animal (assets/animals/<kind>.glb, see source/build.py) into its coat: one material for
## all four detail levels, each shown over its own range of distance, and every clip looping
## but those its build says play `once`. A kind in FUR also wears, on its near level, shells of short
## hair and wet eyes drawn over that material.

const DIR: String = "res://assets/animals"
## Metres from the camera at which the near, middle, far and very far levels end.
const RANGES: Array[float] = [18.0, 45.0, 110.0, 400.0]
const LEVELS: Array[String] = ["near", "mid", "far", "vfar"]
const FUR_SHADER: Shader = preload("res://assets/animals/fur.gdshader")
const EYE_SHADER: Shader = preload("res://assets/animals/eye.gdshader")
## Per kind with fur: `length`, the longest body hair in metres (the vertex colour's r is a share of
## it, from <coat>.py fur_length); `cell`, metres between strands; `lie`, how far a hair bends along
## the skin, in lengths; `shells`, how many layers draw it close up (the cost is nearly all here); `eyes`, whether the build
## says where the eyes look (eye_frame), for the wet eye to be drawn.
const FUR: Dictionary = {
	"lioness": {"length": 0.014, "cell": 0.001, "lie": 0.85, "shells": 10, "eyes": true},
	"lion": {"length": 0.015, "cell": 0.001, "lie": 0.85, "shells": 8, "eyes": true},
	"zebra": {"length": 0.020, "cell": 0.001, "lie": 0.75, "shells": 8, "eyes": false},
	"giraffe": {"length": 0.022, "cell": 0.001, "lie": 0.75, "shells": 8, "eyes": false},
	"buffalo": {"length": 0.030, "cell": 0.0012, "lie": 0.82, "shells": 6, "eyes": false},
	"wildebeest": {"length": 0.022, "cell": 0.001, "lie": 0.78, "shells": 6, "eyes": false},
	"cow": {"length": 0.016, "cell": 0.0011, "lie": 0.85, "shells": 5, "eyes": false},
	"goat": {"length": 0.030, "cell": 0.0013, "lie": 0.75, "shells": 5, "eyes": false},
	"warthog": {"length": 0.022, "cell": 0.0019, "lie": 0.74, "shells": 5, "eyes": false},
}

## Metres from the camera by which each third of the shells has faded out (the last: all of them).
const TIERS: Array[float] = [5.0, 6.5, 9.0]

## Fur and wet eyes on the models dressed from now on; false for weak machines and headless runs.
static var fur_on: bool = true

static var _materials: Dictionary = {}
static var _furs: Dictionary = {}
static var _rested: Dictionary = {}
static var _random: ImageTexture3D


static func info(kind: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [DIR, kind])) as Dictionary


static func material(kind: String, coat: int) -> StandardMaterial3D:
	var key: String = "%s%d" % [kind, coat]
	if not _materials.has(key):
		var coats: Array = info(kind)["coats"]
		var made := StandardMaterial3D.new()
		made.resource_name = kind + "_coat"
		made.albedo_texture = load("%s/%s" % [DIR, coats[coat % coats.size()]]) as Texture2D
		made.normal_enabled = true
		made.normal_texture = load("%s/%s_normal.jpg" % [DIR, kind]) as Texture2D
		made.roughness_texture = load("%s/%s_rough.jpg" % [DIR, kind]) as Texture2D
		made.roughness = 1.0
		made.metallic_specular = 0.15 if FUR.has(kind) else 0.3
		made.rim_enabled = true  # the soft sheen of short hair against the light
		made.rim = 0.06 if FUR.has(kind) else 0.12
		made.rim_tint = 0.6
		made.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		cut_out(made, kind)
		_materials[key] = made
	return _materials[key] as StandardMaterial3D


## A kind that wears hair cards (a mane) has the hair cut out of its coat by the alpha, with the
## edges smoothed by the anti-aliasing.
static func cut_out(made: StandardMaterial3D, kind: String) -> void:
	if not info(kind).get("cutout", false):
		return
	made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	made.alpha_scissor_threshold = 0.4
	made.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	made.alpha_antialiasing_edge = 0.3


## The passes laid over a near level: the wet eyes, then the fur's shells from the root out. `tier`
## leaves out the shells that have faded away by that distance (see TIERS).
static func fur(kind: String, coat: int, tier: int = 0) -> ShaderMaterial:
	var key: String = "%s%d_%d" % [kind, coat, tier]
	if not _furs.has(key):
		var how: Dictionary = FUR[kind]
		var skin: StandardMaterial3D = material(kind, coat)
		var first: ShaderMaterial = null
		if how["eyes"]:
			first = ShaderMaterial.new()
			first.resource_name = kind + "_eye"
			first.shader = EYE_SHADER
		var last: ShaderMaterial = first
		var shells: int = how["shells"]
		for i: int in shells:
			# further off fewer shells draw the coat: every other one goes first, then half the rest
			var goes: int = 0 if i % 2 == 1 else (1 if i % 4 == 2 else 2)
			if goes < tier:
				continue
			var layer := ShaderMaterial.new()
			layer.resource_name = "%s_fur%d" % [kind, i]
			layer.shader = FUR_SHADER
			layer.set_shader_parameter(&"coat_map", skin.albedo_texture)
			layer.set_shader_parameter(&"normal_map", skin.normal_texture)
			layer.set_shader_parameter(&"noise_map", _noise())
			layer.set_shader_parameter(&"shell", (i + 0.6) / shells)
			layer.set_shader_parameter(&"fur_length", how["length"])
			layer.set_shader_parameter(&"cell", how["cell"])
			layer.set_shader_parameter(&"lie", how["lie"])
			layer.set_shader_parameter(&"fade", Vector2(TIERS[goes] - (1.5 if goes < 2 else 3.0), TIERS[goes]))
			if last == null:
				first = layer
			else:
				last.next_pass = layer
			last = layer
		_furs[key] = first
	return _furs[key] as ShaderMaterial


## Which way the hair lies on each vertex of a surface's arrays, out of the vertex colours' b and a
## and the vertex's own tangent space.
static func flow_at_rest(arrays: Array) -> PackedVector3Array:
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var made := PackedVector3Array()
	made.resize(normals.size())
	for i: int in normals.size():
		var tangent := Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
		var other: Vector3 = normals[i].cross(tangent) * tangents[i * 4 + 3]
		made[i] = tangent * (colours[i].b * 2.0 - 1.0) + other * (colours[i].a * 2.0 - 1.0)
	return made


## A small block of random values, for the tufts.
static func _noise() -> ImageTexture3D:
	if _random == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var slices: Array[Image] = []
		for z: int in 32:
			var values := PackedByteArray()
			values.resize(32 * 32)
			for i: int in values.size():
				values[i] = rng.randi_range(0, 255)
			slices.append(Image.create_from_data(32, 32, false, Image.FORMAT_L8, values))
		_random = ImageTexture3D.new()
		_random.create(Image.FORMAT_L8, 32, 32, 32, false, slices)
	return _random


## The mesh again with each vertex's resting place in CUSTOM0, for the strands to hold on to, and in
## CUSTOM1 the way its hair lies there at rest.
static func _with_rest(mesh: ArrayMesh) -> ArrayMesh:
	if _rested.has(mesh):
		return _rested[mesh]
	var made := ArrayMesh.new()
	made.resource_name = mesh.resource_name
	made.blend_shape_mode = mesh.blend_shape_mode
	for i: int in mesh.get_blend_shape_count():
		made.add_blend_shape(mesh.get_blend_shape_name(i))
	for surface: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(surface)
		var places := PackedFloat32Array()
		var lies := PackedFloat32Array()
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var flows: PackedVector3Array = flow_at_rest(arrays)
		for i: int in vertices.size():
			places.append_array([vertices[i].x, vertices[i].y, vertices[i].z])
			lies.append_array([flows[i].x, flows[i].y, flows[i].z])
		arrays[Mesh.ARRAY_CUSTOM0] = places
		arrays[Mesh.ARRAY_CUSTOM1] = lies
		var flags: int = Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		flags |= Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
		flags |= mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		made.add_surface_from_arrays(mesh.surface_get_primitive_type(surface), arrays,
				mesh.surface_get_blend_shape_arrays(surface), {}, flags)
		made.surface_set_material(surface, mesh.surface_get_material(surface))
	_rested[mesh] = made
	_rested[made] = made
	return made


## True for a mesh built with the fur's vertex colours (a model not yet rebuilt has none).
static func _has_colours(mesh: Mesh) -> bool:
	return mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR != 0


## Dresses a freshly instantiated model. `use` replaces the material where textures are not imported.
static func dress(model: Node3D, kind: String, coat: int, use: Material = null) -> void:
	var worn: Material = use if use != null else material(kind, coat)
	# a coat may ask for a shorter mane: the models that have one carry it as the blend shape "short"
	var short: Array = info(kind).get("short", [])
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.material_override = worn
		var shape: int = mesh.find_blend_shape_by_name(&"short")
		if shape >= 0 and not short.is_empty():
			mesh.set_blend_shape_value(shape, float(short[coat % short.size()]))
		var level: int = LEVELS.find(String(mesh.name).rsplit("_", true, 1)[-1])  # "elephant_bull_near" is near too
		if level >= 0:
			mesh.visibility_range_begin = 0.0 if level == 0 else RANGES[level - 1]
			mesh.visibility_range_end = RANGES[level]
		if level == 0 and fur_on and use == null and FUR.has(kind) and _has_colours(mesh.mesh):
			mesh.mesh = _with_rest(mesh.mesh as ArrayMesh)
			mesh.material_overlay = fur(kind, coat)
			var thinner := FurByDistance.new()
			thinner.name = "Fur"
			thinner.mesh = mesh
			thinner.kind = kind
			thinner.coat = coat
			model.add_child(thinner)
	var clips: Dictionary = info(kind)["clips"]
	for node: Node in model.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		for clip: StringName in player.get_animation_list():
			var once: bool = clips.has(String(clip)) and bool(clips[String(clip)].get("once", false))
			player.get_animation(clip).loop_mode = Animation.LOOP_NONE if once else Animation.LOOP_LINEAR


static func make(kind: String = "zebra", coat: int = 0) -> Node3D:
	var model: Node3D = (load("%s/%s.glb" % [DIR, kind]) as PackedScene).instantiate() as Node3D
	dress(model, kind, coat)
	return model


## Lays on a near level only the shells that can still be seen from the camera's distance: a shell
## faded out in its shader still costs all its vertices, in every shadow map too.
class FurByDistance extends Node:
	var mesh: MeshInstance3D
	var kind: String
	var coat: int
	var _tier: int = 0

	func _process(_delta: float) -> void:
		var camera: Camera3D = get_viewport().get_camera_3d()
		if camera == null or not mesh.is_inside_tree():
			return
		var away: float = camera.global_position.distance_to(mesh.global_position)
		var tier: int = 0
		while tier < TIERS.size() and away > TIERS[tier]:
			tier += 1
		if tier != _tier:
			_tier = tier
			mesh.material_overlay = AnimalModel.fur(kind, coat, tier)
