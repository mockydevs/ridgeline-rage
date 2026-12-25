extends "res://tests/test_case.gd"
## Somebody who flees on wheels or by boat: the police come after them, by the streets and over the lake.

const STEP: float = 1.0 / 60.0


func _lake() -> LakeSession:
	var lake := LakeSession.new()
	lake.sampling = false
	tree.root.add_child(lake)
	await physics_steps(20)
	return lake


## A boat of the police comes, keeps up, shoots at a gun thief and is gone when nobody is looked for.
func test_a_boat_follows_over_the_lake() -> void:
	var lake: LakeSession = await _lake()
	var hire: Boat = lake.hire
	lake._board_hire()
	hire.place(Transform3D(Basis.looking_at(Vector3(-0.3, 0.0, -1.0)), Vector3(-925.0, -0.16, 420.0)))
	await physics_steps(2)
	var pursuit: Pursuit = lake.police.pursuit
	var hits: Array[float] = [0.0]
	var bangs: Array[int] = [0]
	lake.police.shot.connect(func(much: float, _from: Vector3) -> void: hits[0] += much)
	lake.police.bang.connect(func(_at: Vector3) -> void: bangs[0] += 1)
	lake.police.hunt(hire.global_position)
	var nearest: float = INF
	var came: int = -1
	for n: int in 60 * 40:
		lake.wish.move = Vector2(0.0, 0.55)
		lake.vitals.restore()
		await tree.physics_frame
		for crew: Pursuit.Crewed in pursuit.boats:
			if came < 0:
				came = n
			nearest = minf(nearest, crew.boat.global_position.distance_to(hire.global_position))
		if bangs[0] >= 6 and nearest < 20.0:
			break
	print("  boat after %.0f s, nearest %.0f m, %d shots, %.0f harm" % [came / 60.0, nearest, bangs[0], hits[0]])
	check(came >= 0, "no boat came")
	check(nearest < 32.0, "it did not keep up: %.0f m" % nearest)
	check(bangs[0] > 0, "they do not shoot from the boat")
	var children: int = lake.get_child_count()
	lake.police.stand_down()
	await physics_steps(3)
	check(pursuit.boats.is_empty() and lake.get_child_count() < children, "the boat is still there")
	check(lake._models.size() == 2, "its model is still known")
	lake.free()


## Cars come for a rider, look for their way anew and get near.
func test_cars_follow_through_the_streets() -> void:
	var lake: LakeSession = await _lake()
	var traffic: Traffic = lake.streets()
	check(traffic != null, "no streets")
	var police: Police = lake.police
	var rider := RigidBody3D.new()
	rider.freeze = true
	lake.add_child(rider)
	traffic.track(rider)
	var net: RoadNet = traffic.net
	var random := RandomNumberGenerator.new()
	random.seed = 5
	# Along the roads, lane by lane, at 9 m/s.
	var lane: int = 0
	for n: int in net.lanes.size():
		if net.lanes[n].node < 0 and net.lanes[n].length > 120.0 and net.lanes[n].next.size() > 0 and net.lanes[n].points[0].length() < 500.0:
			lane = n
			break
	rider.global_position = net.lanes[lane].points[0]
	police.set_process(false)
	lake.set_process(false)
	police.ride = rider
	police.hunt(rider.global_position)
	var s: float = 0.0
	var most: int = 0
	var nearest: float = INF
	var turned: int = 0
	for n: int in 60 * 45:
		s += 9.0 * STEP
		if s > net.lanes[lane].length:
			s = 0.0
			var next: PackedInt32Array = net.lanes[lane].next
			if next.is_empty():
				break
			lane = next[random.randi() % next.size()]
			turned += 1
		rider.global_position = net.sample(lane, s) if net.has_method(&"sample") else net.lanes[lane].points[mini(int(s / net.lanes[lane].length * net.lanes[lane].points.size()), net.lanes[lane].points.size() - 1)]
		rider.linear_velocity = Vector3(9.0, 0.0, 0.0)
		police.last_seen = rider.global_position
		police._process(STEP)
		police.alarm.raise(0, Police.HUNTS)
		await tree.physics_frame
		most = maxi(most, police.pursuit.cars.size())
		for car: EmergencyCar in police.pursuit.cars:
			if is_instance_valid(car):
				nearest = minf(nearest, car.vehicle.position.distance_to(rider.global_position))
	print("  %d cars, nearest %.0f m, %d lanes" % [most, nearest, turned])
	check(most >= 1, "no car came")
	check(nearest < 45.0, "none got near: %.0f m" % nearest)
	police.stand_down()
	check(police.pursuit.cars.is_empty(), "cars left over")
	lake.free()
