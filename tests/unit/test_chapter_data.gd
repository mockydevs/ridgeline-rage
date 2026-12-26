extends TestCase
## The checker of a chapter folder: the real one passes, and each kind of mistake is named.

const REAL: String = "res://data/story/kisumu"
const FOLDER: String = "user://test_chapter_data"


func _sound() -> Dictionary:
	return {
		"chapter": {"id": "c", "title": "C", "map": "kisumu", "missions": ["one", "later"]},
		"places": {"here": {"at": [0, 0], "face": [1, 0]}, "there": {"at": [10, 0]}},
		"people": {"mama": {"name": "Mama", "role": "seller", "model": "woman3", "home": "here", "age": 50}},
		"one": {"id": "one", "title": "One", "needs": [], "pay": 10, "start": "a", "steps": {
			"a": {"kind": "talk", "who": "mama", "goal": "Talk", "lines": [["mama", "Karibu."]],
				"answers": [{"say": "Asante.", "next": "b"}]},
			"b": {"kind": "go", "at": "there", "within": 2, "by": "foot", "next": "z"},
			"z": {"kind": "end", "result": "won"}}},
	}


func _load(files: Dictionary) -> ChapterData:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	for name: String in files:
		var out := FileAccess.open(FOLDER.path_join(name + ".json"), FileAccess.WRITE)
		out.store_string(files[name] if files[name] is String else JSON.stringify(files[name]))
		out.close()
	return ChapterData.load_folder(FOLDER)


## One change to the sound chapter must give an error that says `expected`.
func _mistake(expected: String, change: Callable) -> void:
	var files: Dictionary = _sound()
	change.call(files)
	var data: ChapterData = _load(files)
	check("\n".join(data.errors).contains(expected), "expected '%s', got %s" % [expected, data.errors])


func test_the_real_chapter_is_sound() -> void:
	var data: ChapterData = ChapterData.load_folder(REAL)
	check(data.ok(), "errors: %s" % "\n".join(data.errors))
	check(data.missions.has("eat_first"), "mission 1 is there")
	for id: String in data.chapter["missions"]:
		check(data.missions.has(id) or data.notes.has("mission %s is not written yet" % id), "%s is loaded or noted" % id)
	for who: String in ["margin_writer", "tuner", "expectant_mother", "thief", "songkeeper", "crossing_hand", "grandmother"]:
		check(data.people.has(who), "%s is in people.json" % who)


func test_a_mission_not_written_is_a_note() -> void:
	var data: ChapterData = _load(_sound())
	check(data.ok(), "errors: %s" % data.errors)
	check(data.notes.size() == 1 and data.notes[0].contains("later"), "notes: %s" % data.notes)
	check(data.missions.has("one"), "the written one is there")


func test_a_branch_a_ride_and_a_talk_that_cannot_work() -> void:
	_mistake("a way needs something", func(f: Dictionary) -> void:
		f["one"]["steps"]["b"] = {"kind": "branch", "ways": [{"needs": {}, "next": "z"}], "next": "z"})
	var go: Callable = func(f: Dictionary, gentle: Dictionary) -> void:
		f["one"]["steps"]["b"]["gentle"] = gentle
	_mistake("'else' names", func(f: Dictionary) -> void: go.call(f, {"least": 0.5}))
	_mistake("least", func(f: Dictionary) -> void: go.call(f, {"least": 1.5, "else": "z"}))
	_mistake("'near' must be a number below 'far'", func(f: Dictionary) -> void:
		f["one"]["steps"]["b"] = {"kind": "follow", "who": "mama", "near": 20, "far": 20, "route": ["here", "there"],
				"lost_s": 3, "next": "z"})
	_mistake("leads nowhere", func(f: Dictionary) -> void:
		f["one"]["steps"]["a"]["answers"] = [{"say": "Yes.", "next": "b", "needs": "seen"}])


