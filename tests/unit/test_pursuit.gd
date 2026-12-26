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
	var took: float = 0.0
	for n: int in 60 * 90:
		s += 9.0 * STEP
		if s > net.lanes[lane].length:
			s = 0.0
			var next: PackedInt32Array = net.lanes[lane].next
			if next.is_empty():
				break
			lane = next[random.randi() % next.size()]
			turned += 1
		rider.global_position = net.sample(lane, s) if net.has_method(&"sample") else net.lanes[lane].points[mini(int(s / net.lanes[lane].length * net.lanes[lane].points.size()), net.lanes[lane].points.size() - 1)]
		rider.linear_velocity = net.lanes[lane].heading(s) * 9.0
		police.last_seen = rider.global_position
		police._process(STEP)
		police.alarm.raise(0, Police.HUNTS)
		await tree.physics_frame
		most = maxi(most, police.pursuit.cars.size())
		for car: EmergencyCar in police.pursuit.cars:
			if is_instance_valid(car):
				nearest = minf(nearest, car.vehicle.position.distance_to(rider.global_position))
		took += STEP
		if nearest < 35.0:
			break
	print("  %d cars, nearest %.0f m after %.0f s, %d lanes" % [most, nearest, took, turned])
	check(most >= 1, "no car came")
	check(nearest < 45.0, "none got near: %.0f m" % nearest)
	police.stand_down()
	check(police.pursuit.cars.is_empty(), "cars left over")
	lake.free()


## Shot down on the motorbike: they wake up on foot, nobody hunts them, and the bike waits at its place.
func test_who_is_shot_on_the_bike_wakes_up_on_foot() -> void:
	var profile := PlayerProfile.new()
	profile.vehicle = PlayerProfile.MOTORBIKE
	var lake: LakeSession = await _lake()
	lake.park(ParkedRide.of(profile))
	await physics_steps(20)
	var stood: Vector3 = lake.parked.body().global_position
	lake.ride_in(stood, -lake.parked.body().global_basis.z)
	await physics_steps(10)
	check(lake.mode == LakeSession.Mode.ROAD and lake.parked.riding, "not riding")
	lake._process(STEP)
	check(lake.police.ride == lake.parked.body(), "the police do not know what the player rides")
	lake.police.hunt(lake.police.at())
	lake._shot_at(20.0, stood + Vector3(20.0, 1.0, 0.0))
	check(lake.vitals.health < Vitals.FULL and lake.mode == LakeSession.Mode.ROAD, "one bullet is not the end")
	lake._shot_at(500.0, stood + Vector3(20.0, 1.0, 0.0))
	for n: int in 60 * 12:
		await tree.physics_frame
		if lake.mode == LakeSession.Mode.WALK and lake._black.modulate.a < 0.05:
			break
	check(lake.mode == LakeSession.Mode.WALK and lake.walker.visible, "not on foot")
	check(not lake.police.hunted and lake.police.alarm.level == 0, "still hunted")
	check(not lake.parked.riding and lake.parked.body().global_position.distance_to(stood) < 3.0, "the bike is not where it stands")
	check(tree.root.get_camera_3d() == lake._camera, "seen by the wrong eyes")
	lake._process(STEP)
	check(lake.police.ride == null, "still riding, for the police")
	lake.walker.place(lake.parked.body().global_position + lake.parked.body().global_basis.x * 1.2 + Vector3.UP * 0.3, Vector3.FORWARD)
	await physics_steps(20)
	var offered: Array = lake.offer()
	check(not offered.is_empty() and offered[0] == &"ride_on", "cannot get on again: %s" % [offered])
	lake.free()


## Standing down when a pursuit boat shoots the player must not read a deleted boat.
func test_standing_down_on_boat_shot_does_not_touch_freed_boat() -> void:
	var police := Police.new()
	var player := Walker.new()
	var boat := Boat.new()
	var model := BoatModel.new()
	boat.add_child(model)
	tree.root.add_child(player)
	tree.root.add_child(police)
	tree.root.add_child(boat)
	police.set_process(false)
	player.set_physics_process(false)
	police.player = player
	police.ride = boat
	police.hunted = true
	police.alarm.raise(0, Police.HUNTS)
	police.last_seen = Vector3.ZERO
	var pursuit: Pursuit = police.pursuit
	pursuit.depth = func(_at: Vector3) -> float: return 4.0
	var ended: Array[bool] = []
	pursuit.end_boat = func(b: Boat) -> void:
		if is_instance_valid(b):
			b.free()
	var crew := Pursuit.Crewed.new()
	var chaser := Boat.new()
	var chaser_model := BoatModel.new()
	chaser.add_child(chaser_model)
	tree.root.add_child(chaser)
	chaser.global_position = Vector3(0.0, -0.16, 10.0)
	crew.boat = chaser
	pursuit._man(crew)
	crew.shooter.one.person.rotation.y = 0.0
	pursuit.boats.append(crew)
	await physics_steps(1)
	police.shot.connect(func(_damage: float, _from: Vector3) -> void:
		ended.append(true)
		police.stand_down())
	for _n: int in 40:
		if not ended.is_empty():
			break
		crew.shooter._settles = 0.0
		crew.shooter._waits = 0.0
		crew.shooter.pinned = 0.0
		pursuit.step(STEP, Police.HUNTS)
	check(not ended.is_empty(), "boat shot did not fire")
	check(pursuit.boats.is_empty(), "boats not cleared on stand_down")
	boat.free()
	police.free()
	player.free()
