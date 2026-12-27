class_name CarCabin
extends Node3D
## The view from the driver's seat: the cabin model, the wheel and the driver's arms following the
## car, working instruments, the mirrors and the way the head moves. A child of the CarView, made
## when the inside view begins and freed when it ends. Looks only.
##
## Every position comes from the model's own table (assets/vehicles/source/cabins.py): the parts
## carry theirs in the glb, the rest is in cabins.json.

const DIR: String = "res://assets/vehicles/cabins"
const MODELS: Dictionary = {&"saloon_new": "saloon_cabin", &"pickup_new": "pickup_cabin",
	&"tractor_kifaru": "truck_cabin", &"tractor_nyati": "truck_cabin", &"box_truck": "truck_cabin", &"box_truck_beba": "truck_cabin", &"box_truck_rift": "truck_cabin"}

const WHEEL_TURN: float = 3.927 ## rad each way at full lock: 450 degrees lock to lock
const WHEEL_FOLLOW: float = 18.0 ## per second
const HAND_REACH: float = 1.5708 ## rad the hands go round with the wheel before they shift
const HAND_SHIFT: float = 1.0472 ## rad they come back over the rim before taking hold again
const HAND_REST: float = 0.21 ## rad above three and nine o'clock
const PEDAL_DOWN: float = 0.20 ## rad a pedal swings when it is pressed right down
const PEDAL_FOLLOW: float = 16.0 ## per second
const FOOT_ACROSS: float = 5.5 ## changes from one pedal to the other per second
const FOOT_LIFT: float = 0.028 ## m the foot rises on its way across
const SOLE: float = 0.088 ## m from the ankle down to the underside of the shoe
const HEEL: float = 0.045 ## m from the ankle back to where the heel stands
const LOOK_MOST: float = 1.7453 ## rad: 100 degrees
const LOOK_RATE: float = 3.8 ## rad/s
const HEAD_MOST: float = 0.04 ## m
const HEAD_TURN_MOST: float = 0.0349 ## rad: 2 degrees
const BEADS_RATE: float = 8.4 ## rad/s, a string of 14 cm
const BEADS_DAMPING: float = 0.09
const BEADS_MOST: float = 0.7 ## rad
const HEAD_DOWN: float = 0.085 ## rad the eyes rest below the horizon
const FOV: float = 68.0

const MIRROR_EVERY: int = 3 ## frames between mirror pictures, one mirror at a time
const MIRROR_FAR: float = 120.0
const MIRROR_CENTRE: Vector2i = Vector2i(256, 96)
const MIRROR_OUTER: Vector2i = Vector2i(160, 128)
const MIRROR_LARGE: Vector2i = Vector2i(576, 216) ## the centre one while reversing

const CLUSTER_PIXELS: float = 2000.0 ## per metre of the instrument face
const SWEEP_FROM: float = 225.0 ## degrees from three o'clock, anticlockwise, at zero
const SWEEP: float = 270.0

var info: Dictionary ## this model's entry of cabins.json
var model: Node3D
var wheel_turn: float = 0.0 ## rad, clockwise as the driver sees it
var bunk_view := false
var look: float = 0.0 ## rad the head is turned, right positive
var gear_text: String = ""
var lit_left: bool = false
var lit_right: bool = false
var lit_high: bool = false
var lit_hazards: bool = false
var lit_handbrake: bool = false
var foot_over: float = 0.0 ## the right foot: 0 on the accelerator to 1 on the brake
var pressed: Vector2 = Vector2.ZERO ## how far down accelerator and brake are, 0..1
var mirrors: Array[SubViewport] = [] ## centre, outer right

var _truck := false
var _selector: Node3D
var _audio: AudioStreamPlayer
var _track := ""
var _car: Car
var _lamps: CarLamps
var _wrist: Vector3
var _wrists: Dictionary[String, Skeleton3D] = {} ## the two bones each hand's skin hangs on
var _hand_picture: Texture2D
var _parts: Dictionary = {} # name -> Node3D
var _rest: Dictionary = {} # name -> Transform3D
var _cameras: Array[Camera3D] = []
var _cluster: SubViewport
var _screen: SubViewport
var _cluster_face: ClusterFace
var _screen_face: ScreenFace
var _leaf: Node3D ## the driver's door as seen from within
var _reverse_view: TextureRect
var _frame: int = 0
var _turn_mirror: int = 0
var _velocity: Vector3 = Vector3.ZERO
var _accel: Vector3 = Vector3.ZERO
var _heave: float = 0.0
var _heave_speed: float = 0.0
var _head_offset: Vector3 = Vector3.ZERO
var _beads: Node3D ## the string on the mirror, if the car has one
var _beads_pull: Vector3 = Vector3.ZERO ## m/s^2 of the car, hardly smoothed
var _hang: Vector2 = Vector2.ZERO ## rad of its lower end to the right, forwards
var _hang_speed: Vector2 = Vector2.ZERO
var _head_pitch: float = 0.0
var _head_roll: float = 0.0
var _started: bool = false

static var _info: Dictionary = {}
static var _hands: Dictionary = {}


static func has(car_model: StringName) -> bool:
	return MODELS.has(car_model)


static func info_of(car_model: StringName) -> Dictionary:
	if _info.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("cabins.json")))
		if parsed is Dictionary:
			_info = parsed
		else:
			push_error("CarCabin: failed to parse cabins.json")
	var key := "truck_cabin" if MODELS.get(car_model) == "truck_cabin" else String(car_model)
	if key == "truck_cabin" and not _info.has(key):
		_info[key] = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("truck_cabin.json")))
	var found: Variant = _info.get(key)
	return found if found is Dictionary else {}


static func hands_info() -> Dictionary:
	if _hands.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("hands.json")))
		if parsed is Dictionary:
			_hands = parsed
		else:
			push_error("CarCabin: failed to parse hands.json")
	return _hands


static func scene_of(car_model: StringName) -> PackedScene:
	return load(DIR.path_join("%s.glb" % MODELS[car_model])) as PackedScene


