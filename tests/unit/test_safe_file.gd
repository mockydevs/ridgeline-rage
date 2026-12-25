extends TestCase
## The small files of the player's: swapped in whole, and never trusted.

const PATH: String = "user://test_safe_file.json"


func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_written_whole_and_read_again() -> void:
	check(SafeFile.write(PATH, {"a": 1}) and SafeFile.write(PATH, {"a": 2}), "written twice")
	check(SafeFile.read(PATH).get("a") == 2.0, "the later one counts")
	check(not FileAccess.file_exists(PATH + ".tmp"), "nothing left beside it")
	check(not SafeFile.write("user://no_such_folder/x.json", {}), "a file that cannot be written says so")
	DirAccess.remove_absolute(PATH)
	check(SafeFile.read(PATH).is_empty(), "missing is empty")
	for text: String in ["", "{\"a\": ", "[1, 2]", "null"]:
		_put(PATH, text)
		check(SafeFile.read(PATH).is_empty(), "damaged is empty: %s" % text)
	DirAccess.remove_absolute(PATH)


## Each of these stopped the town from loading its memory with a script error.
func test_damaged_memories_do_no_harm() -> void:
	var l := LakeSession.new()
	l.memory = PATH
	_put(PATH, '{"3": {"stage": [], "liking": {}, "number": "yes", "outings": null}, "4": 7, "5": {"liking": 12.0, "outings": 2}}')
	_put(l._market_file(), '{"outfit": 5, "nightlife": "no", "bought": {"mbita 1": {}, "mbita 2": 3, "mbita 3": -4}}')
	l._recall()
	l._recall_market()
	check(l.known.size() == 2 and l.known[3].stage == Acquaintance.Stage.STRANGER and not l.known[3].number_given, "a stranger again")
	check(l.known[5].liking == 12.0 and l.known[5].outings == 2, "what is sound is kept")
	check(l.outfit == "" and l.nightlife, "the usual clothes and nights")
	check(l._customer == {"mbita 1": 0, "mbita 2": 3, "mbita 3": 0}, "custom: %s" % l._customer)
	DirAccess.remove_absolute(PATH)
	DirAccess.remove_absolute(l._market_file())
	l.free()
