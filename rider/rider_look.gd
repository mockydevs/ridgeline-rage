class_name RiderLook
extends Resource
## Colours, jersey design, number and dirt for one rider. apply_to changes only the rider it is given.

## A range of natural skin tones, light to deep.
const SKIN_TONES: Array[Color] = [
	Color(0.88, 0.70, 0.58), Color(0.78, 0.58, 0.44), Color(0.67, 0.47, 0.33),
	Color(0.54, 0.39, 0.29), Color(0.43, 0.30, 0.22), Color(0.30, 0.205, 0.155),
	Color(0.21, 0.145, 0.115),
]

## Hair styles carried by the model, as meshes named Hair_<name>.
const HAIR: PackedStringArray = ["shaved", "crop", "twists", "cornrows"]
const LODS: int = 3
const GROUPS: PackedStringArray = ["Rider", "Head", "Helmet", "Goggles"]
const DUST := Color(0.42, 0.26, 0.15)
const TEXTURES := "res://assets/textures/bike/"
## slot: [texture set, tiling, normal depth]. Slots not listed keep the weave baked into the model.
const SURFACE_MAPS: Dictionary[String, Array] = {
	"helmet": ["plastic_smooth", 1.0, 0.25],
	"helmet_accent": ["plastic_smooth", 1.0, 0.25],
	"armour": ["plastic_grain", 1.0, 0.5],
	"boots": ["plastic_grain", 2.0, 0.8],
	"rubber": ["rubber", 2.0, 0.7],
	"metal": ["metal_brushed", 2.0, 0.4],
}
## Which pieces flutter, and how much.
const LOOSE: Dictionary[String, float] = {"jersey": 1.0, "jersey_accent": 1.0, "trousers": 0.65, "trousers_accent": 0.65}
const SLOTS: PackedStringArray = ["helmet", "helmet_accent", "goggle_lens", "jersey", "jersey_accent",
	"armour", "trousers", "trousers_accent", "gloves", "boots", "rubber", "metal", "skin"]
const DIGITS: PackedStringArray = [
	"01110 10001 10011 10101 11001 10001 01110", "00100 01100 00100 00100 00100 00100 01110",
	"01110 10001 00001 00110 01000 10000 11111", "11110 00001 00001 01110 00001 00001 11110",
	"00010 00110 01010 10010 11111 00010 00010", "11111 10000 11110 00001 00001 10001 01110",
	"00110 01000 10000 11110 10001 10001 01110", "11111 00001 00010 00100 01000 01000 01000",
	"01110 10001 10001 01110 10001 10001 01110", "01110 10001 10001 01111 00001 00010 01100",
]
const SHADER: String = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 tint : source_color;
uniform float roughness_value = 0.7;
uniform float metallic_value = 0.0;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roughness_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float tiling = 1.0;
uniform float normal_depth = 0.6;
uniform float dirt = 0.0;
uniform vec4 dust : source_color;
uniform bool beads = false;
uniform float cloth = 0.0; // how loose this piece hangs
instance uniform float wind = 0.0; // 0 still air, 1 flat out

// Bead-inspired band: white and blue borders round a run of red and yellow points on black.
vec3 bead_colour(float around, float across) {
	float row = floor(across * 9.0);
	float column = floor(around * 30.0);
	float point = abs(mod(column, 8.0) - 3.5);
	float middle = abs(row - 4.0);
	if (middle > 3.5) { return vec3(0.82, 0.80, 0.74); }
	if (middle > 2.5) { return vec3(0.01, 0.07, 0.30); }
	if (point + middle < 2.0) { return vec3(0.85, 0.50, 0.01); }
	if (point + middle < 4.0) { return vec3(0.50, 0.02, 0.01); }
	if (point + middle < 5.0) { return vec3(0.82, 0.80, 0.74); }
	return middle < 1.0 ? vec3(0.01, 0.16, 0.05) : vec3(0.012);
}

