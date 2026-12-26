class_name HairSwing
extends Node
## A braid, a ponytail or long hair hangs: a short chain of points follows the head in the world, falls,
## swings and lies on the back. The graphics card bends the hair along it.

## Hair -> m over the joint of the head where it begins to hang free.
const HANGS: Dictionary = {"ponytail01": 0.03, "braid01": 0.0, "long01": -0.03, "box_braids": -0.03}
const NEAR: float = 10.0 ## m from the eye; further away it goes with the head
const STEP: float = 1.0 / 90.0
const DRAG: float = 1.9 ## 1/s
const FALLS: float = 9.8
const WIND: float = 2.6 ## m/s of wind it feels at most: whoever goes faster sits in something
const SWINGS: float = 2.0 ## m/s against the head at most
const LIES: float = 90.0 ## 1/s^2 by which it stays on a back that is bent forwards
const BACK: float = 0.25 ## m from the spine to where the back has rounded off to the side

const HAIR: String = "
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 lighter = vec3(1.0);
uniform float bumpy = 1.0;
instance uniform float wet = 0.0;
instance uniform vec3 hangs_from;
instance uniform vec3 hangs_down = vec3(0.0, -1.0, 0.0);
instance uniform float hangs_far = 0.0;
instance uniform float hangs_turn = 0.0;
instance uniform vec3 middle_off;
instance uniform vec3 end_off;
vec3 turned(vec3 v, vec3 axis, float by) {
	return v * cos(by) + cross(axis, v) * sin(by) + axis * dot(axis, v) * (1.0 - cos(by));
}
void vertex() {
	if (hangs_far > 0.0) {
		float along = clamp(dot(VERTEX - hangs_from, hangs_down) / hangs_far, 0.0, 1.15);
		float by = hangs_turn * smoothstep(0.0, 0.5, along);
		VERTEX = hangs_from + turned(VERTEX - hangs_from, hangs_down, by);
		NORMAL = turned(NORMAL, hangs_down, by);
		TANGENT = turned(TANGENT, hangs_down, by);
		// The curve through where it hangs from, its middle and its end.
		VERTEX += along * (4.0 * middle_off - end_off) + along * along * (2.0 * end_off - 4.0 * middle_off);
	}
}
void fragment() {
	vec4 look = texture(cloth, UV);
	ALBEDO = look.rgb * lighter * mix(vec3(1.0), vec3(0.6, 0.6, 0.63), wet);
	ALPHA = look.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(cloth, 0));
	NORMAL_MAP = texture(bumps, UV).rgb;
	NORMAL_MAP_DEPTH = bumpy;
	ROUGHNESS = mix(0.5, 0.3, wet);
	SPECULAR = mix(0.22, 0.5, wet);
	ANISOTROPY = 0.7;
	ANISOTROPY_FLOW = vec2(1.0, 0.0);
}"

static var _shader: Shader
static var _shapes: Dictionary = {} # mesh -> [root, middle, end], in the skeleton's space at rest

var _part: MeshInstance3D
var _skeleton: Skeleton3D
var _head: int
var _chest: int
var _hips: int
var _own: Array[Vector3] = [] ## root, middle and end in the space of the head's bone
var _down: Vector3 ## the same way
var _far: float
var _off: Array[float] = [] ## m the middle and the end lie behind the spine
var _flat: Basis ## the rest of the chest, turned back
var _at: Array[Vector3] = [] ## middle and end, in the world
var _was: Array[Vector3] = []
var _root: Vector3
var _late: float = 0.0
var _hangs: bool = false


static func can(hair: String) -> bool:
	return HANGS.has(hair)


static func made_of(look: StandardMaterial3D) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = HAIR
	var made := ShaderMaterial.new()
	made.shader = _shader
	made.set_shader_parameter(&"cloth", look.albedo_texture)
	made.set_shader_parameter(&"bumps", look.normal_texture)
	made.set_shader_parameter(&"bumpy", look.normal_scale if look.normal_enabled else 0.0)
	var light: Color = look.albedo_color.srgb_to_linear()
	made.set_shader_parameter(&"lighter", Vector3(light.r, light.g, light.b))
	return made


func setup(part: MeshInstance3D, skeleton: Skeleton3D, hair: String) -> void:
	name = "HairSwing"
	process_priority = 100 # after whoever moves the bones
	_part = part
	_skeleton = skeleton
	_head = skeleton.find_bone("Head")
	_chest = skeleton.find_bone("UpperChest")
	_hips = skeleton.find_bone("Hips")
	var rest: Transform3D = skeleton.get_bone_global_rest(_head)
	var shape: Array = _shape(part.mesh, rest.origin.y + float(HANGS[hair]))
	for point: Vector3 in shape:
		_own.append(rest.affine_inverse() * point)
	_down = rest.basis.inverse() * Vector3.DOWN
	_far = shape[0].y - shape[2].y
	_flat = skeleton.get_bone_global_rest(_chest).basis.inverse()
	for i: int in [1, 2]:
		_off.append(shape[i].z - skeleton.get_bone_global_rest(_chest).origin.z)
	skeleton.add_child(self)


