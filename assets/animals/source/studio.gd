extends SceneTree
## The studio the animals are judged in: grass-coloured ground and a low sun. Needs a window.
##
##   godot --path . --script res://assets/animals/source/studio.gd -- <out folder> <kind[,kind...]> <shot> [shot ...]
##
## <kind> is a built animal. Single pictures show the first; herds take the kinds in turn.
## The model and textures are read from their files directly, so no import is needed (except for
## "mai", which stands the group on the Mai Mahiu map). shot: a view (side, front34, rear34, front,
## rear, top, head, headside, head2m, face2m, 34, five, legs, ten, group, pair, far45, mai, sixty, tusk, beside,
## metres:<metres>:<degrees>) optionally followed by :clip:phase:coat:level, or sheet:<clip> for eight phases
## of a clip side by side. "pair" stands the first two kinds together, seen from 8 m in a low golden evening
## sun; "far45" stands the kinds in turn 45 m off at their far level. "mai" and "sixty" (the herd on the map,
## seen from 60 m) and family:<metres> (four on the map, two of the first kind and two of the second, seen
## from that far) replace the studio, so ask for them last.

const SIZE := Vector2i(1280, 800)
const Model := preload("res://assets/animals/animal_model.gd")
const DIR: String = "res://assets/animals/"

var _camera := Camera3D.new()
var _map: Node3D = null
var _sun := DirectionalLight3D.new()
var _stage := Node3D.new()
var _ground := MeshInstance3D.new()
var _materials: Dictionary = {}
var _kinds: PackedStringArray = []
var _views: Dictionary = {}  # the first kind's, from its json


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var out: String = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = SIZE
	root.msaa_3d = Viewport.MSAA_4X
	_kinds = args[1].split(",")
	# a kind whose build failed has no files; going on would stop at a script error and never quit
	for kind: String in _kinds:
		if not (FileAccess.file_exists(DIR + kind + ".json") and FileAccess.file_exists(DIR + kind + ".glb")):
			printerr("ERROR: %s is not built" % kind)
			quit(1)
			return
	_views = AnimalModel.info(_kinds[0])["views"]
	_build()
	for shot: String in args.slice(2):
		var bits: PackedStringArray = shot.split(":")
		var file: String = out.path_join(shot.replace(":", "_") + ".png")
		match bits[0]:
			"sheet":
				await _sheet(bits[1], file)
			"group":
				await _group(Vector3.ZERO, file)
			"pair":
				await _pair(file)
			"far45":
				await _far45(file)
			"mai":
				await _mai(file, 0.0)
			"sixty":
				await _mai(file, 60.0)
			"family":
				await _family(float(bits[1]), file)
			"metres":
				await _metres(float(bits[1]), float(bits[2]), file)
			"beside":
				await _beside(file)
			"tusk":
				await _tusk_close(file)
			_:
				var animal: Node3D = _animal(_kinds[0], int(bits[3]) if bits.size() > 3 else 0,
						bits[1] if bits.size() > 1 else "", float(bits[2]) if bits.size() > 2 else 0.0,
						bits[4] if bits.size() > 4 else "near")
				_stage.add_child(animal)
				_pose(animal)
				_view(bits[0])
				(await _picture()).save_png(file)
				animal.free()
		print("PART ", file.get_file())
	quit()


func _picture() -> Image:
	for i: int in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _sheet(clip: String, file: String) -> void:
	var cell := Vector2i(640, 420)
	var sheet: Image = null
	for i: int in 8:
		var animal: Node3D = _animal(_kinds[0], 0, clip, i / 8.0, "near")
		_stage.add_child(animal)
		_pose(animal)
		_camera.fov = 26.0
		var target: Vector3 = _place("sheet")
		_camera.look_at_from_position(target + Vector3(6.6, 0.5, 0.0) * float(_views["scale"]), target)
		var shot: Image = await _picture()
		var crop: Image = shot.get_region(Rect2i(160, 80, 960, 630))
		crop.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		if sheet == null:
			sheet = Image.create(cell.x * 4, cell.y * 2, false, crop.get_format())
		sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, cell), Vector2i(cell.x * (i % 4), cell.y * (i / 4)))
		animal.free()
	sheet.save_png(file)


