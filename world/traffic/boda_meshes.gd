class_name BodaMeshes
extends RefCounted
## What a boda boda looks like. The motorcycles, people and loads are modelled and posed in Blender
## (assets/boda/source/build.py); here a variant's parts are only picked, joined into a few shared
## meshes and coloured. Nothing is simplified, skinned or baked while the game runs.
##
## A look has a "Body" (bike, people and load, with the lamps in it) and two wheels for close by, a
## "Mid" and a "Far" mesh for further off, and "wheels": where the two axles are. Lamps are lit by
## the instance parameter "lamps": (head, tail or brake, left, right).

enum State { RIDING, WAITING, EMPTY, FALLEN_BIKE, FALLEN_PEOPLE }

const VARIANTS: int = 12
const DIR: String = "res://assets/boda"
const FILES: Array[String] = ["boda_parts.glb", "boda_riders.glb"]
const SLOTS: int = 23
const UPRIGHT: Array[State] = [State.RIDING, State.WAITING, State.EMPTY]
## Sat on the verge to the left of a fallen bike.
const SAT_DRIVER := Vector3(-1.15, 0.0, -0.2)
const SAT_PASSENGER := Vector3(-1.2, 0.0, 0.75)
## A parked bike leans this far on its side stand, give or take a degree.
const STAND_LEAN: float = 9.5 * PI / 180.0
## Left standing, its front wheel is turned to the left by one of these.
const STEER: Array[float] = [14.0 * PI / 180.0, 21.0 * PI / 180.0, 27.0 * PI / 180.0]
## How a part goes round with the handlebars: all of it, more the higher it is (the cables, which are
## held below), or only what of it is at the front.
enum Turn { ALL, BENT, FRONT }

const RED := Color(0.55, 0.035, 0.03)
const BLUE := Color(0.02, 0.12, 0.45)
const BLACK := Color(0.035, 0.035, 0.04)
const MAROON := Color(0.33, 0.02, 0.06)
const GREEN := Color(0.03, 0.30, 0.14)
const YELLOW := Color(0.95, 0.70, 0.03)
const VEST_LIME := Color(0.78, 0.92, 0.05)
const VEST_ORANGE := Color(0.98, 0.40, 0.02)
## The riders' clothes as their pictures average, for the far level.
const SHIRT_MAN := Color(0.55, 0.52, 0.46)
const SHIRT_MAN2_B := Color(0.60, 0.34, 0.08)
const SHIRT_OLD := Color(0.14, 0.20, 0.33)
const SHIRT_OLD_B := Color(0.28, 0.38, 0.10)
const SHIRT_MAN_B := Color(0.42, 0.10, 0.08)
const SHIRT_WOMAN := Color(0.62, 0.36, 0.08)
const SHIRT_WOMAN3 := Color(0.45, 0.07, 0.11)
const SPORT := Color(0.07, 0.08, 0.10)
const TROUSERS_MAN := Color(0.10, 0.15, 0.28)
const TROUSERS_MAN2 := Color(0.22, 0.20, 0.17)
const JEANS := Color(0.12, 0.19, 0.36)
const LEATHER := Color(0.12, 0.07, 0.045)
const PADDED := Color(0.055, 0.075, 0.135)
const SKIN_DEEP := Color(0.27, 0.16, 0.11)
const SKIN_MID := Color(0.42, 0.265, 0.17)