// Loose cloth ripples in the wind. Only ever inwards, so that it stays under the armour.
void vertex() {
	float blown = cloth * wind;
	if (blown > 0.01) {
		vec3 one = vec3(9.0, 23.0, 31.0);
		vec3 two = vec3(-17.0, 38.0, 19.0);
		float a = dot(VERTEX, one) - TIME * 47.0;
		float b = dot(VERTEX, two) - TIME * 71.0;
		float gust = 0.65 + 0.35 * sin(TIME * 3.1 + VERTEX.y * 4.0) * sin(TIME * 1.3);
		float depth = 0.0035 * blown * gust;
		vec3 slope = (cos(a) * one + cos(b) * two) * depth * 1.4;
		VERTEX += NORMAL * (0.5 * sin(a) + 0.5 * sin(b) - 1.0) * depth;
		NORMAL = normalize(NORMAL - slope + NORMAL * dot(NORMAL, slope));
	}
}

void fragment() {
	// The second UV channel marks where dirt and wear collect; the vertex colour holds the shading.
	float grime = clamp(UV2.x * dirt, 0.0, 1.0);
	vec3 base = tint.rgb;
	float relief = 1.0;
	if (beads && UV2.y > 0.5) {
		float across = clamp(UV2.y - 1.0, 0.0, 0.999);
		base = bead_colour(UV.x, across);
		// Each bead is a little dome.
		vec2 cell = fract(vec2(UV.x * 30.0, across * 9.0)) - 0.5;
		relief = 1.0 - smoothstep(0.30, 0.55, length(cell)) * 0.6;
	}
	ALBEDO = mix(base * relief, dust.rgb, grime * 0.85) * COLOR.rgb;
	ROUGHNESS = mix(roughness_value * texture(roughness_map, UV * tiling).r, 0.95, grime);
	METALLIC = metallic_value * (1.0 - grime);
	NORMAL_MAP = texture(normal_map, UV * tiling).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
}
"""

## Which rider this is; each has their own model. The woman comes with darker kit of her own.
@export_enum("man", "woman") var body: String = "man"
@export_enum("plain", "stripe", "beadwork") var design: String = "stripe"
@export var helmet: Color = Color(0.90, 0.90, 0.88)
@export var helmet_accent: Color = Color(0.80, 0.16, 0.08)
@export var goggle_lens: Color = Color(0.34, 0.45, 0.58)
@export var jersey: Color = Color(0.76, 0.14, 0.08)
@export var jersey_accent: Color = Color(0.88, 0.88, 0.85)
@export var armour: Color = Color(0.09, 0.09, 0.10)
@export var trousers: Color = Color(0.14, 0.15, 0.17)
@export var trousers_accent: Color = Color(0.72, 0.13, 0.08)
@export var gloves: Color = Color(0.12, 0.12, 0.13)
@export var boots: Color = Color(0.16, 0.16, 0.18)
@export var rubber: Color = Color(0.045, 0.045, 0.05)
@export var metal: Color = Color(0.62, 0.63, 0.65)
@export var skin: Color = Color(0.30, 0.205, 0.155)
@export_range(0, 999) var number: int = 0 ## 0 hides it
@export_range(0.0, 1.0) var dirt: float = 0.25 ## 0 fresh kit, 1 caked
@export var helmet_on: bool = true ## false shows the bare head; the helmet can then be carried or hung up
@export_range(0.0, 1.0) var stubble: float = 0.7 ## short facial hair, 0 clean shaven
@export_enum("shaved", "crop", "twists", "cornrows") var hair: String = "crop" ## tucked away under the helmet
@export var hair_color: Color = Color(0.115, 0.075, 0.052)

const SKIN_SHADER: String = """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 tint : source_color;
uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_map : hint_default_white, filter_linear_mipmap;
uniform sampler2D pore_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float stubble = 1.0;

