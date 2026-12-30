class_name Person
extends Node3D
## Somebody in everyday clothes who can stand, walk, run, sit and swim: the figures of assets/people,
## which share the riders' bones. Faces -z, soles at y = 0. Set `gait` (or `sitting`) and it moves by itself.

const DIR: String = "res://assets/people/"
const NAMES: Array[String] = ["man", "woman", "man2", "woman2", "woman4_b", "man3", "woman3", "man_b", "woman5", "woman2_b", "man2_b",
	"woman4", "woman_b", "man3_b", "woman3_b", "woman5_b", "woman6", "woman7_b", "woman7", "woman6_b",
	"man4", "man5", "man6", "man7", "man4_b", "man5_b", "man6_b", "man7_b"] ## name_b: other clothes
## The pictures of assets/people that each one wears; several share them.
const WEARS: Dictionary = {
	"man": {"Skin": "designed_male", "Shoes": "sneakers_white", "Bumps": "male_casualsuit04"},
	"man2": {"Skin": "designed_brown", "Shoes": "shoes04", "Bumps": "male_casualsuit03"},
	"man3": {"Skin": "designed_bearded", "Shoes": "shoes03", "Bumps": "male_casualsuit04"},
	"man4": {"Skin": "designed_deep", "Relief": "designed_male", "Shoes": "shoes04", "Bumps": "male_casualsuit04"},
	"man5": {"Skin": "designed_elder", "Shoes": "shoes03", "Bumps": "male_casualsuit03"},
	"man6": {"Skin": "designed_shaven", "Shoes": "shoes04", "Bumps": "male_casualsuit04"},
	"man7": {"Skin": "designed_bald", "Shoes": "shoes03", "Bumps": "male_casualsuit03"},
	"woman": {"Skin": "designed_female", "Shoes": "sneakers_cream", "Hair": "ponytail01", "Bumps": "female_casualsuit01"},
	"woman2": {"Skin": "designed_dark", "Shoes": "shoes03", "Hair": "braid01", "Bumps": "female_elegantsuit01"},
	"woman3": {"Skin": "designed_olive", "Shoes": "shoes03", "Hair": "long01", "Bumps": "female_casualsuit01"},
	"woman4": {"Skin": "designed_umber", "Shoes": "shoes01", "Bumps": "female_casualsuit02"},
	"woman5": {"Skin": "designed_freckled", "Shoes": "shoes04", "Hair": "ponytail01", "Bumps": "female_sportsuit01"},
	"woman6": {"Skin": "designed_tan", "Shoes": "shoes03", "Hair": "long01", "Bumps": "female_sportsuit01"},
	"woman7": {"Skin": "designed_honey", "Shoes": "shoes03", "Hair": "bob02", "Bumps": "female_sportsuit01"},
}
## What differs from WEARS with the third set of clothes, "_c", for going out; as if other people wore them.
const OUT: Dictionary = {
	"woman_c": {"Skin": "designed_umber", "Hair": "box_braids"},
	"woman2_c": {"Skin": "designed_umber", "Hair": "afro", "Shoes": "sneakers_white", "ShoesOf": "woman5"},
	"woman3_c": {"Skin": "designed_umber", "Hair": "box_braids", "Shoes": "sneakers_white", "ShoesOf": "woman5"},
	"woman4_c": {"Shoes": "sneakers_cream", "Hair": "puffs"},
	"woman5_c": {"Skin": "designed_dark", "Shoes": "sneakers_white"},
	"woman6_c": {"Skin": "designed_umber", "Shoes": "sneakers_white", "ShoesOf": "woman5"},
	"woman7_c": {"Skin": "designed_dark", "Shoes": "sneakers_white", "ShoesOf": "woman5"},
	"man_c": {"Skin": "designed_brown"},
	"man2_c": {"Shoes": "sneakers_white", "Skin": "designed_deep", "Relief": "designed_male"},
	"man3_c": {"Skin": "designed_deep", "Relief": "designed_male"},
	"man6_c": {"Shoes": "sneakers_white", "Skin": "designed_deep", "Relief": "designed_male"},
}
## Hair made by make_hair.gd, which takes the place of what the figure has: the picture it is made of.
const HAIRDOS: Dictionary = {"afro": "dense_curls", "puffs": "dense_curls", "box_braids": "box_braids"}
## Hair as it grows is nearly black; these have theirs lighter.
const TINTS: Dictionary = {"woman": Color(1.7, 1.55, 1.5), "woman3": Color(1.15, 1.05, 1.0), "woman5": Color(2.3, 1.4, 0.95), "woman6": Color(1.9, 1.55, 1.35), "woman7": Color(1.45, 1.2, 1.1), "man3": Color(1.25, 1.1, 1.0), "man5": Color(2.3, 2.15, 2.0),
	"woman_c": Color(0.8, 0.77, 0.77), "woman3_c": Color(2.3, 1.35, 0.85), "woman5_c": Color(3.2, 0.8, 0.7)}
