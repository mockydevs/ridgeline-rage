extends TestCase

func test_rigid_trucks_pull_and_stop() -> void:
	var previous := 0.0
	for id: StringName in CarSpec.TRUCKS:
		var rig := CarRig.new(tree, id)
		var view := CarView.new()
		rig.car.add_child(view)
		view.build(rig.car)
		check(view.wheels.size() == 4, "four wheel positions for %s" % id)
		await rig.seconds(1.0)
		rig.input.throttle = 1.0
		await rig.seconds(18.0)
		var speed := rig.car.forward_speed() * 3.6
		print("%s at 18 s: %.1f km/h in gear %d" % [id, speed, rig.car.drivetrain.gear])
		check(speed > maxf(35.0, previous), "useful acceleration in power order for %s" % id)
		previous = speed
		rig.input.throttle = 0.0
		rig.input.brake = 1.0
		await rig.seconds(6.0)
		check(absf(rig.car.forward_speed()) < 0.5, "stop %s" % id)
		rig.close()

func test_truck_menu_and_drive() -> void:
	var path := "user://test_rigid_truck_profile.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	game.profile_path = path
	game.fade_seconds = 0.0
	tree.root.add_child(game)
	while game.busy:
		await tree.process_frame
	await tree.physics_frame
	for id: StringName in CarSpec.TRUCKS:
		game.menu.vehicle_buttons[id].pressed.emit()
		check(game.menu.vehicle == id, "truck menu %s" % id)
	game.menu.free_button.pressed.emit()
	while game.busy:
		await tree.process_frame
	await tree.physics_frame
	check(game.drive != null and game.drive.car.spec.id == &"rift_320", "drive from main menu")
	check(PlayerProfile.load_from(path).vehicle == &"rift_320", "save truck choice")
	if game.drive != null:
		game.drive._set_view(DriveSession.View.BONNET)
		game.drive._swing = PI
		game.drive._pose_bonnet()
		game.drive._set_view(DriveSession.View.INSIDE)
		check(game.drive.view == DriveSession.View.CHASE, "skip missing cab")
	game.free()
	tree.paused = false
	await tree.process_frame