## bike: a, b or c. paint, accent: tank and panels, and their ribbons. cover: a coloured two-seat
## cover and its piping, or none. extras: guard, muffs, phone, canopy, tape.
## driver: [figure, shirt, trousers, shoes, helmet, vest, skin]. Close by, people wear the pictures of
## boda_people.webp; these colours are only what they are drawn with far off, and the helmet's. passenger: the same without a vest,
## or empty: [figure, top, bottom, shoes, helmet or wrap, skin].
const LOOKS: Array[Dictionary] = [
	{"bike": "a", "paint": RED, "accent": Color(0.05, 0.2, 0.7), "cover": [], "extras": ["guard", "phone"], "load": "", "plate": 0, "saying": 0,
		"driver": [0, SHIRT_MAN, TROUSERS_MAN, Color(0.08, 0.06, 0.05), Color(0.75, 0.05, 0.03), VEST_LIME, SKIN_DEEP],
		"passenger": [0, SHIRT_WOMAN, JEANS, Color(0.17, 0.10, 0.06), Color(0.82, 0.83, 0.84), SKIN_DEEP]},
	{"bike": "b", "paint": BLUE, "accent": Color(0.75, 0.78, 0.82), "cover": [], "extras": ["phone", "tape"], "load": "", "plate": 1, "saying": 1,
		"driver": [1, LEATHER, TROUSERS_MAN2, Color(0.20, 0.12, 0.07), Color(0.05, 0.05, 0.06), LEATHER, SKIN_DEEP],
		"passenger": []},
	{"bike": "a", "paint": BLACK, "accent": Color(0.05, 0.5, 0.15), "cover": [Color(0.45, 0.04, 0.06), Color(0.9, 0.85, 0.7)], "extras": ["guard", "muffs", "tape"], "load": "", "plate": 2, "saying": 2,
		"driver": [2, SHIRT_OLD, TROUSERS_MAN, Color(0.05, 0.05, 0.05), Color(0.95, 0.70, 0.03), VEST_LIME, SKIN_DEEP],
		"passenger": [2, SHIRT_WOMAN3, JEANS, Color(0.10, 0.06, 0.05), Color(0.10, 0.35, 0.45), SKIN_DEEP]},
	{"bike": "c", "paint": RED, "accent": Color(0.8, 0.8, 0.8), "cover": [], "extras": ["muffs"], "load": "crate_bread", "plate": 3, "saying": 3,
		"driver": [3, PADDED, TROUSERS_MAN, Color(0.10, 0.07, 0.05), Color(0.05, 0.05, 0.06), PADDED, SKIN_DEEP],
		"passenger": []},
	{"bike": "b", "paint": RED, "accent": Color(0.05, 0.05, 0.05), "cover": [Color(0.04, 0.20, 0.50), Color(0.9, 0.9, 0.9)], "extras": ["canopy", "phone"], "load": "", "plate": 4, "saying": 4,
		"driver": [4, SHIRT_MAN2_B, TROUSERS_MAN2, Color(0.06, 0.05, 0.05), Color(0.04, 0.14, 0.45), VEST_ORANGE, SKIN_DEEP],
		"passenger": [3, SPORT, SPORT, Color(0.55, 0.45, 0.35), Color(0.75, 0.05, 0.03), SKIN_MID]},
	{"bike": "a", "paint": MAROON, "accent": Color(0.85, 0.85, 0.85), "cover": [], "extras": ["guard"], "load": "jerrycans", "plate": 5, "saying": 5,
		"driver": [0, SHIRT_MAN, TROUSERS_MAN, Color(0.08, 0.05, 0.03), Color(0.70, 0.71, 0.72), VEST_LIME, SKIN_DEEP],
		"passenger": []},
	{"bike": "a", "paint": BLUE, "accent": Color(0.8, 0.05, 0.03), "cover": [Color(0.05, 0.40, 0.08), Color(0.05, 0.05, 0.05)], "extras": ["tape"], "load": "sacks", "plate": 6, "saying": 6,
		"driver": [1, LEATHER, TROUSERS_MAN2, Color(0.05, 0.05, 0.05), Color(0.95, 0.70, 0.03), LEATHER, SKIN_DEEP],
		"passenger": []},
	{"bike": "b", "paint": BLACK, "accent": Color(0.75, 0.03, 0.03), "cover": [], "extras": ["muffs", "tape"], "load": "", "plate": 7, "saying": 7,
		"driver": [2, SHIRT_OLD, TROUSERS_MAN, Color(0.05, 0.04, 0.03), Color(0.05, 0.05, 0.06), VEST_LIME, SKIN_DEEP],
		"passenger": [1, SHIRT_OLD_B, TROUSERS_MAN, Color(0.09, 0.07, 0.06), Color(0.05, 0.05, 0.05), SKIN_DEEP]},
	{"bike": "c", "paint": BLACK, "accent": Color(0.75, 0.05, 0.03), "cover": [Color(0.75, 0.40, 0.03), Color(0.05, 0.05, 0.05)], "extras": ["canopy"], "load": "", "plate": 8, "saying": 0,
		"driver": [3, PADDED, TROUSERS_MAN, Color(0.12, 0.08, 0.05), Color(0.75, 0.05, 0.03), PADDED, SKIN_DEEP],
		"passenger": [4, SHIRT_MAN_B, TROUSERS_MAN, Color(0.15, 0.08, 0.05), Color(0.90, 0.75, 0.20), SKIN_DEEP]},
	{"bike": "a", "paint": RED, "accent": Color(0.05, 0.05, 0.06), "cover": [], "extras": ["phone", "muffs"], "load": "mattress", "plate": 9, "saying": 1,
		"driver": [4, SHIRT_MAN2_B, TROUSERS_MAN2, Color(0.07, 0.05, 0.04), Color(0.95, 0.70, 0.03), VEST_ORANGE, SKIN_DEEP],
		"passenger": []},
	{"bike": "b", "paint": GREEN, "accent": Color(0.85, 0.85, 0.82), "cover": [], "extras": ["guard", "tape"], "load": "parcel", "plate": 10, "saying": 2,
		"driver": [0, SHIRT_MAN, TROUSERS_MAN, Color(0.05, 0.04, 0.03), Color(0.70, 0.71, 0.72), VEST_LIME, SKIN_DEEP],
		"passenger": []},
	{"bike": "a", "paint": BLACK, "accent": Color(0.85, 0.55, 0.02), "cover": [Color(0.55, 0.02, 0.35), Color(0.9, 0.9, 0.9)], "extras": ["guard"], "load": "crate_soda", "plate": 11, "saying": 3,
		"driver": [2, SHIRT_OLD, TROUSERS_MAN, Color(0.20, 0.13, 0.08), Color(0.05, 0.25, 0.14), VEST_ORANGE, SKIN_DEEP],
		"passenger": []},
]

