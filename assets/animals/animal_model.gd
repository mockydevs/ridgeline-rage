class_name AnimalModel
extends RefCounted
## Puts a built animal (assets/animals/<kind>.glb, see source/build.py) into its coat: one material for
## all four detail levels, each shown over its own range of distance, and every clip looping.

const DIR: String = "res://assets/animals"
## Metres from the camera at which the near, middle, far and very far levels end.
const RANGES: Array[float] = [18.0, 45.0, 110.0, 400.0]
const LEVELS: Array[String] = ["near", "mid", "far", "vfar"]

static var _materials: Dictionary = {}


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
		made.metallic_specular = 0.3
		made.rim_enabled = true  # the soft sheen of short hair against the light
		made.rim = 0.12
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
	for node: Node in model.find_children("*", "AnimationPlayer", true, false):
		var player := node as AnimationPlayer
		for clip: StringName in player.get_animation_list():
			player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR


static func make(kind: String = "zebra", coat: int = 0) -> Node3D:
	var model: Node3D = (load("%s/%s.glb" % [DIR, kind]) as PackedScene).instantiate() as Node3D
	dress(model, kind, coat)
	return model