## Loose shirts made by assets/people/source/tailor.py, worn over the suit's trousers instead of its own top:
## the colour of each. All sets of clothes of a figure have one, as they share a walk (see WalkShape).
const SHIRTS: Dictionary = {
	"man": Color(0.10, 0.27, 0.33), "man_b": Color(0.055, 0.06, 0.07), "man_c": Color(0.62, 0.07, 0.08),
	"man3": Color(0.06, 0.07, 0.17), "man3_b": Color(0.33, 0.37, 0.31), "man3_c": Color(0.78, 0.74, 0.65),
	"man4": Color(0.62, 0.59, 0.52), "man4_b": Color(0.36, 0.07, 0.06), "man4_c": Color(0.86, 0.86, 0.84),
	"man6": Color(0.74, 0.47, 0.08), "man6_b": Color(0.07, 0.24, 0.14), "man6_c": Color(0.16, 0.30, 0.52),
	"woman": Color(0.60, 0.10, 0.08), "woman_b": Color(0.80, 0.76, 0.68), "woman_c": Color(0.09, 0.30, 0.27),
	"woman3": Color(0.72, 0.42, 0.36), "woman3_b": Color(0.12, 0.16, 0.34), "woman3_c": Color(0.80, 0.52, 0.10),
	"woman5": Color(0.24, 0.34, 0.24), "woman5_b": Color(0.84, 0.84, 0.82), "woman5_c": Color(0.42, 0.12, 0.30),
	"woman6": Color(0.80, 0.76, 0.68), "woman6_b": Color(0.62, 0.30, 0.22), "woman6_c": Color(0.86, 0.62, 0.16),
	"woman7": Color(0.76, 0.56, 0.12), "woman7_b": Color(0.20, 0.34, 0.22), "woman7_c": Color(0.86, 0.86, 0.84),
}
## Those of SHIRTS with a collar, by make_collars.gd: buttoned down to the hem, or a polo shirt.
const COLLARS: Dictionary = {"man_b": "polo", "man3": "buttoned", "man3_c": "buttoned", "man4": "buttoned", "man4_b": "polo",
	"man6_b": "polo", "man6_c": "buttoned"}