## The direction of a needle or a mark on a dial, rad anticlockwise from three o'clock.
static func dial_angle(value: float, most: float) -> float:
	return deg_to_rad(SWEEP_FROM - SWEEP * clampf(value / most, 0.0, 1.0))


## Where the hands are when the wheel is turned: with it up to a quarter turn each way, and beyond
## that sliding back and taking hold again.
static func hand_turn(turn: float) -> float:
	var amount: float = absf(turn)
	if amount <= HAND_REACH:
		return turn
	return signf(turn) * (HAND_REACH - pingpong(amount - HAND_REACH, HAND_SHIFT))


func build(car: Car, lamps: CarLamps, skin: Color, body: String = "man") -> void:
	_car = car
	_lamps = lamps
	name = "Cabin"
	info = info_of(car.spec.model)
	_truck = MODELS[car.spec.model] == "truck_cabin"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model = scene_of(car.spec.model).instantiate()
	add_child(model)
	for label: String in ["SteeringWheel", "NeedleSpeed", "NeedleRevs", "StalkLeft", "StalkRight", "GearLever",
			"Handbrake", "MirrorCentre", "MirrorLeft", "MirrorRight", "Screen", "Cluster", "Cabin", "Fittings", "Outer", "Glass", "DoorCabin", "DoorFittings", "DoorOuter",
			"ArmUpperL", "ArmUpperR", "Beads", "PedalGas", "PedalBrake", "ThighL", "ThighR", "ShinL", "ShinR", "ShoeL", "ShoeR"]:
		if _truck and label in ["Glass", "DoorCabin", "DoorFittings", "DoorOuter"]:
			continue
		var part: Node3D = model.find_child(label, true, false) as Node3D
		_parts[label] = part
		# as seen from the car, also for what hangs on the door
		var parent := part.get_parent() as Node3D
		_rest[label] = parent.transform * part.transform if parent.name == &"Door_FR" else part.transform
	_leaf = model.find_child("Door_FR", true, false) as Node3D
	_beads = model.find_child("Beads", true, false) as Node3D
	if _truck:
		_selector = model.find_child("LightSelector", true, false) as Node3D
		var sleeper := car.spec.id in CarSpec.HAULERS
		model.find_child("DayBox", true, false).visible = not sleeper
		for label in ["Sleeper", "Bolsters"]:
			model.find_child(label, true, false).visible = sleeper
		if sleeper:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(0, 2.43, -1.59)
			lamp.omni_range = 1.55
			lamp.light_energy = 0.85
			lamp.light_color = [Color("#fff0da"), Color("#ffad60"), Color("#92cfff")][car.spec.equipment[6] if car.spec.equipment.size() > 6 else 0]
			add_child(lamp)
	_build_hands(body)
	_paint(skin)
	_build_instruments()
	_build_mirrors()
	_build_light()
	_velocity = car.linear_velocity
	update(0.0)


## Back in the car after a while outside: nothing of what happened then moves the head or the beads.
func wake() -> void:
	bunk_view = false
	_velocity = _car.linear_velocity
	_accel = Vector3.ZERO
	_beads_pull = Vector3.ZERO
	_heave = 0.0
	_heave_speed = 0.0
	_head_offset = Vector3.ZERO
	_head_pitch = 0.0
	_head_roll = 0.0
	look = 0.0
	update(0.0)


## The cabin's own side of the driver's door goes with the door: 0 shut to 1 open.
func set_door(open: float) -> void:
	if _leaf != null:
		_leaf.transform = Transform3D(Basis(Vector3.UP, CarView.DOOR_ANGLE * open), _leaf.position)


func part(label: String) -> Node3D:
	return _parts[label]


## The driver's own hands and forearms, those of the man or of the woman.
func _build_hands(body: String) -> void:
	var kind: String = "Woman" if body == "woman" else "Man"
	var all: Node = (load(DIR.path_join("hands.glb")) as PackedScene).instantiate()
	for side: String in ["L", "R"]:
		for pair: Array in [["Hand", "Hand"], ["ArmFore", "Fore"]]:
			var limb := all.find_child(kind + pair[1] + side, true, false) as Node3D
			limb.get_parent().remove_child(limb)
			limb.owner = null
			model.add_child(limb)
			_parts[pair[0] + side] = limb
			_rest[pair[0] + side] = Transform3D.IDENTITY
	all.free()
	var made: Dictionary = CarCabin.hands_info()
	var wrists: Variant = made.get("joint")
	var at: Array = wrists.get(kind.to_lower(), [0.0, 0.0, 0.0]) if wrists is Dictionary else [0.0, 0.0, 0.0]
	_wrist = Vector3(at[0], at[1], at[2])
	_hand_picture = load(DIR.path_join("skin_%s.jpg" % kind.to_lower()))
	var rows: Array = made["bind"][kind.to_lower()]
	var bind := Transform3D(Basis(_vector(rows[0]), _vector(rows[1]), _vector(rows[2])), _vector(rows[3]))
	var mirror := Transform3D(Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), Vector3.ZERO)
	for side: String in ["L", "R"]:
		_join(side, bind if side == "R" else mirror * bind * mirror)


static func _vector(of: Array) -> Vector3:
	return Vector3(of[0], of[1], of[2])


## Hangs the skin of a hand and its forearm on two bones, so that it bends at the wrist without a seam.
func _join(side: String, bind: Transform3D) -> void:
	var hand := _parts["Hand" + side] as MeshInstance3D
	var arrays: Array = hand.mesh.surface_get_arrays(0)
	var share: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	bones.resize(share.size() * 4)
	weights.resize(share.size() * 4)
	for i: int in share.size():
		bones[i * 4 + 1] = 1
		weights[i * 4] = share[i].x
		weights[i * 4 + 1] = 1.0 - share[i].x
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_TEX_UV2] = null
	var joined := ArrayMesh.new()
	joined.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	joined.surface_set_material(0, hand.mesh.surface_get_material(0))
	hand.mesh = joined
	var skeleton := Skeleton3D.new()
	skeleton.name = "Wrist"
	skeleton.add_bone("hand")
	skeleton.add_bone("forearm")
	hand.add_child(skeleton)
	var skin := Skin.new()
	skin.add_bind(0, Transform3D.IDENTITY)
	skin.add_bind(1, bind)
	hand.skin = skin
	hand.skeleton = hand.get_path_to(skeleton)
	_wrists[side] = skeleton


