extends TestCase
## The map of Kenya: choosing a place far away leads there road by road, on tarmac or off it.

const PATH: String = "user://test_country/profile.json"


func test_ways_through_the_country() -> void:
	check(Array(Journeys.plan(&"hells_gate", &"nairobi_park")) == [&"hells_gate_east", &"naivasha_north", &"kinungi_south", &"mai_mahiu_east"], "by way of Naivasha and Mai Mahiu")
	check(Journeys.km_of(Journeys.plan(&"hells_gate", &"nairobi_park")) == 123, "123 km")
	check(CountryMap.about(&"mai_mahiu", &"kisumu", &"low").begins_with("275 km"), "275 km from the foot of the escarpment")
	check(Journeys.plan(&"kisumu", &"kisumu").is_empty() and Journeys.plan(&"kisumu", &"mbita").is_empty(), "no road")
	check(Journeys.by_boat(&"mbita") and Journeys.by_boat(&"homa_bay") and not Journeys.by_boat(&"kisumu"), "islands and far shores by boat")
	check(CountryMap.legs(&"hells_gate", &"mbita") == [&"hells_gate", &"naivasha", &"naivasha_town", &"nakuru", &"salgaa", &"kericho", &"kisumu", &"mbita"], "road, then boat")
	check(CountryMap.legs(&"mbita", &"mai_mahiu") == [&"mbita", &"kisumu", &"kericho", &"salgaa", &"nakuru", &"naivasha_town", &"naivasha", &"longonot", &"mai_mahiu_town", &"mai_mahiu"], "boat, then road")
	check(CountryMap.legs(&"mbita", &"kisumu") == [&"mbita", &"kisumu"], "boat only")
	for from: StringName in Journeys.WHERE:
		for to: StringName in Journeys.WHERE:
			var legs: Array[StringName] = CountryMap.legs(from, to)
			check(legs[0] == from and legs[-1] == to, "%s to %s" % [from, to])
			for stop: StringName in legs:
				check(legs.count(stop) == 1, "%s to %s comes through %s twice" % [from, to, stop])
			check(not CountryMap.about(from, to).is_empty(), "something to say about it")
	for place: StringName in Journeys.TITLES:
		check(Journeys.WHERE.has(place), "%s is on the map" % place)


func test_the_country_is_drawn_whole() -> void:
	var data: Dictionary = CountryMap.data()
	check(Geometry2D.triangulate_polygon(data["outline"]).size() > 0, "the outline can be filled")
	for part: String in ["lakes", "neighbours"]:
		for ring: PackedVector2Array in data[part]:
			check(Geometry2D.triangulate_polygon(ring).size() > 0, "%s can be filled" % part)
	for place: StringName in Journeys.WHERE:
		check(Geometry2D.is_point_in_polygon(Journeys.WHERE[place], data["outline"]), "%s lies in Kenya" % place)
	var there: PackedVector2Array = CountryMap.road(&"mai_mahiu_town", &"kisumu")
	var back: PackedVector2Array = CountryMap.road(&"kisumu", &"mai_mahiu_town")
	check(there.size() > 20 and there[0] == back[-1] and there[-1] == back[0], "one road, both ways")


func test_choosing_on_the_map() -> void:
	var map := CountryMap.new()
	tree.root.add_child(map)
	map.open(&"mai_mahiu", &"", Route.Mode.FASTEST)
	await tree.process_frame
	await tree.process_frame
	check(map.go_button.disabled == (map.selected == &""), "nothing to set before a choice")
	var got: Array = []
	map.chosen.connect(func(place: StringName, mode: Route.Mode) -> void: got.append_array([place, mode]))
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = map.to_canvas(Journeys.WHERE[&"hells_gate"])
		map._on_canvas_input(click)
	check(map.selected == &"hells_gate", "chosen by a click, got %s" % map.selected)
	map.mode_buttons[Route.Mode.OFF_ROAD].pressed.emit()
	map.go_button.pressed.emit()
	check(got == [&"hells_gate", Route.Mode.OFF_ROAD], "told: %s" % [got])
	var at := Vector2(300.0, 200.0)
	var under: Vector2 = map.to_country(at)
	map.zoom_by(1.5, at)
	check(map.to_country(at).distance_to(under) < 0.001, "zooms on what is pointed at")
	map.free()