static var _task: int = -1 ## the worker joining the looks, -1 before there is one
static var _enough: bool = false ## tells the worker to stop after the look it is making
static var _info: Dictionary = {}
static var _parts: Dictionary = {} ## part name -> Array of [surface name, arrays]
static var _looks: Dictionary = {} ## variant * 8 + state -> look
static var _materials: Dictionary = {} ## variant -> ShaderMaterial, and "lens"


## Makes every upright look. A fallen one is joined when somebody is knocked over.
static func warm() -> void:
	for variant: int in VARIANTS:
		for state: State in UPRIGHT:
			if _enough:
				return
			look(variant, state)


## Joins the looks on a worker while the ride goes on. The model file and the materials are loaded
## here first. Until it is done, nothing else may ask for a look: see `baking`.
static func warm_apart() -> void:
	if _task < 0 and not _warmed():
		_enough = false
		info()
		parts()
		lens_material()
		for variant: int in VARIANTS:
			material(variant)
			people_material(variant)
		_task = WorkerThreadPool.add_task(warm)


static func _warmed() -> bool:
	for variant: int in VARIANTS:
		for state: State in UPRIGHT:
			if not _looks.has(variant * 8 + state):
				return false
	return true


static func baking() -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		settle()
	return _task >= 0


## Stops the worker, if there is one: the ride is being left. The next ride makes what is missing.
static func stop() -> void:
	_enough = true
	settle()
	_enough = false


## Waits for the worker, if there is one.
static func settle() -> void:
	if _task >= 0:
		Workers.finish(_task)
		_task = -1


static func info() -> Dictionary:
	if _info.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("boda.json")))
		if parsed is Dictionary:
			_info = parsed
		else:
			push_error("BodaMeshes: failed to parse boda.json")
	return _info


