extends TestCase
## One world: riding off by the end of a road brings the player to the next place, and back.

const PATH: String = "user://test_journeys/profile.json"


func test_every_way_is_a_real_road_and_leads_back() -> void:
	for way: StringName in Journeys.WAYS:
		var one: Dictionary = Journeys.WAYS[way]
		check(Journeys.WAYS[one["by"]]["by"] == way and Journeys.WAYS[one["by"]]["to"] == one["from"], "%s leads back" % way)
	for place: StringName in Journeys.TITLES:
		check(ResourceLoader.exists("res://assets/journeys/%s.jpg" % place), "a picture of %s" % place)
	for place: StringName in [&"mai_mahiu", &"mai_mahiu_town", &"longonot", &"naivasha", &"hells_gate", &"nairobi_park", &"salama_emali"]:
		var map := RideMap.new(place)
		tree.root.add_child(map.node)
		await tree.process_frame
		for way: StringName in Journeys.WAYS:
			if Journeys.WAYS[way]["from"] != place:
				continue
			var end: Vector2 = Journeys.WAYS[way]["end"]
			var pose: Array[Vector3] = Journeys.arrival(map, way)
			var out: Vector2 = Journeys.outward(end)
			check(Vector2(pose[0].x, pose[0].z).distance_to(end) < 200.0, "%s: arrives near its end, %s" % [way, pose[0]])
			check(map.inside(pose[0], Journeys.EDGE + 5.0), "%s: well on the map" % way)
			check(map.surface_at(pose[0]).id in [&"tarmac", &"murram", &"dry_murram", &"dirt", &"gravel"], "%s: on the road, not on %s" % [way, map.surface_at(pose[0]).id])
			check(Journeys.ahead(place, pose[0], pose[1] * 10.0) == &"", "%s: not sent away on arrival" % way)
			var told: StringName = Journeys.ahead(place, pose[0], -pose[1] * 10.0)
			check(told != &"" and Journeys.WAYS[told]["end"] == end and (told == way or Journeys.WAYS[way].has("led")), "%s: announced to who turns round" % way)
			var edge := Vector3(end.x, 0.0, end.y) - Vector3(out.x, 0.0, out.y) * 20.0
			check(Journeys.leaves(way, edge, map.info.half_size), "%s: left by its end" % way)
			check(not Journeys.leaves(way, edge + Vector3(out.y, 0.0, out.x) * 400.0, map.info.half_size), "%s: and nowhere else" % way)
		map.node.free()


func test_from_the_escarpment_to_the_lake_and_back() -> void:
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
	check(game.menu != null and game.menu.explore_button.has_focus(), "a new player is asked to explore first")
	game.menu.explore_button.pressed.emit()
	await _ready_(game)
	check(game.session != null and game.session.map.info.id == &"mai_mahiu" and game.menu == null, "on the escarpment")
	game.travel(&"mai_mahiu_west")
	await _ready_(game)
	check(game.session != null and game.session.map.info.id == &"mai_mahiu_town", "in the town at the foot of it")
	# To the end of the road west, on the bike and at speed.
	var bike: Bike = game.session.bike
	var pose: Array[Vector3] = Journeys.arrival(game.session.map, &"mai_mahiu_town_west")
	game.session._place(game.session._ground_pose(pose[0], -pose[1]))
	bike.linear_velocity = -pose[1] * 15.0
	await tree.physics_frame
	await tree.process_frame
	await tree.process_frame
	check(game._sign.visible and game._sign.text.contains("Kisumu"), "the road ahead is named")
	var out: Vector2 = Journeys.outward(Journeys.WAYS[&"mai_mahiu_town_west"]["end"])
	var edge: Vector3 = Vector3(-2048.0, 0.0, 1163.7) - Vector3(out.x, 0.0, out.y) * 30.0
	game.session._place(game.session._ground_pose(edge, -pose[1]))
	bike.linear_velocity = -pose[1] * 15.0
	await _until(func() -> bool: return game.busy)
	await _ready_(game)
	check(game.lake != null and game.session == null and game.lake.place == &"kisumu", "by the lake")
	check(PlayerProfile.load_from(PATH).place == &"kisumu", "remembered")
	if game.lake == null:
		game.free()
		return
	var parked: ParkedRide = game.lake.parked
	check(parked.riding and game.lake.mode == LakeSession.Mode.ROAD, "still riding, into town")
	check(parked.body().global_position.x > 900.0 and -parked.body().global_basis.z.x < 0.0, "by the road from the east: %s" % parked.body().global_position)
	check(not game.busy, "and not sent straight back")
	# Out again on the other side of the dual carriageway.
	var away: Vector3 = Vector3(33.0, 0.0, 35.0).normalized()
	parked.arrive(Vector3(951.0, 0.0, 290.0), away)
	parked.body().linear_velocity = away * 15.0
	await tree.process_frame
	await tree.process_frame
	check(game._sign.visible and game._sign.text.contains("Mai Mahiu"), "the road out is named")
	parked.arrive(Vector3(990.0, 0.0, 333.2), away)
	parked.body().linear_velocity = away * 15.0
	await _until(func() -> bool: return game.busy)
	await _ready_(game)
	check(game.session != null and game.lake == null and game.session.map.info.id == &"mai_mahiu_town", "back in Mai Mahiu")
	if game.session != null:
		check(game.session.bike.global_position.x < -1850.0, "where the road from the lake comes in: %s" % game.session.bike.global_position)
		await tree.create_timer(1.0).timeout
		check(not game.busy and not game.session.bike.is_crashed, "standing on the road")
	game.free()
	tree.paused = false


