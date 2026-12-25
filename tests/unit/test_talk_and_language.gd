extends TestCase
## What the rivals say round a race, and the map in two languages.


func _race() -> RivalRace:
	var race := RivalRace.new()
	race.cast_names = CastNames.new()
	for one: RivalCharacter in RivalCharacter.roster():
		race.characters.append(one)
		race.rivals.append(null)
	return race


func test_every_rival_has_words_for_every_end() -> void:
	var race: RivalRace = _race()
	var heard: Dictionary = {}
	for n: int in 6:
		race.starts = n
		var said: String = RivalTalk.on_grid(race)
		check(said.length() > 20, "nobody speaks on the grid: %s" % said)
		heard[said] = true
		for i: int in race.characters.size():
			for when: String in ["player_won_clean", "player_won_rough", "player_lost"]:
				var line: String = RivalTalk._line(race, i, when)
				check(line.begins_with(race.name_of(i + 1)) and line.length() > 20, "no words: %d %s" % [i, when])
	check(heard.size() >= 3, "always the same words")
	race.free()


func test_map_changes_language_and_keeps_it() -> void:
	var before: String = MapText.language
	MapText.set_language("en")
	var screen := MapScreen.new()
	tree.root.add_child(screen)
	screen.open(Vector3.ZERO, Vector3.FORWARD)
	await tree.process_frame
	check(screen.close_button.text == "Close", "not English: %s" % screen.close_button.text)
	screen.language_button.pressed.emit()
	await tree.process_frame
	check(screen.close_button.text == "Funga", "not Swahili: %s" % screen.close_button.text)
	check(screen.language_button.text == "English", "no way back to English")
	check(screen.is_open and screen.canvas != null, "the map closed")
	MapText.set_language("en")
	MapText.recall()
	check(MapText.language == "sw", "not remembered")
	screen.language_button.pressed.emit()
	await tree.process_frame
	check(screen.close_button.text == "Close", "does not go back")
	screen.queue_free()
	MapText.set_language(before)
	MapText.keep()
	await tree.process_frame
