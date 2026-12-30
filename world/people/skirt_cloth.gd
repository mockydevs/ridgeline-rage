class_name SkirtCloth
extends RefCounted
## A narrow skirt lies over both thighs and is stretched between them. Bones alone cannot do that: cloth
## halfway between two legs goes half as far as each, and the leg in front comes through. So the graphics
## card moves whatever cloth is inside the thighs, or between them, out to their surface.

const WORN: Dictionary = {"woman2": "Clothes", "woman2_b": "Clothes", "woman6": "Skirt", "woman7": "Skirt"} ## the part with the skirt
const THIGH: Vector2 = Vector2(0.102, 0.088) ## m, how thick at the hip and at the knee, with room for the few points of the cloth
const LOOSE: float = 0.012 ## m the cloth may stand off that at the hem when the legs are apart
const MIDDLE: Vector3 = Vector3(0.0, 0.0, -0.022) ## m from the bone to the middle of the thigh

## For every shader on the same cloth, also one laid over it.
const STRETCH: String = "
instance uniform vec3 hip_left;
instance uniform vec3 hip_right;
instance uniform vec3 knee_left;
instance uniform vec3 knee_right;
instance uniform float lap = 0.0; // 1 for a skirt that is a part of its own, without a blouse and sleeves
vec3 stretched(vec3 at) {
	vec3 top = (hip_left + hip_right) * 0.5;
	vec3 down = (knee_left + knee_right) * 0.5 - top;
	float far = dot(down, down);
	if (far < 0.0001) {
		return at;
	}
	float along = dot(at - top, down) / far;
	vec3 left = mix(hip_left, knee_left, along);
	vec3 across = mix(hip_right, knee_right, along) - left;
	vec3 out_ = at - left - across * clamp(dot(at - left, across) / max(dot(across, across), 0.0001), 0.0, 1.0);
	out_ -= down * dot(out_, down) / far;
	float is_out = length(out_);
	float thick = mix(%f, %f, clamp(along, 0.0, 1.0));
	float low = smoothstep(0.1, 0.4, along);
	// Only the lower cloth is drawn in, and only as far as the legs are apart.
	float parted = smoothstep(0.24, 0.40, length(knee_right - knee_left));
	// One knee bent is enough: the cloth would stand out from it like a board.
	parted = max(parted, smoothstep(0.03, 0.12, length(knee_right - knee_left - hip_right + hip_left)));
	// Of somebody who sits, the blouse and the sleeves are over the thighs: they stay where they are.
	float stands = smoothstep(0.7, 0.9, -down.y / sqrt(far));
	parted *= stands;
	float near = 1.0 - smoothstep(0.21, 0.25, is_out);
	float loose = max(is_out - thick - %f, 0.0) * parted * near * smoothstep(0.3, 0.6, along);
	// What is under them then lies between them and the seat, and a skirt on them.
	loose = max(loose, max(is_out - thick, 0.0) * (1.0 - stands) * max(smoothstep(0.0, 0.05, -out_.y), 0.85 * lap) * smoothstep(0.0, 0.25, along));
	// The front goes on over the lap: half of it hangs on the hips, which stay behind.
	at += down * max(along, 0.0) * 0.27 * lap * (1.0 - stands) * smoothstep(-0.04, 0.06, out_.y);
	return at + out_ / max(is_out, 0.001) * (max(thick - is_out, 0.0) * low - loose);
}
" % [THIGH.x, THIGH.y, LOOSE]

const CLOTH: String = "
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float specular = 0.1;
instance uniform float wet = 0.0;
" + STRETCH + "
void vertex() {
	VERTEX = stretched(VERTEX);
}
void fragment() {
	ALBEDO = texture(cloth, UV).rgb * mix(vec3(1.0), vec3(0.33, 0.33, 0.36), wet);
	NORMAL_MAP = texture(bumps, UV).rgb;
	ROUGHNESS = mix(0.9, 0.55, wet);
	SPECULAR = mix(specular, 0.5, wet);
}"

static var _shader: Shader

var _part: MeshInstance3D
var _skeleton: Skeleton3D
var _thighs: Array[int] = []
var _knees: Array[int] = []
var _middles: Array[Vector3] = [] ## of the thigh, in the space of its bone


static func is_skirt(called: String, part: String) -> bool:
	return WORN.get(Person.figure(called), "") == part


## The same cloth as `look`, which stretches.
static func made_of(look: StandardMaterial3D) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CLOTH
	var made := ShaderMaterial.new()
	made.shader = _shader
	made.set_shader_parameter(&"cloth", look.albedo_texture)
	made.set_shader_parameter(&"bumps", look.normal_texture)
	made.set_shader_parameter(&"specular", look.metallic_specular)
	return made


func _init(part: MeshInstance3D, skeleton: Skeleton3D) -> void:
	_part = part
	_skeleton = skeleton
	for side: String in ["Left", "Right"]:
		var thigh: int = skeleton.find_bone(side + "UpperLeg")
		_thighs.append(thigh)
		_knees.append(skeleton.find_bone(side + "LowerLeg"))
		_middles.append(skeleton.get_bone_global_rest(thigh).basis.inverse() * MIDDLE)
	part.set_instance_shader_parameter(&"lap", float(part.name == &"Skirt"))
	skeleton.skeleton_updated.connect(_follow)
	_follow()


func _follow() -> void:
	for side: int in 2:
		var thigh: Transform3D = _skeleton.get_bone_global_pose(_thighs[side])
		var middle: Vector3 = thigh.basis * _middles[side]
		_part.set_instance_shader_parameter([&"hip_left", &"hip_right"][side], thigh.origin + middle)
		_part.set_instance_shader_parameter([&"knee_left", &"knee_right"][side], _skeleton.get_bone_global_pose(_knees[side]).origin + middle)
