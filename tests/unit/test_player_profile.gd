extends TestCase
## Every test writes only under its own folder; the real user://profile.json is never touched.

const DIR: String = "user://test_profile"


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


func _sample() -> PlayerProfile:
	var profile := PlayerProfile.new()
	var build: BikeBuild = BikeBuild.stock(&"nyati_650")
	check(build.fit(&"tyre_bogbiter"), "setup: tyre fits")
	build.paint[&"primary"] = Color.html("336699")
	build.graphic = "chevron"
	build.number = 46
	profile.store(build)
	profile.selected = &"nyati_650"
	profile.assist = 2
	profile.rider = {"jacket": "ff8800", "gear": {"helmet": "white", "size": 3}}
	return profile


func _check_sample(profile: PlayerProfile, what: String) -> void:
	check(profile.selected == &"nyati_650", what + ": selected bike")
	check(profile.assist == 2, what + ": assist")
	check(profile.rider.get("jacket") == "ff8800", what + ": rider colour")
	var build: BikeBuild = profile.build_for(&"nyati_650")
	check(build.fitted.get(&"tyres") == &"tyre_bogbiter", what + ": part")
	check(build.paint.get(&"primary", Color.BLACK).to_html(false) == "336699", what + ": paint")
	check(build.graphic == "chevron" and build.number == 46, what + ": graphic and number")


func _check_defaults(profile: PlayerProfile, what: String) -> void:
	check(profile.selected == &"savanna_450" and profile.builds.is_empty() and profile.assist == 1
			and profile.rider.is_empty(), what + ": defaults")


func test_round_trip() -> void:
	var path: String = _path("round")
	check(_sample().save_to(path), "saves")
	_check_sample(PlayerProfile.load_from(path), "reload")
	check(PlayerProfile.load_from(path).path == path, "remembers its path")
	check(not FileAccess.file_exists(path + ".tmp"), "no temporary file left")


func test_missing_file_gives_defaults() -> void:
	_check_defaults(PlayerProfile.load_from(_path("missing")), "missing")


func test_keeps_one_backup_and_uses_it_when_damaged() -> void:
	var path: String = _path("backup")
	var profile: PlayerProfile = _sample()
	profile.save_to(path)
	profile.assist = 0
	profile.save_to(path)
	check(FileAccess.file_exists(path + ".bak"), "backup exists")
	check(PlayerProfile.load_from(path).assist == 0, "newest is read first")
	for damage: String in ["", "{\"version\": 1, \"selec", "[1,2,3]", "{}", "\u0001\u0002 not json"]:
		_write(path, damage)
		_check_sample(PlayerProfile.load_from(path), "damaged '%s'" % damage.c_escape())
	DirAccess.remove_absolute(path)
	_check_sample(PlayerProfile.load_from(path), "deleted main file")


func test_damaged_file_does_not_replace_the_good_backup() -> void:
	var path: String = _path("keep_good")
	_sample().save_to(path)
	_sample().save_to(path)
	_write(path, "garbage")
	_sample().save_to(path)
	_write(path, "garbage again")
	_check_sample(PlayerProfile.load_from(path), "after two damages")


func test_both_damaged_gives_defaults() -> void:
	var path: String = _path("both")
	_write(path, "nonsense")
	_write(path + ".bak", "{\"version\":")
	_check_defaults(PlayerProfile.load_from(path), "both damaged")


func test_hostile_values_are_dropped() -> void:
	var path: String = _path("hostile")
	var texts: Array[String] = [
		"{\"version\":1,\"selected\":42,\"assist\":99,\"rider\":[1],\"builds\":\"x\"}",
		"{\"version\":1,\"selected\":\"../../etc\",\"assist\":1e99,\"rider\":null,\"builds\":[]}",
		"{\"version\":\"1\"}",
		"[".repeat(5000),
		"{\"version\":1,\"rider\":" + "{\"a\":".repeat(600) + "1" + "}".repeat(600) + "}",
	]
	for text: String in texts:
		_write(path, text)
		var profile: PlayerProfile = PlayerProfile.load_from(path)
		check(profile.selected == &"savanna_450", "selected stays valid")
		check(profile.assist == 1, "assist stays valid")
		check(profile.builds.is_empty(), "no builds invented")
	_write(path, JSON.stringify({"version": 1, "builds": {
		"nyati_650": {"model": "tsavo_1000", "parts": {"tyres": "no_such", "engine": 7},
				"paint": {"primary": "zzz"}, "number": -5},
		"made_up": {"model": "made_up"}}}))
	var odd: PlayerProfile = PlayerProfile.load_from(path)
	check(odd.builds.size() == 1 and odd.builds.has(&"nyati_650"), "only real bikes")
	var build: BikeBuild = odd.build_for(&"nyati_650")
	check(build.model_id == &"nyati_650", "the key decides the model")
	check(build.fitted.is_empty() and build.paint.is_empty() and build.number >= 0, "bad fields stay stock")


func test_oversized_file_is_refused() -> void:
	var path: String = _path("big")
	_write(path, "{\"version\":1,\"assist\":2,\"pad\":\"" + "x".repeat(400000) + "\"}")
	_check_defaults(PlayerProfile.load_from(path), "oversized")


func test_unwritable_path_reports_failure() -> void:
	check(not _sample().save_to(DIR.path_join("no_such_folder/p.json")), "save fails cleanly")


func test_build_for_returns_a_copy() -> void:
	var profile: PlayerProfile = _sample()
	var build: BikeBuild = profile.build_for(&"nyati_650")
	build.number = 7
	check(profile.build_for(&"nyati_650").number == 46, "editing the copy changes nothing saved")
	check(profile.build_for(&"nope") == null, "unknown model")


func test_invalid_utf8_rejected_cleanly() -> void:
	var path: String = _path("bad_utf8")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(PackedByteArray([0x80, 0xFF, 0xC0, 0xAF, 0xED, 0xA0, 0x80]))
	file.close()
	check(SafeFile.read(path).is_empty(), "SafeFile rejects invalid UTF-8")
	check(SafeFile.read("").is_empty(), "SafeFile rejects empty path")
	var g: GraphicsSettings = GraphicsSettings.load_from(path)
	check(g.preset == GraphicsSettings.Preset.HIGH, "GraphicsSettings defaults on invalid UTF-8")
	var p: PlayerProfile = PlayerProfile.load_from(path)
	check(p.selected == PlayerProfile.DEFAULT_BIKE, "PlayerProfile defaults on invalid UTF-8")