## The part names a look is made of at one level of detail (0 near, 1 mid, 2 far), each with the
## place it goes: [name, offset]. A third item says how it goes round with the handlebars of a bike
## left standing, a Turn.
static func recipe(variant: int, state: State, lod: int) -> Array:
	var who: Dictionary = LOOKS[variant % VARIANTS]
	var kind: String = who["bike"]
	var passenger: Array = who["passenger"]
	var found: Array = []
	if state != State.FALLEN_PEOPLE:
		var extras: Array = who["extras"]
		if lod == 2:
			found.append(["far_bike_%s" % kind, Vector3.ZERO])
			if "canopy" in extras:
				found.append(["far_canopy", Vector3.ZERO])
			if who["load"] != "":
				found.append(["far_load_%s" % who["load"], Vector3.ZERO])
		else:
			found.append(["bike_%s_%d" % [kind, lod], Vector3.ZERO])
			found.append(["%s_%s_%d" % ["seat" if (who["cover"] as Array).is_empty() else "cover", kind, lod], Vector3.ZERO])
			found.append(["front_%s_%d" % [kind, lod], Vector3.ZERO, Turn.ALL])
			if lod == 0: # too thin to draw further off
				found.append(["cables_%s_0" % kind, Vector3.ZERO, Turn.BENT])
			if lod == 1:
				found.append(["wheelf_%s_1" % kind, Vector3.ZERO, Turn.ALL])
				found.append(["wheelr_%s_1" % kind, Vector3.ZERO])
			for extra: String in extras:
				# the older trim has its guard already
				if not (extra == "guard" and kind == "c"):
					var entry: Array = ["%s_%d" % [extra, lod], Vector3.ZERO]
					if extra in ["muffs", "phone"]:
						entry.append(Turn.ALL)
					elif extra == "tape":
						entry.append(Turn.FRONT)
					found.append(entry)
			if who["load"] != "":
				found.append(["load_%s_%d" % [who["load"], lod], Vector3.ZERO])
			# Parked with nobody by it, a bike rests on its side stand.
			if state == State.EMPTY:
				found.append(["stand_%d" % lod, Vector3.ZERO])
	var suffix: String = "" if lod == 2 else "_%d" % lod
	var drive: String = "far_d" if lod == 2 else "d%d" % who["driver"][0]
	var ride: String = ("far_ph" if not passenger.is_empty() and int(passenger[0]) in (info()["hair_passengers"] as Array).map(func(i: float) -> int: return int(i)) else "far_p") if lod == 2 else ("" if passenger.is_empty() else "p%d" % passenger[0])
	match state:
		State.RIDING:
			found.append(["%s_ride%s" % [drive, suffix], Vector3.ZERO])
			if not passenger.is_empty():
				found.append(["%s_pillion%s" % [ride, suffix], Vector3.ZERO])
		State.WAITING:
			found.append(["%s_wait%s" % [drive, suffix], Vector3.ZERO])
		State.FALLEN_PEOPLE:
			found.append(["%s_sat%s" % [drive, suffix], SAT_DRIVER])
			if not passenger.is_empty():
				found.append(["%s_sat%s" % [ride, suffix], SAT_PASSENGER])
	return found


static func look(variant: int, state: State) -> Dictionary:
	var key: int = variant * 8 + state
	if _looks.has(key):
		return _looks[key]
	var turn: Transform3D = Transform3D.IDENTITY
	if state == State.EMPTY:
		turn = steering(LOOKS[variant % VARIANTS]["bike"], STEER[variant % STEER.size()])
	var made: Dictionary = {
		"Body": _join(recipe(variant, state, 0), variant, turn),
		"Mid": _join(recipe(variant, state, 1), variant, turn),
		"Far": _join(recipe(variant, state, 2), variant),
		"turn": turn,
	}
	if state != State.FALLEN_PEOPLE:
		var kind: String = LOOKS[variant % VARIANTS]["bike"]
		made["Wheel_F"] = _join([["wheelf_%s_0" % kind, Vector3.ZERO]], variant)
		made["Wheel_R"] = _join([["wheelr_%s_0" % kind, Vector3.ZERO]], variant)
		var axles: Array = info()["axles"][kind]
		made["wheels"] = [_vector(axles[0]), _vector(axles[1])]
	_looks[key] = made
	return made


static func _vector(list: Array) -> Vector3:
	return Vector3(list[0], list[1], list[2])


static func parts() -> Dictionary:
	if _parts.is_empty():
		for file: String in FILES:
			var scene: Node = (load(DIR.path_join(file)) as PackedScene).instantiate()
			for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
				var mesh: Mesh = (node as MeshInstance3D).mesh
				var surfaces: Array = []
				for i: int in mesh.get_surface_count():
					surfaces.append([mesh.surface_get_material(i).resource_name, _rising(mesh.surface_get_arrays(i))])
				_parts[String(node.name)] = surfaces
			scene.free()
	return _parts


