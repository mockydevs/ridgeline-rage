extends TestCase
## The names in the profile: kept, checked and never two alike. Writes only under its own folder.

const DIR: String = "user://test_names"


func _path(name: String) -> String:
	DirAccess.make_dir_recursive_absolute(DIR)
	var path: String = DIR.path_join(name + ".json")
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	return path


func _write(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _fulls(names: CastNames) -> Array:
	return RivalCharacter.roster().map(func(one: RivalCharacter) -> String: return names.of(one).full())


func _check_drawn(names: CastNames, what: String) -> void:
	for character: RivalCharacter in RivalCharacter.roster():
		var one: CharacterName = names.of(character)
		check(not one.first.is_empty() and not one.last.is_empty() and one.nickname == character.shown_name,
				"%s: %s" % [what, one.full()])
	check(names.clash() == "", "%s: two called %s" % [what, names.clash()])


func test_a_new_profile_draws_rivals_and_keeps_them() -> void:
	var path: String = _path("new")
	var profile: PlayerProfile = PlayerProfile.load_from(path)
	check(profile.names.fresh and profile.names.player.is_empty(), "drawn, and the player has none")
	_check_drawn(profile.names, "new")
	var before: Array = _fulls(profile.names)
	check(profile.save_to(path), "saves")
	var again: PlayerProfile = PlayerProfile.load_from(path)
	check(_fulls(again.names) == before and not again.names.fresh, "the same ones: %s" % [_fulls(again.names)])
	# Across profiles they differ.
	var others: Dictionary = {}
	for i: int in 20:
		others[str(_fulls(PlayerProfile.load_from(_path("other")).names))] = true
	check(others.size() > 10, "%d different casts in 20" % others.size())


func test_saving_the_players_and_the_rivals_names() -> void:
	var path: String = _path("round")
	var profile: PlayerProfile = PlayerProfile.load_from(path)
	profile.names.player = CharacterName.make("Wanjiru", "Ng'ang'a", "Simba")
	profile.names.rivals[&"radi"] = CharacterName.make("Faith", "Chebet", "Radi")
	profile.names.rivals[&"kisiki"] = CharacterName.make("", "", "Kisiki")
	profile.save_to(path)
	var again: PlayerProfile = PlayerProfile.load_from(path)
	check(again.names.player.full() == "Wanjiru \"Simba\" Ng'ang'a", again.names.player.full())
	check(_fulls(again.names)[1] == "Faith \"Radi\" Chebet" and _fulls(again.names)[2] == "Kisiki", "%s" % [_fulls(again.names)])
	check(FileAccess.get_file_as_string(path).contains("\"version\": 1"), "same version")


func test_an_old_profile_keeps_everything_else() -> void:
	var path: String = _path("old")
	_write(path, JSON.stringify({"version": 1, "selected": "nyati_650", "assist": 2, "rider": {}, "builds": {}}))
	var profile: PlayerProfile = PlayerProfile.load_from(path)
	check(profile.selected == &"nyati_650" and profile.assist == 2, "read")
	_check_drawn(profile.names, "old")


func test_damaged_names_become_defaults() -> void:
	for junk: Variant in [null, 5, "names", [], {"player": 3, "rivals": "x"}, {"rivals": [1, 2]},
			{"rivals": {"radi": 9, "kisiki": {"first": "%%", "last": "[b]"}, "nobody": {"first": "A"}}}]:
		var names: CastNames = CastNames.load_data(junk)
		check(names.player.is_empty() and names.rivals.size() == 3 and names.fresh, "%s" % [junk])
		_check_drawn(names, str(junk))
	var mixed: CastNames = CastNames.load_data({"player": {"first": "A\u202e[i]", "last": "W".repeat(99)},
			"rivals": {"radi": {"first": "Joy", "last": "Kendi"}}})
	check(mixed.player.first == "A" and mixed.player.last.length() == 20, "cleaned")
	check(mixed.rivals[&"radi"].full() == "Joy Kendi", "a good one is kept")


func test_no_two_riders_go_by_the_same_name() -> void:
	var rng := RandomNumberGenerator.new()
	var twice: int = 0
	for i: int in 1000:
		rng.seed = i
		twice += 0 if CastNames.load_data(null, rng).clash() == "" else 1
	check(twice == 0, "%d of 1000 casts with a name twice" % twice)
	var taken: int = 0
	for i: int in 1000:
		rng.seed = i
		var names: CastNames = CastNames.load_data({"player": {"last": "Kamau"}}, rng)
		for character: RivalCharacter in RivalCharacter.roster():
			taken += 1 if names.of(character).short() == "Kamau" else 0
	check(taken == 0, "the player's name drawn %d times" % taken)
	# A file that has one twice, apostrophes of either shape.
	var saved: CastNames = CastNames.load_data({"player": {"last": "Ochieng'"}, "rivals": {
			"polepole": {"last": "OCHIENG\u2019"}, "radi": {"first": "Joy", "last": "Kendi"},
			"kisiki": {"first": "Ruth", "last": "Kendi"}}})
	check(saved.clash() == "" and saved.player.last == "Ochieng'" and saved.rivals[&"radi"].first == "Joy", "mended")
	var classic := CastNames.new()
	check(classic.clash() == "", "the nicknames differ")
	classic.player = CharacterName.make("", "Radi")
	check(classic.clash() == "Radi", "seen")