## Six of them as a herd stands: different coats, different things being done.
func _herd(at: Vector3, height: Callable, level: String = "near") -> Array[Node3D]:
	var spread: float = float(_views["scale"])
	var places: Array = [
		[Vector3(0.0, 0, 0.0), 0.35, 0, "graze", 0.1], [Vector3(2.3, 0, 1.2), -0.2, 1, "idle", 0.35],
		[Vector3(-2.2, 0, 1.6), 0.9, 2, "alert", 0.2], [Vector3(1.0, 0, 3.6), 0.15, 2, "walk", 0.3],
		[Vector3(-3.6, 0, -1.2), -0.5, 1, "graze", 0.6], [Vector3(3.9, 0, -1.6), 1.7, 0, "walk", 0.8]]
	var made: Array[Node3D] = []
	for i: int in places.size():
		var place: Array = places[i]
		var animal: Node3D = _animal(_kinds[i % _kinds.size()], place[2], place[3], place[4], level)
		var spot: Vector3 = at + (place[0] as Vector3) * spread
		spot.y = height.call(spot)
		animal.position = spot
		animal.rotation.y = place[1]
		_stage.add_child(animal)
		_pose(animal)
		made.append(animal)
	return made


func _group(at: Vector3, file: String) -> void:
	var herd: Array[Node3D] = _herd(at, func(_p: Vector3) -> float: return 0.0)
	_camera.fov = 34.0
	var spread: float = float(_views["scale"])
	_camera.look_at_from_position(at + Vector3(9.0, 2.2, -8.5) * spread, at + Vector3(0.0, 0.6, 0.6) * spread)
	(await _picture()).save_png(file)
	for animal: Node3D in herd:
		animal.free()


func _pair(file: String) -> void:
	var sun: Array = [_sun.light_color, _sun.light_energy, _sun.rotation_degrees]
	_sun.light_color = Color(1.0, 0.68, 0.36)
	_sun.light_energy = 1.5
	_sun.rotation_degrees = Vector3(-13.0, 68.0, 0.0)
	var made: Array[Node3D] = []
	for i: int in 2:
		var animal: Node3D = _animal(_kinds[i % _kinds.size()], 0, "idle", 0.2 + 0.3 * i, "near")
		animal.position = [Vector3(-0.45, 0.0, -1.0), Vector3(0.45, 0.0, 1.15)][i]
		animal.rotation.y = [0.45, -0.25][i]
		_stage.add_child(animal)
		_pose(animal)
		made.append(animal)
	_camera.fov = 26.0
	_camera.look_at_from_position(Vector3(7.8, 1.5, -1.8), Vector3(0.0, 0.62, 0.05))
	(await _picture()).save_png(file)
	for animal: Node3D in made:
		animal.free()
	_sun.light_color = sun[0]
	_sun.light_energy = sun[1]
	_sun.rotation_degrees = sun[2]


## Four standing as a group, 45 m away, with the level the game shows from there.
func _far45(file: String) -> void:
	var made: Array[Node3D] = []
	var places: Array = [[Vector3(0.0, 0, -2.2), 0.15, "idle"], [Vector3(0.6, 0, 0.4), -0.5, "alert"],
			[Vector3(-1.0, 0, 2.4), 0.5, "idle"], [Vector3(0.2, 0, 4.4), 3.0, "idle"]]
	for i: int in places.size():
		var animal: Node3D = _animal(_kinds[i % _kinds.size()], 0, places[i][2], 0.2 * i, "far")
		animal.position = places[i][0]
		animal.rotation.y = places[i][1]
		_stage.add_child(animal)
		_pose(animal)
		made.append(animal)
	_camera.fov = 42.0
	_camera.look_at_from_position(Vector3(44.5, 5.0, -4.0), Vector3(0.0, 0.6, 1.0))
	(await _picture()).save_png(file)
	for animal: Node3D in made:
		animal.free()


