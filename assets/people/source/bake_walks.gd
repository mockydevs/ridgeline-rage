extends SceneTree
## Works out how everybody walks and stands, for those too far off to need bones: assets/people/walk/*.res.
## Run it again after build_people.py:
##   godot --headless --path . --script assets/people/source/bake_walks.gd [-- name ...]

const PACE: float = 1.3 ## m/s
const SPOTS: int = 6 ## along each side of a triangle, where its colour is looked up
const FINE: int = 8 ## poses between two that are kept
## Triangles at most, close by and far off.
const PARTS: Dictionary = {"Skin": [2600, 620], "Clothes": [1900, 520], "Shirt": [1700, 420], "Skirt": [500, 160], "Shoes": [460, 110], "Hair": [1100, 260], "Eyes": [120, 0]}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var names: PackedStringArray = OS.get_cmdline_user_args()
	if names.is_empty():
		names = PackedStringArray(Person.WEARS.keys())
		# Those on the pavements whose hair or shoes are not their figure's need a walk of their own.
		for called: String in Passers.LOOKS:
			if Person.HAIRDOS.has(Person.worn(called).get("Hair", "")) or Person.worn(called).has("ShoesOf"):
				names.append(called)
	for called: String in names:
		await _bake(called)
	quit()


func _bake(called: String) -> void:
	var person := Person.new()
	root.add_child(person)
	person.setup_as(called)
	person.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	var parts: Array[Dictionary] = []
	var columns: int = 0
	for part: MeshInstance3D in person._skeleton.find_children("*", "MeshInstance3D", true, false):
		if PARTS.has(String(part.name)):
			var one: Dictionary = _plain(part, PARTS[String(part.name)])
			one["first"] = columns
			columns += (one["corners"] as PackedVector3Array).size()
			parts.append(one)
	var rows: int = WalkShape.WALKS + WalkShape.STANDS
	var places := Image.create(columns, rows, false, Image.FORMAT_RGBAH)
	var turns := Image.create(columns, rows, false, Image.FORMAT_RGBA8)
	# Until the walk has settled, then for two whole steps from where a gait begins.
	var gone: float = 0.0
	person.gait = PACE
	for n: int in 240:
		gone = _walk(person, 1.0 / 60.0)
	var before: float = person.motion._phase
	while person.motion._phase >= before:
		before = person.motion._phase
		_walk(person, 1.0 / 240.0)
	var from: Vector3 = person.position
	before = person.motion._phase
	while person.motion._phase >= before:
		before = person.motion._phase
		_walk(person, 1.0 / 240.0)
	var shape := WalkShape.new()
	shape.stride = from.distance_to(person.position)
	for n: int in WalkShape.WALKS:
		_write(person, parts, places, turns, n)
		for k: int in FINE:
			_walk(person, shape.stride / PACE / WalkShape.WALKS / FINE)
	person.gait = 0.0
	for n: int in 180:
		person.pose(1.0 / 60.0)
	for n: int in WalkShape.STANDS:
		_write(person, parts, places, turns, WalkShape.WALKS + n)
		for k: int in 20:
			person.pose(WalkShape.STANDS_FOR / WalkShape.STANDS / 20.0)
	shape.places = ImageTexture.create_from_image(places)
	shape.turns = ImageTexture.create_from_image(turns)
	shape.near = _mesh(parts, 0)
	_all_in_one(shape, called, parts)
	_list_pictures(shape, called, person)
	var failed: int = ResourceSaver.save(shape, WalkShape.DIR + called + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%s: %d corners, stride %.2f m, saved %d" % [called, columns, shape.stride, failed])
	person.free()


func _walk(person: Person, delta: float) -> float:
	person.position.z -= PACE * delta
	person.pose(delta)
	return -person.position.z


## A part with fewer corners, each of which keeps its bones.
func _plain(part: MeshInstance3D, most: Array) -> Dictionary:
	var arrays: Array = part.mesh.surface_get_arrays(0)
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	made.generate_lods(60.0, 25.0, [])
	var levels: Array[PackedInt32Array] = []
	for limit: int in most:
		var chosen: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for level: int in made.get_surface_lod_count(0):
			if chosen.size() / 3 > limit:
				var fewer: PackedInt32Array = made.get_surface_lod_indices(0, level)
				if part.name == "Hair" and not _covers(arrays[Mesh.ARRAY_VERTEX], fewer, part.mesh.get_aabb()):
					break # a ponytail without the hair on the head
				chosen = fewer
		levels.append(PackedInt32Array() if limit == 0 else chosen)
	var number: Dictionary = {}
	var result: Dictionary = {"part": part, "corners": PackedVector3Array(), "normals": PackedVector3Array(), "marks": PackedVector2Array(), "bones": [], "levels": []}
	var each: int = (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for level: PackedInt32Array in levels:
		var indices := PackedInt32Array()
		for index: int in level:
			if not number.has(index):
				number[index] = number.size()
				result["corners"].append(arrays[Mesh.ARRAY_VERTEX][index])
				result["normals"].append(arrays[Mesh.ARRAY_NORMAL][index])
				result["marks"].append(arrays[Mesh.ARRAY_TEX_UV][index])
				var held: Array = []
				for k: int in each:
					var weight: float = arrays[Mesh.ARRAY_WEIGHTS][index * each + k]
					if weight > 0.01:
						held.append([arrays[Mesh.ARRAY_BONES][index * each + k], weight])
				result["bones"].append(held)
			indices.append(number[index])
		result["levels"].append(indices)
	return result


## Whether these triangles still reach as far as all of them do.
static func _covers(corners: PackedVector3Array, indices: PackedInt32Array, whole: AABB) -> bool:
	if indices.is_empty():
		return false
	var box := AABB(corners[indices[0]], Vector3.ZERO)
	for index: int in indices:
		box = box.expand(corners[index])
	return box.size.distance_to(whole.size) < 0.05 and box.get_center().distance_to(whole.get_center()) < 0.035


func _write(person: Person, parts: Array[Dictionary], places: Image, turns: Image, row: int) -> void:
	var skeleton: Skeleton3D = person._skeleton
	for one: Dictionary in parts:
		var part: MeshInstance3D = one["part"]
		var skin: Skin = part.skin
		var binds: Array[Transform3D] = []
		for n: int in skin.get_bind_count():
			var bone: int = skin.get_bind_bone(n)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(n))
			binds.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(n))
		var skirt: bool = SkirtCloth.is_skirt(person.looks_like, part.name)
		var corners: PackedVector3Array = one["corners"]
		var normals: PackedVector3Array = one["normals"]
		for n: int in corners.size():
			var at := Vector3.ZERO
			var out := Vector3.ZERO
			var sum: float = 0.0
			for held: Array in one["bones"][n]:
				at += binds[held[0]] * corners[n] * float(held[1])
				out += binds[held[0]].basis * normals[n] * float(held[1])
				sum += held[1]
			at /= sum
			if skirt:
				at = _stretched(part, at)
			out = out.normalized() * 0.5 + Vector3.ONE * 0.5
			places.set_pixel(int(one["first"]) + n, row, Color(at.x, at.y, at.z))
			turns.set_pixel(int(one["first"]) + n, row, Color(out.x, out.y, out.z))