## Where the hair hangs from, its middle and its end.
static func _shape(mesh: Mesh, from: float) -> Array:
	if _shapes.has(mesh):
		return _shapes[mesh]
	var points := PackedVector3Array()
	for surface: int in mesh.get_surface_count():
		points.append_array(mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX])
	var end: float = INF
	for point: Vector3 in points:
		end = minf(end, point.y)
	var shape: Array = []
	for level: float in [from, (from + end) * 0.5, end + 0.02]:
		var sum := Vector3.ZERO
		var count: int = 0
		for point: Vector3 in points:
			if absf(point.y - level) < 0.02 and point.z > 0.0: # behind the head
				sum += point
				count += 1
		shape.append(Vector3(0.0, level, sum.z / maxi(count, 1)))
	_shapes[mesh] = shape
	return shape


func _process(delta: float) -> void:
	var eye: Camera3D = _skeleton.get_viewport().get_camera_3d()
	if not _part.is_visible_in_tree() or eye != null and eye.global_position.distance_squared_to(_skeleton.global_position) > NEAR * NEAR:
		if _hangs:
			_part.set_instance_shader_parameter(&"hangs_far", 0.0)
			_hangs = false
		return
	if eye != null and _hangs and not Sight.covers(eye, _skeleton.global_position + Vector3.UP * 0.9, 1.2):
		return
	var space: Transform3D = _skeleton.global_transform
	var head: Transform3D = _skeleton.get_bone_global_pose(_head)
	var in_world: Transform3D = space * head
	var root: Vector3 = in_world * _own[0]
	var stiff: Array[Vector3] = [in_world * _own[1], in_world * _own[2]]
	if not _hangs or root.distance_to(_root) > 0.8:
		_at = stiff.duplicate()
		_was = stiff.duplicate()
		_root = root
		_late = 0.0
		_hangs = true
		_part.set_instance_shader_parameter(&"hangs_far", _far)
	var before: Vector3 = _root
	_root = root
	_late = minf(_late + delta, STEP * 6.0)
	var steps: int = int(_late / STEP)
	_late -= steps * STEP
	var chest: Transform3D = space * _skeleton.get_bone_global_pose(_chest) * Transform3D(_flat, Vector3.ZERO)
	var aside: Vector3 = chest.basis.x.normalized()
	var behind: Vector3 = chest.basis.z.normalized()
	var lengths: Array[float] = [_own[0].distance_to(_own[1]), _own[1].distance_to(_own[2])]
	# The more level the back, the more the hair lies on it by its own weight and does not slide off.
	var bent: float = smoothstep(0.25, 0.65, behind.y)
	# A bent back is two lines, from the neck to the chest and from there to the hips.
	var up: Vector3 = chest.basis.y.normalized()
	var low: Vector3 = (space * _skeleton.get_bone_global_pose(_hips).origin - chest.origin).normalized()
	var low_behind: Vector3 = behind.lerp((behind - low * behind.dot(low)).normalized(), bent)
	var goes: Vector3 = (root - before) / maxi(steps, 1) # m a step
	var air: Vector3 = goes - goes.limit_length(WIND * STEP)
	for step: int in steps:
		var from: Vector3 = before.lerp(root, float(step + 1) / steps)
		for i: int in 2:
			var moves: Vector3 = air + (_at[i] - _was[i] - air) * exp(-(DRAG + 5.0 * bent) * STEP)
			moves = goes + (moves - goes).limit_length(SWINGS * STEP)
			_was[i] = _at[i]
			# Hair keeps a little of its own shape.
			var on: float = (from - chest.origin).dot(up) - lengths[0] - lengths[1] * i
			var lies: Vector3 = chest.origin + (up * on + behind * _off[i] if on > 0.0 else low * -on + low_behind * _off[i])
			_at[i] += moves + (Vector3.DOWN * FALLS * (1.0 - 0.8 * bent) + (stiff[i] - _at[i]) * ([26.0, 7.0][i] * (1.0 - bent)) + (lies - _at[i]) * (LIES * bent)) * STEP * STEP
		for turn: int in 3:
			_at[0] = from + (_at[0] - from).normalized() * lengths[0]
			var apart: Vector3 = _at[1] - _at[0]
			var wrong: Vector3 = apart - apart.normalized() * lengths[1]
			_at[0] += wrong * 0.3
			_at[1] -= wrong * 0.7
			for i: int in 2:
				# It lies on the back and never goes round to the front.
				var from_spine: Vector3 = _at[i] - chest.origin
				var side: float = from_spine.dot(aside) / BACK
				var out: Vector3 = behind if from_spine.dot(up) > 0.0 else low_behind
				var inside: float = _off[i] * sqrt(maxf(1.0 - side * side, 0.1)) - from_spine.dot(out)
				if inside > 0.0:
					_at[i] += out * inside
					_was[i] += out * inside * 0.7 # it does not bounce
	var back: Basis = space.basis.orthonormalized().inverse()
	var down: Vector3 = (head.basis * _down).normalized()
	_part.set_instance_shader_parameter(&"hangs_from", head * _own[0])
	_part.set_instance_shader_parameter(&"hangs_down", down)
	_part.set_instance_shader_parameter(&"middle_off", back * (_at[0] - stiff[0]))
	_part.set_instance_shader_parameter(&"end_off", back * (_at[1] - stiff[1]))
	# The ends lie as the back does, however the head is turned.
	var looks: Vector3 = head.basis * _skeleton.get_bone_global_rest(_head).basis.inverse() * Vector3.BACK
	var faces: Vector3 = _skeleton.get_bone_global_pose(_chest).basis * _flat * Vector3.BACK
	_part.set_instance_shader_parameter(&"hangs_turn", clampf(looks.signed_angle_to(faces, down), -1.4, 1.4) * 0.85)
