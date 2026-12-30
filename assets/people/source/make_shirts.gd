extends SceneTree
## Shirts of tailor.py for the figures of Person.SHIRTS: assets/people/shirts/<figure>_shirt.res, and beside it
## <figure>_legs.res, what that figure's own suit keeps below it. Run it again after build_people.py or slim_hips.py:
##   godot --headless --path . --script assets/people/source/make_shirts.gd -- <folder with <figure>.glb>

const DIR: String = "res://assets/people/"
const UNDER: float = 0.03 ## m the trousers go on above the hem
const SKIRT: float = 0.56 ## m over the ground that a skirt ends which is a part of its own: the suit's is a mini, and somebody who sits shows all under it
const ROOM: float = 0.012 ## m it stands further off the thighs than the mini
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
	for n: int in points.size():
		points[n] -= Vector3(normals[n].x, 0.0, normals[n].z) * TUCKED * smoothstep(hem - 0.005, hem + 0.035, points[n].y)
	if suit.name == &"Skirt":
		var low: float = Array(points).map(func(p: Vector3) -> float: return p.y).min()
		for n: int in points.size():
			if points[n].y < hem:
				points[n].y = hem - (hem - points[n].y) * (hem - SKIRT) / (hem - low)
				points[n] += Vector3(normals[n].x, 0.0, normals[n].z) * ROOM * smoothstep(hem, hem - 0.06, points[n].y)
	arrays[Mesh.ARRAY_VERTEX] = points
	_save(_only_used(arrays), figure + "_legs")
	came.free()
	model.free()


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