func _paint(skin: Color) -> void:
	var painted := StandardMaterial3D.new()
	painted.resource_name = "paint"
	painted.albedo_color = _car.spec.paint
	# As in CarExterior, but with less gloss: seen this flat, a full coat mirrors only pale sky.
	painted.roughness = 0.54
	painted.metallic = 0.31
	painted.metallic_specular = 0.3
	painted.clearcoat_enabled = true
	painted.clearcoat = 0.35
	painted.clearcoat_roughness = 0.135
	# The people's own skin picture, leant towards the tone the player chose.
	var flesh := StandardMaterial3D.new()
	flesh.resource_name = "skin"
	flesh.albedo_texture = _hand_picture
	var tone: Color = RiderLook.for_body("man").skin
	flesh.albedo_color = Color.WHITE.lerp(Color(skin.r / tone.r, skin.g / tone.g, skin.b / tone.b), 0.6)
	flesh.roughness = 0.55
	flesh.metallic_specular = 0.35
	flesh.subsurf_scatter_enabled = true
	flesh.subsurf_scatter_strength = 0.25
	flesh.subsurf_scatter_skin_mode = true
	# What the windscreen itself shows: its tint and the dash in it, weaker after dark.
	var glass := StandardMaterial3D.new()
	glass.resource_name = "Tint"
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.vertex_color_use_as_albedo = true
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.albedo_color = Color(0.4, 0.4, 0.4) if TimeOfDay.is_dark() else Color.WHITE
	var made: Dictionary = {"paint": painted, "skin": flesh, "Tint": glass, "Ambient": _strip(ambient(), 1.5), "Backlight": _strip(Color(0.9, 0.93, 1.0), 0.8)}
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for i: int in mesh.mesh.get_surface_count():
			var label: String = mesh.mesh.surface_get_material(i).resource_name
			var material: StandardMaterial3D = made[label] if made.has(label) else CabinSurfaces.material(label)
			if mesh.name in [&"Upholstery", &"Bolsters"] and label in ["Perforated", "Leather"]:
				material = _trim_material(label)
			mesh.set_surface_override_material(i, material)
	# What the driver cannot see from outside the car has no business in its shadow.
	for label: String in ["Glass", "HandL", "HandR", "ThighL", "ThighR", "ShinL", "ShinR", "ShoeL", "ShoeR", "Cluster", "Screen", "MirrorCentre", "MirrorLeft", "MirrorRight"]:
		if _truck and label == "Glass":
			continue
		(_parts[label] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _trim_material(label: String) -> StandardMaterial3D:
	var surface := label
	var tint := CarSpec.trim_colour(_car.spec.id, _car.spec.cab_finish)
	if _car.spec.id == &"city_180":
		surface = "Cloth"
	elif _car.spec.id == &"beba_240":
		surface = "Leather"
	var mat := CabinSurfaces.material(surface).duplicate() as StandardMaterial3D
	# Keep the baked occlusion in the vertex colours. Neutralise the
	# upholstery dye used by the source mesh before tinting the leather.
	var base := Color(.42, .245, .155) if label == "Perforated" else Color(.165, .165, .175)
	mat.albedo_color /= base
	mat.normal_scale = .72 if label == "Perforated" else .58
	mat.metallic_specular = .31
	mat.albedo_color *= tint if label == "Perforated" else tint.darkened(.45)
	return mat


func _unhandled_key_input(event: InputEvent) -> void:
	if _audio == null or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if key.keycode == KEY_K and key.pressed and not key.echo:
		get_viewport().set_input_as_handled()
		_music(key.shift_pressed)


func _music(next: bool) -> void:
	if not next and _audio.stream != null and (_audio.playing or _audio.stream_paused):
		_audio.stream_paused = not _audio.stream_paused
		_screen_face.media = "Paused" if _audio.stream_paused else _track.get_basename()
	else:
		var folder := DirAccess.open("user://TruckRadio")
		var tracks := PackedStringArray()
		if folder != null:
			for file in folder.get_files():
				if file.get_extension().to_lower() in ["mp3", "ogg"]:
					tracks.append(file)
		_screen_face.media = "Add music in garage"
		if not tracks.is_empty():
			tracks.sort()
			_track = tracks[(tracks.find(_track) + 1) % tracks.size()]
			var path := "user://TruckRadio".path_join(_track)
			var song: AudioStream
			if _track.get_extension().to_lower() == "mp3":
				song = AudioStreamMP3.load_from_file(path)
			else:
				song = AudioStreamOggVorbis.load_from_file(path)
			_audio.stream = song
			_audio.stream_paused = false
			_screen_face.media = "Cannot play file"
			if song != null:
				_audio.play()
				_screen_face.media = _track.get_basename()
	_redraw(_screen, _screen_face)


## The colour of this car's light strips and footwells.
func ambient() -> Color:
	return Color(1.0, 0.62, 0.30) if _car.spec.model.begins_with("pickup") else Color(0.22, 0.62, 1.0)


## A strip or mark that is lit from behind after dark and a plain pale one by day.
func _strip(colour: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.43, 0.45)
	material.roughness = 0.4
	if TimeOfDay.is_dark():
		material.albedo_color = colour.darkened(0.6)
		material.emission_enabled = true
		material.emission = colour
		material.emission_energy_multiplier = energy * (1.0 if TimeOfDay.current == TimeOfDay.NIGHT else 0.7)
	return material


func _viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	return viewport


## A face that lights itself: easy on the eyes at night, plain by day.
func _glowing(texture: Texture2D) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = texture
	var light: float = 0.62 if TimeOfDay.current == TimeOfDay.NIGHT else (0.8 if TimeOfDay.current == TimeOfDay.DUSK else 1.0)
	material.albedo_color = Color(light, light, light)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material


func _build_instruments() -> void:
	var cluster: Dictionary = info["cluster"]
	var size := Vector2i(roundi(cluster["width"] * CLUSTER_PIXELS), roundi(cluster["height"] * CLUSTER_PIXELS))
	_cluster = _viewport(size)
	_cluster_face = ClusterFace.new()
	_cluster_face.cabin = self
	_cluster_face.size = size
	_cluster.add_child(_cluster_face)
	(_parts["Cluster"] as MeshInstance3D).material_override = _glowing(_cluster.get_texture())
	_screen = _viewport(Vector2i(384, 208))
	_screen_face = ScreenFace.new()
	if _truck:
		_screen_face.title = _car.spec.display_name.to_upper()
		if _car.spec.id != &"city_180":
			_audio = AudioStreamPlayer.new()
			_audio.volume_db = -12.0
			_audio.finished.connect(_music.bind(true))
			add_child(_audio)
			_screen_face.media = "K   Play music"
			_screen_face.accent = Color("#e6a056") if _car.spec.id == &"rift_320" else Color("#63bfd1")
	_screen_face.size = Vector2(384, 208)
	_screen.add_child(_screen_face)
	(_parts["Screen"] as MeshInstance3D).material_override = _glowing(_screen.get_texture())
	if TimeOfDay.is_dark():
		var needle := StandardMaterial3D.new()
		needle.albedo_color = Color(0.9, 0.12, 0.06)
		needle.emission_enabled = true
		needle.emission = Color(0.8, 0.1, 0.04)
		needle.emission_energy_multiplier = 0.9
		# only the pointer is lit, not the cap it turns on
		for label: String in ["NeedleSpeed", "NeedleRevs"]:
			var mesh := _parts[label] as MeshInstance3D
			for i: int in mesh.mesh.get_surface_count():
				if mesh.mesh.surface_get_material(i).resource_name != "Metal":
					mesh.set_surface_override_material(i, needle)


func _build_mirrors() -> void:
	var environment: Environment = _mirror_environment()
	for i: int in (3 if _truck else 2):
		var viewport := SubViewport.new()
		viewport.name = "Mirror%d" % i
		viewport.size = MIRROR_CENTRE if i == 0 else MIRROR_OUTER
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		viewport.positional_shadow_atlas_size = 0
		viewport.mesh_lod_threshold = 6.0
		add_child(viewport)
		var camera := Camera3D.new()
		camera.near = 0.08
		camera.far = MIRROR_FAR
		camera.fov = 17.0 if i == 0 else 30.0 ## upright; the width follows the picture's shape
		if _truck:
			camera.fov = 32.0 if i == 0 else 54.0
			if i != 0:
				viewport.size = Vector2i(144, 252)
		camera.cull_mask = 0xfffff & ~PlantField.SMALL_LAYER
		camera.environment = environment
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		viewport.add_child(camera)
		camera.current = true
		mirrors.append(viewport)
		_cameras.append(camera)
	# A viewport's picture is as its camera took it: the panes' own coordinates swap left and right.
	_glass("MirrorCentre", mirrors[0].get_texture(), Vector3.ONE, Vector3.ZERO)
	_glass("MirrorRight", mirrors[1].get_texture(), Vector3.ONE, Vector3.ZERO)
	# The left one is small and far off: it shares the left end of the centre mirror's picture.
	if _truck:
		_glass("MirrorLeft", mirrors[2].get_texture(), Vector3.ONE, Vector3.ZERO)
	else:
		_glass("MirrorLeft", mirrors[0].get_texture(), Vector3(0.36, 1.0, 1.0), Vector3(0.64, 0.0, 0.0))
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_reverse_view = TextureRect.new()
	_reverse_view.texture = mirrors[0].get_texture()
	_reverse_view.flip_h = true
	_reverse_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_reverse_view.anchor_left = 0.34
	_reverse_view.anchor_right = 0.66
	_reverse_view.anchor_top = 0.02
	_reverse_view.anchor_bottom = 0.233
	_reverse_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reverse_view.visible = false
	layer.add_child(_reverse_view)


func _glass(label: String, texture: Texture2D, scale_uv: Vector3, offset: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = texture
	material.albedo_color = Color(0.9, 0.93, 0.95)
	material.uv1_scale = scale_uv
	material.uv1_offset = offset
	(_parts[label] as MeshInstance3D).material_override = material


func _mirror_environment() -> Environment:
	var world: World3D = get_viewport().find_world_3d() if is_inside_tree() else null
	if world == null:
		return null
	var environment: Environment = world.environment
	for node: Node in get_tree().root.find_children("Sky", "WorldEnvironment", true, false):
		environment = (node as WorldEnvironment).environment
	if environment == null:
		return null
	var cheap := environment.duplicate() as Environment
	cheap.glow_enabled = false
	cheap.ssao_enabled = false
	cheap.ssil_enabled = false
	cheap.ssr_enabled = false
	cheap.sdfgi_enabled = false
	cheap.volumetric_fog_enabled = false
	return cheap


## A very low light inside: the sky does not reach under a roof as the eye would have it, and after
## dark the dash must not vanish.
func _build_light() -> void:
	var lamp := OmniLight3D.new()
	lamp.name = "DashGlow"
	lamp.light_color = Color(1.0, 0.8, 0.6)
	lamp.light_energy = 0.09 if TimeOfDay.current == TimeOfDay.NIGHT else (0.06 if TimeOfDay.current == TimeOfDay.DUSK else 0.22)
	if not TimeOfDay.is_dark():
		lamp.light_color = Color(0.85, 0.9, 1.0)
	lamp.light_specular = 0.1
	lamp.omni_range = 1.1
	var eye: Vector3 = eye_at()
	lamp.position = eye + Vector3(-0.25, 0.02, -0.35)
	add_child(lamp)
	# What the strips throw on their surroundings: into both footwells and along the dash. By day the two in
	# the footwells stand for the sky's light that comes back off seats and floor.
	var dark: bool = TimeOfDay.is_dark()
	var wells: Array[Vector3] = [Vector3(0.0, -0.52, -0.62), Vector3(-eye.x * 2.0, -0.52, -0.62)]
	if dark:
		wells.append(Vector3(-eye.x, -0.22, -0.42))
	for at: Vector3 in wells:
		var well := OmniLight3D.new()
		well.light_color = ambient() if dark else Color(1.0, 0.95, 0.88)
		well.light_energy = (0.10 if _car.spec.model.begins_with("pickup") else 0.16) if dark else 0.30
		well.light_specular = 0.2
		well.omni_range = 0.75
		well.position = eye + at
		add_child(well)


func eye_at() -> Vector3:
	var eye: Array = info["eye"]
	return Vector3(eye[0], eye[1], eye[2])


## The camera's place and aim in the car's space, the head's movement and turning included.
func eye_transform() -> Transform3D:
	if bunk_view:
		if _car.linear_velocity.length() < 0.3:
			return Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.23), Vector3(0, 2.36, -2.48))
		bunk_view = false
	var aim := Basis(Vector3.UP, -look) * Basis(Vector3.RIGHT, -(0.127 if _truck else HEAD_DOWN) + _head_pitch) * Basis(Vector3.BACK, _head_roll)
	return Transform3D(aim, eye_at() + _head_offset)


