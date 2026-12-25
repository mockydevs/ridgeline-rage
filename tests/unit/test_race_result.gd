extends RaceFixture
## The finishing order with a rider who never gets there, and starting again.


func test_course_strip_tracks_the_field_in_rider_order() -> void:
	var strip := RaceHud.CourseStrip.new()
	var me := RivalRace.Standing.new()
	me.rider = 0
	me.progress = 60.0
	me.time = -1.0
	var other := RivalRace.Standing.new()
	other.rider = 1
	other.progress = 4.0
	other.time = -1.0
	strip.update_positions([me, other], 10.0, 110.0)
	check(strip.player_x == 240 and strip.rivals[0] == 0, "halfway and behind the grid")
	other.time = 35.0
	strip.update_positions([other, me], 10.0, 110.0)
	check(strip.rivals[0] == 480 and strip.player_x == 240, "finished rider stays at the line")
	strip.free()


## Everyone on the last stretch, that far before the line.
func _near_finish(back: Array) -> void:
	var race: RivalRace = _race()
	_put_player(race.finish_at - float(back[0]))
	for i: int in race.rivals.size():
		race.rivals[i].place(race.rivals[i].route.route_at(race.finish_at - float(back[i + 1])))


func test_those_home_by_time_then_those_out_on_the_trail_by_distance() -> void:
	var player: Stand = await _go()
	var race: RivalRace = _race()
	race.cast_names = CastNames.new() # by their nicknames
	race.finish_wait = 12.0
	_near_finish([90.0, 60.0, 500.0, 25.0])
	race.rivals[1].held = true
	race.rivals[1].bike.freeze = true
	_drive(player)
	var steps: int = 0
	while race.player_time < 0.0 and steps < 120 * 25:
		await tree.physics_frame
		steps += 1
	check(race.state == RivalRace.State.DONE, "over the line")
	await physics_steps(120 * 14)
	await tree.process_frame
	var order: Array = race.standings().map(func(one: RivalRace.Standing) -> int: return one.rider)
	check(order == [3, 1, 0, 2], "Kisiki, Polepole, the player, Radi: %s" % [order])
	check(race.times[3] < race.times[1] and race.times[1] < race.times[0] and race.times[2] < 0.0, "times %s" % race.times)
	check(race.timed_out() and race.position_now() == 3, "third")
	var hud: RaceHud = session.get_node("RaceHud")
	# Below them stands what one of the rivals says.
	var rows: PackedStringArray = hud.result_detail.text.get_slice("\n\n", 0).split("\n")
	check(hud.result_title.text == "Third place" and rows.size() == 4, hud.result_title.text)
	check(rows[0].begins_with("1.  Kisiki") and rows[2].begins_with("3.  You")
			and rows[3].begins_with("4.  Radi") and rows[3].contains("did not finish") and rows[3].contains("to go"),
			hud.result_detail.text)
	check(not hud.course.visible, "the course strip clears at the results")
	check(not rows[0].contains("+") and rows[2].ends_with("+%.2f s" % (race.times[0] - race.times[3]))
			and not rows[3].contains("+"), "only later finishers have a time gap")
	# Too late to count.
	race.rivals[1].held = false
	race.rivals[1].bike.freeze = false
	race.rivals[1].place(race.rivals[1].route.route_at(race.finish_at - 15.0))
	await physics_steps(120 * 6)
	check(race.rival_progress(1) >= race.finish_at - 1.0 and race.times[2] < 0.0, "no time after the race is closed")


func test_a_player_who_never_finishes_ends_up_last() -> void:
	await _go()
	var race: RivalRace = _race()
	race.finish_wait = 5.0
	_near_finish([300.0, 30.0, 45.0, 60.0])
	session.player_input.set("command", RiderInput.new())
	var steps: int = 0
	while race.state != RivalRace.State.DONE and steps < 120 * 30:
		await tree.physics_frame
		steps += 1
	await tree.process_frame
	await tree.process_frame
	var hud: RaceHud = session.get_node("RaceHud")
	check(race.state == RivalRace.State.DONE and race.player_time < 0.0, "closed without the player")
	check(race.position_now() == 4 and hud.result.visible and hud.result_title.text == "You did not finish", hud.result_title.text)
	check(hud.result_detail.text.split("\n")[3].contains("You     did not finish"), hud.result_detail.text)
