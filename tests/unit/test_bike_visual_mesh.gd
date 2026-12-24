extends TestCase
## Mesh soundness, budgets, detail levels, dirt and rebuilding.


func _loaded_look() -> BikeLook:
	var look := BikeLook.new()
	for change: Array in [["engine", "parallel_twin"], ["frame", "trellis"], ["tank", "adventure"], ["seat", "stepped"],
			["front_fender", "beak"], ["headlight", "twin"], ["exhaust", "high_twin"], ["wind", "full_screen"],
			["protection", "full"], ["luggage", "panniers"], ["tyre_tread", "trials"], ["graphic", "beadwork"], ["number", 888]]:
		look.set(change[0], change[1])
	return look


func _meshes(bike: BikeVisual) -> Array[Node]:
	return bike.find_children("*", "MeshInstance3D", true, false)


func _triangles(bike: BikeVisual) -> int:
	var total: int = 0
	for node: MeshInstance3D in _meshes(bike):
		for s: int in node.mesh.get_surface_count():
			total += node.mesh.surface_get_array_index_len(s) / 3
	return total


## Share of triangles whose stored normals agree with the side Godot draws (clockwise), and the
## number of unusable normals.
func _facing(mesh: Mesh) -> Array:
	var good: int = 0
	var count: int = 0
	var broken: int = 0
	for s: int in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for normal: Vector3 in n:
			if not normal.is_finite() or absf(normal.length() - 1.0) > 0.02:
				broken += 1
		for t: int in range(0, idx.size(), 3):
			var a: Vector3 = v[idx[t]]
			var front: Vector3 = (v[idx[t + 2]] - a).cross(v[idx[t + 1]] - a)
			count += 1
			if front.dot(n[idx[t]] + n[idx[t + 1]] + n[idx[t + 2]]) > 0.0:
				good += 1
	return [float(good) / count, broken]


func test_simple_shapes_face_outwards() -> void:
	var kit := MeshKit.new(0)
	var mat: Material = BikeMaterials.alloy()
	kit.box(mat, Vector3(1, 2, 3), Vector3(0.2, 0.3, 0.4))
	kit.rod(mat, Vector3(0, 0, 0), Vector3(0, 1, 0), 0.1)
	kit.disc(mat, Vector3(2, 0, 0), Vector3.RIGHT, 0.2, 0.05)
	var outline := PackedVector2Array([Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.2), Vector2(0, 0.2)])
	kit.slab(mat, outline, 0.1, 1.0, 0.02)
	kit.slab(mat, outline, 0.1, -1.0, 0.02)
	var mesh: ArrayMesh = kit.commit(Transform3D.IDENTITY)
	var facing: Array = _facing(mesh)
	check(facing[0] > 0.999, "normals match the drawn side, share %.4f" % facing[0])
	check(facing[1] == 0, "%d normals are not finite unit vectors" % facing[1])
	# A closed shape with clockwise fronts encloses negative volume by the usual right hand rule.
	var arrays: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var volume: float = 0.0
	for t: int in range(0, idx.size(), 3):
		volume += v[idx[t]].dot(v[idx[t + 1]].cross(v[idx[t + 2]])) / 6.0
	check(volume < -0.02, "shapes are wound outwards, volume %.4f" % volume)


func test_a_box_wound_inside_out_is_corrected() -> void:
	for flip: bool in [false, true]:
		var kit := MeshKit.new(0)
		var verts := PackedVector3Array([Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)])
		var tris := PackedInt32Array([0, 2, 1, 0, 1, 3, 0, 3, 2, 1, 2, 3])
		if flip:
			tris.reverse()
		kit.raw(BikeMaterials.alloy(), verts, tris)
		var arrays: Array = kit.commit(Transform3D.IDENTITY).surface_get_arrays(0)
		for i: int in 4:
			check((arrays[Mesh.ARRAY_NORMAL][i] as Vector3).dot(arrays[Mesh.ARRAY_VERTEX][i] - Vector3(0.25, 0.25, 0.25)) > 0.0,
				"normal %d points away from the middle" % i)


func test_bike_normals_and_budgets_at_every_detail() -> void:
	var bike := BikeVisual.new()
	bike.build(BikeSpec.new(), _loaded_look())
	var limits: PackedInt32Array = [150000, 40000, 4600]
	var least: PackedInt32Array = [50000, 8000, 1500]
	var last: int = 1000000
	for level: int in 3:
		bike.set_detail(level)
		var tris: int = _triangles(bike)
		check_between(tris, least[level], limits[level], "triangles at detail %d" % level)
		check(tris < last, "each level is lighter")
		last = tris
		check(_meshes(bike).size() < 40, "mesh nodes")
		for node: MeshInstance3D in _meshes(bike):
			if level == 2 and node.name in [&"ClutchLever", &"BrakeLever"]:
				check(node.mesh.get_surface_count() == 0, "no levers far off")
				continue
			var facing: Array = _facing(node.mesh)
			check(facing[0] > 0.97, "%s detail %d normals agree, share %.4f" % [node.name, level, facing[0]])
			check(facing[1] == 0, "%s detail %d has %d bad normals" % [node.name, level, facing[1]])
	bike.free()


func test_detail_meshes_are_kept_and_restored() -> void:
	var bike := BikeVisual.new()
	bike.build(BikeSpec.new(), BikeLook.new())
	var full: Mesh = (bike.get_node("Chassis") as MeshInstance3D).mesh
	bike.set_detail(2)
	check((bike.get_node("Chassis") as MeshInstance3D).mesh != full, "distant mesh differs")
	bike.set_detail(0)
	check((bike.get_node("Chassis") as MeshInstance3D).mesh == full, "full mesh reused, not rebuilt")
	bike.free()


