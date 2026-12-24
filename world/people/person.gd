class_name Person
extends Node3D
## Somebody in everyday clothes who can stand, walk, run, sit and swim: the figures of assets/people,
## which share the riders' bones. Faces -z, soles at y = 0. Set `gait` (or `sitting`) and it moves by itself.

const DIR: String = "res://assets/people/"
const NAMES: Array[String] = ["man", "woman", "man2", "woman2", "woman4_b", "man3", "woman3", "man_b", "woman5", "woman2_b", "man2_b",
	"woman4", "woman_b", "man3_b", "woman3_b", "woman5_b", "woman6", "woman7_b", "woman7", "woman6_b"] ## name_b: other clothes
## The pictures of assets/people that each one wears; several share them.
const WEARS: Dictionary = {
	"man": {"Skin": "designed_male", "Shoes": "sneakers_white", "Bumps": "male_casualsuit04"},
	"man2": {"Skin": "designed_brown", "Shoes": "shoes04", "Bumps": "male_casualsuit03"},
	"man3": {"Skin": "designed_bearded", "Shoes": "shoes03", "Bumps": "male_casualsuit04"},
	"woman": {"Skin": "designed_female", "Shoes": "sneakers_cream", "Hair": "ponytail01", "Bumps": "female_casualsuit01"},
	"woman2": {"Skin": "designed_dark", "Shoes": "shoes03", "Hair": "braid01", "Bumps": "female_elegantsuit01"},
	"woman3": {"Skin": "designed_olive", "Shoes": "shoes03", "Hair": "long01", "Bumps": "female_casualsuit01"},
	"woman4": {"Skin": "young_african_female", "Shoes": "shoes01", "Bumps": "female_casualsuit02"},
	"woman5": {"Skin": "designed_freckled", "Shoes": "shoes04", "Hair": "ponytail01", "Bumps": "female_sportsuit01"},
	"woman6": {"Skin": "designed_tan", "Shoes": "shoes03", "Hair": "long01", "Bumps": "female_sportsuit01"},
	"woman7": {"Skin": "tan_female", "Shoes": "shoes03", "Hair": "afro01", "Bumps": "female_sportsuit01"},
}
## Hair as it grows is nearly black; these have theirs lighter.
const TINTS: Dictionary = {"woman": Color(1.7, 1.55, 1.5), "woman3": Color(1.15, 1.05, 1.0), "woman5": Color(2.3, 1.4, 0.95), "woman6": Color(1.9, 1.55, 1.35), "man3": Color(1.25, 1.1, 1.0)}
const LIMBS: Array[Array] = [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "LeftUpperArm", "LeftLowerArm", "LeftHand"],
	["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "RightUpperArm", "RightLowerArm", "RightHand"]]

var ankle: float = 0.1 ## m from the ground to the ankle, in this one's shoes
var gait: float = 0.0 ## m/s it is walking or swimming at
var turning: float = 0.0 ## rad/s, left positive
var push: float = 0.0 ## m/s^2 forwards
var ground: Callable ## (Vector3) -> m of the ground there, in the world; unset, it stands on the level
var motion := PersonMotion.new() ## of whoever is not sitting
var sitting: bool = false: ## on something `seat` m over its feet
	set(value):
		sitting = value
		_posed = false
var seat: float = 0.4
var swimming: bool = false: ## at the surface; the node is then at the depth Walker.FLOAT
	set(value):
		swimming = value
		_posed = false
var reaching_back: bool = false ## the left hand holds something behind

var _skeleton: Skeleton3D
var _posed: bool = false
var _wet: float = 0.0
var _face: Dictionary = {} # move -> [[part, its key], ...]
var _hurt: float = 0.0
var _bloody: ShaderMaterial
var _whole: Dictionary = {} # bone -> Transform3D, as posed, in the skeleton's space

var _bones: Dictionary = {} # bone -> [index, parent's name, rest in the figure's space, its turn, own rest place]
var _late: float = 0.0

static var _looks: Dictionary = {}

const BLOODY: String = "
shader_type spatial;
render_mode blend_mix, depth_draw_never;
uniform float hurt = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	float spots = noise(UV * 9.0 + 3.0) * 0.6 + noise(UV * 31.0) * 0.28 + noise(UV * 90.0) * 0.12;
	float wet = smoothstep(0.80 - 0.34 * hurt, 0.86 - 0.34 * hurt, spots);
	ALBEDO = mix(vec3(0.20, 0.006, 0.006), vec3(0.07, 0.002, 0.002), smoothstep(0.7, 0.9, spots));
	ROUGHNESS = 0.22;
	ALPHA = wet * 0.9;
}"