## The herd on the map: close, or from `far_off` metres with the level the game would show there.
func _mai(file: String, far_off: float) -> void:
	_load_map()
	var map: Node3D = _map
	var height: Callable = func(p: Vector3) -> float: return map.call("height_at", p)
	var at: Vector3 = _open_ground(map)
	at.y = height.call(at)
	var spread: float = float(_views["scale"])
	var herd: Array[Node3D] = _herd(at, height, _level_at(far_off))
	_camera.fov = 42.0
	var from: Vector3 = at + Vector3(9.0, 0, -9.5) * spread
	if far_off > 0.0:
		from = at + Vector3(9.0, 0, -9.5).normalized() * far_off
	from.y = maxf(height.call(from), at.y) + 2.3 * spread + far_off * 0.04
	_camera.look_at_from_position(from, at + Vector3(0, 0.6, 0.5))
	for i: int in 300:
		await process_frame
	(await _picture()).save_png(file)
	for animal: Node3D in herd:
		animal.free()


## The first kind from that many metres, `turn` degrees round from straight ahead, as a person stands.
func _metres(far_off: float, turn: float, file: String) -> void:
	var animal: Node3D = _animal(_kinds[0], 0, "", 0.0, _level_at(far_off))
	_stage.add_child(animal)
	var middle := Vector3(0, _place("at").y * 0.8, _place("at").z * 0.5)
	var way := Vector3(sin(deg_to_rad(turn)), 0, -cos(deg_to_rad(turn)))
	_camera.fov = 42.0
	_camera.look_at_from_position(middle + way * far_off + Vector3(0, far_off * 0.12, 0), middle)
	(await _picture()).save_png(file)
	animal.free()


## The root of the right tusk, from a little in front and to the side.
func _tusk_close(file: String) -> void:
	var animal: Node3D = _animal(_kinds[0], 0, "", 0.0, "near")
	_stage.add_child(animal)
	var top: float = AnimalModel.info(_kinds[0])["sizes"]["shoulder_height"]
	var root := Vector3(0.095 * top, _place("head").y - 0.09 * top, -0.80 * top)
	_camera.fov = 34.0
	_camera.look_at_from_position(root + Vector3(top * 0.62, top * 0.04, -top * 0.42), root)
	(await _picture()).save_png(file)
	animal.free()


## The first two kinds standing side by side.
func _beside(file: String) -> void:
	var made: Array[Node3D] = []
	for i: int in 2:
		var animal: Node3D = _animal(_kinds[i], i, "", 0.0, "near")
		animal.position = Vector3(0, 0, (i * 2.0 - 1.0) * 2.4)
		_stage.add_child(animal)
		made.append(animal)
	_camera.fov = 34.0
	_camera.look_at_from_position(Vector3(15.0, 2.4, -3.0), Vector3(0, 1.55, -0.3))
	(await _picture()).save_png(file)
	for animal: Node3D in made:
		animal.free()


