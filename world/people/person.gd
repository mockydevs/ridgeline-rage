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
	"woman3": {"Skin": "young_african_female", "Shoes": "shoes03", "Hair": "bob02", "Bumps": "female_casualsuit01"},
	"woman4": {"Skin": "young_african_female", "Shoes": "shoes01", "Bumps": "female_casualsuit02"},
	"woman5": {"Skin": "young_african_female", "Shoes": "shoes04", "Hair": "ponytail01", "Bumps": "female_sportsuit01"},
	"woman6": {"Skin": "young_african_female", "Shoes": "shoes03", "Hair": "braid01", "Bumps": "female_sportsuit01"},
	"woman7": {"Skin": "young_african_female", "Shoes": "shoes03", "Hair": "afro01", "Bumps": "female_sportsuit01"},
}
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
		if sitting and not value:
			motion.placed()
			_relax_hands()
		sitting = value
		_posed = false
		if _sitter != null:
			_sitter.placed()
var seat: float = 0.4
var swimming: bool = false: ## at the surface; the node is then at the depth Walker.FLOAT
	set(value):
		swimming = value
		_posed = false
var reaching_back: bool = false ## the left hand holds something behind

var _skeleton: Skeleton3D
var _posed: bool = false
var _wet: float = 0.0
var _sitter: Sitter ## how they sit, once they have

var _bones: Dictionary = {} # bone -> [index, parent's name, rest in the figure's space, its turn, own rest place]
var _late: float = 0.0

static var _looks: Dictionary = {}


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
		look.albedo_color = Color.WHITE.lerp(Color(0.6, 0.6, 0.63), amount if cloth or part.name == &"Hair" else 0.0)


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
	# Far away a few poses a second are enough, and somebody standing there needs hardly any.
	_late += delta
	var camera: Camera3D = get_viewport().get_camera_3d()
	var away: float = camera.global_position.distance_to(global_position) if camera != null and _posed else 0.0
	motion.close = away < 18.0
	var wait: float = 0.0 if away < 18.0 else (0.05 if away < 45.0 else 0.12)
	if wait > 0.0 and gait < 0.05 and not swimming:
		wait = 0.3 if away >= 45.0 or not sitting else 0.05
	if _late >= wait:
		pose(_late)
		_late = 0.0


func pose(delta: float) -> void:
	_posed = true
	if sitting:
		if _sitter == null:
			_sitter = Sitter.new()
			_sitter.setup(self)
		_sitter.sit(delta)
		return
	motion.gait = gait
	motion.turning = turning
	motion.push = push
	motion.swimming = swimming
	motion.ground = ground
	motion.step(delta)


## Where a bone is now, in this node's space. For tests and for hands that hold something.
func joint(bone: String) -> Vector3:
	var at: int = _skeleton.find_bone(bone)
	var place: Transform3D = _skeleton.get_bone_pose(at)
	at = _skeleton.get_bone_parent(at)
	while at >= 0:
		place = _skeleton.get_bone_pose(at) * place
		at = _skeleton.get_bone_parent(at)
	return place.origin
