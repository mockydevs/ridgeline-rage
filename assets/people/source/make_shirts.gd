extends SceneTree
## Shirts of tailor.py for the figures of Person.SHIRTS: assets/people/shirts/<figure>_shirt.res, and beside it
## <figure>_legs.res, what that figure's own suit keeps below it. Run it again after build_people.py or slim_hips.py:
##   godot --headless --path . --script assets/people/source/make_shirts.gd -- <folder with <figure>.glb>

const DIR: String = "res://assets/people/"
const UNDER: float = 0.03 ## m the trousers go on above the hem
const SKIRT: float = 0.56 ## m over the ground that a skirt ends which is a part of its own: the suit's is a mini, and somebody who sits shows all under it
const ROOM: float = 0.012 ## m it stands further off the thighs than the mini
const SHARED: float = 0.10 ## m to either side of the middle a skirt hangs on both legs: split there it peaks, and flaps from the knee in front
const TUCKED: float = 0.022 ## m they are drawn in there, so that they stay under it when somebody sits


func _init() -> void:
	var folder: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(DIR + "shirts")
	var figures: Dictionary = {}
	for called: String in Person.SHIRTS:
		figures[Person.figure(called)] = true
	for figure: String in figures:
		_make(figure, folder.path_join(figure + ".glb"))
	quit()


func _make(figure: String, path: String) -> void:
	var model := (load(DIR + figure + ".glb") as PackedScene).instantiate() as Node3D
	var suit := model.find_child("Skirt", true, false) as MeshInstance3D # with a top of its own, which is not worn then
	if suit == null:
		suit = model.find_child("Clothes", true, false)
	var state := GLTFState.new()
	var file := GLTFDocument.new()
	var failed: int = file.append_from_file(path, state)
	assert(failed == OK, "no shirt at " + path)
	var came: Node = file.generate_scene(state)
	var made := came.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var arrays: Array = made.mesh.surface_get_arrays(0)
	# The shirt lists the bones in an order of its own.
	var to: Dictionary = {}
	var skeleton := came.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for n: int in made.skin.get_bind_count():
		var bone: StringName = made.skin.get_bind_name(n)
		if bone == &"":
			bone = skeleton.get_bone_name(made.skin.get_bind_bone(n))
		for k: int in suit.skin.get_bind_count():
			if suit.skin.get_bind_name(k) == bone:
				to[n] = k
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	for n: int in bones.size():
		assert(weights[n] < 0.001 or to.has(bones[n]), "a bone the figure has not")
		bones[n] = to.get(bones[n], 0)
	arrays[Mesh.ARRAY_BONES] = bones
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var heights: Array = Array(points).map(func(p: Vector3) -> float: return p.y)
	heights.sort()
	var hem: float = heights[heights.size() / 50]
	_save(arrays, figure + "_shirt")
	arrays = suit.mesh.surface_get_arrays(0)
	arrays[Mesh.ARRAY_INDEX] = _below(arrays, INF if suit.name == &"Skirt" else hem + UNDER) # a skirt is open below: of somebody who sits its back is in sight
	points = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if suit.name == &"Skirt":
		normals = _of_both_edges(points, normals)
	for n: int in points.size():
		points[n] -= Vector3(normals[n].x, 0.0, normals[n].z) * TUCKED * smoothstep(hem - 0.005, hem + 0.035, points[n].y)
	if suit.name == &"Skirt":
		var rim: Array[Vector2] = _rim(points, arrays[Mesh.ARRAY_INDEX])
		for n: int in points.size():
			if points[n].y < hem:
				points[n].y = hem - (hem - points[n].y) * (hem - SKIRT) / (hem - _height_of(rim, _round(points[n])))
				points[n] += Vector3(normals[n].x, 0.0, normals[n].z) * ROOM * smoothstep(hem, hem - 0.06, points[n].y)
		_share_between_legs(arrays, points, suit)
	arrays[Mesh.ARRAY_VERTEX] = points
	_save(_only_used(arrays), figure + "_legs")
	came.free()
	model.free()


## Both edges of a seam look the same way, or it opens when the cloth is moved along them.
static func _of_both_edges(points: PackedVector3Array, normals: PackedVector3Array) -> PackedVector3Array:
	var sums: Dictionary = {}
	for n: int in points.size():
		var at: Vector3 = points[n].snappedf(0.0005)
		sums[at] = sums.get(at, Vector3.ZERO) + normals[n]
	var made := PackedVector3Array()
	for point: Vector3 in points:
		made.append((sums[point.snappedf(0.0005)] as Vector3).normalized())
	return made


static func _round(point: Vector3) -> float:
	return atan2(point.x, point.z)