## Two grown ones and two young (the first and second kind given), as a family stands about.
func _family(far_off: float, file: String) -> void:
	_load_map()
	var map: Node3D = _map
	var at: Vector3 = _open_ground(map)
	var places: Array = [
		[Vector3(0.0, 0, 0.0), 0.25, 0, "walk", 0.2], [Vector3(0.6, 0, -2.6), 0.4, 1, "walk", 0.7],
		[Vector3(-0.8, 0, 3.6), -0.15, 2, "graze", 0.55], [Vector3(1.7, 0, 2.3), 0.9, 2, "idle", 0.3]]
	var made: Array[Node3D] = []
	for i: int in places.size():
		var place: Array = places[i]
		var animal: Node3D = _animal(_kinds[i % _kinds.size()], place[2], place[3], place[4], _level_at(far_off))
		var spot: Vector3 = at + (place[0] as Vector3)
		spot.y = map.call("height_at", spot)
		animal.position = spot
		animal.rotation.y = place[1]
		_stage.add_child(animal)
		_pose(animal)
		made.append(animal)
	var middle: Vector3 = at + Vector3(0.3, 0, 0.8)
	middle.y = float(map.call("height_at", middle)) + 1.3
	var from: Vector3 = middle + Vector3(1.0, 0, -0.55).normalized() * far_off
	from.y = maxf(float(map.call("height_at", from)) + 2.2, middle.y + 0.8 + maxf(0.0, far_off - 20.0) * 0.17)
	_camera.fov = 42.0
	_camera.look_at_from_position(from, middle)
	for i: int in 300:
		await process_frame
	(await _picture()).save_png(file)
	for animal: Node3D in made:
		animal.free()


## The level of detail the game would show from that far off.
func _level_at(metres: float) -> String:
	var level: String = "near"
	for i: int in AnimalModel.RANGES.size():
		if metres > AnimalModel.RANGES[i]:
			level = AnimalModel.LEVELS[i + 1]
	return level


func _load_map() -> void:
	if _map == null:
		_stage.visible = false
		root.remove_child(_stage)
		_map = (load("res://world/mai_mahiu/mai_mahiu.gd") as GDScript).new()
		root.add_child(_map)
		_map.call("finish_collision")
		_stage = Node3D.new()
		root.add_child(_stage)
		_camera = Camera3D.new()
		_stage.add_child(_camera)
		_camera.make_current()


## The flattest place with no bush about, near the road: somewhere a herd can be seen.
func _open_ground(map: Node3D) -> Vector3:
	var middle: Vector3 = map.call("zone_center", &"highway")
	var best: Vector3 = middle
	var score: float = INF
	for i: int in range(-20, 21):
		for j: int in range(-20, 21):
			var at: Vector3 = middle + Vector3(i * 12.0, 0, j * 12.0)
			var sum: float = 0.0
			var level: float = map.call("height_at", at)
			for dx: int in range(-3, 4):
				for dz: int in range(-3, 4):
					var p: Vector3 = at + Vector3(dx * 4.0, 0, dz * 4.0)
					sum += float(map.call("bush_cover", p)) * 3.0 + absf(float(map.call("height_at", p)) - level) * 0.25
					# tarmac is no grazing
					if (map.call("surface_at", p) as SurfaceSpec).resource_path.contains("tarmac") and absi(dx) < 2 and absi(dz) < 2:
						sum += 1.0
			if sum < score:
				score = sum
				best = at
	return best


func _material(kind: String, coat: int) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	var coats: Array = AnimalModel.info(kind)["coats"]
	made.albedo_texture = _texture(coats[coat % coats.size()], false)
	made.normal_enabled = true
	made.normal_texture = _texture(kind + "_normal.jpg", true)
	made.roughness_texture = _texture(kind + "_rough.jpg", false)
	made.metallic_specular = 0.3
	made.rim_enabled = true
	made.rim = 0.12
	made.rim_tint = 0.6
	made.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	Model.cut_out(made, kind)
	return made


func _texture(name: String, normal: bool) -> Texture2D:
	var image: Image = Image.load_from_file(ProjectSettings.globalize_path(DIR + name))
	image.generate_mipmaps(normal)
	return ImageTexture.create_from_image(image)


func _animal(kind: String, coat: int, clip: String, phase: float, level: String) -> Node3D:
	var key: String = "%s%d" % [kind, coat]
	if not _materials.has(key):
		_materials[key] = _material(kind, coat)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error: Error = document.append_from_file(ProjectSettings.globalize_path(DIR + kind + ".glb"), state)
	assert(error == OK)
	var model := document.generate_scene(state) as Node3D
	Model.dress(model, kind, coat, _materials[key])
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		mesh.visible = String(mesh.name).ends_with("_" + level)
		mesh.visibility_range_begin = 0.0
		mesh.visibility_range_end = 0.0
	model.set_meta(&"clip", clip)
	model.set_meta(&"phase", phase)
	return model


