extends TestCase


func test_rivals_story_data_complete() -> void:
	var raw: String = FileAccess.get_file_as_string("res://data/story/rivals.json")
	var parsed: Variant = JSON.parse_string(raw)
	check(parsed is Dictionary and (parsed as Dictionary).has("rivals"), "rivals.json parses cleanly")
	var rivals: Dictionary = (parsed as Dictionary)["rivals"]
	for id: String in ["polepole", "radi", "kisiki"]:
		check(rivals.has(id), "story profile present for %s" % id)
		var entry: Dictionary = rivals[id]
		check(String(entry.get("backstory", "")).length() > 25, "backstory for %s" % id)
		check(String(entry.get("contradiction", "")).length() > 20, "contradiction for %s" % id)
		check((entry.get("pre_race", []) as Array).size() >= 2, "pre_race lines for %s" % id)
		check((entry.get("player_won_clean", []) as Array).size() >= 2, "clean win lines for %s" % id)
		check((entry.get("player_lost", []) as Array).size() >= 2, "loss lines for %s" % id)


func test_roadbook_panel_tabs_notes_and_signing() -> void:
	var book := Roadbook.new()
	book.discover(&"mai_mahiu")
	book.learn_phrase(&"habari")
	book.pick_rumour(&"mai_mahiu", 0)
	var panel := RoadbookPanel.new(book)
	check(panel.active_tab == RoadbookPanel.Tab.PAGES, "starts on pages tab")
	panel.select_page(5) # Mombasa
	panel.show_tab(RoadbookPanel.Tab.RUMOURS)
	check(panel.active_tab == RoadbookPanel.Tab.RUMOURS, "switches to rumours")
	panel.show_tab(RoadbookPanel.Tab.PHRASES)
	check(panel.active_tab == RoadbookPanel.Tab.PHRASES, "switches to phrases")
	panel.show_tab(RoadbookPanel.Tab.PAGES)
	check(panel.mood_text().length() > 10, "mood text populated")
	panel.free()