void fragment() {
	vec3 painted = texture(colour_map, UV).rgb;
	vec3 surface = texture(surface_map, UV).rgb;
	// The painted map sits below white so that it can brighten as well as darken.
	vec3 base = tint.rgb * painted * 1.32;
	ALBEDO = mix(base, vec3(0.012, 0.009, 0.008), surface.b * stubble * 0.85) * COLOR.rgb;
	ROUGHNESS = surface.g;
	SPECULAR = 0.3;
	NORMAL_MAP = texture(pore_map, UV * 14.0).rgb;
	NORMAL_MAP_DEPTH = 0.45;
	SSS_STRENGTH = 0.25;
}
"""

static var _shader: Shader
static var _skin_shader: Shader


## A rider in the kit they come with.
static func for_body(which: String) -> RiderLook:
	var made := RiderLook.new()
	if which == "woman":
		made.body = "woman"
		made.design = "plain"
		made.helmet = Color(0.86, 0.85, 0.80)
		made.helmet_accent = Color(0.13, 0.40, 0.27)
		made.jersey = Color(0.17, 0.175, 0.185)
		made.jersey_accent = Color(0.13, 0.40, 0.27)
		made.armour = Color(0.05, 0.05, 0.055)
		made.trousers = Color(0.21, 0.215, 0.225)
		made.trousers_accent = Color(0.12, 0.36, 0.245)
		made.gloves = Color(0.07, 0.07, 0.075)
		made.boots = Color(0.075, 0.075, 0.08)
		made.skin = Color(0.36, 0.235, 0.17)
		made.stubble = 0.0
		made.hair = "cornrows"
	return made


## Paints this look onto an instance of either rider's model.
func apply_to(rider: Node3D) -> void:
	var made: Dictionary[String, Material] = {}
	for group: String in GROUPS:
		var meshes: Array[MeshInstance3D] = _lods(rider, group)
		# A fresh instance shows all three levels on top of each other.
		if meshes.size() == LODS and meshes.all(func(m: MeshInstance3D) -> bool: return m.visible):
			for i: int in LODS:
				meshes[i].visible = i == 0
		for mesh: MeshInstance3D in meshes:
			if mesh.mesh == null:
				continue
			for surface: int in mesh.mesh.get_surface_count():
				var base: Material = mesh.mesh.surface_get_material(surface)
				if not (base is BaseMaterial3D):
					continue
				var slot: String = base.resource_name
				if not made.has(slot):
					made[slot] = _material(slot, base as BaseMaterial3D)
				mesh.set_surface_override_material(surface, made[slot])
	for group: String in ["Helmet", "Goggles"]:
		var carried := rider.find_child(group, true, false) as Node3D
		if carried != null:
			carried.visible = helmet_on
	for style: String in HAIR:
		var mesh := rider.find_child("Hair_" + style, true, false) as MeshInstance3D
		if mesh == null or mesh.mesh == null:
			continue
		for surface: int in mesh.mesh.get_surface_count():
			var base := mesh.mesh.surface_get_material(surface) as BaseMaterial3D
			if base == null:
				continue
			var copy := base.duplicate() as BaseMaterial3D
			# Keeps its own name; only the colour is the rider's.
			copy.albedo_color = hair_color
			# A soft sheen, short of looking wet.
			copy.roughness = 0.75
			copy.metallic_specular = 0.18
			mesh.set_surface_override_material(surface, copy)
		mesh.set_meta(&"worn", style == hair and not helmet_on)
		mesh.visible = style == hair and not helmet_on
	var skeletons: Array[Node] = rider.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty() and skeletons[0].find_children("*", "RiderCorrectives", false, false).is_empty():
		skeletons[0].add_child(RiderCorrectives.new())


## How hard the wind of the ride pulls at the clothes, 0..1.
static func set_wind(rider: Node3D, wind: float) -> void:
	for mesh: MeshInstance3D in _lods(rider, "Rider"):
		mesh.set_instance_shader_parameter(&"wind", wind)


## Shows one level: 0 close up, 1 nearby, 2 far off (which also stops the joint correction).
static func set_detail(rider: Node3D, level: int) -> void:
	for group: String in GROUPS:
		var meshes: Array[MeshInstance3D] = _lods(rider, group)
		for i: int in meshes.size():
			meshes[i].visible = i == clampi(level, 0, LODS - 1)
	# Hair is too fine to matter far off.
	for style: String in HAIR:
		var hair_mesh := rider.find_child("Hair_" + style, true, false) as MeshInstance3D
		if hair_mesh != null:
			hair_mesh.visible = level < 2 and hair_mesh.get_meta(&"worn", false)
	for node: Node in rider.find_children("*", "RiderCorrectives", true, false):
		(node as RiderCorrectives).active = level < 2


static func _lods(rider: Node3D, group: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for i: int in LODS:
		var mesh := rider.find_child("%s_LOD%d" % [group, i], true, false) as MeshInstance3D
		if mesh != null:
			out.append(mesh)
	return out


func _material(slot: String, base: BaseMaterial3D) -> Material:
	if slot == "number_panel":
		return _number_material()
	if slot == "skin":
		return _skin_material(base)
	if slot == "goggle_lens" or slot in ["eyes", "cornea", "glint", "lashes", "teeth", "mouth", "brows"]:
		var copy := base.duplicate() as BaseMaterial3D
		if slot == "goggle_lens":
			copy.albedo_color = Color(goggle_lens, base.albedo_color.a)
		elif slot == "brows" or slot == "lashes":
			# Fine hair catches no sky; left shiny it reads as grey.
			copy.roughness = 1.0
			copy.metallic_specular = 0.1
		return copy
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var material := ShaderMaterial.new()
	material.resource_name = slot
	material.shader = _shader
	# A plain jersey is one colour; the panels, collar and cuffs match the body.
	var colour: Color = jersey if design == "plain" and slot == "jersey_accent" else get(slot)
	material.set_shader_parameter(&"tint", colour)
	material.set_shader_parameter(&"beads", design == "beadwork" and slot.begins_with("jersey"))
	material.set_shader_parameter(&"roughness_value", base.roughness)
	material.set_shader_parameter(&"metallic_value", base.metallic)
	material.set_shader_parameter(&"dirt", dirt)
	material.set_shader_parameter(&"dust", DUST)
	material.set_shader_parameter(&"cloth", LOOSE.get(slot, 0.0))
	if SURFACE_MAPS.has(slot):
		var maps: Array = SURFACE_MAPS[slot]
		material.set_shader_parameter(&"normal_map", load(TEXTURES + maps[0] + "_normal.jpg"))
		material.set_shader_parameter(&"tiling", maps[1])
		material.set_shader_parameter(&"normal_depth", maps[2])
	elif base.normal_texture != null:
		material.set_shader_parameter(&"normal_map", base.normal_texture)
		material.set_shader_parameter(&"normal_depth", base.normal_scale)
	return material


func _skin_material(base: BaseMaterial3D) -> ShaderMaterial:
	if _skin_shader == null:
		_skin_shader = Shader.new()
		_skin_shader.code = SKIN_SHADER
	var material := ShaderMaterial.new()
	material.resource_name = "skin"
	material.shader = _skin_shader
	material.set_shader_parameter(&"tint", skin)
	material.set_shader_parameter(&"stubble", stubble)
	material.set_shader_parameter(&"colour_map", base.albedo_texture)
	material.set_shader_parameter(&"surface_map", base.roughness_texture)
	material.set_shader_parameter(&"pore_map", load(TEXTURES + "seat_vinyl_normal.jpg"))
	return material


func _number_material() -> StandardMaterial3D:
	var image := Image.create_empty(128, 80, false, Image.FORMAT_RGBA8)
	var ink: Color = Color.WHITE if armour.get_luminance() < 0.45 else Color(0.05, 0.05, 0.05)
	image.fill(Color(ink, 0.0))
	if number > 0:
		var text: String = str(clampi(number, 0, 999))
		var cell: int = 7
		var x: int = (image.get_width() - (text.length() * 6 - 1) * cell) / 2
		var y: int = (image.get_height() - 7 * cell) / 2
		for letter: String in text:
			var rows: PackedStringArray = DIGITS[letter.to_int()].split(" ")
			for row: int in 7:
				for column: int in 5:
					if rows[row][column] == "1":
						image.fill_rect(Rect2i(x + column * cell, y + row * cell, cell, cell), ink)
			x += 6 * cell
	var material := StandardMaterial3D.new()
	material.resource_name = "number_panel"
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.roughness = 0.6
	return material
