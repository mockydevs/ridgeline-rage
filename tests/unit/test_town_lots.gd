extends TestCase
## The gardens, building sites and kiosks on a town's open plots, and the poles along its streets.


func test_plots_keep_off_streets_and_houses_and_are_made_near_who_looks() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var yards := map.get_node("Yards") as TownYards
	var lots := yards.get_node("Lots") as TownLots
	var kinds: Dictionary = {}
	for plot: Dictionary in lots.plots:
		kinds[plot["kind"]] = int(kinds.get(plot["kind"], 0)) + 1
		var at: Vector2 = plot["at"]
		for x: float in [-0.5, 0.0, 0.5]:
			for z: float in [-0.5, 0.0, 0.5]:
				var spot: Vector2 = at + plot["way"] * float(plot["wide"]) * x + (plot["way"] as Vector2).orthogonal() * float(plot["deep"]) * z
				check(yards.is_free(spot, 1.0), "a plot in the way at %s" % spot)
	check(kinds.size() == TownLots.Kind.size() and lots.plots.size() > 400, "plots: %s" % kinds)
	for foot: Vector3 in lots.poles:
		check(map.road_clearance(foot) > 0.2, "a pole in the road at %s" % foot)
	# The pieces round one plot are made, and go again once nobody is near.
	var place: Vector2 = lots.plots[0]["at"]
	var eye: Vector3 = lots.global_transform * Vector3(place.x, 2.0, place.y)
	await _follow(lots, eye)
	var made: int = lots._shown.size()
	check(made > 0 and made < lots._pieces.size(), "%d of %d pieces made" % [made, lots._pieces.size()])
	var bodies: int = lots.find_children("*", "StaticBody3D", true, false).size()
	check(bodies > 0, "nothing to bump into")
	await _follow(lots, eye + Vector3(9000.0, 0.0, 0.0))
	check(lots._shown.is_empty(), "%d pieces stay" % lots._shown.size())
	# To go in the middle of making a piece does no harm.
	lots.follow(eye)
	map.free()


func _follow(lots: TownLots, eye: Vector3) -> void:
	for n: int in 3000:
		lots.follow(eye)
		if lots._task < 0:
			lots.follow(eye)
			if lots._task < 0:
				return
		await tree.process_frame
	check(false, "the pieces never get finished")
