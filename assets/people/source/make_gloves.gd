extends SceneTree
## Cuts gloves out of the hands of the figures that are medics: the same skin, a little further out. And
## makes their clothes finer: each piece becomes sixteen, bent as the directions at its corners say.
##   godot --headless --path . --script res://assets/people/source/make_gloves.gd

const OF: Dictionary = {"man": "man4", "woman": "woman3"}
const OUT: float = 0.0011 ## m
const CUFF: float = 0.052 ## m up the arm from the wrist


func _initialize() -> void:
	for called: String in OF:
		var model: Node = (load("res://assets/people/%s.glb" % OF[called]) as PackedScene).instantiate()
		var bones := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var form: Array = (model.find_child("Skin", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)
		var at: PackedVector3Array = form[Mesh.ARRAY_VERTEX]
		var out: PackedVector3Array = form[Mesh.ARRAY_NORMAL]
		var wrist: float = absf(bones.get_bone_global_rest(bones.find_bone("LeftHand")).origin.x)
		var index: PackedInt32Array = form[Mesh.ARRAY_INDEX]
		var known: Dictionary = {}
		var picked := PackedInt32Array()
		var next := PackedInt32Array()
		for t: int in range(0, index.size(), 3):
			if minf(absf(at[index[t]].x), minf(absf(at[index[t + 1]].x), absf(at[index[t + 2]].x))) < wrist - CUFF:
				continue
			for k: int in 3:
				var n: int = index[t + k]
				if not known.has(n):
					known[n] = picked.size()
					picked.append(n)
				next.append(known[n])
		var made: Array = []
		made.resize(Mesh.ARRAY_MAX)
		var places := PackedVector3Array()
		var normals := PackedVector3Array()
		var which := PackedInt32Array()
		var weights := PackedFloat32Array()
		var each: int = (form[Mesh.ARRAY_BONES] as PackedInt32Array).size() / at.size()
		for n: int in picked:
			# Rolled at the end.
			var edge: float = 1.0 - clampf((absf(at[n].x) - wrist + CUFF) / 0.007, 0.0, 1.0)
			places.append(at[n] + out[n] * (OUT + 0.0016 * edge))
			normals.append(out[n])
			for k: int in each:
				which.append(form[Mesh.ARRAY_BONES][n * each + k])
				weights.append(form[Mesh.ARRAY_WEIGHTS][n * each + k])
		made[Mesh.ARRAY_VERTEX] = places
		made[Mesh.ARRAY_NORMAL] = normals
		made[Mesh.ARRAY_BONES] = which
		made[Mesh.ARRAY_WEIGHTS] = weights
		made[Mesh.ARRAY_INDEX] = next
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if each == 8 else 0)
		var look := StandardMaterial3D.new()
		look.albedo_color = Color(0.16, 0.24, 0.58)
		look.roughness = 0.38
		look.metallic_specular = 0.45
		mesh.surface_set_material(0, look)
		print("GLOVES %s %d corners, %s" % [called, picked.size(), error_string(ResourceSaver.save(mesh, "res://assets/people/medic_gloves_%s.res" % called, ResourceSaver.FLAG_COMPRESS))])
		var cloth: Array = (model.find_child("Clothes", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)
		for time: int in 2:
			cloth = _finer(cloth)
		var clothes := ArrayMesh.new()
		clothes.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, cloth)
		print("CLOTHES %s %d corners, %s" % [called, (cloth[0] as PackedVector3Array).size(), error_string(ResourceSaver.save(clothes, "res://assets/people/medic_clothes_%s.res" % called, ResourceSaver.FLAG_COMPRESS))])
		model.free()
	quit()


## Every triangle in four. A new corner lies between two old ones, moved out to where the cloth bends to.
static func _finer(form: Array) -> Array:
	var at: PackedVector3Array = form[Mesh.ARRAY_VERTEX].duplicate()
	var out: PackedVector3Array = form[Mesh.ARRAY_NORMAL].duplicate()
	var uv: PackedVector2Array = form[Mesh.ARRAY_TEX_UV].duplicate()
	var along: PackedFloat32Array = form[Mesh.ARRAY_TANGENT].duplicate()
	var which: PackedInt32Array = form[Mesh.ARRAY_BONES].duplicate()
	var weights: PackedFloat32Array = form[Mesh.ARRAY_WEIGHTS].duplicate()
	# Corners at a seam of the picture have to stay together: one direction for all that lie there.
	var sums: Dictionary = {}
	for n: int in at.size():
		var key := Vector3i((at[n] * 20000.0).round())
		sums[key] = (sums.get(key, Vector3.ZERO) as Vector3) + out[n]
	var bends: PackedVector3Array = []
	for n: int in at.size():
		bends.append((sums[Vector3i((at[n] * 20000.0).round())] as Vector3).normalized())
	var each: int = which.size() / at.size()
	var known: Dictionary = {}
	var between: Callable = func(a: int, b: int) -> int:
		var key := Vector2i(mini(a, b), maxi(a, b))
		if known.has(key):
			return known[key]
		var middle: Vector3 = (at[a] + at[b]) * 0.5
		var on_a: Vector3 = middle - bends[a] * (middle - at[a]).dot(bends[a])
		var on_b: Vector3 = middle - bends[b] * (middle - at[b]).dot(bends[b])
		if bends[a].dot(bends[b]) > 0.2:
			middle = middle.lerp((on_a + on_b) * 0.5, 0.75)
		at.append(middle)
		out.append((out[a] + out[b]).normalized())
		bends.append((bends[a] + bends[b]).normalized())
		uv.append((uv[a] + uv[b]) * 0.5)
		var way: Vector3 = (Vector3(along[a * 4], along[a * 4 + 1], along[a * 4 + 2]) + Vector3(along[b * 4], along[b * 4 + 1], along[b * 4 + 2])).normalized()
		along.append_array([way.x, way.y, way.z, along[a * 4 + 3]])
		var shares: Dictionary = {}
		for from: int in [a, b]:
			for k: int in each:
				shares[which[from * each + k]] = float(shares.get(which[from * each + k], 0.0)) + weights[from * each + k] * 0.5
		var first: Array = shares.keys()
		first.sort_custom(func(x: int, y: int) -> bool: return shares[x] > shares[y])
		var sum: float = 0.0
		for k: int in each:
			sum += float(shares[first[k]]) if k < first.size() else 0.0
		for k: int in each:
			which.append(first[k] if k < first.size() else 0)
			weights.append(float(shares[first[k]]) / sum if k < first.size() else 0.0)
		known[key] = at.size() - 1
		return at.size() - 1
	var next := PackedInt32Array()
	var index: PackedInt32Array = form[Mesh.ARRAY_INDEX]
	for t: int in range(0, index.size(), 3):
		var a: int = index[t]
		var b: int = index[t + 1]
		var c: int = index[t + 2]
		var ab: int = between.call(a, b)
		var bc: int = between.call(b, c)
		var ca: int = between.call(c, a)
		next.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
	var made: Array = []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = at
	made[Mesh.ARRAY_NORMAL] = out
	made[Mesh.ARRAY_TANGENT] = along
	made[Mesh.ARRAY_TEX_UV] = uv
	made[Mesh.ARRAY_BONES] = which
	made[Mesh.ARRAY_WEIGHTS] = weights
	made[Mesh.ARRAY_INDEX] = next
	return made