## A surface's arrays with CUSTOM0 filled: r how far a point of the driver is above his seat (0 at the
## hips, 1 at the head), g the same for the passenger. The model files send this where the lamp code
## goes (10..110 driver, 120..220 passenger), which is cleared.
static func _rising(arrays: Array) -> Array:
	var codes: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var rise := PackedByteArray()
	rise.resize(codes.size() * 4)
	for i: int in codes.size():
		var code: int = roundi(codes[i].y)
		if code < 10:
			continue
		var passenger: bool = code >= 120
		rise[i * 4 + int(passenger)] = roundi((code - (120 if passenger else 10)) * 2.55)
		codes[i].y = 0.0
	arrays[Mesh.ARRAY_TEX_UV2] = codes
	arrays[Mesh.ARRAY_CUSTOM0] = rise
	return arrays


## Turned to the left about the steering line, which goes up and back through the front hub.
static func steering(kind: String, angle: float) -> Transform3D:
	var hub: Vector3 = _vector(info()["axles"][kind][0])
	var rotation := Basis(Vector3(0.0, 1.0, 0.5).normalized(), angle)
	return Transform3D(rotation, hub - rotation * hub)


static func _turned(from: Array, turn: Transform3D, how: Turn) -> Array:
	var made: Array = from.duplicate()
	var points: PackedVector3Array = (from[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var normals: PackedVector3Array = (from[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	var tangents: PackedFloat32Array = (from[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
	var axis: Vector3 = turn.basis.get_rotation_quaternion().get_axis()
	var angle: float = turn.basis.get_rotation_quaternion().get_angle()
	var pivot: Vector3 = Vector3(0.0, 0.286, -0.643)
	for i: int in points.size():
		var p: Vector3 = points[i]
		if how == Turn.FRONT and p.z > -0.2:
			continue
		var move: Transform3D = turn
		if how == Turn.BENT:
			var rotation := Basis(axis, angle * clampf((p.y - 0.5) / 0.4, 0.0, 1.0))
			var on_line: Vector3 = pivot + axis * (p - pivot).dot(axis)
			move = Transform3D(rotation, on_line - rotation * on_line)
		points[i] = move * p
		normals[i] = move.basis * normals[i]
		if tangents.size() == points.size() * 4:
			var t: Vector3 = move.basis * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
			tangents[i * 4] = t.x
			tangents[i * 4 + 1] = t.y
			tangents[i * 4 + 2] = t.z
	made[Mesh.ARRAY_VERTEX] = points
	made[Mesh.ARRAY_NORMAL] = normals
	made[Mesh.ARRAY_TANGENT] = tangents
	return made


## The parts put end to end: one surface for what is solid, one for the lamp covers.
static func _join(list: Array, variant: int, turn: Transform3D = Transform3D.IDENTITY) -> ArrayMesh:
	var joined: Dictionary = {}
	for entry: Array in list:
		# A part not there for this bike or level is simply left out, as a canopy is far off.
		for surface: Array in parts().get(entry[0], []):
			var from: Array = surface[1]
			if entry.size() > 2 and turn != Transform3D.IDENTITY:
				from = _turned(from, turn, entry[2])
			if not joined.has(surface[0]):
				joined[surface[0]] = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(),
						PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array(), PackedByteArray()]
			var into: Array = joined[surface[0]]
			var points: PackedVector3Array = into[0]
			var base: int = points.size()
			var offset: Vector3 = entry[1]
			if offset == Vector3.ZERO:
				points.append_array(from[Mesh.ARRAY_VERTEX])
			else:
				points.append_array(Transform3D(Basis.IDENTITY, offset) * (from[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			into[0] = points
			var indices: PackedInt32Array = into[6]
			var added: PackedInt32Array = from[Mesh.ARRAY_INDEX]
			var start: int = indices.size()
			indices.resize(start + added.size())
			for i: int in added.size():
				indices[start + i] = added[i] + base
			into[6] = indices
			var rise: PackedByteArray = into[7]
			rise.append_array(from[Mesh.ARRAY_CUSTOM0])
			into[7] = rise
			var channels: Array[int] = [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
					Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]
			for n: int in channels.size():
				var list_: Variant = into[n + 1]
				list_.append_array(from[channels[n]])
				into[n + 1] = list_
	var mesh := ArrayMesh.new()
	for label: String in ["body", "lens", "people"]:
		if not joined.has(label):
			continue
		var into: Array = joined[label]
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		var targets: Array[int] = [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
				Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX, Mesh.ARRAY_CUSTOM0]
		for n: int in targets.size():
			arrays[targets[n]] = into[n]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		mesh.surface_set_name(mesh.get_surface_count() - 1, label)
		mesh.surface_set_material(mesh.get_surface_count() - 1, lens_material() if label == "lens"
				else (people_material(variant) if label == "people" else material(variant)))
	return mesh


## The riders' faces, clothes and hair, from their atlas; only the waistcoat's colour is the variant's.
static func people_material(variant: int) -> ShaderMaterial:
	var orange: bool = LOOKS[variant % VARIANTS]["driver"][5] == VEST_ORANGE
	var key: String = "people_orange" if orange else "people_lime"
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = load(DIR.path_join("boda_people.gdshader"))
		made.set_shader_parameter(&"colour_map", load(DIR.path_join("boda_people.webp")))
		made.set_shader_parameter(&"normal_map", load(DIR.path_join("boda_people_normal.png")))
		made.set_shader_parameter(&"vest_shift", 0.25 if orange else 0.0)
		_materials[key] = made
	return _materials[key]


static func lens_material() -> ShaderMaterial:
	if not _materials.has("lens"):
		var lens := ShaderMaterial.new()
		lens.shader = load(DIR.path_join("boda_lens.gdshader"))
		_materials["lens"] = lens
	return _materials["lens"]


## The colours of one variant, by palette slot.
static func palette(variant: int) -> PackedColorArray:
	var who: Dictionary = LOOKS[variant % VARIANTS]
	var driver: Array = who["driver"]
	var passenger: Array = who["passenger"]
	if passenger.is_empty():
		passenger = [0, Color.GRAY, Color.GRAY, Color.BLACK, Color.GRAY, SKIN_MID]
	var cover: Array = who["cover"]
	if cover.is_empty():
		cover = [BLACK, BLACK]
	var load_colour: Color = {"jerrycans": Color(0.93, 0.66, 0.03), "crate_soda": Color(0.65, 0.05, 0.04),
			"crate_bread": Color(0.05, 0.25, 0.55)}.get(who["load"], Color(0.85, 0.85, 0.85))
	var colours: Array = [Color.WHITE, who["paint"], who["accent"], cover[0], cover[1],
			driver[1], driver[2], driver[3], driver[4], driver[5], driver[6],
			passenger[1], passenger[2], passenger[3], passenger[4], passenger[5],
			load_colour, [Color(0.75, 0.05, 0.04), Color(0.03, 0.18, 0.55)][variant % 2], Color(0.05, 0.05, 0.06),
			Color(0.035, 0.028, 0.024), Color(0.04, 0.03, 0.026), Color.WHITE, Color.WHITE]
	return PackedColorArray(colours)


static func material(variant: int) -> ShaderMaterial:
	var key: int = variant % VARIANTS
	if not _materials.has(key):
		var made := ShaderMaterial.new()
		made.shader = load(DIR.path_join("boda.gdshader"))
		made.set_shader_parameter(&"colour_map", load(DIR.path_join("boda_colour.webp")))
		made.set_shader_parameter(&"normal_map", load(DIR.path_join("boda_normal.png")))
		made.set_shader_parameter(&"orm_map", load(DIR.path_join("boda_orm.webp")))
		made.set_shader_parameter(&"palette", palette(key))
		var shift: Array = info()["plate_shift"][LOOKS[key]["plate"]]
		made.set_shader_parameter(&"plate_shift", Vector2(shift[0], shift[1]))
		made.set_shader_parameter(&"saying_shift", float(info()["saying_shift"]) * LOOKS[key]["saying"])
		_materials[key] = made
	return _materials[key]