func test_the_way_ahead_is_in_the_picture_when_it_opens() -> void:
	for from: StringName in Journeys.WHERE:
		for to: StringName in Journeys.WHERE:
			if from == to:
				continue
			var map := CountryMap.new()
			tree.root.add_child(map)
			map.open(from, to, Route.Mode.FASTEST)
			await tree.process_frame
			await tree.process_frame
			for id: StringName in [from, to]:
				check(Rect2(Vector2.ZERO, map.canvas.size).has_point(map.to_canvas(Journeys.WHERE[id])), "%s is seen on the way from %s to %s" % [id, from, to])
			map.free()


func test_highway_or_trail_down_the_escarpment() -> void:
	check(Array(Journeys.plan(&"mai_mahiu", &"kisumu", &"high", Route.Mode.FASTEST)) == [&"mai_mahiu_north", &"kinungi_north", &"naivasha_town_road", &"naivasha_town_north", &"nakuru_south", &"salgaa_south", &"kericho_south"], "by the highway, through Salgaa and Kericho")
	check(Array(Journeys.plan(&"mai_mahiu", &"kisumu", &"high", Route.Mode.OFF_ROAD)) == [&"mai_mahiu_village", &"mai_mahiu_west", &"mai_mahiu_town_north", &"longonot_north", &"naivasha_town_road", &"naivasha_town_north", &"nakuru_south", &"salgaa_south", &"kericho_south"], "down the trail")
	check(Array(Journeys.plan(&"mai_mahiu", &"kisumu", &"low")) == [&"mai_mahiu_west", &"mai_mahiu_town_north", &"longonot_north", &"naivasha_town_road", &"naivasha_town_north", &"nakuru_south", &"salgaa_south", &"kericho_south"], "straight on from the foot")
	check(Array(Journeys.plan(&"kisumu", &"nairobi_park", &"", Route.Mode.OFF_ROAD)) == [&"kisumu_kericho", &"kericho_north", &"salgaa_north", &"nakuru_north", &"naivasha_town_south", &"naivasha_south", &"longonot_east", &"mai_mahiu_town_east", &"mai_mahiu_climb", &"mai_mahiu_east"], "and up it")


func test_quick_road_or_scenic_road_to_naivasha() -> void:
	check(Array(Journeys.plan(&"mai_mahiu", &"naivasha", &"high", Route.Mode.FASTEST)) == [&"mai_mahiu_north", &"kinungi_north"], "quickest by the upper highway")
	check(Array(Journeys.plan(&"mai_mahiu", &"naivasha", &"high", Route.Mode.SCENIC))
			== [&"mai_mahiu_down", &"mai_mahiu_west", &"mai_mahiu_town_north", &"longonot_north"], "past the volcano when there is time")
	check(Array(Journeys.plan(&"mai_mahiu", &"hells_gate", &"high", Route.Mode.OFF_ROAD))
			== [&"mai_mahiu_village", &"mai_mahiu_west", &"mai_mahiu_town_north", &"longonot_north", &"naivasha_lake"], "and off the road, down the trail")