## Turns the head towards where the look control points, -1 to 1, and eases it back when let go.
func turn_head(asked: float, delta: float) -> void:
	var target: float = clampf(asked, -1.0, 1.0) * LOOK_MOST
	var rest: float = absf(target - look)
	look = move_toward(look, target, delta * minf(LOOK_RATE, 0.3 + rest * 6.0))


func _process(delta: float) -> void:
	if _car != null:
		update(delta)


## Shows the car as it is now.
func update(delta: float) -> void:
	_steer(delta)
	_work_pedals(delta)
	_dials()
	_controls()
	_move_head(delta)
	_swing_beads(delta)
	_show_mirrors()


func _steer(delta: float) -> void:
	var lock: float = deg_to_rad(_car.spec.steer_lock_deg)
	var target: float = clampf(_car.steer_angle / lock, -1.0, 1.0) * WHEEL_TURN
	wheel_turn = target if delta <= 0.0 else lerpf(wheel_turn, target, 1.0 - exp(-WHEEL_FOLLOW * delta))
	var rest: Transform3D = _rest["SteeringWheel"]
	(_parts["SteeringWheel"] as Node3D).transform = Transform3D(rest.basis * Basis(Vector3.BACK, -wheel_turn), rest.origin)
	var held: float = hand_turn(wheel_turn)
	var radius: float = info["wheel"]["radius"]
	for side: int in [-1, 1]:
		var label: String = "L" if side < 0 else "R"
		var angle: float = (PI - HAND_REST if side < 0 else HAND_REST) - held
		var out := Vector3(cos(angle), sin(angle), 0.0)
		# The left hand is the right one in a mirror: its own +X points back towards the hub.
		var x: Vector3 = out * side
		var grip := Transform3D(Basis(x, Vector3.BACK.cross(x), Vector3.BACK), out * radius)
		var hand: Transform3D = rest * grip
		(_parts["Hand" + label] as Node3D).transform = hand
		_arm(label, side, hand)