## Those of SHIRTS in woven or printed cloth, by make_prints.py, in colours of its own.
const PRINTS: Array[String] = ["man3", "man3_c", "man4", "man4_c", "man6_c", "woman_b", "woman3", "woman5_b", "woman6_c"]
const SMALL: Dictionary = {&"Teeth": 9.0, &"Lashes": 9.0, &"Eyes": 30.0, &"Brows": 30.0} ## part -> m to which it is drawn
const NEAR: float = 10.0 ## m within which fingers, eyes and hair have a life of their own
const SHADES: Dictionary = {&"Shoes": 14.0, &"Hair": 26.0} ## part -> m to which it has a shadow of its own; the body's hides it
const ROUND: float = 1.6 ## m round the middle of somebody that must be out of the picture
const TURNS: int = 8 ## poses a frame, of people who are not close by
const LIMBS: Array[Array] = [["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes", "LeftUpperArm", "LeftLowerArm", "LeftHand"],
	["RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "RightUpperArm", "RightLowerArm", "RightHand"]]

var looks_like: String = "" ## which of NAMES this is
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
var posed: int = 0 ## how many poses it has had
var stirs: bool = false ## the arms are on their way somewhere, though the feet stand
var taken: bool = false ## something else moves the bones just now
var reaching_back: bool = false ## the left hand holds something behind

var _skeleton: Skeleton3D
var _posed: bool = false
var _wet: float = 0.0
var _sitter: Sitter ## how they sit, once they have
var _shade: int = 0 # how many of the parts have lost their shadow
var _shows: Dictionary = {} # move -> how much of it the face shows
var _face: Dictionary = {} # move -> [[part, its key], ...]
var _hurt: float = 0.0
var _short_top: Array = [] ## the mesh, skin and place of a top that is not worn under a loose shirt
var _bloody: ShaderMaterial
var _skirt: SkirtCloth

var _bones: Dictionary = {} # bone -> [index, parent's name, rest in the figure's space, its turn, own rest place]
static var _turn_frame: int = -1 ## the frame _turns_taken counts for
static var _turns_taken: int = 0
static var _turns_kept: int = 0 ## of this frame, for those the last one turned away
static var _turned_away: int = 0
var _late: float = 0.0
var _seen: bool = true ## in the picture, or fighting

static var _looks: Dictionary = {}
static var _asked: Dictionary = {} # path -> what was read from there, null while it is
static var _skirts: Dictionary = {}
static var _hairs: Dictionary = {}

const BLOODY: String = "
shader_type spatial;
render_mode blend_mix, depth_draw_never;
uniform float hurt = 0.0;
" + SkirtCloth.STRETCH + "
void vertex() {
	VERTEX = stretched(VERTEX);
}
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


## Whose body somebody in other clothes has: "man3" for "man3_b".
static func figure(called: String) -> String:
	return called.trim_suffix("_b").trim_suffix("_c")


## The pictures somebody wears, as in WEARS.
static func worn(called: String) -> Dictionary:
	return (WEARS[figure(called)] as Dictionary).merged(OUT.get(called, {}), true)


func setup_as(called: String, jacket: bool = false) -> void:
	looks_like = called
	var model := (load(DIR + figure(called) + ".glb") as PackedScene).instantiate() as Node3D
	_take(model)
	if HAIRDOS.has(worn(called).get("Hair", "")):
		_put_on_hair(figure(called), worn(called)["Hair"])
	if worn(called).has("ShoesOf"):
		(_skeleton.get_node(^"Shoes") as MeshInstance3D).mesh = load("%shairdos/%s_shoes_of_%s.res" % [DIR, figure(called), worn(called)["ShoesOf"]])
	if SHIRTS.has(called) and not jacket: # a life jacket goes over the tight one
		_put_on_shirt()
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _look(called, part.name)
		if SkirtCloth.is_skirt(called, part.name):
			part.material_override = _skirt_look(called, part.name)
			_skirt = SkirtCloth.new(part, _skeleton)
		var hair: String = worn(called).get("Hair", "") if part.name == &"Hair" else ""
		if HairSwing.can(hair):
			part.material_override = _hair_look(called)
			HairSwing.new().setup(part, _skeleton, hair)
		part.visible = jacket or part.name != &"Jacket"
		if SMALL.has(part.name):
			# Too small for a shadow, and from further off nobody can tell whether they are there.
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			part.visibility_range_end = SMALL[part.name]
		part.lod_bias = 0.6 # a head is 62,000 triangles: more than a person at arm's length needs
		if part.name == &"Crop":
			# Nobody sees single curls from further away; the skin is painted black there.
			part.visibility_range_end = 12.0
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_relax_hands()
	motion.setup(self, _skeleton)
	pose(0.0)


func _put_on_shirt() -> void:
	var suit: MeshInstance3D = _skeleton.get_node_or_null(^"Skirt")
	if suit == null:
		suit = _skeleton.get_node(^"Clothes")
	else: # over a skirt that is a part of its own: the short top is not worn
		var top: MeshInstance3D = _skeleton.get_node(^"Clothes")
		_short_top = [top.mesh, top.skin, top.transform]
		_skeleton.remove_child(top)
		top.free()
	suit.set_meta(&"whole", suit.mesh)
	suit.mesh = load("%sshirts/%s_legs.res" % [DIR, figure(looks_like)])
	var shirt := MeshInstance3D.new()
	shirt.name = "Shirt"
	_skeleton.add_child(shirt)
	shirt.transform = suit.transform
	shirt.skin = suit.skin
	shirt.skeleton = ^".."
	shirt.mesh = load(DIR + _shirt_of(looks_like))


static func _shirt_of(called: String) -> String:
	return "shirts/%s_%s.res" % [figure(called), COLLARS.get(called, "shirt")]


## Without a loose shirt again, in the whole suit: uniforms are painted on that.
func take_off_shirt() -> void:
	var shirt: Node = _skeleton.get_node_or_null(^"Shirt")
	if shirt == null:
		return
	_skeleton.remove_child(shirt)
	shirt.queue_free()
	if _short_top.is_empty():
		var suit: MeshInstance3D = _skeleton.get_node(^"Clothes")
		suit.mesh = suit.get_meta(&"whole")
		return
	var skirt: MeshInstance3D = _skeleton.get_node(^"Skirt")
	skirt.mesh = skirt.get_meta(&"whole")
	var top := MeshInstance3D.new()
	top.name = "Clothes"
	_skeleton.add_child(top)
	top.mesh = _short_top[0]
	top.skin = _short_top[1]
	top.transform = _short_top[2]
	top.skeleton = ^".."
	top.lod_bias = skirt.lod_bias
	top.material_override = _look(looks_like, "Clothes")
	_short_top = []


func _put_on_hair(who: String, hairdo: String) -> void:
	var skin: MeshInstance3D = _skeleton.get_node(^"Skin")
	for called: String in ["Hair", "Crop"]:
		var path: String = "%shairdos/%s_%s%s.res" % [DIR, who, hairdo, "" if called == "Hair" else "_curls"]
		var part: MeshInstance3D = _skeleton.get_node_or_null(called)
		if not ResourceLoader.exists(path):
			if part != null:
				part.free()
			continue
		if part == null:
			part = MeshInstance3D.new()
			part.name = called
			_skeleton.add_child(part)
		part.skin = skin.skin
		part.skeleton = ^".."
		part.mesh = load(path)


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
		if part.material_override is ShaderMaterial and part.name in [&"Clothes", &"Skirt", &"Hair"]:
			part.set_instance_shader_parameter(&"wet", amount)
			continue
		if not part.material_override is StandardMaterial3D:
			continue # riding kit
		var dry: StandardMaterial3D = part.get_meta(&"dry", part.material_override)
		if not part.has_meta(&"dry"):
			part.set_meta(&"dry", dry)
			part.material_override = dry.duplicate()
		var look := part.material_override as StandardMaterial3D
		var cloth: bool = part.name in [&"Clothes", &"Skirt", &"Shirt"]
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
		if part.name in [&"Clothes", &"Skirt", &"Shirt", &"Skin", &"Jacket"]:
			part.material_overlay = _bloody if amount > 0.0 else null
	_bloody.set_shader_parameter(&"hurt", amount)


## Moves the face: Talk, Blink or Smile, 0 to 1.
func face(move: StringName, amount: float) -> void:
	if _face.is_empty():
		for part: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
			for key: int in part.get_blend_shape_count():
				var called: StringName = part.mesh.get_blend_shape_name(key)
				_face[called] = _face.get(called, []) + [[part, key]]
	if _shows.get(move, INF) == amount:
		return
	_shows[move] = amount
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


## Begins to read what somebody is made of, so that setup_as() need not wait for the disk. Call settle() once
## they are there.
static func ask(called: String) -> void:
	var wears: Dictionary = worn(called)
	var paths: PackedStringArray = [figure(called) + ".glb", "eyes.jpg", "pores_normal.jpg"]
	if wears.has("ShoesOf"):
		paths.append("hairdos/%s_shoes_of_%s.res" % [figure(called), wears["ShoesOf"]])
	if HAIRDOS.has(wears.get("Hair", "")):
		for ending: String in ["", "_curls"]:
			paths.append("hairdos/%s_%s%s.res" % [figure(called), wears["Hair"], ending])
	var names: Array = [called + "_clothes", called + "_skirt"]
	if SHIRTS.has(called):
		names.append("shirts/" + figure(called))
		if PRINTS.has(called):
			paths.append("shirts/%s_print.jpg" % called)
		paths.append(_shirt_of(called))
		paths.append("shirts/" + figure(called) + "_legs.res")
	for name: Variant in wears.values():
		if name is String:
			names.append(HAIRDOS.get(name, name))
	for name: Variant in names:
		if name is String:
			for ending: String in [".jpg", ".png", "_normal.jpg", "_rough.jpg"]:
				paths.append(name + ending)
	for file: String in paths:
		if not _asked.has(DIR + file) and ResourceLoader.exists(DIR + file):
			_asked[DIR + file] = null
			ResourceLoader.load_threaded_request(DIR + file)


## Takes over what was asked for, and keeps it for the next who look like that.
static func settle() -> void:
	for path: String in _asked:
		if _asked[path] == null:
			_asked[path] = ResourceLoader.load_threaded_get(path)


static func _skirt_look(called: String, part: String) -> ShaderMaterial:
	if not _skirts.has(called):
		_skirts[called] = SkirtCloth.made_of(_look(called, part))
	return _skirts[called]


static func _hair_look(called: String) -> ShaderMaterial:
	var who: String = called.trim_suffix("_b")
	if not _hairs.has(who):
		_hairs[who] = HairSwing.made_of(_look(called, "Hair"))
	return _hairs[who]


## What a part of somebody is made of; made once.
static func _look(called: String, part: String) -> StandardMaterial3D:
	# Only the cloth differs between a figure and its second set of clothes.
	var wears: Dictionary = worn(called)
	var key: String
	match part:
		"Clothes":
			key = called + "_clothes"
		"Skirt":
			key = called + "_skirt"
		"Shirt":
			key = "shirts/" + figure(called)
		"Skin", "Shoes", "Hair":
			key = HAIRDOS.get(wears[part], wears[part])
		"Brows":
			key = "eyebrow010" if called.begins_with("woman") else "eyebrow001"
		_:
			key = {"Eyes": "eyes", "Lashes": "eyelashes01", "Teeth": "teeth_base", "Jacket": "jacket", "Crop": "curls"}[part]
	var picture: String = key
	var who: String = called.trim_suffix("_b")
	if part in ["Hair", "Crop"] and TINTS.has(who):
		key += who
	if part == "Shirt":
		key += called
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
	var relief: String = wears.get("Relief", picture) if part == "Skin" else picture
	var bumps: String = DIR + (String(wears["Bumps"]) if part == "Clothes" else relief) + "_normal.jpg"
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
	look.metallic_specular = {"Clothes": 0.1, "Shirt": 0.15, "Skirt": 0.15, "Hair": 0.22, "Crop": 0.15, "Skin": 0.42}.get(part, 0.5)
	if part == "Shirt":
		if PRINTS.has(called):
			look.albedo_texture = load("%sshirts/%s_print.jpg" % [DIR, called])
		else:
			look.albedo_color = SHIRTS[called]
		look.roughness = 1.0
		look.roughness_texture = load(DIR + picture + "_rough.jpg")
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif key != picture:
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
		look.roughness_texture = load(DIR + relief + "_rough.jpg")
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
	_late += delta
	var camera: Camera3D = Sight.camera(self)
	if camera == null or not _posed:
		motion.close = true
		motion.near = true
		pose(_late)
		_late = 0.0
		return
	var here: Vector3 = global_position
	var away: float = camera.global_position.distance_to(here)
	motion.close = away < 18.0
	motion.near = away < NEAR
	shade(away)
	var fights: bool = motion.fight.weight > 0.0
	var seen: bool = fights or Sight.covers(camera, here + Vector3.UP * 0.9, ROUND)
	if seen and not _seen:
		# Back in the picture: at once as they are now, and not as they were left.
		_seen = true
		pose(minf(_late, 0.1))
		_late = 0.0
		return
	_seen = seen
	var wait: float = _wait(away, seen, fights)
	if _late >= wait and (wait == 0.0 or takes_turn(_late, wait, delta)):
		pose(_late)
		_late = 0.0


## s between two poses. The nearer somebody is and the more they move, the more of them there are.
func _wait(away: float, seen: bool, fights: bool) -> float:
	if not seen:
		# Only their shadow may be in the picture, or nothing at all.
		return 0.1 if away < 8.0 else (0.3 if away < 25.0 else 1.0)
	var stands: bool = gait < 0.05 and not swimming and not sitting and not fights and not stirs
	if away > 18.0:
		if stands:
			return 0.3
		return 0.032 if away < 25.0 else (0.065 if away < 60.0 else 0.12)
	if stands and absf(turning) < 0.05 and motion.drift == Vector3.ZERO:
		# The feet stay where they are: half the poses are enough.
		return 0.0 if away < 7.0 else (0.03 if away < 12.0 else 0.05)
	return 0.03 if away > 10.0 and gait < 2.0 and not swimming and not fights else 0.0


## Whether somebody who may be posed every `wait` seconds, and last was `late` ago, is posed in this frame.
## Only so many are, or a crowd that began together would all move in one frame and leave the next ones
## empty. Whoever was turned away comes before those whose time has only just come.
static func takes_turn(late: float, wait: float, delta: float) -> bool:
	var frame: int = Engine.get_process_frames()
	if frame != _turn_frame:
		_turn_frame = frame
		_turns_taken = 0
		_turns_kept = mini(_turned_away, TURNS)
		_turned_away = 0
	var again: bool = late - delta >= wait
	if late < wait * 3.0 and _turns_taken >= TURNS - (0 if again else _turns_kept):
		_turned_away += 1
		return false
	if again:
		_turns_kept = maxi(_turns_kept - 1, 0)
	_turns_taken += 1
	return true


## Parts whose shadow nobody can tell from the body's own at that distance have none; far: m, INF for no shadow at all.
func shade(far: float) -> void:
	var level: int = 3 if far == INF else int(far > SHADES[&"Shoes"]) + int(far > SHADES[&"Hair"])
	if level == _shade or _skeleton == null:
		return
	_shade = level
	for part: Node in _skeleton.get_children():
		if not part is MeshInstance3D or SMALL.has(part.name) or part.name == &"Crop":
			continue
		var has: bool = far != INF and far <= float(SHADES.get(part.name, INF))
		(part as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if has else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func pose(delta: float) -> void:
	if taken:
		return
	_posed = true
	posed += 1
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
