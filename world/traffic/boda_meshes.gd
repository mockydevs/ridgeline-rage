class_name BodaMeshes
extends RefCounted
## What a boda boda looks like: the game's own small bike and rider figures, posed once, thinned and
## painted by vertex into a few shared meshes. Nothing here is a skeleton at run time.
##
## A look has a "Body" (bike, people and load, with the lamps in it) and two wheels for close by, and
## one mesh of everything for far off. Lamps are lit by the instance parameter "lamps":
## (head, tail or brake, left, right).

enum State { RIDING, WAITING, EMPTY, FALLEN_BIKE, FALLEN_PEOPLE }

const VARIANTS: int = 8
const MODEL: StringName = &"tumaini_150"
## Triangles close by for the parts that are simplified: the bike's own sculpted parts, and a
## rider's suit. With a passenger it all comes to about 27,000.
const NEAR_BIKE: int = 7000
const NEAR_WHEEL: int = 2300
const NEAR_SUIT: int = 4100
const FAR_BIKE: int = 520 ## triangles at most far off, for each part
const FAR_RIDER: int = 420
const FAR_PASSENGER: int = 380
const WORN: String = "worn"
const PASSENGER_BACK: float = 0.36 ## m behind the rider
const SHADER: String = """
shader_type spatial;
render_mode cull_back;

instance uniform vec4 lamps = vec4(0.0);

void fragment() {
	// UV2: which lamp (0 none, 1 head, 2 tail, 3 left, 4 right) and how rough.
	int lamp = int(UV2.x + 0.5);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV2.y;
	SPECULAR = 0.4;
	float lit = lamp == 1 ? lamps.x : (lamp == 2 ? lamps.y : (lamp == 3 ? lamps.z : (lamp == 4 ? lamps.w : 0.0)));
	if (lamp > 0) {
		EMISSION = COLOR.rgb * lit;
	}
}
"""
## Everyday clothes: shirt or jacket, trousers, shoes, helmet, vest (alpha 0: none).
const DRIVERS: Array[Array] = [
	[Color(0.16, 0.22, 0.36), Color(0.14, 0.14, 0.15), Color(0.09, 0.07, 0.06), Color(0.72, 0.10, 0.08), Color(0.80, 0.86, 0.10)],
	[Color(0.34, 0.30, 0.24), Color(0.20, 0.25, 0.38), Color(0.22, 0.14, 0.09), Color(0.10, 0.12, 0.14), Color(0.95, 0.45, 0.05)],
	[Color(0.45, 0.10, 0.10), Color(0.13, 0.13, 0.14), Color(0.07, 0.07, 0.07), Color(0.86, 0.86, 0.82), Color(0.80, 0.86, 0.10)],
	[Color(0.12, 0.30, 0.20), Color(0.30, 0.25, 0.18), Color(0.11, 0.09, 0.08), Color(0.10, 0.20, 0.50), Color(0, 0, 0, 0)],
]
const PASSENGERS: Array[Array] = [
	[Color(0.62, 0.50, 0.12), Color(0.18, 0.22, 0.34), Color(0.15, 0.10, 0.07)],
	[Color(0.50, 0.14, 0.30), Color(0.12, 0.12, 0.16), Color(0.10, 0.07, 0.06)],
	[Color(0.72, 0.72, 0.70), Color(0.24, 0.22, 0.20), Color(0.08, 0.08, 0.08)],
]
## variant: who and what rides. driver: which clothes, helmet. passenger: clothes or -1, helmet, body.
const WHO: Array[Dictionary] = [
	{"driver": 0, "helmet": true, "passenger": 0, "too": true, "body": "man", "load": ""},
	{"driver": 1, "helmet": true, "passenger": -1, "too": false, "body": "man", "load": ""},
	{"driver": 2, "helmet": true, "passenger": 1, "too": false, "body": "woman", "load": ""},
	{"driver": 3, "helmet": true, "passenger": -1, "too": false, "body": "man", "load": "crate"},
	{"driver": 1, "helmet": true, "passenger": 2, "too": true, "body": "woman", "load": ""},
	{"driver": 0, "helmet": true, "passenger": -1, "too": false, "body": "man", "load": "jerrycans"},
	{"driver": 2, "helmet": false, "passenger": -1, "too": false, "body": "man", "load": "sack"},
	{"driver": 3, "helmet": false, "passenger": 0, "too": true, "body": "man", "load": ""},
]
const TANKS: Array[Color] = [Color(0.45, 0.04, 0.06), Color(0.05, 0.14, 0.34), Color(0.06, 0.06, 0.07), Color(0.08, 0.24, 0.12)]
const SKINS: Array[Color] = [Color(0.30, 0.205, 0.155), Color(0.43, 0.30, 0.22), Color(0.21, 0.145, 0.115)]
## Heights and half width on the standing figure where its clothes change colour.
const SHOE_TOP: float = 0.17
const WAIST: float = 1.03
const VEST_LOW: float = 1.1
const VEST_HIGH: float = 1.46
const VEST_HALF: float = 0.19
## Three wide, five high.
const GLYPHS: Dictionary = {"K": "101101110101101", "R": "110101110101101", "0": "111101101101111",
		"4": "101101111001001", "B": "110101110101110"}

