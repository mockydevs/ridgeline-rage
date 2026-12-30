extends TestCase

func test_rated_power() -> void:
	for id in CarSpec.HAULERS:
		var spec := CarSpec.of(id)
		var drive := CarDrivetrain.new(spec)
		var peak := 0.0
		for rpm in range(600, 2101, 10):
			peak = maxf(peak, drive.torque_at(rpm) * rpm * TAU / (60.0 * 745.7))
		check_near(peak, float(String(id).get_slice("_", 1)), 3.0, "peak hp " + String(id))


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


func test_drop_and_pick_up() -> void:
	var rig := CarRig.new(tree, &"nyati_460")
	var car := rig.car
	var rear := car.trailer
	var view := CarView.new()
	car.add_child(view)
	view.build(car)
	await rig.seconds(1.0)
	view.refresh()
	rear.toggle_hitch()
	view.refresh()
	check(not rear.coupled and rear.freeze and rear.legs.visible, "park trailer on legs")
	check(view._reverse[0].get_parent() == view, "tractor lights restored")
	var parked := rear.global_transform
	rig.input.throttle = 1
	await rig.seconds(2.5)
	check(car.global_position.z < -2.0, "pull clear of parked trailer")
	check(rear.global_transform.is_equal_approx(parked), "trailer holds its ground")
	rear.toggle_hitch()
	check(not rear.coupled, "reject moving tractor")
	rig.input.throttle = 0
	car.place(Transform3D(Basis.IDENTITY, Vector3(1, 0, 0)))
	await rig.seconds(.5)
	rear.toggle_hitch()
	check(not rear.coupled and rear.global_transform.is_equal_approx(parked), "reject offset hitch")
	car.place(Transform3D.IDENTITY)
	await rig.seconds(.6)
	print(rear.toggle_hitch())
	view.refresh()
	await rig.seconds(.5)
	check(rear.coupled and not rear.freeze and not rear.legs.visible, "lock pin and lift legs")
	check(car.linear_velocity.length() < .25, "no impulse on reconnect")
	check(view._reverse[0].get_parent() == rear, "trailer lamps restored")
	rig.close()


func test_payload() -> void:
	var previous := INF
	for slot in [1, 2, 0, 3]:
		var rig := CarRig.new(tree, &"kifaru_540")
		var car := rig.car
		var spec := car.spec.duplicate() as CarSpec
		spec.equipment = [0, 0, 0, 0, 0, slot, 1]
		car.trailer.joint.free()
		car.trailer.free()
		car.trailer = null
		car.spec = spec
		car.place(Transform3D.IDENTITY)
		await rig.seconds(1)
		rig.input.throttle = 1
		await rig.seconds(6)
		var speed := car.forward_speed()
		print("gross kg ", car.mass + car.trailer.mass, " speed at 6 s ", speed * 3.6)
		check(speed < previous and speed > 2, "payload reduces acceleration")
		previous = speed
		rig.close()


func test_saved_options() -> void:
	var owner := PlayerProfile.new()
	owner.path = "user://test_hauler_parts.json"
	var options := [1, 2, 1, 3, 6, 3, 2]
	check(owner.change_truck(&"nyati_460", 2, options), "buy sleeper with freight")
	var saved := PlayerProfile.load_from(owner.path)
	check(saved.equipment.get(&"nyati_460") == options, "restore sleeper configuration")
	check(not saved.fit_parts(&"nyati_460", [0, 0, 0, 0, 0, 4, 0]), "unknown cargo rejected")
	check(saved.fit_parts(&"nyati_460", [0, 0, 0, 0, 0]), "legacy five-part trim")


func test_traffic_brakes_for_parked_trailer() -> void:
	var road := TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [700.0, 0.0]])])
	var lane := road.lane_at(40.0, -2.2, Vector3.RIGHT)
	var following := road.traffic.spawn(&"lorry", lane["lane"], lane["s"], 15.0)
	var rig := CarRig.new(tree, &"nyati_460")
	var car := rig.car
	car.place(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(110, 0, -2.2)))
	await rig.seconds(.5)
	car.trailer.toggle_hitch()
	check(not car.trailer.coupled, "trailer released")
	car.place(Transform3D(Basis.IDENTITY, Vector3(135, 0, 40)))
	road.traffic.track(car)
	for i in 900:
		road.traffic.step(1.0 / 60)
		if following.speed < .1:
			break
	print("lorry ", following.position, " speed ",following.speed, " front ", following.front, " rear ", car.trailer.global_position)
	check(following.speed < .1 and following.position.x + following.front < 97.05, "stop behind dropped trailer")
	road.traffic.forget(car)
	rig.close()
	road.close()
