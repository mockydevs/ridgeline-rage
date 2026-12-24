class_name Person
extends Node3D
## Somebody in everyday clothes who can stand, walk, run, sit and swim: the figures of assets/people,
## which share the riders' bones. Faces -z, soles at y = 0. Set `gait` (or `sitting`) and it moves by itself.

const DIR: String = "res://assets/people/"
const NAMES: Array[String] = ["man", "woman", "man2", "woman2", "woman4_b", "man3", "woman3", "man_b", "woman5", "woman2_b", "man2_b",
	"woman4", "woman_b", "man3_b", "woman3_b", "woman5_b", "woman6", "woman7_b", "woman7", "woman6_b"] ## name_b: other clothes
## The pictures of assets/people that each one wears; several share them.
const WEARS: Dictionary = {
	"man": {"Skin": "young_african_male", "Shoes": "shoes04", "Bumps": "male_casualsuit04"},
	"man2": {"Skin": "middleage_african_male", "Shoes": "shoes04", "Bumps": "male_casualsuit03"},
	"man3": {"Skin": "old_african_male", "Shoes": "shoes03", "Bumps": "male_casualsuit04"},
	"woman": {"Skin": "young_african_female", "Shoes": "shoes01", "Hair": "afro01", "Bumps": "female_casualsuit01"},
	"woman2": {"Skin": "middleage_african_female", "Shoes": "shoes03", "Hair": "braid01", "Bumps": "female_elegantsuit01"},
	"woman3": {"Skin": "young_african_female", "Shoes": "shoes03", "Hair": "long01", "Bumps": "female_casualsuit01"},
	"woman4": {"Skin": "young_african_female", "Shoes": "shoes01", "Bumps": "female_casualsuit02"},
	"woman5": {"Skin": "young_african_female", "Shoes": "shoes04", "Hair": "ponytail01", "Bumps": "female_sportsuit01"},
	"woman6": {"Skin": "young_african_female", "Shoes": "shoes03", "Hair": "braid01", "Bumps": "female_sportsuit01"},
	"woman7": {"Skin": "young_african_female", "Shoes": "shoes03", "Hair": "afro01", "Bumps": "female_sportsuit01"},
}
const LIMBS: Array[Array] = [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "LeftUpperArm", "LeftLowerArm", "LeftHand"],
	["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "RightUpperArm", "RightLowerArm", "RightHand"]]

var ankle: float = 0.1 ## m from the ground to the ankle, in this one's shoes
var gait: float = 0.0 ## m/s it is walking at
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
var _phase: float = 0.0
var _swing: float = 0.0
var _posed: bool = false
var _wet: float = 0.0
var _face: Dictionary = {} # move -> [[part, its key], ...]
var _hurt: float = 0.0
var _bloody: ShaderMaterial
var _flat: float = 0.0 ## 1 lies along the water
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
	_phase = who * 1.7


func setup_as(called: String, jacket: bool = false) -> void:
	var model := (load(DIR + called.trim_suffix("_b") + ".glb") as PackedScene).instantiate() as Node3D
	add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for index: int in _skeleton.get_bone_count():
		var above: int = _skeleton.get_bone_parent(index)
		var rest: Transform3D = _skeleton.get_bone_global_rest(index)
		_bones[_skeleton.get_bone_name(index)] = [index, _skeleton.get_bone_name(above) if above >= 0 else "", rest, rest.basis.orthonormalized(), _skeleton.get_bone_rest(index).origin]
	ankle = _skeleton.get_bone_global_rest(_skeleton.find_bone("LeftFoot")).origin.y
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _look(called, part.name)
		part.visible = jacket or part.name != &"Jacket"
	_relax_hands()
	pose(0.0)


## 0 dry to 1 soaked: cloth turns dark, everything shines. For one who swims; gives them materials of
## their own.
func set_wet(amount: float) -> void:
	if is_equal_approx(amount, _wet):
		return
	_wet = amount
	for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		var dry: StandardMaterial3D = part.get_meta(&"dry", part.material_override)
		if not part.has_meta(&"dry"):
			part.set_meta(&"dry", dry)
			part.material_override = dry.duplicate()
		var look := part.material_override as StandardMaterial3D
		var cloth: bool = part.name in [&"Clothes", &"Skirt"]
		look.roughness = lerpf(dry.roughness, 0.55 if cloth else 0.3, amount)
		look.albedo_color = Color.WHITE.lerp(Color(0.6, 0.6, 0.63), amount if cloth or part.name == &"Hair" else 0.0)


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
			key = {"Eyes": "eyes", "Lashes": "eyelashes01", "Teeth": "teeth_base", "Jacket": "jacket"}[part]
	if _looks.has(key):
		return _looks[key]
	var look := StandardMaterial3D.new()
	for ending: String in [".jpg", ".png"]:
		if ResourceLoader.exists(DIR + key + ending):
			look.albedo_texture = load(DIR + key + ending)
			if ending == ".png":
				look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				look.alpha_scissor_threshold = 0.35
				look.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
				look.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bumps: String = DIR + (String(wears["Bumps"]) if part == "Clothes" else key) + "_normal.jpg"
	if ResourceLoader.exists(bumps):
		look.normal_enabled = true
		look.normal_texture = load(bumps)
	if part in ["Brows", "Lashes"]:
		# Hairs finer than a pixel: let through softly, not cut out.
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
	look.roughness = {"Skin": 0.52, "Eyes": 0.08, "Shoes": 0.6, "Jacket": 0.55, "Teeth": 0.3, "Hair": 0.75}.get(part, 0.9)
	if part == "Skirt":
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.metallic_specular = {"Clothes": 0.35, "Hair": 0.2}.get(part, 0.5)
	if part == "Skin":
		look.subsurf_scatter_enabled = true
		look.subsurf_scatter_strength = 0.12
		look.subsurf_scatter_skin_mode = true
	_looks[key] = look
	return look


func _process(delta: float) -> void:
	# Whoever only sits or stands needs no new pose every frame.
	if not (gait > 0.05 or _swing > 0.01 or swimming or not _posed):
		return
	# Far away a few poses a second are enough.
	_late += delta
	var camera: Camera3D = get_viewport().get_camera_3d()
	var away: float = camera.global_position.distance_to(global_position) if camera != null and _posed else 0.0
	if _late >= (0.0 if away < 18.0 else (0.05 if away < 45.0 else 0.12)):
		pose(_late)
		_late = 0.0


func pose(delta: float) -> void:
	_posed = true
	_swing = move_toward(_swing, clampf(gait / 2.0, 0.0, 1.5) if gait > 0.05 else 0.0, delta * 5.0)
	_phase = wrapf(_phase + delta * TAU * (0.55 + 0.32 * gait) * float(gait > 0.05), 0.0, TAU)
	_whole.clear()
	if swimming:
		_phase = wrapf(_phase + delta * 3.0, 0.0, TAU)
	# Upright to tread water, along the surface to swim.
	if swimming or _flat > 0.0:
		_flat = move_toward(_flat, clampf(gait, 0.0, 1.0), delta * 2.5) if swimming else 0.0
		rotation.x = -1.3 * _flat
		position = Vector3(0.0, 1.05 * _flat, 0.9 * _flat)
	var lean: float = 0.10 if sitting else 0.02 + 0.07 * maxf(_swing - 0.8, 0.0) * 2.0
	for bone: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder"]:
		var turn: float = -lean if bone in ["Spine", "Chest", "UpperChest", "LeftShoulder", "RightShoulder"] else 0.0
		_turn(bone, Basis(Vector3.RIGHT, turn))
	for side: int in 2:
		var names: Array = LIMBS[side]
		var out: float = -1.0 if side == 0 else 1.0
		var at: float = _phase + PI * side
		var thigh: float = 0.45 * _swing * sin(at) + 0.06 * _swing
		var knee: float = _swing * (0.12 + 0.95 * maxf(cos(at), 0.0) * minf(0.6 + 0.4 * _swing, 1.3))
		var spread: float = 0.05
		if swimming:
			thigh = 0.35 * sin(_phase * 2.0 + PI * side) + 0.1
			knee = 0.3
		if sitting:
			thigh = 1.35
			knee = 1.35 - 0.25
			spread = 0.16
		_aim(names[0], names[1], _towards(thigh, out * spread))
		_aim(names[1], names[2], _towards(thigh - knee, out * 0.03))
		_turn(names[2], Basis(Vector3.RIGHT, (thigh - knee) * 0.45))
		_turn(names[3], Basis(Vector3.RIGHT, 0.0))
		var arm: float = -0.42 * _swing * sin(at) + 0.04
		var bend: float = 0.18 + 0.75 * maxf(_swing - 0.6, 0.0)
		var hang: float = 0.16
		if swimming:
			arm = lerpf(0.9 + 0.3 * sin(at), -at, _flat)
			bend = lerpf(0.5, 0.25, _flat)
			hang = lerpf(0.7, 0.2, _flat)
		if sitting:
			arm = 0.45
			bend = 0.75
		if reaching_back and side == 0:
			arm = -0.55
			bend = -0.25
			hang = 0.35
		_aim(names[4], names[5], _towards(arm, out * hang))
		_aim(names[5], names[6], _towards(arm + bend, out * hang * (-0.6 if sitting and not (reaching_back and side == 0) else 0.3)))
		_turn_with(names[6], names[5])
	# Whichever foot is lower stands on the ground; the seat carries who sits.
	var drop: float = INF
	for side: int in 2:
		drop = minf(drop, (_whole[LIMBS[side][2]] as Transform3D).origin.y - ankle)
	var hips: int = _skeleton.find_bone("Hips")
	var height: float = _skeleton.get_bone_rest(hips).origin.y
	_skeleton.set_bone_pose_position(hips, _skeleton.get_bone_rest(hips).origin + Vector3.UP * ((seat + 0.10 - height) if sitting else (0.0 if swimming else -drop)))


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
	var hips: Vector3 = (_whole["Hips"] as Transform3D).origin
	return (_whole[bone] as Transform3D).origin - hips + _skeleton.get_bone_pose_position(_skeleton.find_bone("Hips"))
