extends TestCase
## The boda stages on the map: paving that lies on the ground out to the tarmac, bikes on it,
## nothing solid in the road, lamps by night only and nothing left behind.

var _map: MaiMahiu
var _traffic: Traffic


func _stages() -> void:
	if _traffic != null:
		return
	_map = MaiMahiu.new()
	tree.root.add_child(_map)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	_traffic = Traffic.new()
	_traffic.drawing = false
	_traffic.setup(data["roads"], Callable(_map, &"height_at"), 3)
	_traffic.bush = Callable(_map, &"bush_cover")
	var lines: Array[Curve3D] = [_map.trail()]
	lines.append_array(_map.shortcuts())
	for line: Curve3D in lines:
		_traffic.trails.append(line.get_baked_points())
		_traffic.net.add_crossings(line.get_baked_points())
	tree.root.add_child(_traffic)
	_traffic.set_physics_process(false)
	BodaStages.fill(_traffic)
	share(_traffic)
	share(_map)


func _road(stage: Dictionary, at: Vector3) -> float:
	var line: PackedVector2Array = RoadMarkings._even(_traffic.net.pieces[stage["piece"]]["points"], 1.0)
	var here := Vector2(at.x, at.z)
	var away: float = INF
	for i: int in line.size() - 1:
		away = minf(away, here.distance_to(Geometry2D.get_closest_point_to_segment(here, line[i], line[i + 1])))
	return away


func test_every_place_has_paving_on_the_ground_out_to_the_tarmac() -> void:
	_stages()
	check(_traffic.stages.size() >= 2, "only %d stages" % _traffic.stages.size())
	for stage: Dictionary in _traffic.stages:
		var one: Array[Dictionary] = [stage]
		var all: Array[Dictionary] = _traffic.stages
		_traffic.stages = one
		var paving: MeshInstance3D = BodaStages.paving(_traffic)
		_traffic.stages = all
		var arrays: Array = paving.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var index: PackedInt32Array = PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			index = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index = PackedInt32Array(range(points.size()))
		var inverse: Transform3D = (stage["frame"] as Transform3D).affine_inverse()
		var worst: float = 0.0
		var at_road: int = 0
		var off_road: float = 0.0
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for t: int in range(0, index.size(), 3):
			if kinds[index[t]].x > 0.5:
				continue
			var corners: Array[Vector3] = [points[index[t]], points[index[t + 1]], points[index[t + 2]]]
			corners.append((corners[0] + corners[1] + corners[2]) / 3.0)
			for p: Vector3 in corners:
				worst = maxf(worst, absf(p.y - _map.height_at(p)))
		for i: int in points.size():
			if kinds[i].x > 0.5:
				continue
			var local: Vector3 = inverse * points[i]
			low = low.min(Vector2(local.x, local.z))
			high = high.max(Vector2(local.x, local.z))
			if kinds[i].y < 0.01:
				at_road += 1
				off_road = maxf(off_road, absf(_road(stage, points[i]) - float(stage["road"])))
		check(worst <= 0.03, "paving %.3f m off the ground" % worst)
		check(at_road > 20 and off_road < 0.08, "the paving stops %.2f m from the tarmac's edge (%d)" % [off_road, at_road])
		check(low.x < -5.0 and high.x > 5.0 and low.y < -2.0 and high.y > 4.3, "too small a paving: %s %s" % [low, high])
		# The painted bays (7 lines 1.24 m apart, from 1.75 m to 4 m out) and the bikes in them.
		for x: float in [-3.72, 0.0, 3.72]:
			var edge: float = BodaStages.road_edge(_traffic, stage, RoadMarkings._even(
					_traffic.net.pieces[stage["piece"]]["points"], 1.0), x)
			check(edge > 4.35, "a bay runs onto the road: edge at %.2f m" % edge)
		for spot: Dictionary in stage["bikes"]:
			var local: Vector3 = inverse * (spot["at"] as Vector3)
			check(absf(local.x) < 3.72 and local.z > 1.75 and local.z < 4.0, "a bike out of the bays: %s" % local)
			check((spot["face"] as Vector3).dot((stage["frame"] as Transform3D).basis.z) > 0.97, "nose not to the road")
		paving.free()


func test_nothing_solid_is_in_a_lane_and_what_stands_out_stands_on_the_ground() -> void:
	_stages()
	for stage: Dictionary in _traffic.stages:
		var node: Node3D = BodaStage.build(stage["kind"], stage["paint"], stage["frame"], Callable(_map, &"height_at"))
		tree.root.add_child(node)
		var shapes: Array[Node] = node.find_children("*", "CollisionShape3D", true, false)
		check(shapes.size() >= 20, "only %d solid parts" % shapes.size())
		for found: Node in shapes:
			var shape := found as CollisionShape3D
			var half: Vector3 = (shape.shape as BoxShape3D).size * 0.5
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var p: Vector3 = shape.global_transform * Vector3(half.x * sx, -half.y, half.z * sz)
					p.y = _map.height_at(p)
					check(_traffic.net.near(p, 2.4).is_empty(), "something solid in a lane at %s" % p.round())
		for found: Node in node.find_children("Near_*", "MeshInstance3D", true, false):
			var mesh := found as MeshInstance3D
			var foot: Vector3 = mesh.global_position
			check_near(foot.y, _map.height_at(foot), 0.04, "%s does not stand on the ground" % mesh.name)
		node.free()