func test_each_kind_of_mistake_is_named() -> void:
	_mistake("unknown place nowhere", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["at"] = "nowhere")
	_mistake("unknown person who", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["who"] = "who")
	_mistake("unknown person ghost", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["lines"] = [["ghost", "Boo."]])
	_mistake("unknown place moon", func(f: Dictionary) -> void: f["people"]["mama"]["home"] = "moon")
	_mistake("unknown step gone", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["next"] = "gone")
	_mistake("unknown step gone", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["lose"] = "gone")
	_mistake("unknown step gone", func(f: Dictionary) -> void: f["one"]["start"] = "gone")
	_mistake("unknown kind fly", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["kind"] = "fly")
	_mistake("can never be reached", func(f: Dictionary) -> void:
		f["one"]["steps"]["lonely"] = {"kind": "end", "result": "won"})
	_mistake("step b leads nowhere", func(f: Dictionary) -> void: f["one"]["steps"]["b"].erase("next"))
	_mistake("no end can be reached", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["next"] = "a")
	_mistake("goal is too long", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["goal"] = "g".repeat(61))
	_mistake("line is too long", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["lines"] = [["mama", "l".repeat(91)]])
	_mistake("answer is too long", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["answers"][0]["say"] = "s".repeat(46))
	_mistake("answer without 'next'", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["answers"][0].erase("next"))
	_mistake("when no answer's 'needs' is met", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["answers"][0]["needs"] = "x")
	_mistake("'limits_s' means nothing", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["limits_s"] = 3)
	_mistake("'within' must be a number", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["within"] = "far")
	_mistake("'at' is missing", func(f: Dictionary) -> void: f["one"]["steps"]["b"].erase("at"))
	_mistake("every free answer costs money", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["answers"][0]["money"] = -5)
	_mistake("short words", func(f: Dictionary) -> void: f["one"]["steps"]["a"]["answers"][0]["remember"] = {"x": 3})
	_mistake("'else' names unknown step", func(f: Dictionary) -> void: f["one"]["steps"]["b"]["gentle"] = {"least": 0.5, "else": "no"})
	_mistake("in a ring of branches", func(f: Dictionary) -> void:
		f["one"]["steps"]["b"] = {"kind": "branch", "ways": [{"needs": "x", "next": "z"}], "next": "y"}
		f["one"]["steps"]["y"] = {"kind": "branch", "ways": [{"needs": "x", "next": "b"}], "next": "z"})
	_mistake("age of 18", func(f: Dictionary) -> void: f["people"]["mama"]["age"] = 12)
	_mistake("needs 'at' as [x, z]", func(f: Dictionary) -> void: f["places"]["there"]["at"] = [1])
	_mistake("'needs' names no other mission", func(f: Dictionary) -> void: f["one"]["needs"] = ["nine"])


func test_a_thing_needs_no_age() -> void:
	var files: Dictionary = _sound()
	files["people"]["boat"] = {"name": "The boat", "kind": "boat", "home": "there"}
	check(_load(files).ok(), "a boat is no adult")


func test_broken_files_do_not_crash() -> void:
	_mistake("one.json: line", func(f: Dictionary) -> void: f["one"] = "{\"id\": ")
	_mistake("must hold an object", func(f: Dictionary) -> void: f["places"] = "[1, 2]")
	_mistake("people.json: the file is missing", func(f: Dictionary) -> void: f.erase("people"))
	_mistake("is no object", func(f: Dictionary) -> void: f["one"]["steps"]["b"] = 5)
	_mistake("'missions' must be a list", func(f: Dictionary) -> void: f["chapter"]["missions"] = "one")
	var files: Dictionary = _sound()
	files["one"]["steps"]["a"] = {"kind": 7}
	check(not _load(files).missions.has("one"), "a mission with mistakes is left out")


func after_file() -> void:
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))
	DirAccess.remove_absolute(FOLDER)
	await super()