func test_every_leg_can_be_driven() -> void:
	var dirt_ways: int = 0
	for place: StringName in [&"taveta", &"siaya", &"isiolo", &"nanyuki", &"nyahururu", &"eliye", &"loitokitok", &"mount_homa", &"maralal", &"kimana", &"watamu", &"marsabit", &"lodwar", &"lamu", &"kitale", &"malindi", &"busia", &"bungoma", &"kakamega_forest", &"kakamega", &"migori", &"kisii", &"ruma", &"kwale", &"narok", &"kilifi", &"mara", &"shimba", &"mai_mahiu", &"mai_mahiu_town", &"longonot", &"naivasha", &"naivasha_town", &"hells_gate", &"nairobi_park", &"salama_emali", &"kibwezi_tsavo", &"voi_taru", &"athi_river", &"salgaa", &"meru_nithi", &"ololokwe", &"eldoret", &"iten", &"kabarnet", &"menengai", &"bogoria", &"chyulu", &"mount_kenya", &"aberdares", &"samburu", &"diani", &"amboseli", &"taita", &"suswa", &"olorgesailie",&"karura", &"kinungi", &"lake_baringo", &"mombasa", &"ngong_hills", &"magadi", &"kericho", &"nakuru", &"thika_road", &"thika_karatina", &"nyeri_muranga", &"kerugoya_embu"]:
		var map := RideMap.new(place)
		tree.root.add_child(map.node)
		var net: RoadNet = NavNet.for_map(map, null)
		var finder := RouteFinder.new(net)
		var from: Dictionary = {&"spawn": map.spawn_transform().origin}
		for way: StringName in Journeys.WAYS:
			if Journeys.WAYS[way]["from"] == place:
				from[way] = Journeys.arrival(map, way)[0]
		if Journeys.GOALS.has(place):
			from[&"goal"] = Vector3(Journeys.GOALS[place].x, 0.0, Journeys.GOALS[place].y)
		for start: StringName in from:
			for way: StringName in Journeys.WAYS:
				if Journeys.WAYS[way]["from"] != place or not start in [&"spawn", &"goal"] and Journeys.WAYS[way]["end"] == Journeys.WAYS[start]["end"]:
					continue
				var at: Vector3 = from[start]
				at.y = map.height_at(at)
				if Journeys.side_of(place, at) != Journeys.side_at(way):
					continue
				var dirt: Array[float] = []
				var end: Vector3 = Journeys.exit(map, way)
				check(Vector2(end.x, end.z).distance_to(Journeys.WAYS[way]["end"]) < 20.0, "%s: led to the end of its road" % way)
				for mode: Route.Mode in [Route.Mode.FASTEST, Route.Mode.OFF_ROAD]:
					var route: Route = finder.find_route(at, Vector3.ZERO, end, Vector3.ZERO, mode, RouteGuidance.START_SNAP_REACH)
					check(route.valid, "%s: from %s to %s, mode %d" % [place, start, way, mode])
					var off: float = 0.0
					for part: Route.Segment in route.segments:
						off += part.distance if not finder.tarmac_kinds.get(part.kind, false) else 0.0
					dirt.append(off / maxf(route.length, 1.0))
					print("LEG %s %s -> %s %s: %.1f km, %.0f%% dirt" % [place, start, way, "off-road" if mode == Route.Mode.OFF_ROAD else "fastest", route.length / 1000.0, dirt[-1] * 100.0])
				check(dirt[1] >= dirt[0] - 0.02, "off-road has no less dirt")
				dirt_ways += 1 if dirt[1] > dirt[0] + 0.1 else 0
		map.node.free()
	check(dirt_ways > 0, "somewhere off-road is another way")


