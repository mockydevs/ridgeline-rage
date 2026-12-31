extends TestCase
## The landmarks of Nairobi and Kisumu stand on the footprints of the real buildings, at their height, in place of the plain ones.

static var _map: CityMap


func _city() -> CityMap:
	if not is_instance_valid(_map):
		_map = CityMap.new(&"nairobi")
		tree.root.add_child(_map)
		share(_map)
		_map.show_blocks()
		await physics_steps(2)
	return _map


func test_every_landmark_stands_where_the_real_one_does() -> void:
	var map: CityMap = await _city()
	var marks: Node = map.find_child("Landmarks", true, false)
	check(marks != null, "Nairobi has landmarks")
	var found: Dictionary = map.landmark_buildings()
	check(found.size() == 18, "each entry of city.json lies in a building of its own")
	check(marks.get_child_count() == found.size(), "one model each")
	var models: Array[Node] = marks.get_children()
	for n: int in models.size():
		var index: int = found.keys()[n]
		var model := models[n] as MeshInstance3D
		var box: AABB = model.transform * model.mesh.get_aabb()
		var footprint := Rect2(map.buildings()[index]["shape"][0][0], map.buildings()[index]["shape"][0][1], 0.0, 0.0)
		for corner: Array in map.buildings()[index]["shape"]:
			footprint = footprint.expand(Vector2(corner[0], corner[1]))
		var stands := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		check(footprint.grow(3.5).encloses(stands), "%s keeps to its outline: %s in %s" % [model.name, stands, footprint])
		check(box.end.y - model.position.y >= 5.0, "%s has walls" % model.name)
		var tris: int = 0
		for surface: int in model.mesh.get_surface_count():
			tris += model.mesh.surface_get_array_len(surface) / 3
		check(tris < 15000, "%s is no heavier than it need be: %d" % [model.name, tris])


func test_landmarks_are_as_high_as_in_life() -> void:
	var map: CityMap = await _city()
	for row: Array in [["GreyTower", 140.0], ["BlueTwins", 110.0], ["CreamTwins", 120.0], ["BlueCrown", 99.1], ["BellSlabs", 69.9], ["BronzeTower", 125.0]]:
		var model := map.find_child(row[0], true, false) as MeshInstance3D
		check(absf(model.mesh.get_aabb().end.y - float(row[1])) < 1.5, "%s is %.0f m high" % row)


func test_no_plain_tower_hides_in_a_landmark_and_none_is_hollow() -> void:
	var map: CityMap = await _city()
	for index: int in map.landmark_buildings():
		var ring := PackedVector2Array()
		for corner: Array in map.buildings()[index]["shape"]:
			ring.append(Vector2(corner[0], corner[1]))
		var a: Vector2 = ring[0].lerp(ring[1], 0.5)
		var out: Vector2 = LandmarkParts.out_of(LandmarkParts.turned_right(ring.duplicate()), 0)
		if not Geometry2D.is_point_in_polygon(a - out * 0.3, ring):
			out = -out
		# One walks in under the roof of a platform, over its edge.
		var level: float = map.ground_at(a) + (0.25 if CityLandmarks.OPEN.has(map.landmark_buildings()[index]["as"]) else 2.0)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(a.x + out.x * 3.0, level, a.y + out.y * 3.0), Vector3(a.x - out.x * 3.0, level, a.y - out.y * 3.0), 1)
		check(not map.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "one cannot walk into landmark %d" % index)


func test_the_light_is_on_at_night() -> void:
	var map: CityMap = await _city()
	map.light_windows(0.5)
	check(CityLandmarks._glass.get_shader_parameter(&"evening") == 0.5, "rooms are lit")
	map.light_windows(0.0)
	check(CityLandmarks._glass.get_shader_parameter(&"evening") == 0.0, "and dark by day")


func test_kisumu_has_its_own_landmarks() -> void:
	var map := CityMap.new(&"kisumu")
	_map.get_parent().remove_child(_map)
	tree.root.add_child(map)
	map.show_blocks()
	check(map.landmark_buildings().size() == 3, "the plot drawn round the town hall does not hide it")
	for known: String in ["TownHall", "BlueBelts", "RibbedDomes"]:
		check(map.find_child(known, true, false) != null, "%s is modelled" % known)
	tree.root.remove_child(map)
	map.free()
	tree.root.add_child(_map)
