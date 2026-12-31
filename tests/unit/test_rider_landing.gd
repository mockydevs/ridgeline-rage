extends TestCase
## Down from a drop, however high: the hips sink, rise gently and do not bob a second time.


func test_stands_up_softly_from_low_and_high_drops() -> void:
	var ride := RideHarness.new(self)
	var visual := BikeVisual.new()
	ride.bike.add_child(visual)
	visual.set_detail(2)
	visual.build(ride.bike.spec, BikeCatalog.bike(&"savanna_450").look)
	var figure := RiderFigure.new()
	figure.temperament = 7919
	tree.root.add_child(figure)
	for drop: float in [0.3, 1.5]:
		await ride.place(0.0, 190.0)
		figure.setup(ride.bike, visual)
		ride.launch(10.0)
		var trace: PackedFloat32Array = []
		for frame: int in 360:
			if frame == 120:
				var lifted: BikeState = ride.bike.get_state()
				lifted.position.y += drop
				ride.bike.apply_state(lifted)
			ride.hold_speed(10.0)
			await ride.step(2)
			visual.pose(ride.bike.balance.steer_angle, ride.bike.front_wheel.compression,
					ride.bike.rear_wheel.compression, 0.0, 0.0)
			figure.update_pose(1.0 / 60.0)
			trace.append(figure.intent.absorb)
		var low: int = 120
		for i: int in range(120, 240):
			if trace[i] < trace[low]:
				low = i
		var settled: float = trace[trace.size() - 1]
		var depth: float = settled - trace[low]
		var rise: float = 0.0
		var up: int = -1
		var again: float = 0.0
		for i: int in range(low + 1, trace.size()):
			rise = maxf(rise, (trace[i] - trace[i - 1]) * 60.0)
			if up < 0 and trace[i] >= settled - 0.1 * depth:
				up = i
			elif up >= 0:
				again = maxf(again, settled - trace[i])
		var seconds: float = (up - low) / 60.0
		print("  %.1f m: dipped %.0f mm, rose at %.2f m/s, up after %.2f s, bobbed %.0f%%" %
				[drop, -trace[low] * 1000.0, rise, seconds, 100.0 * again / depth])
		check(depth > 0.07, "the legs soak up a %.1f m drop" % drop)
		check_between(rise, 0.1, 0.68, "and come up softly after %.1f m" % drop)
		check(up > 0 and seconds < 1.5, "standing again in good time after %.1f m" % drop)
		check(again < 0.11 * depth, "without bobbing after %.1f m" % drop)
	figure.free()
	await ride.free_bike()
