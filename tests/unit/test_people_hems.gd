extends TestCase
## Shirt and trousers are one suit: where the shirt hangs over the trousers, none of them comes through,
## however the body is held.

const SUITED: Array[String] = ["man", "man2", "man3", "man4", "man5", "man6", "man7", "woman2", "woman3", "woman4"] ## a top over trousers, shorts or a skirt
const SPARE: float = 0.001 ## m a point may lie outside the shirt


func test_no_trousers_come_through_a_shirt() -> void:
	for called: String in SUITED:
		var one := Person.new()
		tree.root.add_child(one)
		one.setup_as(called)
		one.set_process(false)
		var cloth := one.find_child("Clothes", true, false) as MeshInstance3D
		var skeleton := one.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var arrays: Array = cloth.mesh.surface_get_arrays(0)
		var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var covered: Array = _covered(arrays)
		check(covered.size() > 100, "%s: the shirt covers trousers, %d points" % [called, covered.size()])
		var moves: Array[String] = ["at rest", "standing", "walking", "bending", "sitting"]
		if SkirtCloth.WORN.has(called):
			moves.erase("sitting") # the skirt is then stretched by its shader, which only the picture shows
		for move: String in moves:
			if move == "standing":
				one.motion.starts(3.0)
				for i: int in 60:
					one.pose(1.0 / 60.0)
			elif move == "walking":
				one.gait = 1.4
				for i: int in 60:
					one.pose(1.0 / 60.0)
			elif move == "bending":
				one.gait = 0.0
				for i: int in 60:
					one.pose(1.0 / 60.0)
				for bone: String in ["Spine", "Chest"]:
					var at: int = skeleton.find_bone(bone)
					var frame: Basis = skeleton.get_bone_global_pose(skeleton.get_bone_parent(at)).basis.orthonormalized()
					skeleton.set_bone_pose_rotation(at, Quaternion(frame.inverse() * Vector3.RIGHT, -0.3) * skeleton.get_bone_pose_rotation(at))
			elif move == "sitting":
				one.sitting = true
				for i: int in 60:
					one.pose(1.0 / 60.0)
			var points: PackedVector3Array = rest if move == "at rest" else _skinned(cloth, skeleton, arrays)
			var found: Array = _through(points, covered)
			check(found[0] == 0, "%s %s: %d of %d covered points of the trousers come through the shirt, up to %.1f mm" % [called, move, found[0], covered.size(), found[1] * 1000.0])
		one.free()


## [the trouser point: three corners and its weights on them, the shirt triangle over it: three corners,
## which way round it faces outwards] for every point of the trousers under the shirt at rest.
func _covered(arrays: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var suit: Array = _two_parts(arrays)
	var trousers: Array = suit[0]
	var shirt: Array = suit[1]
	var hem: float = INF
	var top: float = -INF
	for f: PackedInt32Array in trousers:
		for i: int in f:
			top = maxf(top, points[i].y)
	for f: PackedInt32Array in shirt:
		for i: int in f:
			hem = minf(hem, points[i].y)
	var middle := 0.0
	var near := 0
	for f: PackedInt32Array in shirt:
		for i: int in f:
			if points[i].y < hem + 0.12:
				middle += points[i].z
				near += 1
	middle /= maxi(near, 1)
	shirt = shirt.filter(func(f: PackedInt32Array) -> bool: return minf(points[f[0]].y, minf(points[f[1]].y, points[f[2]].y)) <= top)
	var taken: Dictionary = {}
	var found: Array = []
	for f: PackedInt32Array in trousers:
		for share: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5),
				Vector3(0.5, 0, 0.5), Vector3.ONE / 3.0]:
			var p: Vector3 = points[f[0]] * share.x + points[f[1]] * share.y + points[f[2]] * share.z
			if p.y <= hem or taken.has(p.snappedf(0.0005)):
				continue
			taken[p.snappedf(0.0005)] = true
			var from := Vector3(0.0, p.y, middle)
			var way: Vector3 = (p - from).normalized()
			var reach := INF
			var over := PackedInt32Array()
			for s: PackedInt32Array in shirt:
				var a: Vector3 = points[s[0]]
				var b: Vector3 = points[s[1]]
				var c: Vector3 = points[s[2]]
				if (a.y > p.y and b.y > p.y and c.y > p.y) or (a.y < p.y and b.y < p.y and c.y < p.y):
					continue
				var hit: Variant = Geometry3D.ray_intersects_triangle(from, way, a, b, c)
				if hit != null and from.distance_to(hit) < reach:
					reach = from.distance_to(hit)
					over = s
			if over.is_empty():
				continue
			var normal: Vector3 = (points[over[1]] - points[over[0]]).cross(points[over[2]] - points[over[0]])
			found.append([f, share, over, signf(normal.dot(way))])
	return found