func test_dirt_belongs_to_one_bike() -> void:
	var clean := BikeVisual.new()
	var muddy := BikeVisual.new()
	for bike: BikeVisual in [clean, muddy]:
		bike.set_detail(2)
		bike.build(BikeSpec.new(), BikeLook.new())
	muddy.set_dirt(3.0)
	clean.set_dirt(0.0)
	for node: MeshInstance3D in _meshes(muddy):
		check_near(node.get_instance_shader_parameter(&"dirt"), 1.0, 0.001, "clamped to caked")
	for node: MeshInstance3D in _meshes(clean):
		check_near(node.get_instance_shader_parameter(&"dirt"), 0.0, 0.001, "other bike stays clean")
	muddy.build(BikeSpec.new(), BikeLook.new())
	check_near((muddy.get_node("Chassis") as MeshInstance3D).get_instance_shader_parameter(&"dirt"), 1.0, 0.001, "kept over a rebuild")
	clean.free()
	muddy.free()


func test_rebuilding_leaks_no_nodes_and_keeps_the_pose() -> void:
	var bike := BikeVisual.new()
	bike.set_detail(2)
	bike.build(BikeSpec.new(), BikeLook.new())
	bike.pose(0.3, 0.1, 0.1, 1.0, 1.0)
	var grip: Vector3 = bike.grip_transform(true).origin
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var children: int = bike.get_child_count()
	for i: int in 3:
		bike.build(BikeSpec.new(), BikeLook.new())
	check(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == nodes, "node count unchanged")
	check(bike.get_child_count() == children, "child count unchanged")
	check_near(bike.grip_transform(true).origin.distance_to(grip), 0.0, 0.001, "pose kept")
	bike.free()


func test_race_shadows_follow_each_opaque_moving_part() -> void:
	var parent := Bike.new()
	var bike := BikeVisual.new()
	parent.add_child(bike)
	bike.build(BikeSpec.new(), _loaded_look())
	var casters: Array[Node] = bike.find_children("DepthOnly", "MeshInstance3D", true, false)
	check(casters.size() == 7, "one caster per moving part")
	var first: Array[Mesh] = []
	for level: int in [0, 1, 2, 0]:
		bike.set_detail(level)
		bike.pose(0.3, 0.05, 0.04, 0.8, 1.2)
		for i: int in casters.size():
			var caster := casters[i] as MeshInstance3D
			var part := caster.get_parent() as MeshInstance3D
			check(caster.transform.is_equal_approx(Transform3D.IDENTITY), "inherits part motion")
			check(part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no double shadow")
			check(caster.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "depth only")
			if level == 0:
				if first.size() == i:
					first.append(caster.mesh)
				else:
					check(caster.mesh == first[i], "reuses original depth mesh on return")
			_check_shadow_geometry(part.mesh as ArrayMesh, caster.mesh)
	parent.free()


func _check_shadow_geometry(source: ArrayMesh, depth: Mesh) -> void:
	var expected := PackedVector3Array()
	var indices := PackedInt32Array()
	for i: int in (source.get_meta(&"roles") as Array).size():
		var material := source.surface_get_material(i) as BaseMaterial3D
		if material != null and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var arrays: Array = source.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for j: int in triangles:
			indices.append(j + expected.size())
		expected.append_array(points)
	if expected.is_empty():
		check(depth.get_surface_count() == 0, "empty parts stay empty")
		return
	check(depth.get_surface_count() == 1, "a single shadow surface")
	var shadow: Array = depth.surface_get_arrays(0)
	check(shadow[Mesh.ARRAY_VERTEX] == expected, "all opaque surfaces keep their exact silhouette")
	check(shadow[Mesh.ARRAY_INDEX] == indices, "triangle winding and offsets are preserved")


func test_full_detail_builds_in_time() -> void:
	# The first build also compiles the shader and fills the material cache.
	var warm := BikeVisual.new()
	warm.build(BikeSpec.new(), BikeLook.new())
	warm.free()
	var best: float = INF
	for i: int in 3:
		var bike := BikeVisual.new()
		var start: int = Time.get_ticks_usec()
		bike.build(BikeSpec.new(), BikeLook.new())
		best = minf(best, (Time.get_ticks_usec() - start) / 1000.0)
		bike.free()
	check(best < 400.0, "full detail build took %.0f ms" % best)


func test_scanned_textures_are_present_and_within_memory() -> void:
	var bytes: Dictionary[String, int] = {}
	for look: BikeLook in [BikeLook.new(), _loaded_look()]:
		var bike := BikeVisual.new()
		bike.set_detail(2)
		bike.build(BikeSpec.new(), look)
		for node: MeshInstance3D in _meshes(bike):
			for s: int in node.mesh.get_surface_count():
				var mat: ShaderMaterial = node.mesh.surface_get_material(s) as ShaderMaterial
				if mat == null or BikeLamps.is_lamp(mat):
					continue
				for map: String in ["scan_color", "scan_normal", "scan_rough", "scuff_rough"]:
					var texture: Texture2D = mat.get_shader_parameter(map) as Texture2D
					check(texture != null, "%s is loaded" % map)
					if texture != null:
						# Block compressed with mipmaps: two channel normal maps take twice the others.
						var per_pixel: float = 1.0 if map == "scan_normal" else 0.5
						bytes[texture.resource_path] = int(texture.get_width() * texture.get_height() * per_pixel * 4.0 / 3.0)
		bike.free()
	var total: int = 0
	for path: String in bytes:
		total += bytes[path]
	check_between(total / 1048576.0, 1.0, 60.0, "texture memory in MB, shared by all bikes")