static var _material: ShaderMaterial
static var _looks: Dictionary = {} # variant * 8 + state -> {name: ArrayMesh}
static var _people: Dictionary = {} # pose key -> Soup of slot names
static var _far: Dictionary = {} # pose -> Soup: far off, who it is makes no difference
static var _task: int = -1 ## the worker baking the looks, -1 before there is one
static var _enough: bool = false ## tells the worker to stop after the look it is making
static var _thinned: Dictionary = {} # mesh and part -> simplified indices: the same in every pose
static var _bike: Dictionary = {} # "body", "front", "rear", "far" -> Soup, and where things are
const UPRIGHT: Array[State] = [State.RIDING, State.WAITING, State.EMPTY]
const AMBER: String = "#e66603" ## the bike's indicator lenses
const PLATE: String = "#e6e6db" ## its number plate


## Loose triangles with what each corner is made of.
class Soup extends RefCounted:
	var points := PackedVector3Array() ## three to a triangle
	var normals := PackedVector3Array()
	var tags := PackedStringArray() ## one to a triangle: what it is painted as

	func add(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, tag: String) -> void:
		points.append_array([a, b, c])
		normals.append_array([na, nb, nc])
		tags.append(tag)

	func count() -> int:
		return tags.size()

	## The same shape with no more than `most` triangles: corners in one small cube become one. Each
	## pass works on what the last one left, so only the first is over everything.
	func thinned(most: int) -> Soup:
		var result: Soup = self
		var cell: float = 0.022 * sqrt(float(count()) / maxf(most * 4.0, 1.0))
		while result.count() > most:
			result = result._clustered(cell)
			cell *= 1.3
		return result

	func _clustered(cell: float) -> Soup:
		var keys: Array[Vector3i] = []
		var sums: Dictionary = {} # cube -> [sum of points, sum of normals, count]
		for i: int in points.size():
			var key := Vector3i((points[i] / cell).floor())
			keys.append(key)
			var entry: Array = sums.get(key, [Vector3.ZERO, Vector3.ZERO, 0])
			entry[0] += points[i]
			entry[1] += normals[i]
			entry[2] += 1
			sums[key] = entry
		var out := Soup.new()
		var made: Dictionary = {}
		for t: int in tags.size():
			var a: Vector3i = keys[t * 3]
			var b: Vector3i = keys[t * 3 + 1]
			var c: Vector3i = keys[t * 3 + 2]
			if a == b or b == c or a == c:
				continue
			# One of each three corners, whichever way they were listed.
			var listed: Array = [a, b, c]
			listed.sort()
			if made.has(listed):
				continue
			made[listed] = true
			var p: PackedVector3Array = []
			var n: PackedVector3Array = []
			for key: Vector3i in [a, b, c]:
				var entry: Array = sums[key]
				p.append((entry[0] as Vector3) / float(entry[2]))
				n.append((entry[1] as Vector3).normalized())
			out.add(p[0], p[1], p[2], n[0], n[1], n[2], tags[t])
		return out


static func material() -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
	return _material


## Makes the upright looks while the map loads, so that none has to be made while somebody is
## riding. A fallen one is made when somebody is knocked over.
static func warm() -> void:
	for variant: int in VARIANTS:
		for state: State in UPRIGHT:
			if _enough:
				return
			look(variant, state)


## Bakes the looks on a worker while the ride goes on: it takes several seconds. The bike itself is
## taken apart here first, since that shares the player's bike materials. Until it is done, nothing
## else may ask for a look: see `baking`.
static func warm_apart() -> void:
	if _task < 0 and not _warmed():
		_enough = false
		material()
		_bike_parts()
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


