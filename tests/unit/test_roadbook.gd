extends TestCase


func test_loads_all_six_roadbook_chapters() -> void:
	var book := Roadbook.new()
	var pages: Array[Dictionary] = book.pages()
	check(pages.size() == 6, "six chapters loaded: %d" % pages.size())
	var expected: Array[StringName] = [&"mai_mahiu", &"hells_gate", &"kericho", &"kisumu", &"tsavo", &"mombasa"]
	for place: StringName in expected:
		var page: Dictionary = book.page_for(place)
		check(not page.is_empty(), "chapter exists for %s" % place)
		check(String(page.get("wonder_note", "")).length() > 20, "wonder note present for %s" % place)
		check(String(page.get("everyday_hook", "")).length() > 20, "everyday hook present for %s" % place)


func test_discover_notes_signing_and_courtesy() -> void:
	var book := Roadbook.new()
	check(book.discover(&"mai_mahiu"), "first discovery returns true")
	check(not book.discover(&"mai_mahiu"), "duplicate discovery returns false")
	check(not book.discover(&"unknown_town"), "unknown town rejected")
	check(book.discovered_count() == 1, "one chapter discovered")

	check(book.add_note(&"mai_mahiu", "  Foggy\n[b] chai [/b] was great\u202E!  "), "note accepted")
	var saved_note: String = book.note_for(&"mai_mahiu")
	check(not saved_note.contains("[") and not saved_note.contains("\n") and not saved_note.contains("\u202E"),
			"control/markup/bidi stripped: %s" % saved_note)

	check(not book.is_finished(), "not finished until signed")
	check(book.sign_last_page("Akinyi"), "last page signed")
	check(book.is_finished() and book.is_discovered(&"mombasa"), "signing marks mombasa discovered")

	book.note_courtesy(250)
	check(book.courtesy == Roadbook.MAX_COURTESY, "courtesy clamped high")
	book.note_courtesy(-400)
	check(book.courtesy == Roadbook.MIN_COURTESY, "courtesy clamped low")


func test_rumours_missions_and_phrasebook() -> void:
	var book := Roadbook.new()
	var first_r: Dictionary = book.pick_rumour(&"mai_mahiu", 0)
	var second_r: Dictionary = book.pick_rumour(&"mai_mahiu", 0)
	check(not first_r.is_empty() and not second_r.is_empty(), "rumours returned")
	check(first_r.get("id") != second_r.get("id"), "prefers unheard rumour")
	check(not book.pick_rumour(&"unlisted_village", 1).is_empty(), "fallback rumour for unknown place")

	var kinds: Array[StringName] = [&"farm_delivery", &"boda_ride", &"urgent_medicine", &"breakdown_rescue", &"courier_race", &"night_getaway"]
	for kind: StringName in kinds:
		var frame: Dictionary = book.mission_frame(kind, 1)
		check(String(frame.get(&"intro", "")).length() > 15, "mission intro for %s" % kind)
		check(String(frame.get(&"late", "")).length() > 15, "mission late line for %s" % kind)
		check(String(frame.get(&"very_late", "")).length() > 15, "mission very_late line for %s" % kind)

	check(book.learn_phrase(&"mvua"), "learn mvua")
	check(not book.learn_phrase(&"mvua"), "cannot double learn")
	check(not book.learn_phrase(&"nonexistent_word"), "reject unknown phrase")
	check(String(book.phrase_for(&"mvua").get("english", "")) == "Rain", "mvua meaning loaded")


func test_round_trip_and_damaged_save_safety() -> void:
	var book := Roadbook.new()
	book.discover(&"kisumu")
	book.add_note(&"kisumu", "Tilapia at sunset.")
	book.learn_phrase(&"habari")
	book.note_courtesy(12)
	book.sign_last_page("Otieno")
	var packed: Dictionary = book.to_dict()

	var loaded := Roadbook.new()
	loaded.from_dict(packed)
	check(loaded.is_discovered(&"kisumu") and loaded.is_discovered(&"mombasa"), "discoveries restored")
	check(loaded.note_for(&"kisumu") == "Tilapia at sunset.", "note restored")
	check(loaded.learned_phrases.has(&"habari"), "phrase restored")
	check(loaded.courtesy == 12 and loaded.signed_by == "Otieno", "courtesy and signature restored")

	# Damaged/mutated payloads must not crash or corrupt state.
	loaded.from_dict({"discovered": [123, {}, null, "unknown"], "notes": {"kisumu": 99}, "learned_phrases": "bad",
			"heard_rumours": [{}], "signed_by": [], "courtesy": NAN})
	check(loaded.discovered_count() == 0 and loaded.courtesy == 0 and loaded.signed_by.is_empty(),
			"damaged payload safely reset")