## As SkirtCloth.STRETCH has it on the graphics card.
func _stretched(part: MeshInstance3D, at: Vector3) -> Vector3:
	var hip_left: Vector3 = part.get_instance_shader_parameter(&"hip_left")
	var hip_right: Vector3 = part.get_instance_shader_parameter(&"hip_right")
	var knee_left: Vector3 = part.get_instance_shader_parameter(&"knee_left")
	var knee_right: Vector3 = part.get_instance_shader_parameter(&"knee_right")
	var top: Vector3 = (hip_left + hip_right) * 0.5
	var down: Vector3 = (knee_left + knee_right) * 0.5 - top
	var far: float = down.length_squared()
	var along: float = (at - top).dot(down) / far
	var left: Vector3 = hip_left.lerp(knee_left, along)
	var across: Vector3 = hip_right.lerp(knee_right, along) - left
	var out: Vector3 = at - left - across * clampf((at - left).dot(across) / maxf(across.length_squared(), 0.0001), 0.0, 1.0)
	out -= down * out.dot(down) / far
	var is_out: float = out.length()
	var thick: float = lerpf(SkirtCloth.THIGH.x, SkirtCloth.THIGH.y, clampf(along, 0.0, 1.0))
	return at + out / maxf(is_out, 0.001) * maxf(thick - is_out, 0.0) * smoothstep(0.1, 0.4, along)


func _list_pictures(shape: WalkShape, called: String, person: Person) -> void:
	for dressed: String in shape.colours:
		var paths: PackedStringArray = [Person.DIR + Person.figure(called) + ".glb"]
		for part: MeshInstance3D in person._skeleton.find_children("*", "MeshInstance3D", true, false):
			if part.mesh.resource_path.begins_with(Person.DIR + "hairdos/"):
				paths.append(part.mesh.resource_path)
			var look: StandardMaterial3D = Person._look(dressed, part.name)
			for picture: Texture2D in [look.albedo_texture, look.normal_texture]:
				if picture != null and not paths.has(picture.resource_path):
					paths.append(picture.resource_path)
		shape.pictures[dressed] = paths


