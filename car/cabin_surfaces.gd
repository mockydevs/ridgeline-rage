class_name CabinSurfaces
extends RefCounted
## The surfaces inside a car, one material to each name the cabins are built with, from the picture
## sets in assets/vehicles/surfaces/ (<base>_albedo.png, _normal.png, _roughness.png). The colour
## is the model's own, per vertex: each picture is brightened so that its mean is white, and only
## its grain lightens and darkens the model.

const DIR: String = "res://assets/vehicles/surfaces"
## name -> [base of the file names or "" for none, width of a tile m, roughness without a picture,
## metallic, specular, depth of the grain, mean of the albedo picture (sRGB)]
const KINDS: Dictionary = {
	"SoftPlastic": ["plastic", 0.18, 0.78, 0.0, 0.35, 1.0, 0.20],
	"GlossBlack": ["", 1.0, 0.16, 0.0, 0.6, 0.0, 1.0],
	"Metal": ["metal", 0.10, 0.3, 0.85, 0.5, 0.8, 0.293],
	"Leather": ["leather", 0.20, 0.5, 0.0, 0.45, 1.2, 0.16],
	"Perforated": ["perforated", 0.17, 0.5, 0.0, 0.4, 1.2, 0.247],
	"Cloth": ["cloth", 0.20, 0.8, 0.0, 0.2, 1.2, 0.232],
	"Headlining": ["headlining", 0.20, 0.82, 0.0, 0.1, 1.0, 0.655],
	"Carpet": ["carpet", 0.22, 0.95, 0.0, 0.05, 1.5, 0.194],
	"Grille": ["grille", 0.13, 0.4, 0.6, 0.4, 1.2, 0.140],
}

static var _made: Dictionary = {}


static func material(label: String) -> StandardMaterial3D:
	if not _made.has(label):
		_made[label] = _make(label, KINDS.get(label, KINDS["SoftPlastic"]))
	return _made[label]


static func _make(label: String, kind: Array) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.resource_name = label
	made.vertex_color_use_as_albedo = true
	made.roughness = kind[2]
	made.metallic = kind[3]
	made.metallic_specular = kind[4]
	var base: String = DIR.path_join(str(kind[0]))
	if str(kind[0]).is_empty():
		return made
	# Laid over each part from three sides in its own space, so a turning wheel keeps its grain.
	made.uv1_triplanar = true
	made.uv1_scale = Vector3.ONE / float(kind[1])
	made.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	made.albedo_texture = load(base + "_albedo.png")
	var gain: float = 1.0 / Color(float(kind[6]), 0.0, 0.0).srgb_to_linear().r
	made.albedo_color = Color(gain, gain, gain).linear_to_srgb()
	made.normal_enabled = true
	made.normal_texture = load(base + "_normal.png")
	made.normal_scale = kind[5]
	made.roughness = 1.0
	made.roughness_texture = load(base + "_roughness.png")
	made.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return made
