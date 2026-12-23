class_name RiderLook
extends Resource
## Colours, jersey design, number and dirt for one rider. apply_to changes only the rider it is given.

## A range of natural skin tones, light to deep.
const SKIN_TONES: Array[Color] = [
	Color(0.88, 0.70, 0.58), Color(0.78, 0.58, 0.44), Color(0.67, 0.47, 0.33),
	Color(0.55, 0.37, 0.25), Color(0.45, 0.29, 0.20), Color(0.35, 0.22, 0.15),
	Color(0.26, 0.16, 0.11),
]

const LODS: int = 3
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
@export var skin: Color = Color(0.45, 0.29, 0.20)
@export_range(0, 999) var number: int = 0 ## 0 hides it
@export_range(0.0, 1.0) var dirt: float = 0.25 ## 0 fresh kit, 1 caked

static var _shader: Shader


## Paints this look onto an instance of rider.glb.
func apply_to(rider: Node3D) -> void:
	var made: Dictionary[String, Material] = {}
	var meshes: Array[MeshInstance3D] = _lods(rider)
	for mesh: MeshInstance3D in meshes:
		for surface: int in mesh.mesh.get_surface_count():
			var base: Material = mesh.mesh.surface_get_material(surface)
			var slot: String = base.resource_name
			if not made.has(slot):
				made[slot] = _material(slot, base as BaseMaterial3D)
			mesh.set_surface_override_material(surface, made[slot])
	# A fresh instance shows all three levels on top of each other.
	if meshes.size() == LODS and meshes.all(func(m: MeshInstance3D) -> bool: return m.visible):
		set_detail(rider, 0)
	var skeletons: Array[Node] = rider.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty() and skeletons[0].find_children("*", "RiderCorrectives", false, false).is_empty():
		skeletons[0].add_child(RiderCorrectives.new())


## Shows one level: 0 close up, 1 nearby, 2 far off (which also stops the joint correction).
static func set_detail(rider: Node3D, level: int) -> void:
	var meshes: Array[MeshInstance3D] = _lods(rider)
	for i: int in meshes.size():
		meshes[i].visible = i == clampi(level, 0, LODS - 1)
	for node: Node in rider.find_children("*", "RiderCorrectives", true, false):
		(node as RiderCorrectives).active = level < 2


static func _lods(rider: Node3D) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for i: int in LODS:
		var mesh := rider.find_child("Rider_LOD%d" % i, true, false) as MeshInstance3D
		if mesh != null:
			out.append(mesh)
	return out


func _material(slot: String, base: BaseMaterial3D) -> Material:
	if slot == "number_panel":
		return _number_material()
	if slot == "goggle_lens" or slot == "skin" or slot == "eyes":
		var copy := base.duplicate() as BaseMaterial3D
		if slot == "goggle_lens":
			copy.albedo_color = Color(goggle_lens, base.albedo_color.a)
		elif slot == "skin":
			copy.albedo_color = skin
			copy.subsurf_scatter_enabled = true
			copy.subsurf_scatter_strength = 0.2
			copy.subsurf_scatter_skin_mode = true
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
	if SURFACE_MAPS.has(slot):
		var maps: Array = SURFACE_MAPS[slot]
		material.set_shader_parameter(&"normal_map", load(TEXTURES + maps[0] + "_normal.jpg"))
		material.set_shader_parameter(&"tiling", maps[1])
		material.set_shader_parameter(&"normal_depth", maps[2])
	elif base.normal_texture != null:
		material.set_shader_parameter(&"normal_map", base.normal_texture)
		material.set_shader_parameter(&"normal_depth", base.normal_scale)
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
