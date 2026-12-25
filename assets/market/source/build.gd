extends SceneTree
## Builds the meshes of the market stalls. Run paint.gd and an import first, then:
## godot --headless --path . --script res://assets/market/source/build.gd -- <src> [goods|frame] [kind...]

var src: String


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	src = args[0]
	var what: String = args[1] if args.size() > 1 else "all"
	await process_frame
	var Goods: GDScript = load("res://assets/market/source/goods.gd")
	var Frame: GDScript = load("res://assets/market/source/frame.gd")
	var to: String = "res://assets/market/"
	if what != "frame":
		var models: Dictionary = _models()
		for kind: int in 5:
			if args.size() > 2 and not str(kind) in args.slice(2):
				continue
			var line: String = "goods %d:" % kind
			for detail: int in 3:
				var kit: RefCounted = Goods.new().build(kind, detail, models)
				var mesh := ArrayMesh.new()
				kit.commit(mesh)
				ResourceSaver.save(mesh, to + "goods_%d_%d.res" % [kind, detail], ResourceSaver.FLAG_COMPRESS)
				line += " %d" % kit.triangles()
			print(line)
	if what != "goods":
		for variant: int in 4:
			var line: String = "frame %d:" % variant
			for detail: int in 2:
				var kits: Array = Frame.new().build(variant, detail)
				var mesh := ArrayMesh.new()
				for kit: RefCounted in kits:
					kit.commit(mesh)
				ResourceSaver.save(mesh, to + "frame_%d_%d.res" % [variant, detail], ResourceSaver.FLAG_COMPRESS)
				line += " %d+%d" % [kits[0].triangles(), kits[1].triangles()]
			print(line)
	quit()


## The scanned fruit, thinned twice, standing on the origin and 1 m long.
func _models() -> Dictionary:
	var made: Dictionary = {}
	for one: Array in [["bananas", ["bananas_bunch"], 850, 180], ["bananas", ["bananas_a"], 320, 70], ["food_avocado_01", ["avocado"], 200, 48],
			["lemon", ["lemon"], 130, 40], ["food_lime_01", ["lime"], 120, 40], ["yellow_onion", ["onion"], 170, 48],
			["sweet_potato", ["sweet_potato"], 180, 48], ["food_ginger_01", ["ginger"], 260, 60]]:
		var id: String = one[0]
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(src + "/models/%s/%s.gltf" % [id, id], state) != OK:
			push_error("no " + id)
			continue
		var scene: Node = doc.generate_scene(state)
		var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
		found.append_array(scene.find_children("*", "ImporterMeshInstance3D", true, false))
		for name: String in one[1]:
			var node: Node = found[0]
			for candidate: Node in found:
				if String(candidate.name) == name:
					node = candidate
			var mesh: Mesh = node.mesh.get_mesh() if node.mesh is ImporterMesh else node.mesh
			var arrays: Array = mesh.surface_get_arrays(0)
			var key := StringName(name)
			made[key] = [_thinned(arrays, one[2]), _thinned(arrays, one[3])]
			print(name, " ", (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, " -> ", made[key][0].surface_get_array_index_len(0) / 3, ", ", made[key][1].surface_get_array_index_len(0) / 3)
		scene.free()
	return made


## About `want` triangles of it. The skin's places in its picture stay as they were.
func _thinned(arrays: Array, want: int) -> ArrayMesh:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var box := AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		box = box.expand(p)
	var long: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	# Points that share a place and are near in the picture become one, so that it can be thinned.
	var chosen := PackedInt32Array()
	var seen: Dictionary = {}
	var of := PackedInt32Array()
	for n: int in points.size():
		var key: Array = [Vector3i((points[n] / long * 3000.0).round()), Vector2i((uvs[n] * 24.0).round())]
		if not seen.has(key):
			seen[key] = chosen.size()
			chosen.append(n)
		of.append(seen[key])
	var joined: Array = []
	joined.resize(Mesh.ARRAY_MAX)
	var p3 := PackedVector3Array()
	var n3 := PackedVector3Array()
	var t2 := PackedVector2Array()
	for n: int in chosen:
		p3.append((points[n] - foot) / long)
		n3.append(normals[n])
		t2.append(uvs[n])
	var corners := PackedInt32Array()
	for n: int in (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array):
		corners.append(of[n])
	joined[Mesh.ARRAY_VERTEX] = p3
	joined[Mesh.ARRAY_NORMAL] = n3
	joined[Mesh.ARRAY_TEX_UV] = t2
	joined[Mesh.ARRAY_INDEX] = corners
	var thinner := ImporterMesh.new()
	thinner.add_surface(Mesh.PRIMITIVE_TRIANGLES, joined)
	thinner.generate_lods(60.0, 25.0, [])
	var best: PackedInt32Array = corners
	for level: int in thinner.get_surface_lod_count(0):
		var these: PackedInt32Array = thinner.get_surface_lod_indices(0, level)
		if these.size() >= 24 and absf(these.size() / 3.0 - want) < absf(best.size() / 3.0 - want):
			best = these
	# Only the points that are still used.
	var used: Dictionary = {}
	var keep_p := PackedVector3Array()
	var keep_n := PackedVector3Array()
	var keep_t := PackedVector2Array()
	var keep_i := PackedInt32Array()
	for n: int in best:
		if not used.has(n):
			used[n] = keep_p.size()
			keep_p.append(p3[n])
			keep_n.append(n3[n])
			keep_t.append(t2[n])
		keep_i.append(used[n])
	joined[Mesh.ARRAY_VERTEX] = keep_p
	joined[Mesh.ARRAY_NORMAL] = keep_n
	joined[Mesh.ARRAY_TEX_UV] = keep_t
	joined[Mesh.ARRAY_INDEX] = keep_i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, joined)
	return mesh