## [how many of the covered points are outside their shirt triangle, and how far the furthest]
func _through(points: PackedVector3Array, covered: Array) -> Array:
	var outside := 0
	var furthest := 0.0
	for c: Array in covered:
		var f: PackedInt32Array = c[0]
		var share: Vector3 = c[1]
		var over: PackedInt32Array = c[2]
		var p: Vector3 = points[f[0]] * share.x + points[f[1]] * share.y + points[f[2]] * share.z
		var a: Vector3 = points[over[0]]
		var out: Vector3 = (points[over[1]] - a).cross(points[over[2]] - a).normalized() * float(c[3])
		var high: float = (p - a).dot(out)
		if high > SPARE:
			outside += 1
			furthest = maxf(furthest, high)
	return [outside, furthest]


func _skinned(cloth: MeshInstance3D, skeleton: Skeleton3D, arrays: Array) -> PackedVector3Array:
	var moved: Array[Transform3D] = []
	for i: int in cloth.skin.get_bind_count():
		var bone: int = cloth.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(cloth.skin.get_bind_name(i))
		moved.append(skeleton.get_bone_global_pose(bone) * cloth.skin.get_bind_pose(i))
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var each: int = bones.size() / points.size()
	var made := PackedVector3Array()
	for v: int in points.size():
		var p := Vector3.ZERO
		for j: int in each:
			if weights[v * each + j] > 0.0:
				p += (moved[bones[v * each + j]] * points[v]) * weights[v * each + j]
		made.append(p)
	return made