## Shoulder to wrist in two bones, the elbow low and out to the side.
func _arm(label: String, side: int, hand: Transform3D) -> void:
	var shoulder_at: Array = info["shoulders"][0 if side < 0 else 1]
	var shoulder := Vector3(shoulder_at[0], shoulder_at[1], shoulder_at[2])
	var wrist: Vector3 = hand * Vector3(_wrist.x * side, _wrist.y, _wrist.z)
	var upper: float = info["arm"][0]
	var fore: float = info["arm"][1]
	var elbow: Vector3 = _joint(shoulder, wrist, upper, fore, Vector3(0.75 * side, -1.0, 0.1))
	_bone("ArmUpper" + label, shoulder, elbow, upper)
	# Rolled so that the back of the forearm runs on into the back of the hand.
	_bone("ArmFore" + label, elbow, wrist, fore, hand.basis * Vector3(0.766 * side, 0.0, 0.643))
	_wrists[label].set_bone_global_pose(1, hand.affine_inverse() * (_parts["ArmFore" + label] as Node3D).transform)


## Where two bones from one point to another meet, bent towards `pole`; both stretch if they must.
func _joint(from: Vector3, to: Vector3, first: float, second: float, pole: Vector3) -> Vector3:
	var span: Vector3 = to - from
	var length: float = span.length()
	var stretch: float = maxf(length / (first + second - 0.004), 1.0)
	var a: float = first * stretch
	var b: float = second * stretch
	var way: Vector3 = span / length
	var along: float = (a * a - b * b + length * length) / (2.0 * length)
	return from + way * along + (pole - way * pole.dot(way)).normalized() * sqrt(maxf(a * a - along * along, 0.0))


## The pedals as the gearbox understands them, so that in reverse too the right one goes down. The
## right foot works both, the left one rests.
func _work_pedals(delta: float) -> void:
	var gas: float = clampf(_car.drivetrain.drive_pedal, 0.0, 1.0)
	var brake: float = clampf(_car.drivetrain.brake_pedal, 0.0, 1.0)
	var goal: float = 1.0 if brake > 0.02 else (0.0 if gas > 0.02 else foot_over)
	var follow: float = 1.0
	if delta <= 0.0:
		foot_over = goal
	else:
		foot_over = move_toward(foot_over, goal, FOOT_ACROSS * delta)
		follow = 1.0 - exp(-PEDAL_FOLLOW * delta)
	# a pedal goes down only under the foot
	pressed.x = lerpf(pressed.x, gas if foot_over < 0.1 else 0.0, follow)
	pressed.y = lerpf(pressed.y, brake if foot_over > 0.9 else 0.0, follow)
	_tip("PedalGas", Vector3.RIGHT, pressed.x * PEDAL_DOWN)
	_tip("PedalBrake", Vector3.RIGHT, pressed.y * PEDAL_DOWN)
	var feet: Dictionary = info["feet"]
	var across: float = smoothstep(0.0, 1.0, foot_over)
	_leg("R", 1, lerpf(feet["gas"], feet["brake"], across), maxf(pressed.x, pressed.y), sin(foot_over * PI) * FOOT_LIFT, -0.10)
	_leg("L", -1, feet["rest"], 0.0, 0.0, 0.12)


