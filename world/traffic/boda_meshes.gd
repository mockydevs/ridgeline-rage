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
const FAR_BIKE: int = 520 ## triangles at most far off, for each part
const FAR_RIDER: int = 420
const FAR_PASSENGER: int = 380
const HAIR: int = 500 ## triangles of an uncovered head of hair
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

static var _material: ShaderMaterial
static var _looks: Dictionary = {} # variant * 8 + state -> {name: ArrayMesh}
static var _people: Dictionary = {} # pose key -> Soup of slot names
static var _bike: Dictionary = {} # "body", "front", "rear" -> Soup, and where things are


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
		for state: State in [State.RIDING, State.WAITING, State.EMPTY]:
			look(variant, state)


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
		_lamps(extras, bike)
		if state == State.RIDING or state == State.FALLEN_BIKE:
			_load(extras, who["load"], bike["seat"])
		if state == State.WAITING or state == State.EMPTY:
			_stand(extras)
		_append(near, extras, Vector3.ZERO)
		_append(far, extras, Vector3.ZERO)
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
	var body := Soup.new()
	var front := Soup.new()
	var rear := Soup.new()
	var front_at := Vector3.ZERO
	var rear_at := Vector3.ZERO
	for node: Node in visual.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var place: Transform3D = mesh.transform
		var above: Node = mesh.get_parent()
		while above != visual:
			place = (above as Node3D).transform * place
			above = above.get_parent()
		var into: Soup = body
		if mesh == visual.get(&"_front_wheel"):
			into = front
			front_at = place.origin
			place.origin = Vector3.ZERO
		elif mesh == visual.get(&"_rear_wheel"):
			into = rear
			rear_at = place.origin
			place.origin = Vector3.ZERO
		for surface: int in mesh.mesh.get_surface_count():
			_gather(into, mesh.mesh, surface, place, _bike_tag(mesh.mesh.surface_get_material(surface), model.look))
	_bike = {"body": body, "front": front, "rear": rear, "front_at": front_at, "rear_at": rear_at,
			"seat": visual.seat_transform().origin, "peg": visual.peg_transform(true).origin,
			"grip": visual.grip_transform(true).origin}
	visual.free()
	var whole := Soup.new()
	for part: String in ["body", "front", "rear"]:
		_append(whole, _bike[part], _bike.get(part + "_at", Vector3.ZERO))
	_bike["far"] = whole.thinned(FAR_BIKE)
	return _bike


## A bike surface's colour as a tag; the tank and panels are tagged so that they can be repainted.
static func _bike_tag(material_: Material, colours: BikeLook) -> String:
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


static func _gather(into: Soup, mesh: Mesh, surface: int, place: Transform3D, tag: String) -> void:
	var arrays: Array = mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
	var count: int = indices.size() if not indices.is_empty() else points.size()
	for i: int in range(0, count - 2, 3):
		var k: PackedInt32Array = [i, i + 1, i + 2]
		if not indices.is_empty():
			k = [indices[i], indices[i + 1], indices[i + 2]]
		into.add(place * points[k[0]], place * points[k[1]], place * points[k[2]],
				place.basis * normals[k[0]], place.basis * normals[k[1]], place.basis * normals[k[2]], tag)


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

	# The rider model's own far level is what is seen close to here: these stand for a whole person
	# in traffic, not for the player's own rider.
	var near := Soup.new()
	var chest_low: float = pose.joint[RiderPose.HIPS].y + 0.1
	var chest_high: float = pose.joint[RiderPose.UPPER_CHEST].y + 0.13
	var parts: Array[String] = ["Rider_LOD2", "Head_LOD2" if helmet else "Head_LOD1"]
	if helmet:
		parts.append("Helmet_LOD2")
	for part: String in parts:
		var mesh := model.find_child(part, true, false) as MeshInstance3D
		if mesh != null:
			_skin(near, mesh, skeleton, to_figure, chest_low, chest_high)
	var far: Soup = near.thinned(far_most)
	if not helmet:
		var hair := model.find_child("Hair_cornrows" if body == "woman" else "Hair_crop", true, false) as MeshInstance3D
		if hair != null:
			var strands := Soup.new()
			_skin(strands, hair, skeleton, to_figure, chest_low, chest_high)
			_append(near, strands.thinned(HAIR), Vector3.ZERO)
	model.free()
	var made: Dictionary = {"near": near, "far": far}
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
		chest_low: float, chest_high: float) -> void:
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
	if skin != null:
		for i: int in skin.get_bind_count():
			var bone: int = skin.get_bind_bone(i)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(i))
			binds.append(to_figure * _posed(skeleton, bone) * skin.get_bind_pose(i))
	for surface: int in node.mesh.get_surface_count():
		var material_: Material = node.mesh.surface_get_material(surface)
		var slot: String = material_.resource_name if material_ != null else "hair"
		if node.name.begins_with("Hair"):
			slot = "hair"
		var arrays: Array = node.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if binds.is_empty():
			for v: int in points.size():
				points[v] = rigid * points[v]
				normals[v] = (rigid.basis * normals[v]).normalized()
		if not binds.is_empty() and arrays[Mesh.ARRAY_BONES] != null:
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
		for i: int in range(0, indices.size() - 2, 3):
			var a: int = indices[i]
			var b: int = indices[i + 1]
			var c: int = indices[i + 2]
			var tag: String = slot
			# The trunk of a jacket is where a reflector vest goes.
			var middle: Vector3 = (points[a] + points[b] + points[c]) / 3.0
			if slot in ["jersey", "jersey_accent", "armour"] and middle.y > chest_low and middle.y < chest_high \
					and absf(middle.x) < 0.19:
				tag = "vest"
			into.add(points[a], points[b], points[c], normals[a], normals[b], normals[c], tag)