## The faces of the suit by the parts that hang together: what is worn under the shirt, and the shirt.
func _two_parts(arrays: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var places: Dictionary = {} # a point, however often the seams split it -> its number
	var place := PackedInt32Array()
	for p: Vector3 in points:
		var key: Vector3 = p.snappedf(0.00001)
		if not places.has(key):
			places[key] = places.size()
		place.append(places[key])
	var root := PackedInt32Array(range(places.size()))
	for f: int in indices.size() / 3:
		for j: int in [1, 2]:
			var one: int = _first(root, place[indices[f * 3]])
			var other: int = _first(root, place[indices[f * 3 + j]])
			root[other] = one
	var parts: Dictionary = {}
	for f: int in indices.size() / 3:
		var part: int = _first(root, place[indices[f * 3]])
		if not parts.has(part):
			parts[part] = []
		parts[part].append(indices.slice(f * 3, f * 3 + 3))
	var found: Array = parts.values()
	found.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	check(found.size() >= 2, "a shirt and trousers, %d parts" % found.size())
	# The two large parts, the shirt the one that reaches higher; a button is a part of its own.
	var high := func(list: Array) -> float:
		var at: float = -INF
		for f: PackedInt32Array in list:
			at = maxf(at, maxf(points[f[0]].y, maxf(points[f[1]].y, points[f[2]].y)))
		return at
	var both: Array = found.slice(0, 2)
	both.sort_custom(func(a: Array, b: Array) -> bool: return high.call(a) < high.call(b))
	return both


func _first(root: PackedInt32Array, i: int) -> int:
	while root[i] != i:
		i = root[i]
	return i


## A crop top leaves the waist bare: below the upper edge of the trousers the belly stays behind the cloth.
func test_no_belly_comes_through_the_front_of_a_waistband() -> void:
	for called: String in ["woman", "woman5"]: # the others' shirts hang over the waist
		var one := Person.new()
		tree.root.add_child(one)
		one.setup_as(called)
		one.set_process(false)
		var cloth := one.find_child("Clothes", true, false) as MeshInstance3D
		var skin := one.find_child("Skin", true, false) as MeshInstance3D
		var skeleton := one.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var worn: Array = cloth.mesh.surface_get_arrays(0)
		var bare: Array = skin.mesh.surface_get_arrays(0)
		var under: Array = _behind_the_waistband(worn, bare)
		check(under.size() > 20, "%s: the trousers cover the belly below their edge, %d points" % [called, under.size()])
		one.motion.starts(3.0)
		for move: String in ["standing", "in a wide step"]:
			one.gait = 0.0 if move == "standing" else 1.4
			for i: int in 60:
				one.pose(1.0 / 60.0)
			var most := 0
			var furthest := 0.0
			for phase: int in (1 if move == "standing" else 10):
				# One list of points, the trousers' and behind them the skin's.
				var all: PackedVector3Array = _skinned(cloth, skeleton, worn)
				var first: int = all.size()
				all.append_array(_skinned(skin, skeleton, bare))
				var found: Array = _through(all, under.map(func(c: Array) -> Array:
					return [PackedInt32Array([c[0][0] + first, c[0][1] + first, c[0][2] + first]), c[1], c[2], c[3]]))
				most = maxi(most, found[0])
				furthest = maxf(furthest, found[1])
				for i: int in 7:
					one.pose(1.0 / 60.0)
			check(most == 0, "%s %s: %d of %d points of the belly come through the trousers, up to %.1f mm" % [called, move, most, under.size(), furthest * 1000.0])
		one.free()


## [the skin point: three corners and its weights on them, the trouser triangle over it, which way round it
## faces outwards] for the front of the body within 5 cm below the upper edge of the trousers, at rest.
func _behind_the_waistband(worn: Array, bare: Array) -> Array:
	var points: PackedVector3Array = worn[Mesh.ARRAY_VERTEX]
	var skin: PackedVector3Array = bare[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = bare[Mesh.ARRAY_INDEX]
	var trousers: Array = _two_parts(worn)[0]
	var top: float = -INF
	for f: PackedInt32Array in trousers:
		for i: int in f:
			top = maxf(top, points[i].y)
	var middle := 0.0
	var near := 0
	for f: PackedInt32Array in trousers:
		for i: int in f:
			if points[i].y > top - 0.12:
				middle += points[i].z
				near += 1
	middle /= maxi(near, 1)
	var band: Array = trousers.filter(func(f: PackedInt32Array) -> bool: return maxf(points[f[0]].y, maxf(points[f[1]].y, points[f[2]].y)) > top - 0.2)
	var taken: Dictionary = {}
	var found: Array = []
	for t: int in indices.size() / 3:
		var f: PackedInt32Array = indices.slice(t * 3, t * 3 + 3)
		for share: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5),
				Vector3(0.5, 0, 0.5), Vector3.ONE / 3.0]:
			var p: Vector3 = skin[f[0]] * share.x + skin[f[1]] * share.y + skin[f[2]] * share.z
			if p.y > top or p.y < top - 0.16 or p.z > middle or absf(p.x) > 0.11 or taken.has(p.snappedf(0.0005)):
				continue
			taken[p.snappedf(0.0005)] = true
			var from := Vector3(0.0, p.y, middle)
			var way: Vector3 = Vector3(p.x, 0.0, p.z - middle).normalized()
			var over: Array = _hit(from, way, points, band)
			# Under the edge of the trousers, and not far under it.
			if over.is_empty() or _hit(from + Vector3.UP * 0.004, way, points, band).is_empty() or not _hit(from + Vector3.UP * 0.05, way, points, band).is_empty():
				continue
			var s: PackedInt32Array = over[0]
			var normal: Vector3 = (points[s[1]] - points[s[0]]).cross(points[s[2]] - points[s[0]])
			found.append([f, share, s, signf(normal.dot(way))])
	return found


## [the nearest of the triangles the ray meets], or nothing
func _hit(from: Vector3, way: Vector3, points: PackedVector3Array, faces: Array) -> Array:
	var reach := INF
	var over: Array = []
	for s: PackedInt32Array in faces:
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, way, points[s[0]], points[s[1]], points[s[2]])
		if hit != null and from.distance_to(hit) < reach:
			reach = from.distance_to(hit)
			over = [s]
	return over