func test_lamps_are_out_by_day_and_lit_at_night_without_shadows() -> void:
	var was: StringName = TimeOfDay.current
	for pair: Array in _kinds_by_hour():
		var hour: StringName = pair[1]
		TimeOfDay.current = hour
		var node: Node3D = BodaStage.build(pair[0], Color.RED, Transform3D.IDENTITY)
		var lights: Array[Node] = node.find_children("*", "OmniLight3D", true, false)
		check(lights.size() == (0 if hour == TimeOfDay.DAY else 3), "%d lamps at %s" % [lights.size(), hour])
		for found: Node in lights:
			var light := found as OmniLight3D
			check(not light.shadow_enabled, "a lamp casts shadows")
			check(light.distance_fade_enabled and light.distance_fade_begin + light.distance_fade_length <= 90.0,
					"a lamp shines past 90 m")
		var glowing: int = 0
		for found: Node in node.find_children("*", "MeshInstance3D", true, false):
			var mesh := found as MeshInstance3D
			for surface: int in mesh.mesh.get_surface_count():
				var material := mesh.get_surface_override_material(surface) as ShaderMaterial
				glowing += int(float(material.get_shader_parameter(&"glow")) > 0.0)
		check((glowing > 0) == (hour != TimeOfDay.DAY), "%d lit surfaces at %s" % [glowing, hour])
		node.free()
	TimeOfDay.current = was


func test_leaving_the_ride_takes_every_stage_with_it() -> void:
	var map := RideMap.new(MapCatalog.MAI_MAHIU)
	tree.root.add_child(map.node)
	var before: int = tree.root.get_child_count()
	var traffic: Traffic = Traffic.for_map(map, 0.0, 3)
	tree.root.add_child(traffic)
	traffic.set_physics_process(false)
	var made: Array[Node] = traffic.find_children("Stage*", "Node3D", false, false)
	check(made.size() == traffic.stages.size() + 1, "%d nodes for %d stages and their paving" % [made.size(),
			traffic.stages.size()])
	traffic.free()
	for node: Node in made:
		check(not is_instance_valid(node), "a stage is left behind")
	check(tree.root.get_child_count() == before, "something is left in the world")
	map.node.free()


func _kinds_by_hour() -> Array[Array]:
	var found: Array[Array] = []
	for kind: String in BodaStage.info()["kinds"]:
		for hour: StringName in [TimeOfDay.DAY, TimeOfDay.DUSK, TimeOfDay.NIGHT]:
			found.append([StringName(kind), hour])
	return found


func test_a_hub_only_where_its_longer_plot_is_open_and_never_two() -> void:
	_stages()
	var hubs: int = 0
	for stage: Dictionary in _traffic.stages:
		if stage["kind"] == &"hub":
			hubs += 1
			check(BodaStages._free(_traffic, stage["frame"], BodaStages.PLOT_HALF[&"hub"]), "a Hub without room")
	check(hubs <= 1, "%d Hubs" % hubs)
	var kinds: Array = _traffic.stages.map(func(s: Dictionary) -> StringName: return s["kind"])
	check(&"wing" in kinds and &"arch" in kinds, "the map's stages: %s" % [kinds])


func test_a_hubs_paving_lies_on_the_ground_and_is_as_long_as_its_roof_needs() -> void:
	_stages()
	var all: Array[Dictionary] = _traffic.stages
	var one: Dictionary = all[0].duplicate()
	one["kind"] = &"hub"
	var only: Array[Dictionary] = [one]
	_traffic.stages = only
	var paving: MeshInstance3D = BodaStages.paving(_traffic)
	_traffic.stages = all
	var inverse: Transform3D = (one["frame"] as Transform3D).affine_inverse()
	var arrays: Array = paving.mesh.surface_get_arrays(0)
	var worst: float = 0.0
	var reach: float = 0.0
	for i: int in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		if (arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)[i].x < 0.0:
			var p: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
			worst = maxf(worst, absf(p.y - _map.height_at(p)))
			reach = maxf(reach, absf((inverse * p).x))
	check(worst <= 0.03, "paving %.3f m off the ground" % worst)
	check(reach > 7.0, "only %.1f m of paving either way" % reach)
	paving.free()