func test_the_journey_leads_from_place_to_place() -> void:
	DirAccess.make_dir_recursive_absolute(PATH.get_base_dir())
	for left: String in [PATH, PATH + ".bak"]:
		if FileAccess.file_exists(left):
			DirAccess.remove_absolute(left)
	var game := Game.new()
	game.profile_path = PATH
	game.fade_seconds = 0.0
	game.quit_action = func() -> void: pass
	tree.root.add_child(game)
	await _ready_(game)
	game.menu.explore_button.pressed.emit()
	await _ready_(game)
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	game.get_viewport().push_input(tab)
	check(game.country.is_open and tree.paused, "Tab opens the map of Kenya")
	game.country.select(&"naivasha")
	game.country.set_mode(Route.Mode.TARMAC_ONLY)
	game.country.go_button.pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check(not tree.paused and not game.country.is_open, "and the ride goes on")
	var guidance: RouteGuidance = game.session.guidance
	var end: Vector2 = Journeys.WAYS[&"mai_mahiu_north"]["end"]
	check(guidance.has_route() and guidance.mode == Route.Mode.TARMAC_ONLY, "led, on tarmac: %s" % guidance.status)
	check(Vector2(guidance.destination.x, guidance.destination.z).distance_to(end) < 100.0, "to the road to Naivasha, %s" % guidance.destination)
	check(PlayerProfile.load_from(PATH).trip_to == &"naivasha" and PlayerProfile.load_from(PATH).trip_mode == Route.Mode.TARMAC_ONLY, "kept when the game is closed")
	game.travel(&"mai_mahiu_north")
	await _ready_(game)
	await tree.process_frame
	await tree.process_frame
	check(game.profile.place == &"kinungi" and game._next == &"kinungi_north", "through Kinungi, on by %s" % game._next)
	game.travel(&"kinungi_north")
	await _ready_(game)
	await tree.process_frame
	await tree.process_frame
	guidance = game.session.guidance
	check(guidance != null, "led there too")
	if guidance == null:
		game.free()
		return
	check(game.profile.place == &"naivasha", "in the next place")
	check(guidance.has_route() or game.profile.trip_to == &"", "led on, or there: %s" % guidance.status)
	print("TRIP at Naivasha: route %s, %.0f m, trip %s" % [guidance.has_route(), guidance.route.length if guidance.has_route() else 0.0, game.profile.trip_to])
	if guidance.has_route():
		guidance.clear()
		guidance.status = &"arrived"
		await tree.process_frame
	check(game.profile.trip_to == &"" and game._news.contains("Naivasha"), "arrived: %s" % game._news)
	# By boat at the end.
	game._on_place_chosen(&"mbita", Route.Mode.SCENIC)
	await tree.process_frame
	await tree.process_frame
	check(guidance.has_route(), "led back towards the lake")
	game.travel(&"naivasha_north")
	await _ready_(game)
	game.travel(&"kinungi_south")
	await _ready_(game)
	await tree.process_frame
	await tree.process_frame
	if game._next != &"mai_mahiu_down":
		check(false, "down by the highway, %s" % game._next)
		game.free()
		return
	check(game._next == &"mai_mahiu_down", "down by the highway, %s" % game._next)
	var ride: RideSession = game.session
	game.travel(game._next)
	await _ready_(game)
	await tree.process_frame
	await tree.process_frame
	check(game.session == ride and ride.bike.global_position.y < Journeys.FOOT and game._next == &"mai_mahiu_west", "at the foot of it without loading, %s" % ride.bike.global_position)
	check(ride.guidance.has_route(), "and on to the west")
	game.travel(&"mai_mahiu_west")
	await _ready_(game)
	await tree.process_frame
	await tree.process_frame
	check(game.profile.place == &"mai_mahiu_town" and game._next == &"mai_mahiu_town_north", "through the town, %s" % game._next)
	# By the volcano, the lake, Nakuru, Salgaa and Kericho; the last of those roads ends at Kisumu.
	game.travel(&"kericho_south")
	await _ready_(game)
	await tree.process_frame
	await tree.process_frame
	check(game.profile.trip_to == &"mbita" and game._news.contains("boat"), "told of the boat: %s" % game._news)
	game._end_trip()
	game.free()
	tree.paused = false


func _ready_(game: Game) -> void:
	for i: int in 6000:
		await tree.process_frame
		if not game.busy:
			return
	check(false, "the screen never came")


func test_the_line_waits_for_somebody_beside_the_road() -> void:
	var map := RideMap.new(&"mai_mahiu")
	tree.root.add_child(map.node)
	var guidance := RouteGuidance.new(NavNet.for_map(map, null))
	guidance.mode = Route.Mode.OFF_ROAD
	var start: Transform3D = map.spawn_transform()
	check(guidance.set_destination_at(Vector3(-736.0, 0.0, 2047.0), start.origin, -start.basis.z, 0.0), "led down the trail")
	var line: PackedVector3Array = guidance.route.points.duplicate()
	# Fallen into the bush 40 m from the trail, turning about.
	for n: int in 40:
		guidance.update(Vector3(1358.0, 664.0, -1156.0), Vector3.FORWARD.rotated(Vector3.UP, n), 1.0 + n * 0.25)
	check(guidance.reroute_count == 0 and guidance.route.points == line, "the line stays, %d reroutes" % guidance.reroute_count)
	map.node.free()


## Nyeri lies nearer to Nairobi by Kenol, and nearer to Karatina and Meru by Kiganjo.
func test_two_roads_to_nyeri() -> void:
	check(Journeys.plan(&"thika_road", &"nyeri_muranga") == [&"kenol_muranga"], "from Nairobi by Kenol")
	check(Journeys.plan(&"nyeri_muranga", &"thika_road") == [&"muranga_south"], "to Nairobi by Kenol")
	check(Journeys.plan(&"thika_karatina", &"nyeri_muranga") == [&"kiganjo_nyeri"], "from Karatina by Kiganjo")
	check(Journeys.plan(&"meru_nithi", &"nyeri_muranga") == [&"nithi_south", &"kerugoya_north", &"kiganjo_nyeri"], "from Meru by Embu and Kiganjo")
	check(Journeys.plan(&"thika_road", &"thika_karatina") == [&"superhighway_north"], "to Karatina on the superhighway")