## The meshes of one variant in one state. Near: "Body", "Wheel_F", "Wheel_R"; far: "Far".
## "wheels": where the two axles are.
static func look(variant: int, state: State) -> Dictionary:
	var key: int = variant * 8 + state
	if _looks.has(key):
		return _looks[key]
	var who: Dictionary = WHO[variant % VARIANTS]
	var bike: Dictionary = _bike_parts()
	var near := Soup.new()
	var far := Soup.new()
	var has_bike: bool = state != State.FALLEN_PEOPLE
	if has_bike:
		_append(near, bike["body"], Vector3.ZERO)
		_append(far, bike["far"], Vector3.ZERO)
		var extras := Soup.new()
		var seen := Soup.new()
		_lamps(seen, bike, true)
		_lamps(extras, bike, false)
		_plate(extras, bike["body"])
		if state == State.RIDING or state == State.FALLEN_BIKE:
			_load(extras, who["load"], bike["seat"])
		if state == State.WAITING or state == State.EMPTY:
			_stand(extras)
		_append(near, extras, Vector3.ZERO)
		_append(far, seen, Vector3.ZERO)
		if state == State.RIDING or state == State.FALLEN_BIKE:
			var goods := Soup.new()
			_load(goods, who["load"], bike["seat"])
			_append(far, goods.thinned(150), Vector3.ZERO)
	var passenger: bool = int(who["passenger"]) >= 0
	var riders: Array = [] # [pose, body, helmet, far budget, where, is the passenger]
	match state:
		State.RIDING:
			riders.append(["ride_two" if passenger else "ride", "man", who["helmet"], FAR_RIDER, Vector3.ZERO, false])
			if passenger:
				riders.append(["pillion", who["body"], who["too"], FAR_PASSENGER, Vector3.ZERO, true])
		State.WAITING:
			riders.append(["wait", "man", who["helmet"], FAR_RIDER, Vector3.ZERO, false])
		State.FALLEN_PEOPLE:
			# Sat on the verge to the left of the bike, getting their breath back.
			riders.append(["sat", "man", who["helmet"], FAR_RIDER, Vector3(-1.15, 0.0, -0.2), false])
			if passenger:
				riders.append(["sat", who["body"], who["too"], FAR_PASSENGER, Vector3(-1.2, 0.0, 0.75), true])
	for rider: Array in riders:
		var prefix: String = "p:" if rider[5] else "d:"
		var figure: Dictionary = _person(rider[0], rider[1], rider[2], rider[3])
		_append(near, figure["near"], rider[4], prefix)
		_append(far, figure["far"], rider[4], prefix)
	var made: Dictionary = {"Body": _mesh(near, variant), "Far": _mesh(far, variant)}
	if has_bike:
		made["Wheel_F"] = _mesh(bike["front"], variant)
		made["Wheel_R"] = _mesh(bike["rear"], variant)
		made["wheels"] = [bike["front_at"], bike["rear_at"]]
	_looks[key] = made
	return made


static func _append(into: Soup, from: Soup, at: Vector3, prefix: String = "") -> void:
	into.points.append_array(Transform3D(Basis.IDENTITY, at) * from.points)
	into.normals.append_array(from.normals)
	for tag: String in from.tags:
		into.tags.append(prefix + tag)


# ----- the bike -----

static func _bike_parts() -> Dictionary:
	if not _bike.is_empty():
		return _bike
	var model: BikeModel = BikeCatalog.bike(MODEL)
	var visual := BikeVisual.new()
	visual.build(model.spec, model.look)
	visual.set_detail(2)
	var rough: Dictionary = _bike_soups(visual, model.look, {})
	visual.set_detail(0)
	var fine: Dictionary = _bike_soups(visual, model.look, {"body": NEAR_BIKE, "front": NEAR_WHEEL, "rear": NEAR_WHEEL})
	_bike = {"body": fine["body"], "front": fine["front"], "rear": fine["rear"],
			"front_at": fine["front_at"], "rear_at": fine["rear_at"],
			"seat": visual.seat_transform().origin, "peg": visual.peg_transform(true).origin,
			"grip": visual.grip_transform(true).origin}
	visual.free()
	var whole := Soup.new()
	for part: String in ["body", "front", "rear"]:
		_append(whole, rough[part], rough.get(part + "_at", Vector3.ZERO))
	_bike["far"] = whole.thinned(FAR_BIKE)
	return _bike


## The bike as it now is, as "body", "front" and "rear" soups, each within its budget if it has one.
static func _bike_soups(visual: BikeVisual, colours: BikeLook, budgets: Dictionary) -> Dictionary:
	var found: Dictionary = {"body": [], "front": [], "rear": [], "front_at": Vector3.ZERO, "rear_at": Vector3.ZERO}
	for node: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var place: Transform3D = mesh.transform
		var above: Node = mesh.get_parent()
		while above != visual:
			place = (above as Node3D).transform * place
			above = above.get_parent()
		var part: String = "body"
		if mesh == visual.get(&"_front_wheel"):
			part = "front"
		elif mesh == visual.get(&"_rear_wheel"):
			part = "rear"
		if part != "body":
			found[part + "_at"] = place.origin
			place.origin = Vector3.ZERO
		for surface: int in mesh.mesh.get_surface_count():
			found[part].append([mesh.mesh, surface, place, _bike_tag(mesh.mesh.surface_get_material(surface), colours)])
	var made: Dictionary = {"front_at": found["front_at"], "rear_at": found["rear_at"]}
	for part: String in ["body", "front", "rear"]:
		var total: int = 0
		for entry: Array in found[part]:
			total += _surface_triangles(entry[0], entry[1])
		var share: float = minf(1.0, float(budgets.get(part, total)) / maxf(total, 1.0))
		var soup := Soup.new()
		for entry: Array in found[part]:
			_gather(soup, entry[0], entry[1], entry[2], entry[3],  1.0 if (entry[3] as String).begins_with("lamp") else share)
		made[part] = soup
	return made


static func _surface_triangles(mesh: Mesh, surface: int) -> int:
	var arrays: Array = mesh.surface_get_arrays(surface)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if indices != null and not (indices as PackedInt32Array).is_empty():
		return (indices as PackedInt32Array).size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