## One leg from the hip to a shoe whose heel stands on the floor and whose sole lies on a pedal.
func _leg(label: String, side: int, x: float, down: float, lift: float, toe_out: float) -> void:
	var feet: Dictionary = info["feet"]
	var swing := Basis(Vector3.RIGHT, down * PEDAL_DOWN)
	var hang: float = feet["hang"]
	var hinge := Vector3(x, float(feet["pad"][0]) + hang, feet["pad"][1])
	var face: Vector3 = swing * Basis(Vector3.RIGHT, -float(feet["lean"])) * Vector3.BACK
	var touch: Vector3 = hinge + swing * Vector3(0.0, -hang, 0.0) + face * 0.011
	var heel := Vector3(x, float(feet["floor"]) + lift, hinge.z + 0.150)
	var pitch: float = atan2(touch.y + lift * 1.6 - heel.y, heel.z - touch.z)
	var stand: Basis = Basis(Vector3.UP, toe_out) * Basis(Vector3.RIGHT, pitch)
	var ankle: Vector3 = heel - stand * Vector3(0.0, -SOLE, HEEL)
	(_parts["Shoe" + label] as Node3D).transform = Transform3D(stand, ankle)
	var hip := Vector3(float(info["eye"][0]) + float(feet["hip"][0]) * side, feet["hip"][1], feet["hip"][2])
	var shin_end: Vector3 = ankle + stand * Vector3(0.0, 0.018, 0.004)
	var thigh: float = feet["leg"][0]
	var shin: float = feet["leg"][1]
	var knee: Vector3 = _joint(hip, shin_end, thigh, shin, Vector3(float(feet["splay"]) * side, 1.0, 0.0))
	_bone("Thigh" + label, hip, knee, thigh)
	_bone("Shin" + label, knee, shin_end, shin)


func _bone(label: String, from: Vector3, to: Vector3, length: float, up: Vector3 = Vector3.UP) -> void:
	var span: Vector3 = to - from
	var basis := Basis.looking_at(span.normalized(), up)
	basis.z *= span.length() / length
	(_parts[label] as Node3D).transform = Transform3D(basis, from)


func _dials() -> void:
	var speed: float = _car.linear_velocity.length() * 3.6
	_needle("NeedleSpeed", dial_angle(speed, info["speed_max"]))
	_needle("NeedleRevs", dial_angle(_car.drivetrain.rpm / 1000.0, info["revs_max"]))


func _needle(label: String, angle: float) -> void:
	var rest: Transform3D = _rest[label]
	(_parts[label] as Node3D).transform = Transform3D(rest.basis * Basis(Vector3.BACK, angle - PI * 0.5), rest.origin)


## Telltales, gear, the levers and the screen.
func _controls() -> void:
	var gear: int = _car.drivetrain.gear
	var text: String = "R" if gear < 0 else str(gear)
	var left: bool = _lamps != null and _lamps.left_lit()
	var right: bool = _lamps != null and _lamps.right_lit()
	var high: bool = _lamps != null and _lamps.high_on()
	var hazards: bool = _lamps != null and _lamps.hazards
	var held: bool = _car.input != null and _car.input.handbrake
	if text != gear_text or left != lit_left or right != lit_right or high != lit_high or hazards != lit_hazards \
			or held != lit_handbrake:
		gear_text = text
		lit_left = left
		lit_right = right
		if _selector != null:
			_selector.rotation.z = -.61 if high else 0.0
		lit_high = high
		lit_hazards = hazards
		lit_handbrake = held
		_redraw(_cluster, _cluster_face)
	# Kenya's cars are built for the left of the road: the indicator lever is on the right, and goes
	# the way the wheel will turn.
	var asked: int = _lamps.indicator if _lamps != null else 0
	_tip("StalkRight", Vector3.BACK, -0.17 * asked)
	_tip("GearLever", Vector3.RIGHT, -0.22 if gear < 0 else 0.12)
	_tip("Handbrake", Vector3.RIGHT, 0.30 if held else 0.0)
	var heading: float = fposmod(rad_to_deg(atan2(-_car.global_basis.z.x, _car.global_basis.z.z)), 360.0)
	var bucket: int = roundi(heading / 5.0)
	if bucket != _screen_face.bucket:
		_screen_face.bucket = bucket
		_screen_face.heading = heading
		_redraw(_screen, _screen_face)


func _redraw(viewport: SubViewport, face: Control) -> void:
	face.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _tip(label: String, axis: Vector3, angle: float) -> void:
	var rest: Transform3D = _rest[label]
	(_parts[label] as Node3D).transform = Transform3D(rest.basis * Basis(axis, angle), rest.origin)


## The head lags the car a little: into bends, down under braking, and behind it over bumps. Never
## more than a few centimetres and two degrees.
func _move_head(delta: float) -> void:
	if delta <= 0.0 or delta > 0.2:
		_velocity = _car.linear_velocity
		return
	var basis: Basis = _car.global_basis.orthonormalized()
	var raw: Vector3 = (_car.linear_velocity - _velocity) / delta
	_velocity = _car.linear_velocity
	raw = raw.limit_length(14.0)
	_beads_pull = _beads_pull.lerp(raw, 1.0 - exp(-25.0 * delta))
	_accel = _accel.lerp(raw, 1.0 - exp(-5.0 * delta))
	var side: float = _accel.dot(basis.x) ## positive in a right bend
	var braking: float = _accel.dot(basis.z) ## positive when slowing
	# A damped spring under the seat: the head arrives a little after the body.
	_heave_speed += (-_accel.y * 0.45 - _heave * 120.0 - _heave_speed * 16.0) * delta
	_heave = clampf(_heave + _heave_speed * delta, -0.025, 0.025)
	var offset := Vector3(clampf(side * 0.003, -0.022, 0.022), _heave, clampf(-braking * 0.0028, -0.025, 0.012))
	_head_offset = _head_offset.lerp(offset.limit_length(HEAD_MOST), 1.0 - exp(-6.0 * delta))
	var pitch: float = clampf(-braking * 0.0028, -HEAD_TURN_MOST, HEAD_TURN_MOST * 0.5)
	var roll: float = clampf(-side * 0.0032, -HEAD_TURN_MOST, HEAD_TURN_MOST)
	var turn: Vector2 = Vector2(pitch, roll).limit_length(HEAD_TURN_MOST)
	_head_pitch = lerpf(_head_pitch, turn.x, 1.0 - exp(-5.0 * delta))
	_head_roll = lerpf(_head_roll, turn.y, 1.0 - exp(-4.0 * delta))


