extends SceneTree
## Which part of each loose shirt's picture is sleeve, for make_prints.py, as triangles:
##   godot --headless --path . --script assets/people/source/sleeves.gd -- <file.json>


func _init() -> void:
	var found: Dictionary = {}
	for called: String in Person.PRINTS:
		var figure: String = Person.figure(called)
		if not found.has(figure):
			found[figure] = _sleeves((load("%sshirts/%s_shirt.res" % [Person.DIR, figure]) as Mesh).surface_get_arrays(0))
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(found))
	quit()


## The pieces of the picture whose middle lies beside the body.
func _sleeves(arrays: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var places: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var up := PackedInt32Array(range(points.size()))
	var root := func(n: int) -> int:
		while up[n] != n:
			up[n] = up[up[n]]
			n = up[n]
		return n
	for n: int in range(0, indices.size(), 3):
		for k: int in [1, 2]:
			up[root.call(indices[n + k])] = root.call(indices[n])
	var side: Dictionary = {}
	for n: int in indices:
		var sum: Vector2 = side.get(root.call(n), Vector2.ZERO)
		side[root.call(n)] = sum + Vector2(points[n].x, 1.0)
	var made: Array = []
	for n: int in range(0, indices.size(), 3):
		var sum: Vector2 = side[root.call(indices[n])]
		if absf(sum.x / sum.y) > 0.15:
			made.append([0, 1, 2].map(func(k: int) -> Array: return [places[indices[n + k]].x, places[indices[n + k]].y]))
	return made
