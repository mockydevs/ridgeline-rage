class_name ChapterSave
extends RefCounted
## What is won and remembered of a chapter, the money given and taken, and the last save step, in a
## file of its own (profile.json is never touched). Nothing in the file is trusted; an unreadable one
## is kept beside it as <path>.bad.

const DEFAULT_PATH: String = "user://chapter_save.json"
const VERSION: int = 1
const MAX_ENTRIES: int = 128
const MAX_TEXT: int = 128
const MAX_MONEY: int = 100000000

var path: String = DEFAULT_PATH ## empty: nothing is kept
var won: Array[String] = []
var memory: Dictionary = {} ## name -> true, false or a word
var given: int = 0 ## all money the chapter has paid the player
var taken: int = 0 ## all money the player has paid in it
var checkpoint: Dictionary = {} ## {mission, step, memory, given, taken, comfort}


func _init(p_path: String = DEFAULT_PATH) -> void:
	path = p_path


func is_won(mission: String) -> bool:
	return won.has(mission)


func win(mission: String, remembered: Dictionary, p_given: int, p_taken: int) -> void:
	if not won.has(mission):
		won.append(mission)
	memory.merge(remembered, true)
	pay(p_given, p_taken)
	checkpoint = {}


func pay(p_given: int, p_taken: int) -> void:
	given = clampi(given + p_given, 0, MAX_MONEY)
	taken = clampi(taken + p_taken, 0, MAX_MONEY)


func keep() -> void:
	if path.is_empty():
		return
	var out: Dictionary = {"version": VERSION, "won": won, "memory": memory, "given": given, "taken": taken,
			"checkpoint": checkpoint}
	if not SafeFile.write(path, out):
		push_warning("The chapter could not be saved")


func load_from_disk() -> Error:
	won = []
	memory = {}
	given = 0
	taken = 0
	checkpoint = {}
	if path.is_empty() or not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND
	var root: Dictionary = SafeFile.read(path)
	if SafeFile.number(root.get("version")) != float(VERSION):
		_keep_bad_file()
		return ERR_FILE_CORRUPT
	if root.get("won") is Array:
		for id: Variant in root["won"]:
			if won.size() < MAX_ENTRIES and id is String and not won.has(id):
				won.append((id as String).left(MAX_TEXT))
	memory = _clean_memory(root.get("memory"))
	given = _money(root.get("given"))
	taken = _money(root.get("taken"))
	var at: Variant = root.get("checkpoint")
	if at is Dictionary and at.get("mission") is String and at.get("step") is String:
		checkpoint = {"mission": (at["mission"] as String).left(MAX_TEXT), "step": (at["step"] as String).left(MAX_TEXT),
				"memory": _clean_memory(at.get("memory")), "given": _money(at.get("given")),
				"taken": _money(at.get("taken")), "comfort": clampf(SafeFile.number(at.get("comfort"), 1.0), 0.0, 1.0)}
	return OK


func _keep_bad_file() -> void:
	var bad: String = path + ".bad"
	if not FileAccess.file_exists(bad) and DirAccess.copy_absolute(path, bad) != OK:
		push_warning("The unreadable chapter save could not be kept aside")


static func _money(value: Variant) -> int:
	return int(clampf(SafeFile.number(value), 0.0, MAX_MONEY))


static func _clean_memory(raw: Variant) -> Dictionary:
	var clean: Dictionary = {}
	if not raw is Dictionary:
		return clean
	for key: Variant in raw:
		if clean.size() >= MAX_ENTRIES or not key is String:
			continue
		var value: Variant = raw[key]
		if value is String:
			clean[(key as String).left(MAX_TEXT)] = (value as String).left(MAX_TEXT)
		elif value is bool:
			clean[(key as String).left(MAX_TEXT)] = value
	return clean
