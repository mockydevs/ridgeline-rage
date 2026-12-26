class_name CarPaint
extends RefCounted
## Lacquered paint for the traffic, and the shade a vehicle throws on the ground right under itself.
## The models' paint picture is white with murram dust laid over it: the dust is read back from it, so
## that each vehicle can be as clean or as dusty as it likes, and the lacquer is dull only where it lies.

const PAINT: String = """
shader_type spatial;

uniform vec3 colour : source_color = vec3(0.8);
uniform float dusty = 0.3;
uniform float metal = 0.3;
uniform sampler2D picture : filter_linear_mipmap_anisotropic, repeat_enable;

const vec3 DUST = vec3(0.264, 0.073, 0.027);

varying vec3 at;

float grain(vec3 p) {
	return fract(sin(dot(floor(p), vec3(12.99, 78.23, 37.72))) * 43758.55);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 seen = texture(picture, UV).rgb;
	float lies = clamp((seen.r - seen.b) / 0.37, 0.0, 1.0) * dusty;
	// Flakes in the paint, gone before they are finer than a pixel.
	float near = 1.0 - smoothstep(4.0, 12.0, length(VERTEX));
	float flake = (grain(at * 700.0) - 0.5) * near * metal;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 base = colour * (1.0 + flake * 0.5) * mix(1.0, 0.72, edge * metal);
	ALBEDO = mix(base, DUST, lies);
	METALLIC = metal * (1.0 - lies);
	ROUGHNESS = mix(0.42, 0.95, lies);
	SPECULAR = 0.5;
	CLEARCOAT = 1.0 - lies;
	CLEARCOAT_ROUGHNESS = mix(0.06, 0.6, lies);
}
"""
## Darkest under the middle and where the tyres stand, gone a hand's breadth outside the body. Pulled a
## little towards the eye so that it does not fight the ground.
const SHADE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

uniform vec2 half_size = vec2(0.9, 2.2);
uniform float past = 0.35;

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 0.997;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 q = abs(at) - half_size + vec2(0.45);
	float out_by = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.45;
	ALBEDO = vec3(0.0);
	ALPHA = (1.0 - smoothstep(-0.55, past, out_by)) * 0.8;
}
"""
const PAST: float = 0.35 ## m the shade reaches beyond the body
const HEIGHT: float = 0.03 ## m over the ground
## Solid colours have no metal in them: white, yellow and orange are sold plain.
const METALLIC: Array[float] = [0.0, 0.55, 0.35, 0.3, 0.45, 0.4, 0.0, 0.0]

static var _paint: Shader
static var _shade: Shader
static var _shades: Dictionary = {} # size -> Mesh


## The paint of a model's own material in one of VehicleView's colours. dusty: 0 washed, 1 as baked.
static func paint(base: BaseMaterial3D, colour: Color, metal: float, dusty: float) -> ShaderMaterial:
	if _paint == null:
		_paint = Shader.new()
		_paint.code = PAINT
	var made := ShaderMaterial.new()
	made.resource_name = "paint"
	made.shader = _paint
	made.set_shader_parameter(&"colour", colour)
	made.set_shader_parameter(&"metal", metal)
	made.set_shader_parameter(&"dusty", dusty)
	made.set_shader_parameter(&"picture", base.albedo_texture)
	return made


## The shade under a body of this width and length, to be hung where the ground is.
static func shade(width: float, length: float) -> MeshInstance3D:
	var size := Vector2(width, length)
	if not _shades.has(size):
		if _shade == null:
			_shade = Shader.new()
			_shade.code = SHADE
		var material := ShaderMaterial.new()
		material.shader = _shade
		material.render_priority = -1
		material.set_shader_parameter(&"half_size", size * 0.5)
		material.set_shader_parameter(&"past", PAST)
		var plane := PlaneMesh.new()
		plane.size = size + Vector2.ONE * PAST * 2.0
		plane.material = material
		_shades[size] = plane
	var node := MeshInstance3D.new()
	node.name = "Shade"
	node.mesh = _shades[size]
	node.position.y = HEIGHT
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node
