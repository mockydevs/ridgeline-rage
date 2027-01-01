extends TestCase
## The highway brings the player over the causeway into the real middle of Mombasa, and out again.

const WAYS: Dictionary = {&"mombasa_island": &"mombasa", &"mombasa_city_north": &"mombasa_city", &"mombasa_city_south": &"mombasa_city", &"diani_north": &"diani"}


func test_both_ends_lie_on_the_road() -> void:
	for way: StringName in WAYS:
		var place: StringName = WAYS[way]
		var map := RideMap.new(place)
		tree.root.add_child(map.node)
		await tree.process_frame
		var end: Vector2 = Journeys.WAYS[way]["end"]
		var pose: Array[Vector3] = Journeys.arrival(map, way)
		var out: Vector2 = Journeys.outward(end)
		check(map.surface_at(pose[0]).id == &"tarmac", "%s: arrives on the road, not on %s" % [way, map.surface_at(pose[0]).id])
		check(Vector2(pose[0].x, pose[0].z).distance_to(end) < 200.0, "%s: near its end" % way)
		check(Vector2(pose[1].x, pose[1].z).dot(out) < -0.5, "%s: heading in" % way)
		check(Journeys.ahead(place, pose[0], pose[1] * 10.0) == &"", "%s: not sent away on arrival" % way)
		check(not Journeys.leaves(way, pose[0], map.info.half_size), "%s: nor taken for leaving" % way)
		check(Journeys.ahead(place, pose[0], -pose[1] * 10.0) == way, "%s: announced to who turns round" % way)
		check(Journeys.leaves(way, Vector3(end.x - out.x * 20.0, 0.0, end.y - out.y * 20.0), map.info.half_size), "%s: left by its end" % way)
		# In a city one is led along the streets of its traffic.
		var traffic: Traffic = Traffic.for_map(map, 0.0) if map.node is CityMap else null
		var finder := RouteFinder.new(NavNet.for_map(map, traffic))
		var leave: Vector3 = Journeys.exit(map, way)
		var goal := Vector3(Journeys.GOALS[place].x, 0.0, Journeys.GOALS[place].y)
		check(map.surface_at(goal).id == &"tarmac", "%s: its goal is on the road" % place)
		for mode: Route.Mode in [Route.Mode.FASTEST, Route.Mode.OFF_ROAD]:
			for leg: Array in [[map.spawn_transform().origin, leave, "start to way"], [goal, leave, "goal to way"], [pose[0], goal, "way to goal"]]:
				var route: Route = finder.find_route(leg[0], Vector3.ZERO, leg[1], Vector3.ZERO, mode, RouteGuidance.START_SNAP_REACH)
				check(route.valid, "%s: %s, mode %d" % [place, leg[2], mode])
				print("LEG %s %s: %.2f km" % [place, leg[2], route.length / 1000.0])
		if traffic != null:
			traffic.free()
		map.node.free()


func test_the_highway_goes_past_the_way_in_only_once() -> void:
	# Beyond the way in, whoever got there by small streets is left alone.
	var end: Vector2 = Journeys.WAYS[&"mombasa_island"]["end"]
	var half := Vector2(2048.0, 6144.0)
	for past: float in [60.0, 400.0, 2500.0]:
		var at := Vector3(end.x, 0.0, end.y + past)
		check(Journeys.ahead(&"mombasa", at, Vector3(0.0, 0.0, 15.0)) == &"" and not Journeys.leaves(&"mombasa_island", at, half), "%.0f m past it" % past)


func test_the_country_knows_the_way() -> void:
	var ways: Array[StringName] = Journeys.plan(&"nairobi", &"mombasa_city")
	check(not ways.is_empty() and ways[0] == &"nairobi_south" and ways[-1] == &"mombasa_island", "from city to city: %s" % [ways])
	var home: Array[StringName] = Journeys.plan(&"mombasa_city", &"nairobi")
	check(home.size() == ways.size() and home[0] == &"mombasa_city_north", "and home: %s" % [home])


func test_driven_in_and_out() -> void:
	var game := Game.new()
	game.profile_path = ""
	game.fade_seconds = 0.0
	game.quit_action = func() -> void: pass
	tree.root.add_child(game)
	await _ready_(game)
	game.menu.vehicle_buttons[&"pickup"].pressed.emit()
	game.profile.place = &"mombasa"
	game.menu.explore_button.pressed.emit()
	await _ready_(game)
	for step: Array in [[&"mombasa_island", &"mombasa_city"], [&"mombasa_city_north", &"mombasa"]]:
		var way: StringName = step[0]
		check(game.drive != null, "driving")
		if game.drive == null:
			break
		var pose: Array[Vector3] = Journeys.arrival(game.drive.map, way)
		var end: Vector2 = Journeys.WAYS[way]["end"]
		game.drive.arrive(Vector3(end.x, 0.0, end.y) + pose[1] * 80.0, -pose[1])
		game.drive.car.linear_velocity = -pose[1] * 15.0
		await tree.process_frame
		await tree.process_frame
		check(game._sign.visible and game._sign.text.contains("Jomo Kenyatta"), "the road ahead is named: %s" % game._sign.text)
		var short := Vector3(end.x, 0.0, end.y) + pose[1] * 25.0
		game.drive.arrive(short, -pose[1])
		game.drive.car.linear_velocity = -pose[1] * 15.0
		for n: int in 600:
			if game.busy or game.profile.place == step[1]:
				break
			await tree.process_frame
		await _ready_(game)
		check(game.profile.place == step[1] and game.drive != null and game.drive.map.info.id == step[1], "on to %s" % step[1])
		await physics_steps(90)
		check(not game.busy and game.profile.place == step[1], "and staying there")
		if game.drive != null:
			var car: Car = game.drive.car
			check(car.global_basis.y.y > 0.95 and game.drive.map.surface_at(car.global_position).id == &"tarmac", "standing on the road")
	game.free()
	tree.paused = false


func _ready_(game: Game) -> void:
	for frame: int in 6000:
		if not game.busy:
			break
		await tree.process_frame
	await physics_steps(5)