## who: any number; the same number is the same person. jacket: wears a life jacket. The player is
## "man" or "woman" by name.
func setup(who: int, jacket: bool = false, _close: bool = false) -> void:
	setup_as(NAMES[who % NAMES.size()], jacket)
	motion.starts(who * 1.7)


func setup_as(called: String, jacket: bool = false) -> void:
	var model := (load(DIR + called.trim_suffix("_b") + ".glb") as PackedScene).instantiate() as Node3D
	_take(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _look(called, part.name)
		part.visible = jacket or part.name != &"Jacket"
		if part.name == &"Crop":
			# Nobody sees single curls from further away; the skin is painted black there.
			part.visibility_range_end = 12.0
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_relax_hands()
	motion.setup(self, _skeleton)
	pose(0.0)


## The player as on the bike: helmet, boots and riding kit.
func setup_rider(look: RiderLook) -> void:
	var model := (load(RiderFigure.MODELS[look.body]) as PackedScene).instantiate() as Node3D
	_take(model)
	look.apply_to(model)
	RiderLook.set_detail(model, 0)
	_relax_hands()
	motion.setup(self, _skeleton)
	pose(0.0)


func _take(model: Node3D) -> void:
	add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for index: int in _skeleton.get_bone_count():
		var above: int = _skeleton.get_bone_parent(index)
		var rest: Transform3D = _skeleton.get_bone_global_rest(index)
		_bones[_skeleton.get_bone_name(index)] = [index, _skeleton.get_bone_name(above) if above >= 0 else "", rest, rest.basis.orthonormalized(), _skeleton.get_bone_rest(index).origin]
	ankle = _skeleton.get_bone_global_rest(_skeleton.find_bone("LeftFoot")).origin.y


## 0 dry to 1 soaked: cloth turns dark, everything shines. For one who swims; gives them materials of
## their own.
func set_wet(amount: float) -> void:
	if is_equal_approx(amount, _wet):
		return
	_wet = amount
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		if not part.material_override is StandardMaterial3D:
			continue # riding kit
		var dry: StandardMaterial3D = part.get_meta(&"dry", part.material_override)
		if not part.has_meta(&"dry"):
			part.set_meta(&"dry", dry)
			part.material_override = dry.duplicate()
		var look := part.material_override as StandardMaterial3D
		var cloth: bool = part.name in [&"Clothes", &"Skirt"]
		look.roughness = lerpf(dry.roughness, 0.55 if cloth else 0.3, amount)
		look.metallic_specular = lerpf(dry.metallic_specular, 0.5, amount) # dry cotton hardly shines
		look.albedo_color = dry.albedo_color.lerp(dry.albedo_color * Color(0.6, 0.6, 0.63), amount if cloth or part.name == &"Hair" else 0.0)


## 0 whole to 1 badly bitten: torn, bloody places on clothes and skin.
func set_hurt(amount: float) -> void:
	amount = snappedf(amount, 0.05)
	if is_equal_approx(amount, _hurt):
		return
	_hurt = amount
	if _bloody == null:
		_bloody = ShaderMaterial.new()
		_bloody.shader = Shader.new()
		_bloody.shader.code = BLOODY
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		if part.name in [&"Clothes", &"Skirt", &"Skin", &"Jacket"]:
			part.material_overlay = _bloody if amount > 0.0 else null
	_bloody.set_shader_parameter(&"hurt", amount)


## Moves the face: Talk, Blink or Smile, 0 to 1.
func face(move: StringName, amount: float) -> void:
	if _face.is_empty():
		for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
			for key: int in part.get_blend_shape_count():
				var called: StringName = part.mesh.get_blend_shape_name(key)
				_face[called] = _face.get(called, []) + [[part, key]]
	for place: Array in _face.get(move, []):
		(place[0] as MeshInstance3D).set_blend_shape_value(place[1], amount)


## Fingers a little bent, as they hang by themselves.
func _relax_hands() -> void:
	for side: String in ["Left", "Right"]:
		var out: float = -1.0 if side == "Left" else 1.0
		for finger: int in 4:
			for joint_: int in 3:
				var bone: int = _skeleton.find_bone(side + ["Index", "Middle", "Ring", "Little"][finger] + ["Proximal", "Intermediate", "Distal"][joint_])
				_bend(bone, Basis(Vector3.BACK, -out * ([0.30, 0.42, 0.25][joint_] + 0.06 * finger)))
		_bend(_skeleton.find_bone(side + "ThumbProximal"), Basis(Vector3.UP, -out * 0.35))


## Turns a bone against its parent, by a turn given for the T-pose.
func _bend(bone: int, by: Basis) -> void:
	var above: Basis = _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(bone)).basis.orthonormalized()
	_skeleton.set_bone_pose_rotation(bone, (above.inverse() * by * _skeleton.get_bone_global_rest(bone).basis.orthonormalized()).get_rotation_quaternion())