## The string of beads on the mirror hangs the way gravity and the car's own pull have it, and swings on.
func _swing_beads(delta: float) -> void:
	if _beads == null:
		return
	if delta <= 0.0 or delta > 0.2:
		_hang = Vector2.ZERO
		_hang_speed = Vector2.ZERO
	else:
		var felt: Vector3 = _car.global_basis.orthonormalized().inverse() * (_beads_pull + Vector3(0.0, 9.81, 0.0))
		# Where it would come to rest: x sideways, y to and fro, rad.
		var rest := Vector2(atan2(-felt.x, maxf(felt.y, 3.0)), atan2(felt.z, maxf(felt.y, 3.0)))
		var parts: int = ceili(delta / 0.01)
		var h: float = delta / parts
		for i: int in parts:
			_hang_speed += ((rest - _hang) * BEADS_RATE * BEADS_RATE - _hang_speed * 2.0 * BEADS_DAMPING * BEADS_RATE) * h
			_hang += _hang_speed * h
		_hang = _hang.limit_length(BEADS_MOST)
	_beads.basis = Basis(Vector3.BACK, _hang.x) * Basis(Vector3.RIGHT, _hang.y)


## Stagger mirror passes so at most one renders per frame after entry.
func _show_mirrors() -> void:
	var back: bool = _car.drivetrain.gear < 0
	if back != _reverse_view.visible:
		_reverse_view.visible = back
		mirrors[0].size = MIRROR_LARGE if back else MIRROR_CENTRE
	var every: int = 2 if back else MIRROR_EVERY
	_frame += 1
	var body: Transform3D = _car.get_global_transform_interpolated() if _started else _car.global_transform
	_started = true
	if _truck:
		# Prime all three on entry, then stagger updates. The cargo box blocks a
		# normal centre mirror, so the roof monitor uses a camera on the rear sill.
		for i in 3:
			if _frame > 1 and _frame % 6 != i * 2:
				continue
			if _frame > 1 and i != 0:
				var camera := get_viewport().get_camera_3d()
				var pane: Node3D = _parts["MirrorRight" if i == 1 else "MirrorLeft"]
				# Check both vertical edges, including on ultrawide displays.
				if camera != null and not camera.is_position_in_frustum(pane.to_global(Vector3(-.14, 0, 0))) \
						and not camera.is_position_in_frustum(pane.to_global(Vector3(.14, 0, 0))):
					continue
			var side := 1.0 if i == 1 else -1.0
			var origin := Vector3(0, 3.12, 3.66) if i == 0 else Vector3(side * 1.405, 2.17, -2.89)
			var rotation := Basis(Vector3.UP, PI + (0.0 if i == 0 else side * .19)) * Basis(Vector3.RIGHT, -.26 if i == 0 else -.16)
			var mount := body
			if _car.trailer != null:
				if i == 0 and not _car.trailer.coupled:
					origin = Vector3(0, 2.64, -0.45)
					rotation = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -.38)
				elif i == 0:
					mount = _car.trailer.get_global_transform_interpolated()
					origin = Vector3(0, 3.42, 2.69)
				else:
					origin.z += 0.31
			_cameras[i].global_transform = Transform3D((mount.basis * rotation).orthonormalized(), mount * origin)
			mirrors[i].render_target_update_mode = SubViewport.UPDATE_ONCE
		return
	if _frame % every != 0 and _frame > 1:
		return
	_turn_mirror = (_turn_mirror + 1) % 2
	var glass: Node3D = _parts["MirrorCentre" if _turn_mirror == 0 else "MirrorRight"]
	var at: Vector3 = (_rest[glass.name] as Transform3D).origin
	# Straight back from the middle; a little outwards from the one on the door.
	var out: float = 0.0 if _turn_mirror == 0 else 0.2
	var aim := Basis(Vector3.UP, PI + out) * Basis(Vector3.RIGHT, -0.04)
	_cameras[_turn_mirror].global_transform = Transform3D((body.basis * aim).orthonormalized(), body * at)
	mirrors[_turn_mirror].render_target_update_mode = SubViewport.UPDATE_ONCE


