class_name BikeSculpt
extends RefCounted
## Parts sculpted in Blender (assets/bikes/source). A part is used when its file exists for the
## look's choice; otherwise the code made shape is built. Each file holds three detail levels and
## named mount points, authored for one reference bike and fitted here to the layout in hand.

const DIR: String = "res://assets/bikes/parts/"
## The layout every part is authored for; kit.py holds the same numbers.
const REF_RAKE: float = 27.0
const REF_FRONT_RADIUS: float = 0.34
const REF_REAR_RADIUS: float = 0.33
const REF_CYLINDER: float = 0.315 ## room the cylinder has above the crank case
const CYLINDER_BASE: float = 0.07
## Beadwork on the bodywork: 5 mm beads, fifteen rows. kit.py lays 1.6 m along and 0.26 m across.
const BEADS: float = 320.0
const BAND_HEIGHT: float = 0.075 / 0.26
## Fitted meshes kept for bikes that share a layout.
const FIT_LIMIT: int = 96

static var _files: Dictionary[String, Dictionary] = {}
static var _fitted: Dictionary[String, Array] = {}


## The sculpted part for a slot of this look, or "" when the code made one applies.
static func pick(slot: StringName, look: BikeLook) -> String:
	var part: String = ""
	match slot:
		&"tank":
			part = _in_line("tank_" + look.tank, look)
		&"tail":
			# Shaped to run on from the sculpted side panels, so only with a sculpted tank.
			if pick(&"tank", look).is_empty():
				return ""
			if look.front_fender == "low" or look.front_fender == "beak":
				part = "tail_" + look.front_fender
			elif look.tank == "rally":
				part = "tail_rally"
			elif look.tank == "none":
				part = "tail_trials"
			else:
				part = _in_line("tail_" + look.front_fender, look) if look.tank == "slim" else "tail_" + look.front_fender
		&"seat":
			part = "seat_" + look.seat
		&"front_fender":
			part = "front_fender_" + look.front_fender
		&"headlight":
			part = "headlight_" + look.headlight
		&"screen":
			part = "screen_" + look.wind
		&"panniers":
			part = "luggage_" + look.luggage
		&"engine":
			part = BikeMechanicals.engine_part(look)
		&"guards":
			if look.wind == "hand_guards" or look.wind == "rally_screen" or look.protection == "full":
				part = "wind_hand_guards"
	if part.is_empty() or not ResourceLoader.exists(DIR + part + ".glb"):
		return ""
	return part


## The body line's own version of a part, or the plain one.
static func _in_line(part: String, look: BikeLook) -> String:
	var own: String = part + "_" + look.body_line
	return own if look.body_line != "modern" and ResourceLoader.exists(DIR + own + ".glb") else part


static func has_mount(part: String, name: String) -> bool:
	return (_load(part)["mounts"] as Dictionary).has(name)


## Where a mount point of the part ends up on this layout.
static func mount(part: String, name: String, at: BikeLayout) -> Vector3:
	var mounts: Dictionary = _load(part)["mounts"]
	return _fit_point(part, mounts, mounts[name], at)


## Bounds on this layout of a part's surfaces of one material; empty when it has none. With a side,
## only what lies more than a hand's width out to that side.
static func material_box(part: String, material: String, at: BikeLayout, side: float = 0.0) -> AABB:
	var box := AABB()
	var first: bool = true
	for surface: Dictionary in _fit(part, 0, at):
		if surface["material"] != material:
			continue
		for p: Vector3 in surface["verts"]:
			if side != 0.0 and p.x * side < 0.06:
				continue
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box


## A point given relative to the reference engine, moved the way the engine part is.
static func engine_point(at: BikeLayout, rel: Vector3) -> Vector3:
	var k: float = _cylinder_stretch(at)
	if rel.y > CYLINDER_BASE:
		rel.y = CYLINDER_BASE + (rel.y - CYLINDER_BASE) * k
	return at.engine_centre + rel * at.engine_scale


## swap renames materials, for parts that come in more than one finish.
static func add(kit: MeshKit, part: String, at: BikeLayout, swap: Dictionary = {}) -> void:
	for surface: Dictionary in _fit(part, kit.detail, at):
		if swap.has(surface["material"]):
			surface = surface.duplicate()
			surface["material"] = swap[surface["material"]]
		kit.sculpted(surface)


