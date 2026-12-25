class_name TrafficPeople
extends RefCounted
## The people inside the traffic's vehicles: who sits where, joined into one mesh for each kind and
## level of detail, so that they cost one draw call. The figures are in assets/traffic_people, drawn
## with the boda riders' pictures and, like them, marked in CUSTOM0 for the shader that moves them.

const DIR: String = "res://assets/traffic_people"
## m to which the near and the middle figures are drawn. Past VehicleView.LOD_NEAR the windows of
## the middle bodies are solid, so only an open vehicle goes on with the far ones.
const NEAR_END: float = 14.0
const MID_END: float = 45.0
const FAR_END: float = 130.0
const OPEN: Array[StringName] = [&"tuktuk"]
const VARIANTS: int = 4 ## ways each kind is filled
const MOST: int = 14 ## people in one vehicle
## How much light of their own lifts them out of the cabin's shade; none at night, so none glows.
const FILL: Dictionary = {TimeOfDay.DAY: 0.3, TimeOfDay.DUSK: 0.07, TimeOfDay.NIGHT: 0.0}

static var _seats: Dictionary = {}
static var _info: Dictionary = {}
static var _parts: Dictionary = {} # part name -> surface arrays
static var _meshes: Dictionary = {} # "kind variant lod" -> ArrayMesh
static var _material: ShaderMaterial
## Whether they are joined on a worker, so that a ride does not stop for them. Without a screen
## there is nothing to stop, and whoever asks has them at once.
static var apart: bool = DisplayServer.get_name() != "headless"
static var _task: int = -1 ## the worker joining one filling, -1 while there is none
static var _filling: String = "" ## whose it is
static var _made: Array[ArrayMesh] = [] # what it has joined, one for each level of detail


static func seats(kind: StringName) -> Array:
	if _seats.is_empty():
		var parsed_seats: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("seats.json")))
		var parsed_info: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("people.json")))
		if parsed_seats is Dictionary:
			_seats = parsed_seats
		else:
			push_error("TrafficPeople: failed to parse seats.json")
		if parsed_info is Dictionary:
			_info = parsed_info
		else:
			push_error("TrafficPeople: failed to parse people.json")
	return _seats.get(String(kind), [])


## Who is aboard: [figure, Transform3D in the vehicle]. There is always a driver; the other seats are
## filled as they would be, a matatu or a bus fuller than a car, and no figure twice side by side.
static func aboard(kind: VehicleKinds.Kind, variant: int) -> Array:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash(String(kind.id)) + variant * 7919
	var found: Array = []
	var turn: Dictionary = {}
	var seen: Dictionary = {} # whose face, how many times already
	var crowded: bool = kind.group in [&"matatu", &"bus", &"coach"]
	for seat: Array in seats(kind.id):
		var what: String = seat[3]
		var driver: bool = what == "wheel" or what == "bars"
		if not driver and (kind.alone or found.size() >= MOST or luck.randf() > (0.72 if crowded else 0.45)):
			continue
		var group: String = what if what != "seat" else "lap"
		var choices: Array = _info.keys().filter(func(n: String) -> bool: return n.begins_with(group + "_"))
		choices.sort()
		if not turn.has(group):
			turn[group] = luck.randi() % choices.size()
		# the one of these whose face is here least often
		var figure: String = ""
		for n: int in choices.size():
			var other: String = choices[(int(turn[group]) + n) % choices.size()]
			if figure == "" or seen.get(_face(other), 0) < seen.get(_face(figure), 0):
				figure = other
		turn[group] = int(turn[group]) + 1
		seen[_face(figure)] = int(seen.get(_face(figure), 0)) + 1
		# A low roof: the figure is a little smaller, and sits into its seat.
		var top: float = _info[figure]["top"]
		var room: float = float(seat[4]) - 0.02
		var size: float = clampf(room / top, 0.9, 1.0)
		var sink: float = clampf(top * size - room, 0.0, 0.07)
		found.append([figure, Transform3D(Basis.from_scale(Vector3.ONE * size),
				Vector3(seat[0], float(seat[1]) - sink, seat[2]))])
	return found


static func _face(figure: String) -> String:
	return String(_info[figure]["who"]).trim_suffix("_b")


static func parts() -> Dictionary:
	if _parts.is_empty():
		var scene: Node = (load(DIR.path_join("traffic_people.glb")) as PackedScene).instantiate()
		for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (node as MeshInstance3D).mesh
			_parts[String(node.name)] = BodaMeshes._rising(mesh.surface_get_arrays(0))
		scene.free()
	return _parts


static func _filling_of(kind: VehicleKinds.Kind, variant: int) -> String:
	return "%s%s %d" % [kind.id, " alone" if kind.alone else "", variant % VARIANTS]


## Everyone aboard as one mesh: lod 0 near, 1 middle, 2 far. Null where the kind has no seats.
static func mesh(kind: VehicleKinds.Kind, variant: int, lod: int) -> ArrayMesh:
	var key: String = "%s %d" % [_filling_of(kind, variant), lod]
	if not _meshes.has(key):
		material()
		_meshes[key] = _join(kind, variant % VARIANTS, lod)
	return _meshes[key]


