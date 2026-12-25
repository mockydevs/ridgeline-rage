extends TestCase
## The rider over a real ride: no snapping or flipping while the bike accelerates, turns, brakes,
## crosses bumps and jumps.

const LIMIT: float = 14.0 ## rad/s for any bone, against the bike


func test_no_sudden_jumps_over_a_scripted_ride() -> void:
	# One rider whose right hand slips at the landing, one whose left hand does.
	for temperament: int in [7919, 15838]:
		await _ride(temperament)


func _ride(temperament: int) -> void:
	var ride := RideHarness.new(self)
	var visual := BikeVisual.new()
	ride.bike.add_child(visual)
	visual.set_detail(2)
	visual.build(ride.bike.spec, BikeCatalog.bike(&"savanna_450").look)
	var figure := RiderFigure.new()
	figure.temperament = temperament
	tree.root.add_child(figure)
	await ride.place(TestPark.JUMPS_X, 135.0)
	figure.setup(ride.bike, visual)

	var skeleton: Skeleton3D = null
	var last: Array[Quaternion] = []
	var worst: float = 0.0
	var where: String = ""
	var stood: float = 0.0
	var sat: float = 1.0
	# seconds, throttle, steer, brake, weight
	var script: Array = [[0.5, 0.0, 0.0, 0.0, 0.0], [2.5, 0.6, 0.0, 0.0, 0.0], [1.5, 0.5, 0.0, 0.0, -1.0],
		[1.0, 0.0, 0.0, 1.0, 1.0], [1.5, 0.2, 0.6, 0.0, 0.0], [1.5, 0.2, -0.6, 0.0, 0.0], [0.5, 0.0, 0.5, 0.6, 0.0],
		[2.0, 0.25, -0.7, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0, 0.0]]
	for part: Array in script:
		for frame: int in int(part[0] * 60.0):
			ride.input.throttle = part[1]
			ride.input.steer = part[2]
			ride.input.front_brake = part[3]
			ride.input.weight = part[4]
			await ride.step(2)
			visual.pose(ride.bike.balance.steer_angle, ride.bike.front_wheel.compression,
					ride.bike.rear_wheel.compression, 0.0, 0.0)
			figure.update_pose(1.0 / 60.0)
			skeleton = figure.pose.skeleton
			for bone: int in skeleton.get_bone_count():
				var turned: Quaternion = skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
				if last.size() > bone:
					var rate: float = last[bone].angle_to(turned) * 60.0
					if rate > worst:
						worst = rate
						where = "%s at %.1f m/s" % [skeleton.get_bone_name(bone), ride.bike.forward_speed()]
					last[bone] = turned
				else:
					last.append(turned)
			stood = maxf(stood, figure.intent.stand)
			sat = minf(sat, figure.intent.stand)
	print("  fastest bone %.1f rad/s (%s); stand %.2f to %.2f; crashed %s" % [worst, where, sat, stood, ride.bike.is_crashed])
	check_between(worst, 0.5, LIMIT, "bone angular speed")
	check(sat < 0.1 and stood > 0.8, "the ride covers both sitting and standing")
	check(not ride.bike.is_crashed, "the scripted ride stays upright")

	# The same again over a jump, where the body has the most to do.
	await ride.place(TestPark.JUMPS_X, 115.0)
	figure.on_respawn()
	ride.input.steer = 0.0
	ride.input.front_brake = 0.0
	ride.launch(13.0)
	last.clear()
	worst = 0.0
	var dip: float = 0.0
	var chin: float = 0.0
	var rise: float = 0.0
	var sunk: float = 0.0
	for frame: int in 240:
		ride.hold_line(TestPark.JUMPS_X)
		ride.hold_speed(13.0)
		await ride.step(2)
		visual.pose(ride.bike.balance.steer_angle, ride.bike.front_wheel.compression,
				ride.bike.rear_wheel.compression, 0.0, 0.0)
		figure.update_pose(1.0 / 60.0)
		dip = minf(dip, figure.intent.absorb)
		chin = maxf(chin, figure.intent.nod.x)
		rise = maxf(rise, (figure.intent.absorb - sunk) * 60.0)
		sunk = figure.intent.absorb
		for bone: int in skeleton.get_bone_count():
			var turned: Quaternion = skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
			if last.size() > bone:
				worst = maxf(worst, last[bone].angle_to(turned) * 60.0)
				last[bone] = turned
			else:
				last.append(turned)
	print("  over the jump: fastest bone %.1f rad/s, hips dipped %.0f mm" % [worst, -dip * 1000.0])
	print("  landing: chin %.2f rad, up again at %.2f m/s" % [chin, rise])
	check_between(worst, 0.5, LIMIT, "bone angular speed over a jump")
	check_between(dip, -0.27, -0.05, "legs soak up the landing")
	check_between(rise, 0.1, 0.68, "and stand up again without hurry")
	figure.free()
	await ride.free_bike()
