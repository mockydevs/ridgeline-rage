extends TestCase
## The small life of the player's own car: it trembles with its engine, feels the grain of the road, and
## stands still when nobody is in it.


func test_the_car_is_never_made_of_glass() -> void:
	var drive := DriveSession.new()
	drive.car_id = &"saloon"
	drive.start_map = MapCatalog.TEST_PARK
	drive.traffic_share = 0.0
	tree.root.add_child(drive)
	await physics_steps(60)
	var idle: Vector2 = await _shaking(drive, 0.0)
	var road: Vector2 = await _shaking(drive, 14.0)
	print("  shaking up and down: %.2f mm at a standstill, %.1f mm at 50 km/h; nose %.3f and %.3f deg"
			% [idle.x * 1000.0, road.x * 1000.0, rad_to_deg(idle.y), rad_to_deg(road.y)])
	check_between(idle.x, 0.0002, 0.0015, "the engine is felt")
	check_between(road.x, 0.0015, 0.012, "so is the road")
	check_between(rad_to_deg(road.y), 0.02, 0.4, "and it rocks the car a little")
	drive.view_car.set_people(false)
	await tree.process_frame
	await tree.process_frame
	check(drive.view_car.shake == Transform3D.IDENTITY, "nothing trembles in an empty car")
	drive.free()
	await physics_steps(2)


## Range of the height in m, range of the nose in rad, over a second and a half. The wheels stay where the car has them.
func _shaking(drive: DriveSession, speed: float) -> Vector2:
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var lifted: float = 0.0
	for i: int in 180:
		drive.car.linear_velocity = -drive.car.global_basis.z * speed + Vector3(0.0, drive.car.linear_velocity.y, 0.0)
		await tree.physics_frame
		await tree.process_frame
		if i < 60:
			continue
		var shake: Transform3D = drive.view_car.shake
		var now := Vector2(shake.origin.y, asin(shake.basis.z.y))
		low = low.min(now)
		high = high.max(now)
		var wheel: Node3D = drive.view_car.wheels[0]
		var steady: Vector3 = (drive.view_car.global_transform * shake.affine_inverse()).affine_inverse() * wheel.global_position
		lifted = maxf(lifted, Vector2(steady.x, steady.z).distance_to(Vector2(drive.view_car._rest[0].origin.x, drive.view_car._rest[0].origin.z)))
	check(lifted < 0.0005, "the wheels keep their place, off by %.2f mm" % (lifted * 1000.0))
	return high - low


func test_the_beads_hang_the_way_the_car_pulls() -> void:
	for id: StringName in CarSpec.IDS:
		var drive := DriveSession.new()
		drive.car_id = id
		drive.start_map = MapCatalog.TEST_PARK
		drive.traffic_share = 0.0
		tree.root.add_child(drive)
		await physics_steps(60)
		drive._set_view(DriveSession.View.INSIDE)
		var cabin: CarCabin = drive.view_car.cabin
		drive.set_process(false)
		drive.view_car.set_process(false)
		cabin.set_process(false)
		var beads := cabin.model.find_child("Beads", true, false) as Node3D
		check(beads != null, "%s has beads on its mirror" % id)
		if beads == null:
			drive.free()
			continue
		# Braking, then a bend to the right: where the lower end goes, in the car's own directions.
		for pull: Vector3 in [Vector3(0.0, 0.0, 6.0), Vector3(5.0, 0.0, 0.0)]:
			var end := Vector3.ZERO
			var most: float = 0.0
			for i: int in 600:
				# The car stands: only what the cabin is told about its speed changes.
				cabin._velocity = drive.car.linear_velocity - drive.car.global_basis * pull / 60.0
				cabin.update(1.0 / 60.0)
				end = beads.basis * Vector3.DOWN
				most = maxf(most, Vector2(end.x, end.z).length())
			var way := Vector3(-signf(pull.x), 0.0, -signf(pull.z))
			check(end.dot(way) > 0.35, "%s: pulled %s the beads hang %s" % [id, pull, end])
			check(most > end.dot(way) * 1.2, "%s: they swing past that place first" % id)
		drive.free()
		await physics_steps(2)