## A part authored along +Z (mounts from, end and rim) laid from one point to another and made this
## thick. Used for silencers.
static func add_along(kit: MeshKit, part: String, from: Vector3, to: Vector3, radius: float) -> void:
	var key: String = "%s %d %v %v %.4f" % [part, kit.detail, from, to, radius]
	if _fitted.has(key):
		for surface: Dictionary in _fitted[key]:
			kit.sculpted(surface)
		return
	var out: Array = []
	var file: Dictionary = _load(part)
	var mounts: Dictionary = file["mounts"]
	var wide: float = radius / (mounts["rim"] as Vector3).x
	var z: Vector3 = (to - from).normalized()
	var x: Vector3 = Vector3.UP.cross(z).normalized()
	var basis := Basis(x * wide, z.cross(x) * wide, z * (from.distance_to(to) / (mounts["end"] as Vector3).z))
	var turn: Basis = basis.inverse().transposed()
	for source: Dictionary in file["lods"][kit.detail]:
		var arrays: Array = source["arrays"]
		var verts: PackedVector3Array = Transform3D(basis, from) * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
		for i: int in normals.size():
			normals[i] = (turn * normals[i]).normalized()
		var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
		if tangents != null:
			tangents = (tangents as PackedFloat32Array).duplicate()
			for i: int in range(0, tangents.size(), 4):
				var t: Vector3 = (basis * Vector3(tangents[i], tangents[i + 1], tangents[i + 2])).normalized()
				tangents[i] = t.x
				tangents[i + 1] = t.y
				tangents[i + 2] = t.z
		out.append({"material": source["material"], "verts": verts, "normals": normals, "tangents": tangents,
			"uv": arrays[Mesh.ARRAY_TEX_UV], "uv2": arrays[Mesh.ARRAY_TEX_UV2], "index": arrays[Mesh.ARRAY_INDEX],
			"bake": file["bake"] if kit.detail == 0 else ""})
		kit.sculpted(out[out.size() - 1])
	if _fitted.size() >= FIT_LIMIT:
		_fitted.clear()
	_fitted[key] = out


static func _cylinder_stretch(at: BikeLayout) -> float:
	return clampf(at.seat_height - 0.14 - (at.engine_centre.y + CYLINDER_BASE), 0.2, 0.34) / REF_CYLINDER


## Reads a part once: its surfaces per detail level and its mount points.
static func _load(part: String) -> Dictionary:
	if _files.has(part):
		return _files[part]
	var scene: Node = (load(DIR + part + ".glb") as PackedScene).instantiate()
	var lods: Array = [[], [], []]
	var mounts: Dictionary[String, Vector3] = {}
	for child: Node in scene.find_children("*", "Node3D", true, false):
		var node := child as Node3D
		if String(node.name).begins_with("mount_"):
			mounts[String(node.name).trim_prefix("mount_")] = node.position
		elif node is MeshInstance3D and String(node.name).begins_with("lod"):
			var level: int = String(node.name).substr(3).to_int()
			var mesh: Mesh = (node as MeshInstance3D).mesh
			for s: int in mesh.get_surface_count():
				var arrays: Array = mesh.surface_get_arrays(s)
				lods[level].append({"material": mesh.surface_get_material(s).resource_name, "arrays": arrays})
	scene.free()
	var bake: String = DIR + part + "_bake.png"
	_files[part] = {"lods": lods, "mounts": mounts, "bake": bake if ResourceLoader.exists(bake) else ""}
	return _files[part]


static func _fit(part: String, level: int, at: BikeLayout) -> Array:
	var key: String = "%s %d %s" % [part, level, at.key]
	if _fitted.has(key):
		return _fitted[key]
	var file: Dictionary = _load(part)
	var mounts: Dictionary = file["mounts"]
	var out: Array = []
	for source: Dictionary in file["lods"][level]:
		var arrays: Array = source["arrays"]
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
		_warp(part, mounts, verts, normals, at)
		var surface: Dictionary = {"material": source["material"], "verts": verts, "normals": normals,
			"tangents": arrays[Mesh.ARRAY_TANGENT], "uv": arrays[Mesh.ARRAY_TEX_UV], "uv2": arrays[Mesh.ARRAY_TEX_UV2],
			"index": arrays[Mesh.ARRAY_INDEX], "bake": file["bake"] if level == 0 else ""}
		out.append(surface)
	if _fitted.size() >= FIT_LIMIT:
		_fitted.clear()
	_fitted[key] = out
	return out


static func _is_body(part: String) -> bool:
	return part.begins_with("tank_") or part.begins_with("tail_") or part.begins_with("seat_")


static func _fit_point(part: String, mounts: Dictionary, point: Vector3, at: BikeLayout) -> Vector3:
	var verts := PackedVector3Array([point])
	var normals := PackedVector3Array([Vector3.UP])
	_warp(part, mounts, verts, normals, at)
	return verts[0]


