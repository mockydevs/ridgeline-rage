extends TestCase
## Every animal in assets/animals, as the game loads it: levels, material, clips, feet that stay where
## they are put. A kind is any json there; the table holds what is agreed for some of them.

const DIR: String = "res://assets/animals"
## The most any animal may have (the park's rules); a kind in AGREED is held to less.
const MOST: Dictionary = {"near": 40000, "mid": 9000, "far": 1000, "vfar": 180}
## The most a kind's model, images and json may weigh together, in bytes.
const MOST_BYTES: int = 12000000
## Agreed budgets, clips and the ground speed each gait is made for, in metres a second.
const AGREED: Dictionary = {
	"zebra": {
		"budgets": {"near": 36000, "mid": 9000, "far": 900, "vfar": 150},
		"clips": ["alert", "gallop", "graze", "idle", "trot", "walk"],
		"speeds": {"walk": 1.3, "trot": 3.5, "gallop": 11.0},
	},
	"elephant": {
		"budgets": {"near": 40000, "mid": 9000, "far": 1000, "vfar": 180},
		"clips": ["alert", "charge", "dust", "fast", "graze", "idle", "walk"],
		"speeds": {"walk": 1.4, "fast": 5.0},
	},
	"elephant_bull": {
		"budgets": {"near": 40000, "mid": 9000, "far": 1000, "vfar": 180},
		"clips": ["alert", "charge", "dust", "fast", "graze", "idle", "walk"],
		"speeds": {"walk": 1.4, "fast": 5.0},
	},
	"elephant_calf": {
		"budgets": {"near": 40000, "mid": 9000, "far": 1000, "vfar": 180},
		"clips": ["alert", "charge", "dust", "fast", "graze", "idle", "walk"],
		"speeds": {"walk": 1.4, "fast": 5.0},
	},
	"lioness": {
		"budgets": {"near": 36000, "mid": 9000, "far": 1000, "vfar": 180},
		"clips": ["alert", "drink", "idle", "lie", "roar", "run", "sit", "sleep", "stalk", "trot", "walk", "yawn"],
		"speeds": {"walk": 1.2, "trot": 3.2, "run": 14.0, "stalk": 0.45},
	},
	"lion": {
		"budgets": {"near": 76000, "mid": 9000, "far": 1000, "vfar": 180},  # near: its mane is hair cards
		"clips": ["alert", "drink", "idle", "lie", "roar", "run", "sit", "sleep", "stalk", "trot", "walk", "yawn"],
		"speeds": {"walk": 1.2, "trot": 3.1, "run": 13.0, "stalk": 0.45},
	},
}

static var shared: Dictionary = {}


func _kinds() -> PackedStringArray:
	var found := PackedStringArray()
	for file: String in DirAccess.get_files_at(DIR):
		if file.get_extension() == "json":
			found.append(file.get_basename())
	for kind: String in AGREED:
		check(found.has(kind), kind + " is built")
	return found


func _budgets(kind: String) -> Dictionary:
	if AGREED.has(kind):
		return AGREED[kind]["budgets"]
	var own: Dictionary = AnimalModel.info(kind)["budgets"]
	for level: String in MOST:
		check(int(own[level]) <= int(MOST[level]), "%s %s budget %d" % [kind, level, own[level]])
	return own


func _clips(kind: String) -> Array:
	var clips: Array = AnimalModel.info(kind)["clips"].keys()
	for needed: String in AGREED[kind]["clips"] if AGREED.has(kind) else ["alert", "idle", "walk"]:
		check(clips.has(needed), "%s: clip %s is in the json" % [kind, needed])
	return clips


func _animal(kind: String) -> Node3D:
	if not is_instance_valid(shared.get(kind)):
		shared[kind] = AnimalModel.make(kind, 0)
		tree.root.add_child(shared[kind])
		share(shared[kind])
	return shared[kind]


func _part(kind: String, type: String) -> Node:
	return _animal(kind).find_children("*", type, true, false)[0]


func _meshes(kind: String) -> Dictionary:
	var found: Dictionary = {}
	for node: Node in _animal(kind).find_children("*", "MeshInstance3D", true, false):
		var name := String(node.name)
		found[name.get_slice("_", name.get_slice_count("_") - 1)] = node
	return found