## Far off one piece is enough, each corner in the colour of the cloth or skin there.
func _all_in_one(shape: WalkShape, called: String, parts: Array[Dictionary]) -> void:
	var apart: ArrayMesh = _mesh(parts, 1)
	var whole: Array = []
	whole.resize(Mesh.ARRAY_MAX)
	var corners := PackedVector3Array()
	var normals := PackedVector3Array()
	var columns := PackedVector2Array()
	var indices := PackedInt32Array()
	for surface: int in apart.get_surface_count():
		var arrays: Array = apart.surface_get_arrays(surface)
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(corners.size() + index)
		corners.append_array(arrays[Mesh.ARRAY_VERTEX])
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		columns.append_array(arrays[Mesh.ARRAY_TEX_UV2])
	whole[Mesh.ARRAY_VERTEX] = corners
	whole[Mesh.ARRAY_NORMAL] = normals
	whole[Mesh.ARRAY_TEX_UV2] = columns
	whole[Mesh.ARRAY_INDEX] = indices
	shape.far = ArrayMesh.new()
	shape.far.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole)
	for clothes: String in ["", "_b", "_c"] if called == Person.figure(called) else [""]:
		if clothes != "" and not ResourceLoader.exists(Person.DIR + called + clothes + "_clothes.jpg"):
			continue
		var colours := PackedColorArray()
		for surface: int in apart.get_surface_count():
			var look: StandardMaterial3D = Person._look(called + clothes, apart.surface_get_name(surface))
			var picture := Image.load_from_file(ProjectSettings.globalize_path(look.albedo_texture.resource_path))
			picture.convert(Image.FORMAT_RGBA8)
			picture.fix_alpha_edges()
			colours.append_array(_painted(picture, look.albedo_color, apart.surface_get_arrays(surface)))
		shape.colours[called + clothes] = colours


## For each corner the colour of the triangles round it, not of the one spot: a seam or the dark between
## two strands would otherwise spread over all of them.
func _painted(picture: Image, tint: Color, arrays: Array) -> PackedColorArray:
	var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var sums: Array[Vector4] = []
	sums.resize(marks.size())
	sums.fill(Vector4.ZERO)
	var wide := Vector2(picture.get_size() - Vector2i.ONE)
	for n: int in range(0, indices.size(), 3):
		var a: Vector2 = marks[indices[n]]
		var b: Vector2 = marks[indices[n + 1]]
		var c: Vector2 = marks[indices[n + 2]]
		var sum := Vector4.ZERO
		for i: int in SPOTS:
			for k: int in SPOTS - i:
				var u: float = (i + 0.33) / SPOTS
				var v: float = (k + 0.33) / SPOTS
				var spot: Color = picture.get_pixelv(Vector2i(((a + (b - a) * u + (c - a) * v).posmod(1.0) * wide).round()))
				var lit: Color = spot.srgb_to_linear()
				sum += Vector4(lit.r, lit.g, lit.b, 1.0) * (spot.a + 0.001)
		sum *= maxf(absf((b - a).cross(c - a)), 0.000001) / sum.w
		for k: int in 3:
			sums[indices[n + k]] += sum
	var colours := PackedColorArray()
	for sum: Vector4 in sums:
		var colour := Color(sum.x / sum.w * tint.r, sum.y / sum.w * tint.g, sum.z / sum.w * tint.b).clamp()
		colours.append(colour.linear_to_srgb())
	return colours


func _mesh(parts: Array[Dictionary], level: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for one: Dictionary in parts:
		var indices: PackedInt32Array = one["levels"][level]
		if indices.is_empty():
			continue
		var number: Dictionary = {}
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		var corners := PackedVector3Array()
		var normals := PackedVector3Array()
		var marks := PackedVector2Array()
		var columns := PackedVector2Array()
		var kept := PackedInt32Array()
		for index: int in indices:
			if not number.has(index):
				number[index] = number.size()
				corners.append(one["corners"][index])
				normals.append(one["normals"][index])
				marks.append(one["marks"][index])
				columns.append(Vector2(int(one["first"]) + index, 0.0))
			kept.append(number[index])
		arrays[Mesh.ARRAY_VERTEX] = corners
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = marks
		arrays[Mesh.ARRAY_TEX_UV2] = columns
		arrays[Mesh.ARRAY_INDEX] = kept
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, String((one["part"] as Node).name))
	mesh.custom_aabb = AABB(Vector3(-0.8, 0.0, -0.8), Vector3(1.6, 2.1, 1.6))
	return mesh