## The triangles of a surface's arrays, simplified to about `share` of them by the engine's own
## simplifier, which keeps the outline. It only picks among the corners there are, so bone weights
## stay with them.
static func _indices(arrays: Array, share: float) -> PackedInt32Array:
	var full := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		full = arrays[Mesh.ARRAY_INDEX]
	if full.is_empty():
		full.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		for i: int in full.size():
			full[i] = i
	# Small things, such as a lever or a lamp, are left whole.
	if share >= 0.99 or full.size() < 900:
		return full
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 60.0, [])
	var best: PackedInt32Array = full
	for level: int in importer.get_surface_lod_count(0):
		var fewer: PackedInt32Array = importer.get_surface_lod_indices(0, level)
		if fewer.size() < best.size():
			best = fewer
		if best.size() <= full.size() * share:
			break
	return best


## A bike surface's colour as a tag; the tank and panels are tagged so that they can be repainted.
static func _bike_tag(material_: Material, colours: BikeLook) -> String:
	# The bike's own lenses light up.
	if material_ == BikeMaterials.lamp():
		return "lamp1"
	if material_ == BikeMaterials.tail_lamp():
		return "lamp2"
	var colour := Color(0.12, 0.12, 0.13)
	if material_ is BaseMaterial3D:
		colour = (material_ as BaseMaterial3D).albedo_color
	elif material_ is ShaderMaterial:
		var value: Variant = (material_ as ShaderMaterial).get_shader_parameter(&"base_color")
		if value is Color:
			colour = value
	if colour.is_equal_approx(colours.primary):
		return "tank"
	return "#" + colour.to_html(false)


static func _gather(into: Soup, mesh: Mesh, surface: int, place: Transform3D, tag: String,
		share: float = 1.0) -> void:
	var arrays: Array = mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = _indices(arrays, share)
	for i: int in range(0, indices.size() - 2, 3):
		var a: int = indices[i]
		var b: int = indices[i + 1]
		var c: int = indices[i + 2]
		var pa: Vector3 = place * points[a]
		var pb: Vector3 = place * points[b]
		var pc: Vector3 = place * points[c]
		var what: String = tag
		if tag == AMBER:
			what = "lamp3" if pa.x + pb.x + pc.x < 0.0 else "lamp4"
		into.add(pa, pb, pc, (place.basis * normals[a]).normalized(), (place.basis * normals[b]).normalized(),
				(place.basis * normals[c]).normalized(), what)


# ----- people -----

## One rider in one of the poses, in bike space: {"near": Soup, "far": Soup}.
static func _person(pose_name: String, body: String, helmet: bool, far_most: int) -> Dictionary:
	var key: String = "%s_%s_%s_%d" % [pose_name, body, helmet, far_most]
	if _people.has(key):
		return _people[key]
	var bike: Dictionary = _bike_parts()
	var model := (load(RiderFigure.MODELS[body]) as PackedScene).instantiate() as Node3D
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var to_figure: Transform3D = skeleton.transform
	var above: Node = skeleton.get_parent()
	while above != null and above is Node3D:
		to_figure = (above as Node3D).transform * to_figure
		above = above.get_parent()
	# A model made facing +Z is turned round.
	var foot: int = skeleton.find_bone("LeftFoot")
	var toes: int = skeleton.find_bone("LeftToes")
	if toes >= 0 and (to_figure * skeleton.get_bone_global_rest(toes).origin).z \
			> (to_figure * skeleton.get_bone_global_rest(foot).origin).z:
		to_figure = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * to_figure
	var pose := RiderPose.new()
	pose.bind(skeleton, to_figure)

	var seat: Vector3 = bike["seat"]
	var peg: Vector3 = bike["peg"]
	var grip: Vector3 = bike["grip"]
	var mounts := RiderPose.Mounts.new()
	var intent := RiderPose.Intent.new()
	intent.upright = 1.0
	mounts.knee_width = 0.17
	for side: int in 2:
		var s: float = -1.0 if side == 0 else 1.0
		var hand := Vector3(s * grip.x, grip.y, grip.z)
		var sole := Vector3(s * peg.x, peg.y, peg.z)
		match pose_name:
			"ride_two":
				mounts.seat = seat + Vector3(0.0, 0.0, -0.1)
			"pillion":
				mounts.seat = seat + Vector3(0.0, 0.03, PASSENGER_BACK - 0.1)
				# Holding on at the rider's waist, feet on the pegs behind.
				hand = seat + Vector3(s * 0.17, 0.3, -0.04)
				sole = Vector3(s * (peg.x + 0.03), peg.y + 0.06, peg.z + PASSENGER_BACK)
				mounts.knee_width = 0.23
			"wait":
				mounts.seat = seat
				# Both feet down.
				sole = Vector3(s * 0.34, 0.03, seat.z - 0.24)
			"sat":
				mounts.seat = Vector3(0.0, 0.06, 0.0)
				sole = Vector3(s * 0.19, 0.04, -0.66)
				hand = Vector3(s * 0.2, 0.46, -0.36)
				mounts.knee_width = 0.17
			_:
				mounts.seat = seat
		mounts.grips[side] = Transform3D(Basis.IDENTITY, hand)
		mounts.pegs[side] = sole
	pose.solve(intent, mounts)
	pose.set_fingers(1.0)

	# The suit is the model's middle level thinned a little; the face is hardly seen under a helmet.
	var near := Soup.new()
	var parts: Array[String] = ["Rider_LOD1", "Head_LOD2" if helmet else "Head_LOD1"]
	if helmet:
		parts.append("Helmet_LOD1")
	var far_parts: Array[String] = []
	if not _far.has(pose_name):
		far_parts = ["Rider_LOD2", "Head_LOD2", "Helmet_LOD2"]
	var far := Soup.new()
	var head: Vector3 = pose.joint[RiderPose.HEAD]
	var scalp: Vector3 = Vector3.INF if helmet else head
	for part: String in parts:
		var mesh := model.find_child(part, true, false) as MeshInstance3D
		if mesh != null:
			var share: float = 1.0
			if part == "Rider_LOD1":
				var total: int = 0
				for surface: int in mesh.mesh.get_surface_count():
					total += _surface_triangles(mesh.mesh, surface)
				share = float(NEAR_SUIT) / total
			_skin(near, mesh, skeleton, to_figure, share, scalp)
	for part: String in far_parts:
		var mesh := model.find_child(part, true, false) as MeshInstance3D
		if mesh != null:
			_skin(far, mesh, skeleton, to_figure, 1.0, Vector3.INF)
	model.free()
	if not _far.has(pose_name):
		_far[pose_name] = far.thinned(far_most)
	var made: Dictionary = {"near": near, "far": _far[pose_name]}
	_people[key] = made
	return made


