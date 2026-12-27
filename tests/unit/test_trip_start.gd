extends TestCase

const PATH: String = "user://tests/trip_start.json"


## At Voi the car stands facing Nairobi. Whoever sets off for Mombasa does not drive 2 km the wrong way to turn.
func test_a_trip_starts_the_right_way() -> void:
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
	var saloon: Button = game.menu.vehicle_buttons[&"saloon"]
	saloon.button_pressed = true
	saloon.pressed.emit()
	game.profile.place = &"voi_taru"
	game.menu.explore_button.pressed.emit()
	await _ready_(game)
	check(game.drive != null and game.profile.place == &"voi_taru", "driving at Voi")
	if game.drive == null:
		game.free()
		return
	var car: Car = game.drive.car
	game.drive.traffic.spawning = false
	game.drive.traffic.clear()
	# Somebody is just coming where the car would be put.
	for found: Dictionary in game.drive.traffic.net.near(car.global_position, 9.0):
		var lane: RoadNet.Lane = game.drive.traffic.net.lanes[found["lane"]]
		if lane.node < 0 and lane.heading(found["s"]).dot(-car.global_basis.z) < -0.8:
			check(game.drive.traffic.spawn(&"lorry", found["lane"], found["s"] - 8.0, 0.0) != null, "a lorry stands on the other side")
	var lengths: Dictionary = {}
	for to: StringName in [&"mombasa", &"kibwezi_tsavo"]:
		var end: Vector2 = Journeys.WAYS[&"taru_south" if to == &"mombasa" else &"voi_north"]["end"]
		game._on_place_chosen(to, Route.Mode.FASTEST)
		await tree.process_frame
		await tree.process_frame
		var guidance: RouteGuidance = game.drive.guidance
		check(guidance.has_route(), "led to %s" % to)
		var away: Vector2 = end - Vector2(car.global_position.x, car.global_position.z)
		lengths[to] = guidance.route.length / away.length()
		check(lengths[to] < 1.15, "to %s: %.0f m of road for %.0f m" % [to, guidance.route.length, away.length()])
		check(Vector2(-car.global_basis.z.x, -car.global_basis.z.z).dot(away.normalized()) > 0.5, "facing the way to %s" % to)
		await physics_steps(120)
		check(car.global_basis.y.y > 0.95 and car.global_position.y < game.drive.map.height_at(car.global_position) + 1.0, "it stands on the road")
	# Somebody who is driving is never turned round.
	car.linear_velocity = -car.global_basis.z * 15.0
	var before: Vector3 = car.global_basis.z
	game._on_place_chosen(&"mombasa", Route.Mode.FASTEST)
	await tree.process_frame
	await tree.process_frame
	check(car.global_basis.z.dot(before) > 0.95, "not while driving")
	print("TRIP START: %s" % lengths)
	game.free()
	tree.paused = false


func _ready_(game: Game) -> void:
	for frame: int in 6000:
		if not game.busy:
			break
		await tree.process_frame
	await physics_steps(5)
