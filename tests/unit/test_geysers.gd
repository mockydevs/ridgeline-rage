extends TestCase
## Hot springs that spout: on dry ground, off the roads, with bare ground round them.


func test_springs_stand_on_dry_ground_off_the_roads() -> void:
	var found: int = 0
	for id: String in DirAccess.get_directories_at(RegionMap.PLACES):
		var place: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RegionMap.PLACES.path_join(id).path_join("place.json")))
		if not place.has("geysers"):
			continue
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RegionMap.PLACES.path_join(id).path_join("map_data/map.json")))
		for spring: Array in place["geysers"]:
			found += 1
			var at := Vector2(spring[0], spring[1])
			var near: float = INF
			for road: Dictionary in map["roads"]:
				for post: Array in road["points"]:
					near = minf(near, at.distance_to(Vector2(post[0], post[1])))
			for post: Array in map["trail"]:
				near = minf(near, at.distance_to(Vector2(post[0], post[2])))
			check(near > Geysers.mound_radius(spring[2]) + 2.0, "%s: spring at %s is %.0f m from a road" % [id, at, near])
			for pond: Dictionary in map.get("ponds", []):
				var ring := PackedVector2Array()
				for post: Array in pond["points"]:
					ring.append(Vector2(post[0], post[1]))
				check(not Geometry2D.is_point_in_polygon(at, ring), "%s: spring at %s lies under water" % [id, at])
	check(found > 10, "the springs of Bogoria")


func test_water_mounds_and_steam() -> void:
	var land := Node3D.new()
	tree.root.add_child(land)
	var ground := func(at: Vector3) -> float: return 5.0 + at.x * 0.1
	check(Geysers.put_on(land, [], ground) == null, "none where none are asked for")
	var made: Geysers = Geysers.put_on(land, [[10.0, 20.0, 2.0], [-30.0, 0.0, 1.0]], ground)
	check((made.get_node("Water") as MultiMeshInstance3D).multimesh.instance_count == 2, "a jet each")
	check(land.has_node("SteamVents"), "steam over them")
	var box: AABB = made.global_transform * (made.get_node("Mounds") as MeshInstance3D).get_aabb()
	check(box.has_point(Vector3(10.0, 6.3, 20.0)) and box.size.x > 40.0, "mounds on the ground, got %s" % box)
	check(Geysers.bare([[10.0, 20.0, 2.0]])[0].z > Geysers.mound_radius(2.0), "nothing grows close by")
	land.free()