# ----- lamps, loads and the stand -----

static func _box(into: Soup, size: Vector3, at: Vector3, tag: String, turn: Basis = Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	_gather(into, box, 0, Transform3D(turn, at), tag)


static func _lamps(into: Soup, bike: Dictionary) -> void:
	var front: Vector3 = bike["front_at"]
	var rear: Vector3 = bike["rear_at"]
	var seat: Vector3 = bike["seat"]
	var head := Vector3(0.0, seat.y + 0.14, front.z + 0.16)
	var tail := Vector3(0.0, seat.y - 0.08, rear.z + 0.2)
	_box(into, Vector3(0.13, 0.12, 0.05), head, "lamp1")
	_box(into, Vector3(0.11, 0.07, 0.05), tail, "lamp2")
	for side: float in [-1.0, 1.0]:
		var tag: String = "lamp3" if side < 0.0 else "lamp4"
		for at: Vector3 in [head + Vector3(side * 0.17, -0.06, 0.02), tail + Vector3(side * 0.16, -0.02, -0.02)]:
			_box(into, Vector3(0.075, 0.055, 0.055), at, tag)
			_box(into, Vector3(0.09, 0.015, 0.015), at - Vector3(side * 0.07, 0.0, 0.0), "#141416")


static func _load(into: Soup, what: String, seat: Vector3) -> void:
	var rack: Vector3 = seat + Vector3(0.0, 0.04, 0.46)
	match what:
		"crate":
			_box(into, Vector3(0.46, 0.04, 0.34), rack + Vector3(0, 0.02, 0), "#6b4a26")
			for y: float in [0.11, 0.2, 0.29]:
				for z: float in [-0.165, 0.165]:
					_box(into, Vector3(0.46, 0.055, 0.018), rack + Vector3(0, y, z), "#8a6434")
				for x: float in [-0.225, 0.225]:
					_box(into, Vector3(0.018, 0.055, 0.32), rack + Vector3(x, y, 0), "#8a6434")
			_box(into, Vector3(0.4, 0.16, 0.28), rack + Vector3(0, 0.12, 0), "#4f6a22")
		"jerrycans":
			var yellow: String = "#d9a812"
			for x: float in [-0.29, 0.29]:
				_box(into, Vector3(0.15, 0.34, 0.27), rack + Vector3(x, -0.17, 0.0), yellow)
				_box(into, Vector3(0.06, 0.05, 0.06), rack + Vector3(x, 0.02, -0.08), "#22242a")
			_box(into, Vector3(0.27, 0.34, 0.16), rack + Vector3(0, 0.18, 0.05), yellow)
			_box(into, Vector3(0.06, 0.05, 0.06), rack + Vector3(0.07, 0.37, 0.05), "#22242a")
		"sack":
			_box(into, Vector3(0.52, 0.2, 0.38), rack + Vector3(0, 0.11, 0), "#b5a27a")
			_box(into, Vector3(0.42, 0.13, 0.3), rack + Vector3(0.02, 0.26, 0.01), "#b5a27a",
					Basis(Vector3.UP, 0.12))
			_box(into, Vector3(0.54, 0.02, 0.03), rack + Vector3(0, 0.2, 0), "#2b2620")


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
	if tag.begins_with("#"):
		return [Color.html(tag), 0, 0.55]
	if tag == "tank":
		return [TANKS[variant % TANKS.size()], 0, 0.3]
	if tag.begins_with("lamp"):
		lamp = tag.substr(4).to_int()
		var lens: Array[Color] = [Color(0.9, 0.9, 0.8), Color(0.45, 0.03, 0.02), Color(0.85, 0.42, 0.02),
				Color(0.85, 0.42, 0.02)]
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
		"goggle_lens", "eyes", "cornea":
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
