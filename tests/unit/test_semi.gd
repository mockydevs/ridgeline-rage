extends TestCase

func test_coupled() -> void:
	for id in CarSpec.HAULERS:
		var rig := CarRig.new(tree, id)
		var car := rig.car
		var rear := car.trailer
		var view := CarView.new()
		car.add_child(view)
		view.build(car)
		view.refresh()
		check(view.tandem.size() == 2, "tractor tandem")
		check(view._reverse[0].get_parent() == rear, "reverse lamps on trailer")
		check(rear.tyres.size() == 6, "three trailer axles")
		await rig.seconds(1.0)
		rig.input.throttle = 1
		await rig.seconds(6.0)
		rig.input.steer = 0.38
		await rig.seconds(2.0)
		var angle := rad_to_deg(car.global_basis.z.angle_to(rear.global_basis.z))
		var gap := (car.global_transform * rear.fifth).distance_to(rear.global_transform * rear.pin)
		print(id, " speed ", car.forward_speed(), " angle ", angle, " gap ", gap, " rear ", rear.global_position)
		check(car.forward_speed() > 2, "pulls loaded trailer")
		check(angle > 2 and angle < 76 and gap < 0.08, "articulation and pin")
		rig.input.steer = 0
		rig.input.throttle = 0
		rig.input.brake = 1
		await rig.seconds(5.0)
		check(absf(car.forward_speed()) < 0.5, "stops")
		rig.input.brake = 0
		await rig.seconds(0.6)
		rig.input.brake = 1
		await rig.seconds(3.0)
		print("reverse ", car.forward_speed(), " ", rear.linear_velocity.dot(-rear.global_basis.z))
		check(rear.linear_velocity.dot(-rear.global_basis.z) < -0.3, "backs up")
		car.place(Transform3D.IDENTITY)
		check(rear.global_position.is_equal_approx(rear.fifth - rear.pin), "reset aligns rig")
		rig.close()