func _ready_(game: Game) -> void:
	await tree.process_frame
	await _until(func() -> bool: return not game.busy)


func _until(done: Callable) -> void:
	for n: int in 3000:
		if done.call():
			return
		await tree.process_frame
	check(false, "waited too long")


func test_by_car_and_over_the_lake() -> void:
	var game := Game.new()
	game.profile_path = ""
	game.fade_seconds = 0.0
	game.quit_action = func() -> void: pass
	tree.root.add_child(game)
	await _ready_(game)
	game.menu.vehicle_buttons[&"pickup"].pressed.emit()
	game.profile.place = &"mbita"
	game.menu.explore_button.pressed.emit()
	await _ready_(game)
	check(game.lake != null and game.lake.place == &"mbita" and game.lake.parked.session == null, "no car on the island shore")
	game.lake._load_place(&"kisumu")
	check(game.lake.parked.visible, "it waited in Kisumu")
	await tree.process_frame
	var views: Array[Node] = game.lake.parked.find_children("*", "CarView", true, false)
	check(views.size() == 1 and (views[0] as Node3D).global_position.distance_to(game.lake.parked.body().global_position) < 0.1, "and is drawn where it stands")
	check(views.size() == 1 and (views[0] as Node3D).is_visible_in_tree(), "to be seen")
	var parked: ParkedRide = game.lake.parked
	game.lake.walker.place(parked.body().global_position + parked.body().global_basis.z * 3.6 + Vector3.UP * 0.2, Vector3.FORWARD)
	await tree.physics_frame
	var offered: Array = game.lake.offer()
	check(not offered.is_empty(), "something to do behind the pickup")
	check(parked.within_reach(game.lake.walker.global_position), "it can be reached from behind too")
	game.travel(&"kisumu_road")
	await _ready_(game)
	check(game.drive != null and game.lake == null and game.drive.car_id == &"pickup", "on in the pickup")
	if game.drive != null:
		var car: Car = game.drive.car
		check(car.global_position.x < -1850.0 and -car.global_basis.z.x > 0.0, "on the road from the lake, heading in: %s" % car.global_position)
		check(not game.busy, "and not sent straight back")
		# Towards the end of the road again: the sign, but no word of the map's end.
		car.linear_velocity = car.global_basis.z * 30.0
		await tree.process_frame
		await tree.process_frame
		game.drive._watch_stuck(0.0)
		check(game._sign.visible, "the road ahead is named")
		check(game.drive.nearing_edge(), "where the map's end would be announced")
		check(not game.drive._hint.visible, "but is not: one word about the road ahead, not two")
		game.drive._rolled = 100.0
		game.drive.way_ahead = true
		game.drive._stuck = 100.0
		car.linear_velocity = Vector3.ZERO
		car.input.throttle = 1.0
		game.drive._watch_stuck(0.0)
		check(game.drive._hint.visible, "a car that is stuck is still helped")
		car.linear_velocity = car.global_basis.z * 30.0
		await tree.process_frame
		await tree.process_frame
		game.drive.set_paused(true)
		check(not game._sign.visible, "nothing over the pause menu")
		game.drive.set_paused(false)
	game._on_menu_requested()
	await _ready_(game)
	check(game.menu != null and game.menu.place == &"mai_mahiu_town" and game.menu.explore_button.has_focus(), "Explore goes on from there")
	game.free()
	tree.paused = false


func test_out_of_the_garage_into_the_place_where_the_player_is() -> void:
	var game := Game.new()
	game.profile_path = ""
	game.fade_seconds = 0.0
	game.quit_action = func() -> void: pass
	tree.root.add_child(game)
	await _ready_(game)
	game.profile.place = &"kisumu"
	game.menu.garage_button.pressed.emit()
	check(game.profile.mode == PlayerProfile.EXPLORE and game.garage != null, "in the garage")
	game.garage.ui.ride_button.pressed.emit()
	await _ready_(game)
	check(game.lake != null and game.session == null and game.garage == null and game.lake.place == &"kisumu", "by the lake, not riding over it")
	# From a ride into the garage and out on another build: the ride that waited is gone.
	game.profile.place = &"hells_gate"
	game._on_menu_requested()
	await _ready_(game)
	game.profile.place = &"hells_gate"
	game.menu.explore_button.pressed.emit()
	await _ready_(game)
	check(game.session != null and game.session.map.info.id == &"hells_gate", "at Hell's Gate, whatever map the quick ride has")
	game._on_garage_requested()
	await _ready_(game)
	game.garage.ui.ride_button.pressed.emit()
	await _ready_(game)
	check(game.session != null and game.session.is_inside_tree() and game.session.map.info.id == &"hells_gate" and game.garage == null, "still there")
	game.free()
	tree.paused = false
