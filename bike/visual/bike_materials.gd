class_name BikeMaterials
extends RefCounted
## Materials shared between all bikes; one instance per distinct kind and colour.

const GRAPHICS: PackedStringArray = ["plain", "stripe", "split", "fade", "chevron", "beadwork"]

## UV is the side view position inside each panel (x front to back, y bottom to top).
const PAINT_SHADER: String = """
shader_type spatial;
uniform vec3 base_color : source_color;
uniform vec3 accent_color : source_color;
uniform int graphic = 0;

void fragment() {
	vec2 p = UV;
	vec3 c = base_color;
	if (graphic == 1) {
		float d = p.y - 0.62 + (p.x - 0.5) * 0.35;
		if (abs(d) < 0.09 || abs(d + 0.19) < 0.035) c = accent_color;
	} else if (graphic == 2) {
		if (p.y < 0.56 - (p.x - 0.5) * 0.45) c = accent_color;
	} else if (graphic == 3) {
		c = mix(base_color, accent_color, smoothstep(0.2, 0.85, p.x));
	} else if (graphic == 4) {
		float v = fract(p.x * 3.0 + abs(p.y - 0.5) * 1.8);
		if (v < 0.34 && p.x > 0.15) c = accent_color;
	} else if (graphic == 5) {
		// Rows of beads in bands of triangles and diamonds, after East African beadwork.
		float band = (p.y - 0.28) / 0.44;
		if (band > 0.0 && band < 1.0) {
			vec2 bead = floor(vec2(p.x * 48.0, band * 15.0));
			float row = bead.y;
			float tri = abs(mod(bead.x, 12.0) - 6.0);
			vec3 white = vec3(0.92, 0.9, 0.85);
			vec3 black = vec3(0.02);
			if (row < 1.0 || row > 13.0) c = white;
			else if (row < 2.0 || row > 12.0) c = black;
			else if (row < 6.0) c = tri < row - 1.0 ? accent_color : vec3(0.03, 0.25, 0.55);
			else if (row < 9.0) c = tri + abs(row - 7.0) * 2.0 < 4.0 ? vec3(0.95, 0.65, 0.04) : black;
			else c = tri < 13.0 - row ? accent_color : vec3(0.05, 0.38, 0.14);
			vec2 cell = fract(vec2(p.x * 48.0, band * 15.0)) - 0.5;
			c *= 1.0 - smoothstep(0.3, 0.5, length(cell)) * 0.45;
		}
	}
	ALBEDO = c;
	ROUGHNESS = 0.26;
	RIM = 0.22;
	RIM_TINT = 0.4;
	SPECULAR = 0.5;
	CLEARCOAT = 0.5;
	CLEARCOAT_ROUGHNESS = 0.2;
}
"""

static var _cache: Dictionary[String, Material] = {}
static var _shader: Shader = null


static func _standard(key: String, color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var id: String = key + color.to_html()
	if not _cache.has(id):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = metallic
		mat.roughness = roughness
		_cache[id] = mat
	return _cache[id]


static func body_paint(look: BikeLook) -> ShaderMaterial:
	var graphic: int = maxi(0, GRAPHICS.find(look.graphic))
	var id: String = "body%s%s%d" % [look.primary.to_html(), look.secondary.to_html(), graphic]
	if not _cache.has(id):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = PAINT_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter(&"base_color", look.primary)
		mat.set_shader_parameter(&"accent_color", look.secondary)
		mat.set_shader_parameter(&"graphic", graphic)
		_cache[id] = mat
	return _cache[id]


## Glossy moulded bodywork in a paint colour.
static func plastic(color: Color) -> Material:
	var mat: StandardMaterial3D = _standard("plastic", color, 0.0, 0.26)
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.5
	mat.clearcoat_roughness = 0.15
	mat.rim_enabled = true
	mat.rim = 0.22
	mat.rim_tint = 0.4
	return mat


## Unpainted black trim: guards, mudflaps, covers.
static func matte() -> Material:
	return _standard("matte", Color(0.035, 0.035, 0.04), 0.0, 0.78)


## Sand cast aluminium: engine cases, frame spars.
static func cast() -> Material:
	return _standard("cast", Color(0.38, 0.39, 0.41), 0.65, 0.62)


static func painted_metal(color: Color) -> Material:
	return _standard("paintedmetal", color, 0.45, 0.3)


static func alloy() -> Material:
	return _standard("alloy", Color(0.76, 0.77, 0.8), 0.95, 0.24)


static func chrome() -> Material:
	return _standard("chrome", Color(0.85, 0.86, 0.88), 1.0, 0.14)


static func dark_metal() -> Material:
	return _standard("darkmetal", Color(0.13, 0.13, 0.14), 0.55, 0.55)


static func exhaust_steel() -> Material:
	return _standard("exhaust", Color(0.5, 0.43, 0.33), 0.9, 0.34)


static func rubber() -> Material:
	return _standard("rubber", Color(0.028, 0.028, 0.03), 0.0, 0.92)


static func vinyl(color: Color) -> Material:
	return _standard("vinyl", color, 0.0, 0.68)


static func lamp() -> Material:
	var mat: StandardMaterial3D = _standard("lamp", Color(0.95, 0.96, 0.9), 0.1, 0.08)
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.9, 0.8)
	mat.emission_energy_multiplier = 0.35
	return mat


static func tail_lamp() -> Material:
	var mat: StandardMaterial3D = _standard("tail", Color(0.6, 0.02, 0.02), 0.1, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.0, 0.0)
	return mat


static func screen() -> Material:
	var mat: StandardMaterial3D = _standard("screen", Color(0.35, 0.45, 0.52, 0.34), 0.2, 0.05)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	return mat
