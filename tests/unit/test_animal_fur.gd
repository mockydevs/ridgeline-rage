extends TestCase
## The lioness's fur and eyes: what the near level carries from the build (vertex colour r fur length,
## g eye, b and a the way the hair lies) and the passes that draw them, and the switch.


func _meshes(model: Node3D) -> Dictionary:
	var found: Dictionary = {}
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var name := String(node.name)
		found[name.get_slice("_", name.get_slice_count("_") - 1)] = node
	return found


func _lioness() -> Dictionary:
	var model: Node3D = AnimalModel.make("lioness", 0)
	tree.root.add_child(model)
	share(model)
	return _meshes(model)


func _near_arrays() -> Array:
	return (_lioness()["near"] as MeshInstance3D).mesh.surface_get_arrays(0)


func test_only_the_near_level_has_colours() -> void:
	var meshes: Dictionary = _lioness()
	for level: String in meshes:
		var mesh: Mesh = (meshes[level] as MeshInstance3D).mesh
		var coloured: bool = (mesh as ArrayMesh).surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR != 0
		check(coloured == (level == "near"), "%s: colours only on the near level" % level)


func test_eyes_are_marked_and_bare() -> void:
	var arrays: Array = _near_arrays()
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var seen: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var eyes: int = 0
	var furred: int = 0
	var open: int = 0
	for i: int in colours.size():
		if colours[i].g > 0.5:
			eyes += 1
			furred += int(colours[i].r > 0.0)
			open += int(seen[i].length() < 0.3)
			check(places[i].y > 0.6 and places[i].z < -0.4, "eye vertex %d is in the head" % i)
	check(eyes > 100, "%d eye vertices" % eyes)
	check(furred == 0, "%d eye vertices with fur" % furred)
	check(open > 4, "UV2 holds the middle of each eye: %d" % open)


## The numbers arrive as written (linear, not turned into sRGB): the back 0.68, the belly 1.
func test_lengths_read_back_and_the_hair_lies_backwards() -> void:
	var arrays: Array = _near_arrays()
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var places: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var flows: PackedVector3Array = AnimalModel.flow_at_rest(arrays)
	var back := Vector2.ZERO
	var belly := Vector2.ZERO
	var backwards := Vector3.ZERO
	for i: int in colours.size():
		if absf(places[i].z) > 0.25 or places[i].y < 0.4:
			continue
		if normals[i].y > 0.9:
			back += Vector2(colours[i].r, 1.0)
			backwards += flows[i]
		elif normals[i].y < -0.9:
			belly += Vector2(colours[i].r, 1.0)
	check(back.y > 8 and belly.y > 8, "vertices on the back %d and belly %d" % [back.y, belly.y])
	check_near(back.x / back.y, 0.68, 0.04, "fur length on the back")
	check_near(belly.x / belly.y, 1.0, 0.04, "fur length on the belly")
	# the head is toward -Z, so backwards is +Z
	check(backwards.z / back.y > 0.9, "hair on the back lies %s" % (backwards / back.y))


func test_only_the_near_level_has_the_fur_passes() -> void:
	var meshes: Dictionary = _lioness()
	for level: String in meshes:
		var over: Material = (meshes[level] as MeshInstance3D).material_overlay
		check((over != null) == (level == "near"), "%s: fur passes only near" % level)
	var passes: int = 0
	var layer: Material = (meshes["near"] as MeshInstance3D).material_overlay
	while layer != null:
		passes += 1
		layer = layer.next_pass
	check(passes == int(AnimalModel.FUR["lioness"]["shells"]) + 1, "eye and %d shells" % (passes - 1))


func test_the_switch() -> void:
	AnimalModel.fur_on = false
	var bare: Dictionary = _lioness()
	AnimalModel.fur_on = true
	for level: String in bare:
		check((bare[level] as MeshInstance3D).material_overlay == null, "%s: no fur when off" % level)
	check((_lioness()["near"] as MeshInstance3D).material_overlay != null, "fur when on again")


## Further off fewer shells are laid on: all, half, a third, and past the last tier the eyes alone.
func test_fewer_shells_further_off() -> void:
	var counts: Array[int] = []
	for tier: int in AnimalModel.TIERS.size() + 1:
		var count: int = 0
		var layer: Material = AnimalModel.fur("lioness", 0, tier)
		while layer != null:
			count += 1
			layer = layer.next_pass
		counts.append(count - 1)
	check(counts == [10, 5, 3, 0], "shells by tier: %s" % [counts])
