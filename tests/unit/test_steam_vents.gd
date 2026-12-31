extends TestCase
## Steam out of the ground of a volcano: where the place says, on its ground and off its roads.


func test_vents_stand_on_the_ground() -> void:
	var land := Node3D.new()
	tree.root.add_child(land)
	var ground := func(at: Vector3) -> float: return at.x * 0.1
	check(SteamVents.put_on(land, [], ground) == null, "none where none are asked for")
	var vents: SteamVents = SteamVents.put_on(land, [[100.0, 20.0, 30.0], [-50.0, 0.0, 12.0]], ground)
	check(vents.multimesh.instance_count == 2, "one each")
	var first: Transform3D = SteamVents.place([100.0, 20.0, 30.0], ground)
	check(absf(first.origin.y - 9.7) < 0.01 and first.origin.z == 20.0, "its foot in the ground, got %s" % first.origin)
	check(absf(first.basis.get_scale().y - 30.0) < 0.01, "as high as told")
	land.free()


func test_no_vent_on_a_road() -> void:
	var found: int = 0
	for id: String in DirAccess.get_directories_at(RegionMap.PLACES):
		var place: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RegionMap.PLACES.path_join(id).path_join("place.json")))
		if not place.has("vents"):
			continue
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RegionMap.PLACES.path_join(id).path_join("map_data/map.json")))
		for vent: Array in place["vents"]:
			found += 1
			var at := Vector2(vent[0], vent[1])
			var near: float = INF
			for road: Dictionary in map["roads"]:
				for post: Array in road["points"]:
					near = minf(near, at.distance_squared_to(Vector2(post[0], post[1])))
			for post: Array in map["trail"]:
				near = minf(near, at.distance_squared_to(Vector2(post[0], post[2])))
			check(sqrt(near) > 10.0, "%s: vent at %s is %.0f m from a road" % [id, at, sqrt(near)])
	check(found > 0, "some place has vents")