## Whether everyone of one filling is joined. Where they are not, a worker is set to it, one filling
## at a time: ask again in a later frame.
static func ready(kind: VehicleKinds.Kind, variant: int) -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		settle()
	var filling: String = _filling_of(kind, variant)
	var missing: bool = false
	for lod: int in _levels(kind):
		missing = missing or not _meshes.has("%s %d" % [filling, lod])
	if not missing:
		return true
	if not apart:
		for lod: int in _levels(kind):
			mesh(kind, variant, lod)
		return true
	if _task < 0:
		# All that is loaded is loaded here: the worker only reads it.
		seats(kind.id)
		parts()
		material()
		_filling = filling
		_task = WorkerThreadPool.add_task(_join_apart.bind(kind, variant % VARIANTS))
	return false


## Waits for the worker, if there is one, and takes what it made.
static func settle() -> void:
	if _task < 0:
		return
	Workers.finish(_task)
	_task = -1
	for lod: int in _made.size():
		if not _meshes.has("%s %d" % [_filling, lod]):
			_meshes["%s %d" % [_filling, lod]] = _made[lod]
	_made = []


static func _join_apart(kind: VehicleKinds.Kind, variant: int) -> void:
	var made: Array[ArrayMesh] = []
	for lod: int in _levels(kind):
		made.append(_join(kind, variant, lod))
	_made = made


static func _levels(kind: VehicleKinds.Kind) -> int:
	return 3 if kind.id in OPEN else 2


## The figures aboard put end to end. Called from the worker too.
static func _join(kind: VehicleKinds.Kind, variant: int, lod: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colours := PackedColorArray()
	var places := PackedVector2Array()
	var codes := PackedVector2Array()
	var rise := PackedByteArray()
	var indices := PackedInt32Array()
	for entry: Array in aboard(kind, variant):
		var from: Array = parts()["%s_%d" % [entry[0], lod]]
		var at: Transform3D = entry[1]
		var base: int = points.size()
		points.append_array(at * (from[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		normals.append_array(from[Mesh.ARRAY_NORMAL]) # scaled alike on every axis: unchanged
		tangents.append_array(from[Mesh.ARRAY_TANGENT])
		colours.append_array(from[Mesh.ARRAY_COLOR])
		places.append_array(from[Mesh.ARRAY_TEX_UV])
		codes.append_array(from[Mesh.ARRAY_TEX_UV2])
		rise.append_array(from[Mesh.ARRAY_CUSTOM0])
		var added: PackedInt32Array = from[Mesh.ARRAY_INDEX]
		var start: int = indices.size()
		indices.resize(start + added.size())
		for i: int in added.size():
			indices[start + i] = added[i] + base
	var made: ArrayMesh = null
	if not points.is_empty():
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_TEX_UV] = places
		arrays[Mesh.ARRAY_TEX_UV2] = codes
		arrays[Mesh.ARRAY_CUSTOM0] = rise
		arrays[Mesh.ARRAY_INDEX] = indices
		made = ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
				Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		made.surface_set_material(0, _material)
	return made


## The riders' material, with the cabin's light.
static func material() -> ShaderMaterial:
	if _material == null:
		_material = BodaMeshes.people_material(0).duplicate() as ShaderMaterial
	_material.set_shader_parameter(&"fill", FILL.get(TimeOfDay.current, 0.0))
	return _material


## Hangs the people of a vehicle on its sprung body, each level of detail in its range. Returns the
## mesh instances, empty where nobody sits in this kind. Ask `ready` first, or they are joined here.
static func seat_in(body: Node3D, kind: VehicleKinds.Kind, variant: int) -> Array[MeshInstance3D]:
	var made: Array[MeshInstance3D] = []
	if seats(kind.id).is_empty():
		return made
	material() # the hour may have changed since the meshes were made
	var ranges: Array = [[0.0, NEAR_END], [NEAR_END, MID_END]]
	if kind.id in OPEN:
		ranges.append([MID_END, FAR_END])
	for lod: int in ranges.size():
		var node := MeshInstance3D.new()
		node.name = "People_%d" % lod
		node.mesh = mesh(kind, variant, lod)
		node.visibility_range_begin = ranges[lod][0]
		node.visibility_range_end = ranges[lod][1]
		# Under a roof they cast nothing that would be seen.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(node)
		made.append(node)
	return made


## Where the heads go, in metres at head height: to the right, back, and up. The body's springs say:
## a body rolled to the right has bodies that went on further still, a dipped nose has heads thrown
## forward, and a body tossed by the road leaves them behind.
static func sway(springs: BodySprings) -> Vector4:
	var road: float = (springs.wheels[0] + springs.wheels[1] + springs.wheels[2] + springs.wheels[3]) * 0.25
	return Vector4(clampf(-springs.pose.y * 1.1, -0.06, 0.06), clampf(springs.pose.x * 1.8, -0.07, 0.035),
			clampf((springs.pose.z - road) * 1.5, -0.01, 0.01) + springs.tremble.x, 0.0)
