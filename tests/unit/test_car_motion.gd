extends TestCase


func test_cabin_follows_the_rendered_eye_at_speed() -> void:
	var drive := DriveSession.new()
	drive.car_id = &"saloon"
	drive.start_map = MapCatalog.TEST_PARK
	drive.traffic_share = 0.0
	tree.root.add_child(drive)
	await physics_steps(60)
	var cabin := drive.view_car
	drive._set_view(DriveSession.View.INSIDE)
	drive.car.linear_velocity = -drive.car.global_basis.z * 25.0
	var worst := 0.0
	for i: int in 24:
		await tree.process_frame
		var eye := cabin.cabin.eye_transform().origin
		await tree.create_timer(0.0).timeout
		var camera_eye := drive.get_viewport().get_camera_3d().global_position
		worst = maxf(worst, camera_eye.distance_to(cabin.cabin.to_global(eye)))
	print("Peak cabin displacement (m): ", worst)
	check(worst < 0.002, "dashboard and eye stay together at road speed")
	drive._set_view(DriveSession.View.CHASE)
	await physics_steps(4)
	drive.free()
	await physics_steps(2)