## What a part of somebody is made of; made once.
static func _look(called: String, part: String) -> StandardMaterial3D:
	# Only the cloth differs between a figure and its second set of clothes.
	var wears: Dictionary = WEARS[called.trim_suffix("_b")]
	var key: String
	match part:
		"Clothes":
			key = called + "_clothes"
		"Skirt":
			key = called + "_skirt"
		"Skin", "Shoes", "Hair":
			key = wears[part]
		"Brows":
			key = "eyebrow010" if called.begins_with("woman") else "eyebrow001"
		_:
			key = {"Eyes": "eyes", "Lashes": "eyelashes01", "Teeth": "teeth_base", "Jacket": "jacket", "Crop": "curls"}[part]
	var picture: String = key
	var who: String = called.trim_suffix("_b")
	if part in ["Hair", "Crop"] and TINTS.has(who):
		key += who
	if _looks.has(key):
		return _looks[key]
	var look := StandardMaterial3D.new()
	for ending: String in [".jpg", ".png"]:
		if ResourceLoader.exists(DIR + picture + ending):
			look.albedo_texture = load(DIR + picture + ending)
			if ending == ".png":
				look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				look.alpha_scissor_threshold = 0.35
				look.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				look.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bumps: String = DIR + (String(wears["Bumps"]) if part == "Clothes" else picture) + "_normal.jpg"
	if ResourceLoader.exists(bumps):
		look.normal_enabled = true
		look.normal_texture = load(bumps)
	if part in ["Brows", "Lashes"]:
		# Hairs finer than a pixel: let through softly, not cut out.
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
	look.roughness = {"Skin": 0.52, "Eyes": 0.08, "Shoes": 0.6, "Jacket": 0.55, "Teeth": 0.4, "Hair": 0.5}.get(part, 0.9)
	if part == "Skirt":
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.metallic_specular = {"Clothes": 0.1, "Skirt": 0.15, "Hair": 0.22, "Crop": 0.15, "Skin": 0.42}.get(part, 0.5)
	if key != picture:
		look.albedo_color = TINTS[who]
	if part == "Teeth":
		look.albedo_color = Color(0.62, 0.58, 0.55) # in the shade of the lips
	if part == "Crop":
		look.uv1_scale = Vector3.ONE * 6.0
		look.vertex_color_use_as_albedo = true
		look.alpha_scissor_threshold = 0.5
	if part == "Hair":
		look.anisotropy_enabled = true
		look.anisotropy = 0.7
	if part == "Skin":
		look.roughness = 1.0
		look.roughness_texture = load(DIR + key + "_rough.jpg")
		look.normal_scale = 0.8
		look.detail_enabled = true
		look.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		look.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		look.uv2_scale = Vector3.ONE * 30.0
		look.detail_normal = load(DIR + "pores_normal.jpg")
		look.detail_mask = _half()
		look.subsurf_scatter_enabled = true
		look.subsurf_scatter_strength = 0.2
		look.subsurf_scatter_skin_mode = true
	_looks[key] = look
	return look


## Half of the pores, half of the larger relief.
static func _half() -> Texture2D:
	var grey := Image.create(4, 4, false, Image.FORMAT_RGB8)
	grey.fill(Color(0.45, 0.45, 0.45))
	return ImageTexture.create_from_image(grey)