func _pose(model: Node3D) -> void:
	var clip: String = model.get_meta(&"clip")
	if clip.is_empty():
		return
	var player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	player.play(clip)
	player.seek(float(model.get_meta(&"phase")) * player.current_animation_length, true)
	player.pause()


func _place(name: String) -> Vector3:
	var at: Array = _views[name]
	return Vector3(at[0], at[1], at[2])


func _view(view: String) -> void:
	var size: float = float(_views["scale"])
	var target: Vector3 = _place("at")
	var from := Vector3(1.0, 0.04, 0.0) * 6.2
	_camera.fov = 26.0
	match view:
		"front34": from = Vector3(0.66, 0.20, -0.74) * 6.2
		"rear34": from = Vector3(0.62, 0.24, 0.74) * 6.2
		"left": from = Vector3(-1.0, 0.04, 0.0) * 6.2
		"front": from = Vector3(0.0, 0.06, -1.0) * 6.0
		"rear": from = Vector3(0.0, 0.10, 1.0) * 6.0
		"top": from = Vector3(0.02, 1.0, 0.0) * 7.0
		"head":
			target = _place("head")
			from = Vector3(0.80, 0.06, -0.58) * 2.3 * float(_views["head_scale"]) / size
		"headside":
			target = _place("headside")
			from = Vector3(1.0, 0.0, 0.0) * 2.4 * float(_views["head_scale"]) / size
		"34":
			target = _place("head")
			from = Vector3(0.75, 0.05, -0.66) * 2.0 / size
		"five":
			target = _place("head")
			from = Vector3(0.75, 0.05, -0.66) * 5.0 / size
		"head2m":
			target = _place("headside")
			from = Vector3(1.0, 0.0, 0.0) * 2.0 / size
		"face2m":
			target = _place("head")
			from = Vector3(0.0, 0.03, -1.0) * 2.0 / size
		"seam":
			target = _place("seam")
			from = Vector3(1.0, 0.04, 0.0) * 2.2
		"legs":
			target = _place("legs")
			from = Vector3(0.93, 0.10, -0.36) * 3.2
		"ten":
			from = Vector3(0.80, 0.08, -0.6) * 10.0
			_camera.fov = 40.0
	_camera.look_at_from_position(target + from * size, target, Vector3.FORWARD if view == "top" else Vector3.UP)


func _build() -> void:
	root.add_child(_stage)
	var environment := Environment.new()
	var material := ProceduralSkyMaterial.new()
	material.sky_top_color = Color(0.30, 0.50, 0.80)
	material.sky_horizon_color = Color(0.80, 0.80, 0.78)
	material.ground_horizon_color = Color(0.55, 0.50, 0.38)
	material.ground_bottom_color = Color(0.30, 0.27, 0.16)
	var sky := Sky.new()
	sky.sky_material = material
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.ambient_light_energy = 0.75
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 4.0
	environment.ssao_enabled = true
	environment.ssao_radius = 0.2
	var world := WorldEnvironment.new()
	world.environment = environment
	_stage.add_child(world)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 30.0
	_sun.shadow_blur = 1.5
	_sun.light_color = Color(1.0, 0.92, 0.80)
	_sun.light_energy = 1.0
	_sun.rotation_degrees = Vector3(-30.0, 125.0, 0.0)
	_stage.add_child(_sun)
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	_ground.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.42, 0.40, 0.21)
	grass.roughness = 0.95
	_ground.material_override = grass
	_stage.add_child(_ground)
	_camera.near = 0.05
	_stage.add_child(_camera)
	_camera.make_current()