func _pose_at(kind: String, clip: String, seconds: float) -> void:
	var player := _part(kind, "AnimationPlayer") as AnimationPlayer
	player.play(clip)
	player.seek(seconds, true)
	player.pause()


## The near mesh's vertices as the skeleton holds them now.
func _skinned(mesh: MeshInstance3D, skeleton: Skeleton3D) -> PackedVector3Array:
	var arrays: Array = mesh.mesh.surface_get_arrays(0)
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / rest.size()
	var matrices: Array[Transform3D] = []
	for i: int in mesh.skin.get_bind_count():
		var bone: int = mesh.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(mesh.skin.get_bind_name(i))
		matrices.append(skeleton.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(i))
	var made := PackedVector3Array()
	made.resize(rest.size())
	for v: int in rest.size():
		var at := Vector3.ZERO
		for k: int in per:
			var w: float = weights[v * per + k]
			if w > 0.0:
				at += matrices[bones[v * per + k]] * rest[v] * w
		made[v] = at
	return made


func test_four_levels_within_their_budgets() -> void:
	for kind: String in _kinds():
		var meshes: Dictionary = _meshes(kind)
		check(meshes.size() == 4, kind + ": four levels")
		var budgets: Dictionary = _budgets(kind)
		for level: String in budgets:
			check(meshes.has(level), "%s: %s is there" % [kind, level])
			var mesh: Mesh = (meshes[level] as MeshInstance3D).mesh
			check(mesh.get_surface_count() == 1, "%s: %s is one surface" % [kind, level])
			var count: int = (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			check(count <= budgets[level], "%s %s: %d triangles of %d" % [kind, level, count, budgets[level]])
			check(count == int(AnimalModel.info(kind)["levels"][level]), "%s: %s matches the json" % [kind, level])


## Each level is drawn over its own distances, one after the other and never two at once.
func test_one_level_at_a_time() -> void:
	for kind: String in _kinds():
		var meshes: Dictionary = _meshes(kind)
		var from: float = 0.0
		for level: String in AnimalModel.LEVELS:
			var mesh := meshes[level] as MeshInstance3D
			check(mesh.visibility_range_begin == from, "%s: %s begins at %.0f m" % [kind, level, mesh.visibility_range_begin])
			check(mesh.visibility_range_end > from, "%s: %s ends at %.0f m" % [kind, level, mesh.visibility_range_end])
			from = mesh.visibility_range_end


func test_each_kind_within_its_size() -> void:
	for kind: String in _kinds():
		var files: Array = [kind + ".glb", kind + ".json", kind + "_normal.jpg", kind + "_rough.jpg"]
		files.append_array(AnimalModel.info(kind)["coats"])
		var total: int = 0
		for file: String in files:
			total += FileAccess.get_file_as_bytes(DIR + "/" + file).size()
		check(total <= MOST_BYTES, "%s: %d bytes of %d" % [kind, total, MOST_BYTES])


func test_one_material_and_three_coats() -> void:
	for kind: String in _kinds():
		var used: Dictionary = {}
		for mesh: MeshInstance3D in _meshes(kind).values():
			used[mesh.material_override] = true
		check(used.size() == 1, kind + ": one material for every level")
		var coats: int = (AnimalModel.info(kind)["coats"] as Array).size()
		check(coats >= 3, "%s: %d coats" % [kind, coats])
		var textures: Dictionary = {}
		for coat: int in coats:
			var material: StandardMaterial3D = AnimalModel.material(kind, coat)
			check(material.albedo_texture != null and material.normal_texture != null and material.roughness_texture != null,
					"%s: coat %d has colour, normal and roughness" % [kind, coat])
			check(material.albedo_texture.get_width() == 2048, "%s: coat %d is 2048 wide" % [kind, coat])
			textures[material.albedo_texture] = true
		check(textures.size() == coats, kind + ": the coats differ")


func test_clips_are_there_and_close() -> void:
	for kind: String in _kinds():
		var player := _part(kind, "AnimationPlayer") as AnimationPlayer
		var skeleton := _part(kind, "Skeleton3D") as Skeleton3D
		var clips: Dictionary = AnimalModel.info(kind)["clips"]
		for clip: String in _clips(kind):
			check(player.has_animation(clip), "%s: %s is there" % [kind, clip])
			var length: float = player.get_animation(clip).length
			check_near(length, float(clips[clip]["seconds"]), 0.002, "%s: %s length" % [kind, clip])
			var poses: Array = []
			# A clip that plays once ends in the first pose of the clip that follows it.
			var once: bool = bool(clips[clip].get("once", false))
			check((player.get_animation(clip).loop_mode == Animation.LOOP_NONE) == once, "%s: %s loops or not" % [kind, clip])
			var next: String = clips[clip]["into"] if once else clip
			for moment: Array in [[next, 0.0], [clip, length]]:
				# not through play(): a looping clip wraps its end onto its start
				player.get_animation(moment[0]).loop_mode = Animation.LOOP_NONE
				_pose_at(kind, moment[0], moment[1])
				var list: Array[Transform3D] = []
				for bone: int in skeleton.get_bone_count():
					list.append(skeleton.get_bone_global_pose(bone))
				poses.append(list)
			player.get_animation(next).loop_mode = Animation.LOOP_LINEAR
			var worst: float = 0.0
			for bone: int in skeleton.get_bone_count():
				worst = maxf(worst, poses[0][bone].origin.distance_to(poses[1][bone].origin))
				worst = maxf(worst, poses[0][bone].basis.y.distance_to(poses[1][bone].basis.y) * 0.2)
			check(worst < 0.003, "%s: %s closes: %.4f" % [kind, clip, worst])


func test_standing_feet_stay_put_at_the_stated_speed() -> void:
	for kind: String in _kinds():
		var skeleton := _part(kind, "Skeleton3D") as Skeleton3D
		var info: Dictionary = AnimalModel.info(kind)
		for clip: String in _clips(kind):
			var data: Dictionary = info["clips"][clip]
			var speed: float = float(data["speed"])
			if AGREED.has(kind):
				check_near(speed, float(AGREED[kind]["speeds"].get(clip, 0.0)), 0.001, "%s: %s speed" % [kind, clip])
			for leg: String in data["stance"]:
				var bone: int = skeleton.find_bone(info["feet"][leg])
				check(bone >= 0, "%s: foot %s has its bone" % [kind, leg])
				var at: Array = info["soles"][leg]
				var held: Vector3 = skeleton.get_bone_global_rest(bone).affine_inverse() * Vector3(at[0], at[1], at[2])
				var from: float = float(data["stance"][leg][0])
				var duty: float = float(data["stance"][leg][1])
				var places := PackedVector3Array()
				for i: int in 13:
					var since: float = minf(duty, 0.999) * i / 12.0 * 0.96
					var seconds: float = fposmod(from + since, 1.0) * float(data["seconds"])
					_pose_at(kind, clip, seconds)
					var place: Vector3 = skeleton.get_bone_global_pose(bone) * held
					places.append(place + Vector3(0, 0, -speed * since * float(data["seconds"])))
				var worst: float = 0.0
				for a: Vector3 in places:
					for b: Vector3 in places:
						worst = maxf(worst, a.distance_to(b))
				check(worst < 0.02, "%s: %s %s slides %.1f mm" % [kind, clip, leg, worst * 1000.0])


func test_nothing_goes_under_the_ground() -> void:
	for kind: String in _kinds():
		var skeleton := _part(kind, "Skeleton3D") as Skeleton3D
		var mesh: MeshInstance3D = _meshes(kind)["near"]
		var player := _part(kind, "AnimationPlayer") as AnimationPlayer
		for clip: String in _clips(kind):
			var length: float = player.get_animation(clip).length
			var low: float = INF
			for i: int in 8:
				_pose_at(kind, clip, length * i / 8.0)
				for v: Vector3 in _skinned(mesh, skeleton):
					low = minf(low, v.y)
			check(low > -0.01, "%s: %s lowest %.1f mm" % [kind, clip, low * 1000.0])


func test_built_from_the_sources_in_the_tree() -> void:
	for kind: String in _kinds():
		var sources: Dictionary = AnimalModel.info(kind)["sources"]
		check(sources.size() >= 5, kind + ": the json names its sources")
		for file: String in sources:
			var text: String = FileAccess.get_file_as_string(DIR + "/source/" + file)
			check(text.replace("\r\n", "\n").md5_text() == sources[file], "%s changed since the %s was built" % [file, kind])