## A bone as posed, in skeleton space. Composed here: a skeleton outside the tree does not update.
static func _posed(skeleton: Skeleton3D, bone: int) -> Transform3D:
	var result: Transform3D = skeleton.get_bone_pose(bone)
	var above: int = skeleton.get_bone_parent(bone)
	while above >= 0:
		result = skeleton.get_bone_pose(above) * result
		above = skeleton.get_bone_parent(above)
	return result


## A skinned mesh as it stands in the skeleton's present pose.
static func _skin(into: Soup, node: MeshInstance3D, skeleton: Skeleton3D, to_figure: Transform3D,
		share: float, scalp: Vector3) -> void:
	var skin: Skin = node.skin
	var binds: Array[Transform3D] = []
	# A helmet is not skinned: it rides on the head bone.
	var rigid := Transform3D.IDENTITY
	if skin == null:
		var place: Transform3D = node.transform
		var above: Node = node.get_parent()
		while above != skeleton and not above is BoneAttachment3D:
			place = (above as Node3D).transform * place
			above = above.get_parent()
		if above is BoneAttachment3D:
			place = _posed(skeleton, skeleton.find_bone((above as BoneAttachment3D).bone_name)) * place
		rigid = to_figure * place
	else:
		for i: int in skin.get_bind_count():
			var bone: int = skin.get_bind_bone(i)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(i))
			binds.append(to_figure * _posed(skeleton, bone) * skin.get_bind_pose(i))
	for part: Array in _parts(node):
		var slot: String = part[0]
		var arrays: Array = part[1]
		var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var points: PackedVector3Array = rest.duplicate()
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var known: String = "%s/%s/%s/%.3f" % [skeleton.get_bone_count(), node.name, slot, share]
		known += "/%d" % (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if not _thinned.has(known):
			_thinned[known] = _indices(arrays, share)
		var indices: PackedInt32Array = _thinned[known]
		if binds.is_empty():
			for v: int in points.size():
				points[v] = rigid * points[v]
				normals[v] = (rigid.basis * normals[v]).normalized()
		elif arrays[Mesh.ARRAY_BONES] != null:
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			@warning_ignore("integer_division")
			var each: int = bones.size() / points.size()
			for v: int in points.size():
				var p := Vector3.ZERO
				var n := Vector3.ZERO
				for k: int in each:
					var weight: float = weights[v * each + k]
					if weight <= 0.0:
						continue
					var bind: Transform3D = binds[bones[v * each + k]]
					p += bind * points[v] * weight
					n += bind.basis * normals[v] * weight
				points[v] = p
				normals[v] = n.normalized()
		# Anything worn on the body is coloured by where it is on the standing figure, so that the
		# suit's armour, panels and boots become an ordinary shirt, trousers and shoes.
		var dressed: bool = slot == WORN
		for i: int in range(0, indices.size() - 2, 3):
			var t: PackedInt32Array = [indices[i], indices[i + 1], indices[i + 2]]
			if scalp == Vector3.INF or not node.name.begins_with("Head"):
				var tag_of: String = slot if not dressed else _whole(rest[t[0]], rest[t[1]], rest[t[2]])
				if not tag_of.is_empty():
					into.add(points[t[0]], points[t[1]], points[t[2]], normals[t[0]], normals[t[1]], normals[t[2]], tag_of)
					continue
			# Cut along the colour borders: pieces are lists of weights of the three corners.
			var pieces: Array = [PackedVector3Array([Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)])]
			if dressed:
				for border: Array in [[1, SHOE_TOP], [1, WAIST], [1, VEST_LOW], [1, VEST_HIGH],
						[0, -VEST_HALF], [0, VEST_HALF]]:
					pieces = _cut(pieces, rest[t[0]], rest[t[1]], rest[t[2]], border[0], border[1])
			for piece: PackedVector3Array in pieces:
				var tag: String = slot
				if dressed:
					var middle := Vector3.ZERO
					for w: Vector3 in piece:
						middle += (rest[t[0]] * w.x + rest[t[1]] * w.y + rest[t[2]] * w.z) / piece.size()
					tag = _worn_at(middle)
				for k: int in range(1, piece.size() - 1):
					var p: PackedVector3Array = []
					var n: PackedVector3Array = []
					for w: Vector3 in [piece[0], piece[k], piece[k + 1]]:
						p.append(points[t[0]] * w.x + points[t[1]] * w.y + points[t[2]] * w.z)
						n.append((normals[t[0]] * w.x + normals[t[1]] * w.y + normals[t[2]] * w.z).normalized())
					var painted: String = tag
					# A bare head has short hair over the top and the back.
					if scalp != Vector3.INF and slot == "skin" and node.name.begins_with("Head"):
						var m: Vector3 = (p[0] + p[1] + p[2]) / 3.0
						if m.y > scalp.y + 0.11 or (m.z > scalp.z + 0.02 and m.y > scalp.y + 0.03):
							painted = "hair"
					into.add(p[0], p[1], p[2], n[0], n[1], n[2], painted)


