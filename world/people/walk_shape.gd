class_name WalkShape
extends Resource
## Somebody's walk, worked out beforehand (see assets/people/source/bake_walks.gd): where each corner of a
## plain body is in every frame, in a picture that the graphics card reads. So a whole street of people
## costs a few drawings and no bones.

const DIR: String = "res://assets/people/walk/"
const WALKS: int = 16 ## frames of two steps
const STANDS: int = 8 ## frames after those, of somebody who waits
const STANDS_FOR: float = 5.0 ## s they last
const SHADER: String = "
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D places : filter_nearest, repeat_disable;
uniform sampler2D turns : filter_nearest, repeat_disable;
uniform sampler2D cloth : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 colour = vec4(1.0);
uniform float cut_out = 0.0;
uniform bool painted = false; // the colours are in the corners
uniform float roughness = 0.9;
uniform float specular = 0.2;
void vertex() {
	// INSTANCE_CUSTOM: which frame, 0 to 1; whether they stand.
	bool stands = INSTANCE_CUSTOM.y > 0.5;
	int first = stands ? WALKS : 0;
	int count = stands ? STANDS : WALKS;
	float at = fract(INSTANCE_CUSTOM.x) * float(count);
	int a = int(at) % count;
	int b = (a + 1) % count;
	int column = int(UV2.x + 0.5);
	VERTEX = mix(texelFetch(places, ivec2(column, first + a), 0).xyz, texelFetch(places, ivec2(column, first + b), 0).xyz, fract(at));
	NORMAL = normalize(mix(texelFetch(turns, ivec2(column, first + a), 0).xyz, texelFetch(turns, ivec2(column, first + b), 0).xyz, fract(at)) * 2.0 - 1.0);
}
void fragment() {
	vec4 look = texture(cloth, UV) * colour;
	ALBEDO = painted ? pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) : look.rgb;
	if (cut_out > 0.0) {
		ALPHA = look.a;
		ALPHA_SCISSOR_THRESHOLD = cut_out;
	}
	ROUGHNESS = roughness;
	SPECULAR = specular;
}"

static var _shader: Shader
static var _shapes: Dictionary = {}

@export var near: ArrayMesh ## its surfaces are called as the parts of a Person are
@export var far: ArrayMesh ## all in one piece, without colours
@export var colours: Dictionary ## of the corners of `far`, for each set of clothes: "man4_b" -> PackedColorArray
@export var pictures: Dictionary ## all that a Person in those clothes needs from the disk: "man4_b" -> PackedStringArray
@export var places: ImageTexture
@export var turns: ImageTexture
@export var stride: float = 1.4 ## m, of two steps


static func of(called: String) -> WalkShape:
	if not _shapes.has(called):
		# Other hair or other shoes than the figure's: a walk of their own.
		var own: String = DIR + called + ".res"
		_shapes[called] = load(own if ResourceLoader.exists(own) else DIR + Person.figure(called) + ".res")
	return _shapes[called]


## The mesh of somebody in their own clothes.
func dressed(called: String, close: bool) -> ArrayMesh:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER.replace("WALKS", str(WALKS)).replace("STANDS", str(STANDS))
	if not close:
		return _painted(called)
	var mesh := near.duplicate() as ArrayMesh
	for surface: int in mesh.get_surface_count():
		var look: StandardMaterial3D = Person._look(called, mesh.surface_get_name(surface))
		var made := ShaderMaterial.new()
		made.shader = _shader
		made.set_shader_parameter(&"places", places)
		made.set_shader_parameter(&"turns", turns)
		made.set_shader_parameter(&"cloth", look.albedo_texture)
		made.set_shader_parameter(&"colour", look.albedo_color)
		made.set_shader_parameter(&"cut_out", look.alpha_scissor_threshold if look.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else 0.0)
		made.set_shader_parameter(&"roughness", minf(look.roughness, 0.7) if mesh.surface_get_name(surface) == "Skin" else look.roughness)
		made.set_shader_parameter(&"specular", look.metallic_specular)
		mesh.surface_set_material(surface, made)
	return mesh


func _painted(called: String) -> ArrayMesh:
	var arrays: Array = far.surface_get_arrays(0)
	arrays[Mesh.ARRAY_COLOR] = colours[called]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var made := ShaderMaterial.new()
	made.shader = _shader
	made.set_shader_parameter(&"places", places)
	made.set_shader_parameter(&"turns", turns)
	made.set_shader_parameter(&"painted", true)
	mesh.surface_set_material(0, made)
	return mesh