func _process(delta: float) -> void:
	# Whoever only sits needs no new pose.
	if sitting and _posed:
		return
	# Far away a few poses a second are enough, and somebody standing there needs hardly any.
	_late += delta
	var camera: Camera3D = get_viewport().get_camera_3d()
	var away: float = camera.global_position.distance_to(global_position) if camera != null and _posed else 0.0
	motion.close = away < 18.0
	var wait: float = 0.0 if away < 18.0 else (0.05 if away < 45.0 else 0.12)
	if wait > 0.0 and gait < 0.05 and not swimming:
		wait = 0.3
	if _late >= wait:
		pose(_late)
		_late = 0.0


func pose(delta: float) -> void:
	_posed = true
	if sitting:
		_sit()
		return
	motion.gait = gait
	motion.turning = turning
	motion.push = push
	motion.swimming = swimming
	motion.ground = ground
	motion.step(delta)


## On something, hands on the knees or one behind.
func _sit() -> void:
	_whole.clear()
	for bone: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder"]:
		_turn(bone, Basis(Vector3.RIGHT, -0.10 if bone in ["Spine", "Chest", "UpperChest", "LeftShoulder", "RightShoulder"] else 0.0))
	for side: int in 2:
		var names: Array = LIMBS[side]
		var out: float = -1.0 if side == 0 else 1.0
		var thigh: float = 1.35
		var knee: float = 1.10
		_aim(names[0], names[1], _towards(thigh, out * 0.16))
		_aim(names[1], names[2], _towards(thigh - knee, out * 0.03))
		_turn(names[2], Basis(Vector3.RIGHT, (thigh - knee) * 0.45))
		_turn(names[3], Basis(Vector3.RIGHT, 0.0))
		var behind: bool = reaching_back and side == 0
		var arm: float = -0.55 if behind else 0.45
		var bend: float = -0.25 if behind else 0.75
		var hang: float = 0.35 if behind else 0.16
		_aim(names[4], names[5], _towards(arm, out * hang))
		_aim(names[5], names[6], _towards(arm + bend, out * hang * (0.3 if behind else -0.6)))
		_turn_with(names[6], names[5])
	var hips: int = _skeleton.find_bone("Hips")
	var rest: Vector3 = _skeleton.get_bone_rest(hips).origin
	_skeleton.set_bone_pose_position(hips, Vector3(rest.x, seat + 0.10, rest.z))


## A direction in the figure's space: `forward` rad from straight down to the front.
static func _towards(forward: float, sideways: float) -> Vector3:
	return Vector3(sideways, -cos(forward), -sin(forward)).normalized()


## Gives a bone its rest orientation turned by `by`, all in the figure's space.
func _turn(bone: String, by: Basis) -> void:
	var known: Array = _bones[bone]
	var above: Transform3D = _whole.get(known[1], _bones[known[1]][2] if known[1] != "" else Transform3D.IDENTITY)
	var basis_now: Basis = by * (known[3] as Basis)
	_whole[bone] = Transform3D(basis_now, above * (known[4] as Vector3))
	_skeleton.set_bone_pose_rotation(known[0], (above.basis.orthonormalized().inverse() * basis_now).get_rotation_quaternion())


## Points a bone at `way`, by the shortest turn from how it lies at rest.
func _aim(bone: String, next: String, way: Vector3) -> void:
	_turn(bone, Basis(Quaternion(((_bones[next][2] as Transform3D).origin - (_bones[bone][2] as Transform3D).origin).normalized(), way)))


## A hand goes on in the line of its arm.
func _turn_with(bone: String, arm: String) -> void:
	_turn(bone, (_whole[arm] as Transform3D).basis * (_bones[arm][3] as Basis).inverse())


## Where a bone is now, in this node's space. For tests and for hands that hold something.
func joint(bone: String) -> Vector3:
	var at: int = _skeleton.find_bone(bone)
	var place: Transform3D = _skeleton.get_bone_pose(at)
	at = _skeleton.get_bone_parent(at)
	while at >= 0:
		place = _skeleton.get_bone_pose(at) * place
		at = _skeleton.get_bone_parent(at)
	return place.origin