## [name, arrays] for each thing to be painted alike. Everything worn on the body is coloured by
## place, so it is joined into one: simplified apart, the elbows and the like came away as holes.
static func _parts(node: MeshInstance3D) -> Array:
	var found: Array = []
	var worn: Array = []
	for surface: int in node.mesh.get_surface_count():
		var material_: Material = node.mesh.surface_get_material(surface)
		var slot: String = material_.resource_name if material_ != null else "hair"
		var arrays: Array = node.mesh.surface_get_arrays(surface)
		if not node.name.begins_with("Rider") or slot not in ["jersey", "jersey_accent", "armour", "trousers",
				"trousers_accent", "boots", "rubber", "metal", "number_panel"]:
			found.append([slot, arrays])
			continue
		if worn.is_empty():
			worn = arrays
			continue
		var before: int = (worn[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var indices: PackedInt32Array = worn[Mesh.ARRAY_INDEX]
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(before + i)
		worn[Mesh.ARRAY_INDEX] = indices
		for channel: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_TEX_UV,
				Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if worn[channel] != null and arrays[channel] != null:
				var joined: Variant = worn[channel]
				joined.append_array(arrays[channel])
				worn[channel] = joined
	if not worn.is_empty():
		found.append([WORN, worn])
	return found


## What is worn at a place on the standing figure.
static func _worn_at(at: Vector3) -> String:
	if at.y < SHOE_TOP:
		return "boots"
	if at.y < WAIST:
		return "trousers"
	if at.y > VEST_LOW and at.y < VEST_HIGH and absf(at.x) < VEST_HALF:
		return "vest"
	return "jersey"


## What a whole triangle is, or "" if a border crosses it.
static func _whole(a: Vector3, b: Vector3, c: Vector3) -> String:
	var low: Vector3 = a.min(b).min(c)
	var high: Vector3 = a.max(b).max(c)
	for y: float in [SHOE_TOP, WAIST, VEST_LOW, VEST_HIGH]:
		if low.y < y and high.y > y:
			return ""
	if (low.x < VEST_HALF and high.x > VEST_HALF) or (low.x < -VEST_HALF and high.x > -VEST_HALF):
		return ""
	return _worn_at((a + b + c) / 3.0)


## Each convex piece of a triangle divided where a coordinate of the standing figure crosses a value.
static func _cut(pieces: Array, a: Vector3, b: Vector3, c: Vector3, axis: int, at: float) -> Array:
	var out: Array = []
	var lowest: float = minf(a[axis], minf(b[axis], c[axis]))
	var highest: float = maxf(a[axis], maxf(b[axis], c[axis]))
	if at <= lowest or at >= highest:
		return pieces
	for piece: PackedVector3Array in pieces:
		var below := PackedVector3Array()
		var above := PackedVector3Array()
		for i: int in piece.size():
			var p: Vector3 = piece[i]
			var q: Vector3 = piece[(i + 1) % piece.size()]
			var dp: float = a[axis] * p.x + b[axis] * p.y + c[axis] * p.z - at
			var dq: float = a[axis] * q.x + b[axis] * q.y + c[axis] * q.z - at
			if dp <= 0.0:
				below.append(p)
			if dp >= 0.0:
				above.append(p)
			if dp * dq < 0.0:
				var cross: Vector3 = p.lerp(q, dp / (dp - dq))
				below.append(cross)
				above.append(cross)
		for side: PackedVector3Array in [below, above]:
			if side.size() >= 3:
				out.append(side)
	return out


# ----- lamps, loads and the stand -----

static func _box(into: Soup, size: Vector3, at: Vector3, tag: String, turn: Basis = Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	_gather(into, box, 0, Transform3D(turn, at), tag)


## A box with rounded edges and corners.
static func _rounded(into: Soup, size: Vector3, at: Vector3, radius: float, tag: String,
		turn: Basis = Basis.IDENTITY, round_: int = 12) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = round_
	@warning_ignore("integer_division")
	ball.rings = maxi(1, round_ / 2 - 1)
	var arrays: Array = ball.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var flat: Vector3 = (size * 0.5 - Vector3.ONE * radius).max(Vector3.ZERO)
	var points := PackedVector3Array()
	var out := PackedVector3Array()
	for n: Vector3 in normals:
		var corner := Vector3(signf(snappedf(n.x, 0.001)), signf(snappedf(n.y, 0.001)), signf(snappedf(n.z, 0.001)))
		points.append(at + turn * (corner * flat + n * radius))
		out.append(turn * n)
	for i: int in range(0, indices.size() - 2, 3):
		var a: int = indices[i]
		var b: int = indices[i + 1]
		var c: int = indices[i + 2]
		if points[a].is_equal_approx(points[b]) or points[b].is_equal_approx(points[c]) or points[a].is_equal_approx(points[c]):
			continue
		into.add(points[a], points[b], points[c], out[a], out[b], out[c], tag)


## Front indicators (the bike has its own at the back) and, far off, lamps big enough to see.
static func _lamps(into: Soup, bike: Dictionary, far: bool) -> void:
	var front: Vector3 = bike["front_at"]
	var rear: Vector3 = bike["rear_at"]
	var seat: Vector3 = bike["seat"]
	var head := Vector3(0.0, seat.y + 0.08, front.z + 0.17)
	var size: float = 0.1 if far else 0.055
	for side: float in [-1.0, 1.0]:
		var tag: String = "lamp3" if side < 0.0 else "lamp4"
		_rounded(into, Vector3(size * 1.3, size, size), head + Vector3(side * 0.16, 0.0, 0.0), size * 0.45, tag, Basis.IDENTITY, 6 if far else 14)
		_box(into, Vector3(0.09, 0.015, 0.015), head + Vector3(side * 0.09, 0.0, 0.0), "#141416")
		if far:
			_rounded(into, Vector3(0.13, 0.1, 0.1), Vector3(side * 0.13, seat.y - 0.12, rear.z + 0.2), 0.045, tag, Basis.IDENTITY, 6)
	if far:
		_rounded(into, Vector3(0.12, 0.09, 0.07), Vector3(0.0, seat.y - 0.09, rear.z + 0.2), 0.03, "lamp2", Basis.IDENTITY, 6)


## Yellow, black edged, with the invented registration the other vehicles carry.
static func _plate(into: Soup, body: Soup) -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	for t: int in body.count():
		if body.tags[t] != PLATE:
			continue
		for k: int in 3:
			low = low.min(body.points[t * 3 + k])
			high = high.max(body.points[t * 3 + k])
	if low == Vector3.INF:
		return
	var tilt := Basis(Vector3.RIGHT, -0.22)
	var centre: Vector3 = (low + high) * 0.5 + tilt.z * 0.006
	var wide: float = high.x - low.x
	for edge: float in [-1.0, 1.0]:
		_box(into, Vector3(wide, 0.005, 0.002), centre + tilt.y * edge * 0.039, "#111113", tilt)
		_box(into, Vector3(0.005, 0.083, 0.002), centre + tilt.x * edge * (wide * 0.5 - 0.004), "#111113", tilt)
	var lines: Array[String] = ["KRR", "004B"]
	for row: int in 2:
		var text: String = lines[row]
		for i: int in text.length():
			var glyph: String = GLYPHS[text[i]]
			var at: Vector3 = centre + tilt.x * ((i - (text.length() - 1) * 0.5) * 0.022) + tilt.y * (0.017 - 0.034 * row)
			for cell: int in 15:
				if glyph[cell] == "1":
					_box(into, Vector3(0.0054, 0.0052, 0.002),
							at + tilt.x * ((cell % 3 - 1) * 0.0054) + tilt.y * ((2 - cell / 3) * 0.0052), "#111113", tilt)


static func _load(into: Soup, what: String, seat: Vector3) -> void:
	var rack: Vector3 = seat + Vector3(0.0, 0.04, 0.46)
	var strap := "#1c1c1f"
	match what:
		"crate":
			_rounded(into, Vector3(0.46, 0.04, 0.34), rack + Vector3(0, 0.02, 0), 0.012, "#6b4a26")
			for y: float in [0.11, 0.2, 0.29]:
				for z: float in [-0.165, 0.165]:
					_rounded(into, Vector3(0.46, 0.055, 0.02), rack + Vector3(0, y, z), 0.008, "#8a6434")
				for x: float in [-0.225, 0.225]:
					_rounded(into, Vector3(0.02, 0.055, 0.32), rack + Vector3(x, y, 0), 0.008, "#8a6434")
			for x: float in [-0.12, 0.0, 0.12]:
				for z: float in [-0.07, 0.07]:
					_rounded(into, Vector3(0.12, 0.13, 0.13), rack + Vector3(x, 0.14, z), 0.06, "#4f6a22")
			_box(into, Vector3(0.49, 0.012, 0.035), rack + Vector3(0, 0.325, 0), strap)
		"jerrycans":
			var yellow: String = "#d9a812"
			var cans: Array[Vector3] = [rack + Vector3(-0.29, -0.15, 0.0), rack + Vector3(0.29, -0.15, 0.0),
					rack + Vector3(0.0, 0.215, 0.04)]
			for n: int in cans.size():
				var at: Vector3 = cans[n]
				var size := Vector3(0.16, 0.34, 0.27) if n < 2 else Vector3(0.27, 0.34, 0.16)
				var along := Vector3(0, 0, 1) if n < 2 else Vector3(1, 0, 0)
				_rounded(into, size, at, 0.05, yellow)
				# The handle, the spout with its cap, and the strap round it.
				for end: float in [-0.055, 0.035]:
					_rounded(into, Vector3(0.03, 0.05, 0.03), at + along * end + Vector3(0, 0.185, 0), 0.012, yellow)
				_rounded(into, Vector3(0.03, 0.028, 0.03) + along * 0.11, at + along * -0.01 + Vector3(0, 0.215, 0), 0.012, yellow)
				_rounded(into, Vector3(0.05, 0.04, 0.05), at + along * 0.095 + Vector3(0, 0.183, 0), 0.015, "#22242a")
				_rounded(into, size + Vector3(0.008, 0.008, 0.008) - size * along.abs() + along.abs() * 0.035,
						at + along * -0.07, 0.008, strap)
			_box(into, Vector3(0.6, 0.012, 0.035), rack + Vector3(0, 0.022, -0.06), strap)
		"sack":
			_rounded(into, Vector3(0.52, 0.22, 0.38), rack + Vector3(0, 0.11, 0), 0.09, "#b5a27a")
			_rounded(into, Vector3(0.42, 0.16, 0.3), rack + Vector3(0.02, 0.26, 0.01), 0.075, "#b5a27a",
					Basis(Vector3.UP, 0.12))
			_box(into, Vector3(0.04, 0.012, 0.4), rack + Vector3(-0.12, 0.345, 0), strap)
			_box(into, Vector3(0.04, 0.012, 0.4), rack + Vector3(0.12, 0.345, 0), strap)


## A centre stand holding the bike up.
static func _stand(into: Soup) -> void:
	for side: float in [-1.0, 1.0]:
		_box(into, Vector3(0.03, 0.36, 0.03), Vector3(side * 0.13, 0.17, 0.12), "#17181a",
				Basis(Vector3.BACK, side * 0.25))
		_box(into, Vector3(0.07, 0.015, 0.05), Vector3(side * 0.175, 0.008, 0.12), "#17181a")


# ----- painting -----

static func _paint(tag: String, variant: int) -> Array:
	var who: Dictionary = WHO[variant % VARIANTS]
	var lamp: int = 0
	var rough: float = 0.7
	if tag == PLATE:
		return [Color(0.93, 0.72, 0.05), 0, 0.35]
	if tag.begins_with("#"):
		return [Color.html(tag), 0, 0.55]
	if tag == "tank":
		return [TANKS[variant % TANKS.size()], 0, 0.3]
	if tag.begins_with("lamp"):
		lamp = tag.substr(4).to_int()
		var lens: Array[Color] = [Color(0.86, 0.88, 0.85), Color(0.75, 0.04, 0.02), Color(1.0, 0.55, 0.03),
				Color(1.0, 0.55, 0.03)]
		return [lens[lamp - 1], lamp, 0.2]
	var passenger: bool = tag.begins_with("p:")
	var slot: String = tag.substr(2)
	var clothes: Array = PASSENGERS[maxi(int(who["passenger"]), 0)] if passenger else DRIVERS[who["driver"]]
	var colour: Color = clothes[0]
	match slot:
		"trousers", "trousers_accent":
			colour = clothes[1]
		"boots", "rubber":
			colour = clothes[2]
		"skin", "gloves":
			colour = SKINS[(variant + (1 if passenger else 0)) % SKINS.size()]
		"helmet", "helmet_accent":
			colour = DRIVERS[who["driver"]][3] if not passenger else Color(0.55, 0.57, 0.6)
			rough = 0.25
		"eyes", "cornea", "goggle_lens":
			colour = Color(0.05, 0.04, 0.04)
			rough = 0.15
		"hair", "brows", "lashes":
			colour = Color(0.05, 0.035, 0.028)
		"mouth":
			colour = Color(0.22, 0.09, 0.08)
		"teeth", "glint":
			colour = Color(0.7, 0.68, 0.62)
		"metal":
			colour = Color(0.3, 0.3, 0.32)
		"vest":
			var vest: Color = (clothes[4] if not passenger else clothes[0])
			colour = vest if vest.a > 0.5 else (clothes[0] as Color)
	return [colour, lamp, rough]


static func _mesh(soup: Soup, variant: int) -> ArrayMesh:
	var colours := PackedColorArray()
	var codes := PackedVector2Array()
	colours.resize(soup.points.size())
	codes.resize(soup.points.size())
	var known: Dictionary = {}
	for t: int in soup.count():
		var tag: String = soup.tags[t]
		if not known.has(tag):
			known[tag] = _paint(tag, variant)
		var paint: Array = known[tag]
		for k: int in 3:
			colours[t * 3 + k] = (paint[0] as Color).srgb_to_linear()
			codes[t * 3 + k] = Vector2(paint[1], paint[2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = soup.points
	arrays[Mesh.ARRAY_NORMAL] = soup.normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV2] = codes
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material())
	return mesh
