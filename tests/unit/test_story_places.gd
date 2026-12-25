extends TestCase


func test_story_places_schema_and_nairobi_park_rumours() -> void:
	var raw: String = FileAccess.get_file_as_string("res://data/story/places.json")
	var parsed: Variant = JSON.parse_string(raw)
	check(parsed is Dictionary and (parsed as Dictionary).has("places"), "places.json parses cleanly")
	var regions: Dictionary = (parsed as Dictionary)["places"]
	var expected: Array[String] = ["mai_mahiu", "hells_gate", "kericho", "kisumu", "homa_bay", "mbita", "nairobi_park", "tsavo", "mombasa"]
	for region: String in expected:
		check(regions.has(region), "region present: %s" % region)
		var list: Array = regions[region]
		check(list.size() >= 2, "at least 2 hooks for %s" % region)
		for entry: Dictionary in list:
			check(Place.is_valid_kind_name(String(entry.get("kind", ""))), "valid Place.Kind for %s" % entry.get("id", ""))
			check(String(entry.get("note", "")).length() > 25, "rich hook note for %s" % entry.get("id", ""))
	var book := Roadbook.new()
	check(book.rumours_for(&"nairobi_park").size() >= 2, "nairobi_park rumours loaded")