## The face behind the needles: two dials with their numbers, the telltales and the gear.
class ClusterFace extends Control:
	var cabin: CarCabin

	const INK := Color(0.92, 0.94, 0.96)
	const DIM := Color(0.20, 0.22, 0.25)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.016, 0.024))
		var cluster: Dictionary = cabin.info["cluster"]
		var most: int = cabin.info["speed_max"]
		_dial(cluster["speed"], cluster["dial"], most, 20, 40 if most > 200 else 20, "km/h", 1000.0)
		_dial(cluster["revs"], cluster["dial"], cabin.info["revs_max"], 1, 1, "x1000/min", cabin.info["redline"])
		var font: Font = ThemeDB.fallback_font
		var middle: float = size.x * 0.5
		_centred(font, Vector2(middle, size.y * 0.46), cabin.gear_text, 56, INK)
		_centred(font, Vector2(middle, size.y * 0.58), "GEAR", 17, Color(0.55, 0.6, 0.68))
		var y: float = size.y * 0.15
		for side: float in [-1.0, 1.0]:
			var lit: bool = cabin.lit_left if side < 0.0 else cabin.lit_right
			var x: float = middle + side * 34.0
			draw_colored_polygon(PackedVector2Array([Vector2(x + side * 14, y), Vector2(x, y - 12), Vector2(x, y - 5),
					Vector2(x - side * 12, y - 5), Vector2(x - side * 12, y + 5), Vector2(x, y + 5), Vector2(x, y + 12)]),
					Color(0.2, 1.0, 0.35) if lit else DIM)
		# main beam, handbrake, hazards
		var blue: Color = Color(0.25, 0.55, 1.0) if cabin.lit_high else DIM
		var low: float = size.y * 0.93
		draw_arc(Vector2(middle - 44, low), 9.0, -PI * 0.5, PI * 0.5, 10, blue, 4.0)
		for i: int in 3:
			draw_line(Vector2(middle - 62, low - 7 + i * 7), Vector2(middle - 47, low - 7 + i * 7), blue, 2.5)
		var red: Color = Color(1.0, 0.18, 0.12) if cabin.lit_handbrake else DIM
		draw_arc(Vector2(middle, low), 11.0, 0.0, TAU, 20, red, 2.5)
		_centred(font, Vector2(middle, low + 6), "P", 17, red)
		var amber: Color = Color(1.0, 0.62, 0.1) if cabin.lit_hazards and (cabin.lit_left or cabin.lit_right) else DIM
		draw_polyline(PackedVector2Array([Vector2(middle + 44, low - 11), Vector2(middle + 56, low + 9),
				Vector2(middle + 32, low + 9), Vector2(middle + 44, low - 11)]), amber, 3.0)

	func _dial(at: Array, radius: float, most: int, mark: int, numbered: int, unit: String, red_from: float) -> void:
		var centre := size * 0.5 + Vector2(float(at[0]), -float(at[1])) * CLUSTER_PIXELS
		var r: float = radius * CLUSTER_PIXELS
		var font: Font = ThemeDB.fallback_font
		draw_circle(centre, r + 4.0, Color(0.035, 0.045, 0.06))
		draw_arc(centre, r + 3.0, 0.0, TAU, 64, Color(0.45, 0.5, 0.58), 2.5, true)
		if red_from < most:
			draw_arc(centre, r - 4.0, -CarCabin.dial_angle(red_from, most), -CarCabin.dial_angle(most, most), 16,
					Color(0.9, 0.12, 0.08), 7.0, true)
		var step: float = mark / 2.0
		for i: int in roundi(most / step) + 1:
			var value: float = i * step
			var angle: float = CarCabin.dial_angle(value, most)
			var way := Vector2(cos(angle), -sin(angle))
			var major: bool = i % 2 == 0
			draw_line(centre + way * (r - (13.0 if major else 7.0)), centre + way * (r - 1.0), INK, 3.0 if major else 1.5, true)
			if major and roundi(value) % numbered == 0:
				_centred(font, centre + way * (r - 27.0) + Vector2(0, 7), str(roundi(value)), 19 if most > 100 else 23, INK)
		_centred(font, centre + Vector2(0, r * 0.62), unit, 15, Color(0.55, 0.6, 0.68))

	func _centred(font: Font, at: Vector2, text: String, font_size: int, colour: Color) -> void:
		var wide: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(font, at - Vector2(wide * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)


## The centre screen: a compass that turns with the car.
class ScreenFace extends Control:
	var title := "NJIA"
	var media := ""
	var accent := Color.WHITE
	var heading: float = 0.0 ## degrees from north, clockwise
	var bucket: int = -1
	var map: Texture2D

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.07, 0.11))
		# a dimmed map behind the compass, cut to the screen's shape
		if map == null:
			# held here: a picture let go before the frame is drawn comes out white
			map = load(CabinSurfaces.DIR.path_join("navigation.png"))
		var wide: float = map.get_height() * size.x / size.y
		draw_texture_rect_region(map, Rect2(Vector2.ZERO, size),
				Rect2((map.get_width() - wide) * 0.5, 0.0, wide, map.get_height()), Color(0.8, 0.8, 0.8))
		draw_rect(Rect2(0, 0, size.x, 34), Color(0.05, 0.11, 0.17))
		var font: Font = ThemeDB.fallback_font
		draw_string(font, Vector2(14, 24), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.75, 0.85, 0.95))
		draw_string(font, Vector2(size.x - 90, 24), TimeOfDay.TITLES[TimeOfDay.current], HORIZONTAL_ALIGNMENT_RIGHT, 76, 20,
				Color(0.75, 0.85, 0.95))
		if not media.is_empty():
			draw_rect(Rect2(0, 34, 195, 3), accent)
			draw_rect(Rect2(0, 118, 191, 90), Color(0.025, 0.05, 0.07, .96))
			draw_string(font, Vector2(12, 144), "AUDIO", HORIZONTAL_ALIGNMENT_LEFT, 166, 17, accent)
			draw_string(font, Vector2(12, 172), media.left(17), HORIZONTAL_ALIGNMENT_LEFT, 170, 18, Color.WHITE)
			draw_string(font, Vector2(12, 197), "Shift+K   Next", HORIZONTAL_ALIGNMENT_LEFT, 170, 15, accent)
		var centre := Vector2(size.x * 0.74, size.y * 0.58)
		draw_circle(centre, 92.0, Color(0.02, 0.05, 0.08, 0.85))
		draw_arc(centre, 66.0, 0.0, TAU, 64, Color(0.2, 0.55, 0.65), 3.0, true)
		for i: int in 8:
			var angle: float = deg_to_rad(i * 45.0 - heading) - PI * 0.5
			var way := Vector2(cos(angle), sin(angle))
			draw_line(centre + way * 56.0, centre + way * 66.0, Color(0.6, 0.75, 0.85), 2.0, true)
			if i % 2 == 0:
				draw_string(font, centre + way * 82.0 + Vector2(-7, 7), ["N", "E", "S", "W"][i >> 1], HORIZONTAL_ALIGNMENT_LEFT,
						-1, 20, Color(1.0, 0.55, 0.35) if i == 0 else Color(0.8, 0.88, 0.95))
		draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -28), centre + Vector2(18, 22), centre + Vector2(0, 11),
				centre + Vector2(-18, 22)]), Color(0.3, 0.85, 0.6))
