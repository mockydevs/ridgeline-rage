extends TestCase
## The sculpted parts: they load, sit where they belong on every bike, clear the front tyre and
## take a repaint without any mesh being remade.


func _build(id: StringName, level: int = 0) -> BikeVisual:
	var model: BikeModel = BikeCatalog.bike(id)
	var bike := BikeVisual.new()
	bike.set_detail(level)
	bike.build(model.spec, model.look)
	return bike


func _placed(bike: BikeVisual, node: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	while node != bike:
		out = node.transform * out
		node = node.get_parent()
	return out


func _points(bike: BikeVisual, node: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s: int in node.mesh.get_surface_count():
		out.append_array(_placed(bike, node) * (node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	return out


## Bounds of one part fitted to a bike, from the surfaces the loader would add.
func _part_box(id: StringName, slot: StringName) -> AABB:
	var model: BikeModel = BikeCatalog.bike(id)
	var kit := MeshKit.new(0)
	BikeSculpt.add(kit, BikeSculpt.pick(slot, model.look), BikeLayout.new(model.spec, model.look))
	var box := AABB()
	var first: bool = true
	for surface: Dictionary in kit._sculpted:
		for p: Vector3 in surface["verts"]:
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	return box


func test_every_bike_has_sculpted_bodywork() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		for slot: StringName in [&"tank", &"tail", &"seat", &"headlight"]:
			check(not BikeSculpt.pick(slot, model.look).is_empty(), "%s has no sculpted %s" % [model.id, slot])


func test_shared_choices_still_get_their_own_shapes() -> void:
	var seen: Dictionary[String, StringName] = {}
	for id: StringName in [&"savanna_450", &"ndama_125", &"kongoni_240", &"nyuki_300", &"duma_450", &"umeme_ex"]:
		var look: BikeLook = BikeCatalog.bike(id).look
		for slot: StringName in [&"tank", &"tail"]:
			var part: String = BikeSculpt.pick(slot, look)
			check(not seen.has(part), "%s shares %s with %s" % [id, part, seen.get(part, &"")])
			seen[part] = id


func test_only_fitted_options_add_parts() -> void:
	var look := BikeLook.new()
	look.body_line = "soft_trail"
	check(BikeSculpt.pick(&"seat", look) == "seat_flat", "the seat ignores the body line")
	look.wind = "none"
	check(BikeSculpt.pick(&"guards", look).is_empty(), "no guards unless fitted")
	check(BikeSculpt.pick(&"screen", look).is_empty(), "no screen unless fitted")
	look.front_fender = "minimal"
	check(BikeSculpt.pick(&"front_fender", look).is_empty(), "no file, so the code made shape stays")


func test_parts_fit_every_bike() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var at := BikeLayout.new(model.spec, model.look)
		var seat: AABB = _part_box(model.id, &"seat")
		check(seat.position.z < at.seat_point.z and seat.end.z > at.seat_point.z, "%s seat spans the rider" % model.id)
		# The pillion step of a stepped seat rises above the rider's place.
		check_between(seat.end.y - at.seat_height, -0.02, 0.11, "%s seat height" % model.id)
		var tank: AABB = _part_box(model.id, &"tank")
		check(tank.position.z < at.seat_front_z, "%s tank reaches forward of the saddle" % model.id)
		check(tank.position.z > at.front_axle.z, "%s tank stays behind the front axle" % model.id)
		check_between(tank.size.x, 0.1, 0.5, "%s tank width" % model.id)
		check(tank.position.y > at.rear_radius * 0.8, "%s tank clear of the ground" % model.id)
		var tail: AABB = _part_box(model.id, &"tail")
		check(tail.end.z > at.rear_axle.z, "%s tail covers the rear wheel" % model.id)
		# A road guard arcs behind its wheel and carries the lamp on its end.
		check(tail.end.z < at.rear_axle.z + at.rear_radius + 0.2, "%s tail is not endless" % model.id)
		var lamp: AABB = _part_box(model.id, &"headlight")
		check(lamp.get_center().z < at.steer_point(at.head_top_y).z, "%s lamp ahead of the steering head" % model.id)
		check_between(lamp.get_center().y - at.head_top_y, -0.2, 0.12, "%s lamp by the bars" % model.id)


func test_guards_sit_round_the_grips() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		if BikeSculpt.pick(&"guards", model.look).is_empty():
			continue
		var at := BikeLayout.new(model.spec, model.look)
		var box: AABB = _part_box(model.id, &"guards")
		check_near(box.end.x, at.grip.x + 0.085, 0.02, "%s guard reaches past the grip" % model.id)
		check_near(-box.position.x, box.end.x, 0.01, "%s guards are a pair" % model.id)
		check(box.position.z < at.grip.z - 0.08, "%s guard stands ahead of the lever" % model.id)


func test_front_tyre_clears_everything_on_the_bars_at_full_compression() -> void:
	for model: BikeModel in BikeCatalog.bikes():
		var bike: BikeVisual = _build(model.id)
		var at := BikeLayout.new(model.spec, model.look)
		bike.pose(0.0, model.spec.front_travel, 0.0, 0.0, 0.0)
		var axle: Vector3 = _placed(bike, bike.get_node("Steering/ForkLowers/FrontWheel")).origin
		var half: float = model.look.front_tyre_width * 0.5
		var worst: float = 0.0
		# Fender, lamp, wheel and clamps all turn together, so straight ahead answers for full lock.
		for p: Vector3 in _points(bike, bike.get_node("Steering")):
			if absf(p.x) < half:
				worst = maxf(worst, at.front_radius - Vector2(p.y - axle.y, p.z - axle.z).length())
		check(worst <= 0.002, "%s: the tyre runs %.0f mm into the fender, lamp or clamps" % [model.id, worst * 1000.0])
		bike.free()


func test_repaint_changes_colours_and_number_without_new_meshes() -> void:
	var bike: BikeVisual = _build(&"savanna_450")
	var original: BikeLook = BikeCatalog.bike(&"savanna_450").look
	var chassis: MeshInstance3D = bike.get_node("Chassis")
	var mesh: ArrayMesh = chassis.mesh
	var before: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var surfaces: int = mesh.get_surface_count()
	var drawn: Array = _extra_surfaces(mesh)
	var nodes: int = bike.find_children("*", "Node3D", true, false).size()
	var look: BikeLook = original.duplicate()
	look.primary = Color(0.1, 0.9, 0.2)
	look.graphic = "stripe"
	look.number = 7
	bike.repaint(look)
	check(chassis.mesh == mesh, "the chassis mesh is kept")
	check(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == before, "its shape is untouched")
	check(not _has_colour(bike, original.primary), "nothing keeps the old colour")
	check(_count_colour(bike, look.primary) >= 3, "bodywork, fender and guards take the new one")
	check(_extra_surfaces(mesh) != drawn, "new number drawn")
	look.number = 0
	bike.repaint(look)
	check(mesh.get_surface_count() < surfaces and _extra_surfaces(mesh).is_empty(), "number can be removed")
	look.number = 123
	bike.repaint(look)
	check(not _extra_surfaces(mesh).is_empty(), "and put back")
	check(bike.find_children("*", "Node3D", true, false).size() == nodes, "no nodes come or go")
	bike.free()


func test_repaint_reaches_every_detail_level_and_no_other_bike() -> void:
	var mine: BikeVisual = _build(&"savanna_450")
	var other: BikeVisual = _build(&"savanna_450")
	mine.set_detail(1)
	mine.set_detail(0)
	var look: BikeLook = BikeCatalog.bike(&"savanna_450").look.duplicate()
	look.primary = Color(0.3, 0.2, 0.9)
	mine.repaint(look)
	for level: int in [1, 2, 0]:
		mine.set_detail(level)
		check(_has_colour(mine, look.primary), "detail %d repainted" % level)
	check(not _has_colour(other, look.primary), "the other bike keeps its paint")
	mine.free()
	other.free()


func _count_colour(bike: BikeVisual, colour: Color) -> int:
	var count: int = 0
	for node: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
		for s: int in node.mesh.get_surface_count():
			var mat := node.mesh.surface_get_material(s) as ShaderMaterial
			if mat != null and not BikeLamps.is_lamp(mat) and (mat.get_shader_parameter(&"base_color") as Color).is_equal_approx(colour):
				count += 1
	return count


func _has_colour(bike: BikeVisual, colour: Color) -> bool:
	return _count_colour(bike, colour) > 0


func test_every_bike_stays_in_budget_at_every_level() -> void:
	var limits: PackedInt32Array = [120000, 42000, 6000]
	for model: BikeModel in BikeCatalog.bikes():
		var bike: BikeVisual = _build(model.id)
		var last: int = 1000000
		for level: int in 3:
			bike.set_detail(level)
			var triangles: int = 0
			for node: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
				for s: int in node.mesh.get_surface_count():
					triangles += node.mesh.surface_get_array_index_len(s) / 3
			check(triangles <= limits[level], "%s detail %d has %d triangles" % [model.id, level, triangles])
			check(triangles < last, "%s detail %d is lighter" % [model.id, level])
			last = triangles
		bike.free()


func test_baked_maps_are_compressed_and_fit_in_memory() -> void:
	var bytes: float = 0.0
	for file: String in ResourceLoader.list_directory(BikeSculpt.DIR):
		if not file.ends_with("_bake.png"):
			continue
		var image: Image = (load(BikeSculpt.DIR + file) as Texture2D).get_image()
		check(image.is_compressed(), "%s is block compressed" % file)
		bytes += image.get_data().size()
	# With the scanned sets capped at 60 MB, this keeps all bike textures under 120 MB.
	check_between(bytes / 1048576.0, 1.0, 60.0, "baked maps in MB, shared by all bikes")


func test_a_second_build_of_a_bike_is_quick() -> void:
	_build(&"savanna_450").free()
	var best: float = INF
	for i: int in 3:
		var start: int = Time.get_ticks_usec()
		var bike: BikeVisual = _build(&"savanna_450")
		best = minf(best, (Time.get_ticks_usec() - start) / 1000.0)
		bike.free()
	check(best < 200.0, "build took %.0f ms" % best)


## Vertex data of the surfaces after the shapes: the race number.
func _extra_surfaces(mesh: ArrayMesh) -> Array:
	var out: Array = []
	for s: int in range((mesh.get_meta(&"roles") as Array).size(), mesh.get_surface_count()):
		out.append(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
	return out


## Surfaces that draw nothing: number plates on a bike without a number.
func _hidden_surfaces(bike: BikeVisual) -> int:
	var count: int = 0
	for node: MeshInstance3D in bike.find_children("*", "MeshInstance3D", true, false):
		for s: int in node.mesh.get_surface_count():
			var mat := node.mesh.surface_get_material(s) as ShaderMaterial
			if mat != null and mat.get_shader_parameter(&"hidden") == true:
				count += 1
	return count


func test_number_plates_go_away_with_the_number() -> void:
	for id: StringName in [&"kongoni_240", &"marsabit_900", &"savanna_450"]:
		var bike: BikeVisual = _build(id)
		var look: BikeLook = BikeCatalog.bike(id).look.duplicate()
		look.number = 0
		bike.repaint(look)
		check(_hidden_surfaces(bike) >= 1, "%s shows a blank plate" % id)
		look.number = 21
		bike.repaint(look)
		check(_hidden_surfaces(bike) == 0, "%s hides the plate under its number" % id)
		check(bike.look() == look, "%s reports the look last painted" % id)
		bike.free()


func test_look_is_the_one_last_built() -> void:
	var bike := BikeVisual.new()
	check(bike.look() == null, "nothing built yet")
	var look: BikeLook = BikeCatalog.bike(&"duma_450").look
	bike.set_detail(2)
	bike.build(BikeCatalog.bike(&"duma_450").spec, look)
	check(bike.look() == look, "the built look")
	bike.free()


func test_a_bike_built_again_is_the_same_shape_in_its_own_colours() -> void:
	var first: BikeVisual = _build(&"savanna_450")
	var look: BikeLook = BikeCatalog.bike(&"savanna_450").look.duplicate()
	look.primary = Color(0.2, 0.4, 0.6)
	var second := BikeVisual.new()
	second.build(BikeCatalog.bike(&"savanna_450").spec, look)
	for path: String in ["Chassis", "Steering", "Swingarm/RearWheel"]:
		var a := first.get_node(path) as MeshInstance3D
		var b := second.get_node(path) as MeshInstance3D
		check(a.mesh != b.mesh, "%s: each bike has a mesh of its own to repaint" % path)
		check(_points(first, a) == _points(second, b), "%s: the same vertices" % path)
	check(_has_colour(second, look.primary), "the second bike wears its own colour")
	check(not _has_colour(first, look.primary), "the first keeps its colour")
	look.seat_height += 0.05
	var taller := BikeVisual.new()
	taller.build(BikeCatalog.bike(&"savanna_450").spec, look)
	check(_points(taller, taller.get_node("Chassis")) != _points(second, second.get_node("Chassis")), "another seat height is another shape")
	for bike: BikeVisual in [first, second, taller]:
		bike.free()
