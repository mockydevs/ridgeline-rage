extends TestCase

func test_rigid_trucks_pull_and_stop() -> void:
	var previous := 0.0
	for id: StringName in CarSpec.RIGIDS:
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
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	var game: Game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	game.profile_path = path
	game.fade_seconds = 0.0
	tree.root.add_child(game)
	while game.busy:
		await tree.process_frame
	await tree.physics_frame
	for id: StringName in CarSpec.RIGIDS:
		game.menu.vehicle_buttons[id].pressed.emit()
		check(game.menu.vehicle == id, "truck menu %s" % id)
	game.menu.garage_button.pressed.emit()
	var shop = game.menu.get_child(-1)
	shop.select_model(&"nyati_460")
	check(shop.model.find_child("Simba", true, false) == null, "regional tractor has its own grille")
	shop.select_model(&"simba_660")
	var trim := shop.model.find_child("Simba", true, false) as MeshInstance3D
	check(trim != null and trim.mesh.get_faces().size() / 3 <= 700, "high-roof kit on shared chassis")
	check(shop.equipment.text.contains("14 gears"), "heavy haul gearbox")
	shop.select_model(&"nyati_460")
	check(shop.model.find_child("Simba", true, false) == null, "no carried over high roof")
	shop.select_model(&"rift_320")
	for i in CarSpec.PARTS.size():
		shop.cycle_part(i)
		shop.cycle_part(i)
	shop.buy.pressed.emit()
	check(game.profile.fleet.is_empty(), "purchase needs confirmation")
	shop.buy.pressed.emit()
	check(game.profile.equipment.get(&"rift_320") == [2, 2, 2, 2, 2], "preview saved with purchase")
	shop.drive.pressed.emit()
	await tree.process_frame
	game.menu.free_button.pressed.emit()
	while game.busy:
		await tree.process_frame
	await tree.physics_frame
	check(game.drive != null and game.drive.car.spec.id == &"rift_320", "drive from main menu")
	check(PlayerProfile.load_from(path).vehicle == &"rift_320", "save truck choice")
	if game.drive != null:
		var kit := game.drive.view_car.equipment
		check(kit != null, "garage fittings on road")
		game.drive.lamps.high_beam = true
		game.drive.lamps.step(.016)
		check(kit.lens.emission_energy_multiplier > 0.0, "auxiliary light on")
		game.drive.lamps.high_beam = false
		game.drive.lamps.step(.016)
		check(kit.lens.emission_energy_multiplier == 0.0, "auxiliary light off")
		check(CarSpec.of(&"rift_320").equipment == [0, 0, 0, 0, 0], "stock vehicle unchanged")
		game.drive._set_view(DriveSession.View.BONNET)
		game.drive._swing = PI
		game.drive._pose_bonnet()
		game.drive._set_view(DriveSession.View.INSIDE)
		await tree.process_frame
		var cab := game.drive.view_car.cabin
		check(cab != null and cab.mirrors.size() == 3, "two mirrors and a rear monitor")
		check(cab.eye_at().x > 0.5 and cab.eye_at().y > 2.0, "raised driver on the right")
		check(cab.info["redline"] * 1000 == game.drive.car.spec.redline_rpm, "diesel dial scale")
	game.free()
	tree.paused = false
	await tree.process_frame


func test_all_truck_instruments() -> void:
	for id: StringName in CarSpec.TRUCKS:
		var rig := CarRig.new(tree, id)
		var view := CarView.new()
		rig.car.add_child(view)
		view.build(rig.car)
		var lamps := CarLamps.new()
		rig.car.add_child(lamps)
		lamps.setup(rig.car, view)
		view.set_inside(true, lamps)
		var cab := view.cabin
		var knob := cab.model.find_child("LightSelector", true, false) as Node3D
		lamps.high_beam = true
		cab.update(.016)
		check(knob != null and knob.rotation.z < -.5, "selector turns with high beam")
		lamps.high_beam = false
		cab.update(.016)
		check(is_zero_approx(knob.rotation.z), "selector returns with low beam")
		var face := cab.part("Cluster")
		rig.car.freeze = true
		for fraction: float in [0.0, 0.5, 0.8]:
			rig.car.linear_velocity = Vector3.FORWARD * (140.0 * fraction / 3.6)
			rig.car.drivetrain.rpm = 3000.0 * fraction
			cab.update(0.016)
			for label: String in ["NeedleSpeed", "NeedleRevs"]:
				var tip: Vector3 = face.global_basis.inverse() * cab.part(label).global_basis.y
				var target := deg_to_rad(225.0 - 270.0 * fraction)
				check_near(angle_difference(target, atan2(tip.y, tip.x)), 0.0, 0.01, "%s %s" % [id, label])
		rig.car.drivetrain.gear = -1
		cab.update(0.016)
		check(cab.gear_text == "R", "reverse gear on the cluster")
		check(cab.mirrors[0].size == CarCabin.MIRROR_LARGE, "enlarged reversing camera")
		view.set_inside(false)
		rig.close()


func test_fleet_budget_and_persistence() -> void:
	var path := "user://test_truck_trade.json"
	var owner := PlayerProfile.new()
	owner.path = path
	check(owner.change_truck(&"city_180", 0), "purchase city")
	check(owner.change_truck(&"beba_240", 2), "purchase touring truck")
	check(not owner.change_truck(&"rift_320", 0), "no overdraft")
	check(owner.truck_balance() == 1250000, "remaining budget")
	var saved := PlayerProfile.load_from(path)
	check(saved.fleet.get(&"beba_240") == 2, "saved upholstery")
	check(saved.change_truck(&"beba_240", -1), "trade in touring truck")
	check(not saved.change_truck(&"beba_240", -1), "cannot trade the same truck twice")
	check(saved.change_truck(&"city_180", -1), "return city")
	check(saved.truck_balance() == PlayerProfile.TRUCK_BUDGET, "full refund")
	check(saved.change_truck(&"rift_320", 1), "exchange for executive truck")
	check(PlayerProfile.load_from(path).truck_balance() == 1600000, "trade persisted")

	check(not saved.fit_parts(&"city_180", [1, 1, 1, 1, 1]), "only owned trucks may be fitted")
	check(not saved.fit_parts(&"rift_320", [9, 1, 1, 1, 1]), "unknown parts rejected")
	check(saved.fit_parts(&"rift_320", [1, 2, 2, 1, 4]), "install parts")
	var restored := PlayerProfile.load_from(path)
	check(restored.equipment.get(&"rift_320") == [1, 2, 2, 1, 4], "equipment survives restart")
	check(restored.change_truck(&"rift_320", -1) and restored.equipment.is_empty(), "parts leave with truck")
