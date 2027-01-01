extends TestCase
## The board on the equator stands where a main road crosses the line, beside the road.


func test_only_main_roads_that_cross_have_one() -> void:
	var roads: Array = [{"kind": "trunk", "points": [[0, -50], [10, 50], [10, 90]]}, {"kind": "track", "points": [[900, -50], [900, 50]]},
			{"kind": "primary", "points": [[2000, 5], [2000, 80]]}, {"kind": "trunk", "points": [[20, -50], [30, 50]]}]
	var found: Array[Dictionary] = EquatorSign.crossings(roads, 0.0)
	check(found.size() == 1 and found[0]["at"].is_equal_approx(Vector2(5, 0)), "one board for two lanes, none for a track: %s" % [found])
	check(EquatorSign.crossings(roads, 500.0).is_empty(), "none away from the line")


func test_meru_lies_on_the_equator() -> void:
	var map := RegionMap.new(&"meru_nithi")
	tree.root.add_child(map)
	var boards: Array[Node] = map.find_children("EquatorSign*", "MeshInstance3D", false, false)
	check(boards.size() == 1, "%d boards" % boards.size())
	for board: Node3D in boards:
		check(absf(board.position.z + map.offset().y) < EquatorSign.ASIDE + 1.0, "it stands on the line")
		check(EquatorSign.bare(map).has(Vector3(board.position.x, board.position.z, EquatorSign.CLEAR)), "no plant stands before it")
		check(absf(board.position.y - map.height_at(board.position)) < 0.5, "it stands on the ground")
	map.queue_free()
