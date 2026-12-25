extends TestCase
## Jobs through the real ride: offered, taken, carried, delivered and paid.


func _ride() -> RideSession:
	var session := RideSession.new()
	session.start_map = MapCatalog.MAI_MAHIU
	tree.root.add_child(session)
	for i: int in 5:
		await tree.physics_frame
	return session


func _end(session: RideSession) -> void:
	tree.paused = false
	session.queue_free()
	await tree.physics_frame
	await tree.physics_frame


func _stand_at(session: RideSession, at: Vector3) -> void:
	session._place(session._ground_pose(at, Vector3.FORWARD))
	for i: int in 90:
		await tree.physics_frame


func test_both_jobs_can_be_done_one_after_the_other() -> void:
	var session: RideSession = await _ride()
	var jobs: RideJobs = session.jobs
	check(jobs.jobs().size() == 2, "expected two jobs here")
	check(not jobs.keeps, "a ride without a profile would write the player's file")
	session.go_to_job()
	for i: int in 90:
		await tree.physics_frame
	check(jobs.offered != null and jobs.offered.id == &"farm_delivery", "the farm job is not offered")
	var alone: float = session.bike.mass
	jobs.take(jobs.offered)
	await tree.process_frame
	check(is_equal_approx(session.bike.mass, alone + 28.0), "the crates weigh nothing")
	check(jobs._crates != null and jobs._crates.is_visible_in_tree(), "no crates to be seen")
	await _stand_at(session, jobs.runner.active.goal_position)
	for i: int in 60:
		await tree.physics_frame
	check(jobs.runner.state == MissionRunner.State.COMPLETED, "not delivered: %s" % jobs.runner.last_result)
	check(jobs.save.total_earned > 500, "paid %d" % jobs.save.total_earned)
	check(is_equal_approx(session.bike.mass, alone), "the load is still on")
	check(session.story.courtesy > 0 and not session.story.heard_rumours.is_empty(), "nothing heard from the customer")

	jobs._result_left = 0.0
	for i: int in 3:
		await tree.physics_frame
	check(jobs.offered != null and jobs.offered.id == &"boda_ride", "no passenger where the farm job ends")
	jobs.take(jobs.offered)
	for i: int in 4:
		await tree.process_frame
	var pillion: Pillion = jobs._pillion
	check(pillion != null, "nobody got on")
	if pillion != null:
		var bike: Transform3D = session._visual.global_transform.affine_inverse()
		var rider: RiderFigure = session._rider
		var hips: Vector3 = pillion._pose.joint[RiderPose.HIPS]
		check(hips.z - rider.pose.joint[RiderPose.HIPS].z > 0.22, "the passenger sits in the rider: %s" % [hips])
		check((bike * pillion.person.global_position).length() < 0.01, "the passenger is not on the bike")
	await _end(session)


func test_a_fall_throws_the_passenger_and_spoils_the_ride() -> void:
	var session: RideSession = await _ride()
	var jobs: RideJobs = session.jobs
	jobs.take(MissionCatalog.mission(&"boda_ride"))
	await tree.process_frame
	session.bike.linear_velocity = -session.bike.global_basis.z * 8.0
	await tree.physics_frame
	session.bike.is_crashed = true
	for i: int in 30:
		await tree.physics_frame
		await tree.process_frame
	check(jobs._pillion != null and jobs._pillion.thrown(), "the passenger stayed on a crashed bike")
	check(jobs.runner.falls == 1, "the fall was not counted")
	session.respawn()
	for i: int in 5:
		await tree.physics_frame
		await tree.process_frame
	check(not jobs._pillion.thrown(), "the passenger did not get back on")
	jobs.give_up()
	check(session.bike._cargo == 0.0, "still loaded after giving up")
	await _end(session)


func test_the_roadbook_opens_from_the_pause_menu() -> void:
	var session: RideSession = await _ride()
	check(session.story.is_discovered(&"mai_mahiu"), "arriving did not find the page")
	session.set_paused(true)
	session._pause_menu.roadbook_button.pressed.emit()
	var panel: RoadbookPanel = null
	for child: Node in session.get_children():
		if child is RoadbookPanel:
			panel = child
	check(panel != null, "no roadbook")
	if panel != null:
		panel.closed.emit()
	check(session._pause_menu.visible, "the pause menu did not come back")
	await _end(session)