## The lower edge of a skirt all the way round, as (angle, height). A slit in it is left out.
func _rim(points: PackedVector3Array, indices: PackedInt32Array) -> Array[Vector2]:
	var sides: Dictionary = {}
	for n: int in range(0, indices.size(), 3):
		for k: int in 3:
			var ends: Array = [points[indices[n + k]].snappedf(0.0001), points[indices[n + (k + 1) % 3]].snappedf(0.0001)]
			ends.sort()
			sides[ends] = sides.get(ends, 0) + 1
	var middle: float = 0.0
	for point: Vector3 in points:
		middle += point.y / points.size()
	var edge: Dictionary = {}
	for ends: Array in sides:
		for point: Vector3 in ends:
			if sides[ends] == 1 and point.y < middle:
				edge[Vector2(_round(point), point.y)] = true
	var rim: Array[Vector2] = []
	for at: Vector2 in edge:
		if not edge.keys().any(func(other: Vector2) -> bool: return absf(angle_difference(at.x, other.x)) < 0.12 and other.y < at.y - 0.015):
			rim.append(at)
	rim.sort()
	return rim


func _height_of(rim: Array[Vector2], angle: float) -> float:
	for n: int in rim.size():
		var before: Vector2 = rim[n - 1] - (Vector2(TAU, 0.0) if n == 0 else Vector2.ZERO)
		if angle <= rim[n].x:
			return remap(angle, before.x, rim[n].x, before.y, rim[n].y) if rim[n].x - before.x > 0.0001 else rim[n].y
	return remap(angle, rim[-1].x, rim[0].x + TAU, rim[-1].y, rim[0].y)


## What of the cloth hangs on the legs goes over from the one to the other little by little.
func _share_between_legs(arrays: Array, points: PackedVector3Array, suit: MeshInstance3D) -> void:
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var thighs: Array[int] = [-1, -1]
	var legs: Array[int] = []
	for n: int in suit.skin.get_bind_count():
		var bone: String = suit.skin.get_bind_name(n)
		if bone.ends_with("Leg"):
			legs.append(n)
		if bone.ends_with("UpperLeg"):
			thighs[int(suit.skin.get_bind_pose(n).affine_inverse().origin.x > 0.0)] = n
	assert(thighs.min() >= 0, "no thighs")
	var each: int = bones.size() / points.size()
	for n: int in points.size():
		var others: Array[Vector2] = []
		var hung: float = 0.0
		for k: int in range(n * each, (n + 1) * each):
			if legs.has(bones[k]):
				hung += weights[k]
			elif weights[k] > 0.0:
				others.append(Vector2(weights[k], bones[k]))
			bones[k] = 0
			weights[k] = 0.0
		others.sort()
		others.reverse()
		var to_left: float = smoothstep(-SHARED, SHARED, points[n].x)
		var all: Array[Vector2] = [Vector2(hung * to_left, thighs[1]), Vector2(hung * (1.0 - to_left), thighs[0])]
		all.append_array(others.slice(0, each - 2))
		var sum: float = all.reduce(func(so_far: float, one: Vector2) -> float: return so_far + one.x, 0.0)
		for k: int in all.size():
			bones[n * each + k] = int(all[k].y)
			weights[n * each + k] = all[k].x / sum
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights


## The triangles of the lowest piece that begin below that height.
func _below(arrays: Array, height: float) -> PackedInt32Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var first: Dictionary = {}
	var up := PackedInt32Array()
	for n: int in points.size():
		up.append(first.get_or_add(points[n].snappedf(0.0001), n))
	var root := func(n: int) -> int:
		while up[n] != n:
			up[n] = up[up[n]]
			n = up[n]
		return n
	for n: int in range(0, indices.size(), 3):
		for k: int in [1, 2]:
			up[root.call(indices[n + k])] = root.call(indices[n])
	var lowest: int = indices[0]
	for n: int in indices:
		if points[n].y < points[lowest].y:
			lowest = n
	var piece: int = root.call(lowest)
	var kept := PackedInt32Array()
	for n: int in range(0, indices.size(), 3):
		if root.call(indices[n]) == piece and minf(points[indices[n]].y, minf(points[indices[n + 1]].y, points[indices[n + 2]].y)) < height:
			kept.append_array(indices.slice(n, n + 3))
	return kept


func _only_used(arrays: Array) -> Array:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.deindex()
	tool.index()
	return tool.commit_to_arrays()


func _save(arrays: Array, called: String) -> void:
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	made.generate_lods(60.0, 25.0, [])
	var failed: int = ResourceSaver.save(made.get_mesh(), "%sshirts/%s.res" % [DIR, called], ResourceSaver.FLAG_COMPRESS)
	print("%s: %d triangles, saved %d" % [called, (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, failed])