static func _warp(part: String, mounts: Dictionary, verts: PackedVector3Array, normals: PackedVector3Array,
		at: BikeLayout) -> void:
	var count: int = verts.size()
	if mounts.has("frontaxle") or mounts.has("rearaxle"):
		# Guards that hug a wheel grow with it.
		var front: bool = mounts.has("frontaxle")
		var from: Vector3 = mounts["frontaxle" if front else "rearaxle"]
		var to: Vector3 = at.front_axle if front else at.rear_axle
		var k: float = ((at.front_radius if front else at.rear_radius) + 0.05) / ((REF_FRONT_RADIUS if front else REF_REAR_RADIUS) + 0.05)
		for i: int in count:
			var d: Vector3 = verts[i] - from
			verts[i] = to + Vector3(d.x, d.y * k, d.z * k)
	elif mounts.has("luggage"):
		var from: Vector3 = mounts["luggage"]
		var to := Vector3(0, at.seat_height, at.rear_axle.z)
		for i: int in count:
			verts[i] += to - from
	elif mounts.has("steer"):
		# Lamps and screens keep their place against the fork, and lean with it.
		var from: Vector3 = mounts["steer"]
		var to: Vector3 = at.fork_point(at.head_top_y)
		var lean := Basis(Vector3.RIGHT, at.rake - deg_to_rad(REF_RAKE))
		for i: int in count:
			verts[i] = to + lean * (verts[i] - from)
			normals[i] = lean * normals[i]
	elif _is_body(part):
		# Stretched piece by piece between the steering head, seat nose, pivot and rear axle.
		var from := PackedFloat32Array()
		for name: String in ["head", "seat_front", "pivot", "axle"]:
			from.append((mounts[name] as Vector3).z)
		var to := PackedFloat32Array([at.steer_point(at.seat_height).z, at.seat_front_z, at.pivot.z, at.rear_axle.z])
		var target: float = at.seat_height
		if part.begins_with("tail_"):
			target = maxf(at.seat_height, at.rear_radius * 2.0 + 0.14)
		var lift: float = target - (mounts["seat"] as Vector3).y
		# A part with a "ramp" mount starts level with the saddle and only climbs towards the axle.
		var climb: float = 0.0
		if mounts.has("ramp"):
			climb = target - at.seat_height
			lift -= climb
		var slope := PackedFloat32Array()
		for i: int in 3:
			slope.append((to[i + 1] - to[i]) / (from[i + 1] - from[i]))
		for i: int in count:
			var v: Vector3 = verts[i]
			var z: float = v.z
			var stretch: float = 1.0
			if z <= from[0]:
				z += to[0] - from[0]
			elif z >= from[3]:
				z += to[3] - from[3]
			else:
				var k: int = 0 if z < from[1] else 1 if z < from[2] else 2
				stretch = slope[k]
				z = to[k] + (z - from[k]) * stretch
			verts[i] = Vector3(v.x, v.y + lift + climb * smoothstep(to[2], to[3], z), z)
			if stretch != 1.0:
				var n: Vector3 = normals[i]
				normals[i] = Vector3(n.x, n.y, n.z / stretch).normalized()
	elif part.begins_with("front_fender_"):
		var from: Vector3 = mounts["fender"]
		var y: float = at.clamp_bottom_y - 0.02
		var to := Vector3(0, y, at.fork_point(y).z)
		var k: float = clampf(at.front_radius / REF_FRONT_RADIUS, 0.85, 1.1)
		for i: int in count:
			var d: Vector3 = verts[i] - from
			verts[i] = to + Vector3(d.x, d.y, d.z * k)
			var n: Vector3 = normals[i]
			normals[i] = Vector3(n.x, n.y, n.z / k).normalized()
	elif part.begins_with("wind_"):
		var move: Vector3 = at.grip - (mounts["grip"] as Vector3)
		for i: int in count:
			var v: Vector3 = verts[i]
			verts[i] = Vector3(v.x + signf(v.x) * move.x, v.y + move.y, v.z + move.z)
	elif part == "frame_pivot":
		var move: Vector3 = at.pivot - (mounts["pivot"] as Vector3)
		for i: int in count:
			verts[i] += move
	elif part.begins_with("engine_"):
		var from: Vector3 = mounts["engine"]
		var s: float = at.engine_scale
		var k: float = _cylinder_stretch(at)
		if part != "engine_single" and part != "engine_electric":
			# The others keep their own proportions, squashed only where the tank would be in the way.
			var height: float = (mounts["top"] as Vector3).y - from.y - CYLINDER_BASE
			k = clampf((at.seat_height - 0.09 - at.engine_centre.y - CYLINDER_BASE * s) / (height * s), 0.7, 1.0)
		for i: int in count:
			var d: Vector3 = verts[i] - from
			if d.y > CYLINDER_BASE:
				d.y = CYLINDER_BASE + (d.y - CYLINDER_BASE) * k
				var n: Vector3 = normals[i]
				normals[i] = Vector3(n.x, n.y / k, n.z).normalized()
			verts[i] = at.engine_centre + d * s
