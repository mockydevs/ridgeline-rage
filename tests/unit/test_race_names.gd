extends RaceFixture
## The names on the grid, in the race readout and in the results.


func _names() -> CastNames:
	var names := CastNames.new()
	names.player = CharacterName.make("Wanjiru", "Ng'ang'a")
	names.rivals[&"polepole"] = CharacterName.make("Brian", "Otieno", "Polepole")
	names.rivals[&"radi"] = CharacterName.make("Faith", "Chebet", "Radi")
	names.rivals[&"kisiki"] = CharacterName.make("Kevin", "Mutua", "Kisiki")
	return names


func _hud() -> RaceHud:
	return session.get_node("RaceHud")


func test_grid_readout_and_results_show_the_names() -> void:
	await _ride()
	_race().cast_names = _names()
	session.restart_race()
	await tree.process_frame
	await tree.process_frame
	var grid: Label = _hud().grid
	check(grid.position.y > session._hud.help_panel.get_rect().end.y, "roster below the controls")
	check(grid.visible and grid.text.contains("Wanjiru Ng'ang'a (you)") and grid.text.contains("Faith \"Radi\" Chebet")
			and grid.text.contains("Brian \"Polepole\" Otieno") and grid.text.contains("Kevin \"Kisiki\" Mutua"), grid.text)
	await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 2)
	await tree.process_frame
	check(not grid.visible, "gone once away")

	var race: RivalRace = _race()
	_hold_all()
	_put_player(50.0)
	_stand_rival(0, 120.0)
	_stand_rival(1, 40.0)
	_stand_rival(2, 20.0)
	await physics_steps(10)
	await tree.process_frame
	var text: String = _hud().status.text
	check(text.contains("Ahead: Otieno ") and text.contains("Behind: Chebet "), text)
	check(not text.contains("Polepole") and not text.contains("Brian"), "short: " + text)
	_put_player(130.0)
	await physics_steps(3)
	check(race.note == "You passed Otieno", race.note)
	_stand_rival(0, 140.0)
	await physics_steps(3)
	check(race.note == "Otieno passed you", race.note)

	race.state = RivalRace.State.DONE
	await tree.process_frame
	await tree.process_frame
	var rows: String = _hud().result_detail.text
	check(rows.contains("Wanjiru Ng'ang'a (you)") and rows.contains("Faith \"Radi\" Chebet")
			and rows.contains("Kevin \"Kisiki\" Mutua"), rows)


func test_the_longest_names_fit_the_screen() -> void:
	await _ride()
	var names: CastNames = _names()
	var wide: Array[CharacterName] = [names.player]
	wide.append_array(names.rivals.values())
	for i: int in wide.size():
		wide[i].first = "W".repeat(20)
		wide[i].last = "W".repeat(19) + "ABCD"[i]
		wide[i].nickname = "M".repeat(20)
	_race().cast_names = names
	session.restart_race()
	await tree.process_frame
	await tree.process_frame
	check(_hud().grid.get_combined_minimum_size().x + _hud().grid.position.x <= 1500.0,
			"grid %.0f" % _hud().grid.get_combined_minimum_size().x)
	await physics_steps(int(RivalRace.COUNT_SECONDS * 120.0) + 2)
	await tree.process_frame
	await tree.process_frame
	check(_hud().status.get_combined_minimum_size().x <= 1920.0, "readout %.0f" % _hud().status.get_combined_minimum_size().x)
	_race().state = RivalRace.State.DONE
	await tree.process_frame
	await tree.process_frame
	check(_hud().result.get_combined_minimum_size().x <= 1920.0, "results %.0f" % _hud().result.get_combined_minimum_size().x)
	_race().cast_names = null
	await _leave()
