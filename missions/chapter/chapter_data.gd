class_name ChapterData
extends RefCounted
## One story chapter as read from its folder (chapter.json, places.json, people.json and a file for
## each mission), checked as a whole. A mistake becomes a line in `errors`, never a crash, and a
## mission with a mistake is left out, so that the runner only ever sees sound ones.

const KINDS: Array[String] = ["go", "talk", "carry", "ride_with", "follow", "catch", "wait", "branch", "end"]
const BY: Array[String] = ["foot", "bike", "boat", "any"]
const HOURS: Array[String] = ["day", "dusk", "night"]
const MAX_GOAL: int = 60
const MAX_LINE: int = 90
const MAX_SAY: int = 45
const MAX_BYTES: int = 262144
const ADULT: int = 18
const MAX_WORD: int = 24 ## a word that is remembered
const EVERY_STEP: Array[String] = ["kind", "goal", "limit_s", "lose", "lines", "save"]
## The keys a kind needs, and those it may have besides.
const NEEDED: Dictionary = {
	"go": ["at", "within", "by", "next"], "talk": ["who"], "carry": ["what", "from", "at", "within", "next"],
	"ride_with": ["who", "at", "least", "next"], "follow": ["who", "near", "far", "route", "lost_s", "next"],
	"catch": ["who", "within", "next"], "wait": ["next"], "branch": ["ways", "next"], "end": ["result"],
}
const MAY: Dictionary = {"go": ["gentle"], "talk": ["answers", "next"], "ride_with": ["within"], "wait": ["hour", "seconds"]}

var chapter: Dictionary = {}
var places: Dictionary = {} ## id -> {at, face, note}
var people: Dictionary = {} ## id -> {name, role, model, home, age}, or {name, kind, home} for a thing
var missions: Dictionary = {} ## id -> mission, only the sound ones
var errors: PackedStringArray = []
var notes: PackedStringArray = [] ## worth knowing, but no mistake


static func load_folder(folder: String) -> ChapterData:
	var data := ChapterData.new()
	data._load(folder)
	return data


func ok() -> bool:
	return errors.is_empty()


## Where a place lies, x and z of the map. Height comes from the ground.
func spot(place: String) -> Vector2:
	var at: Array = places[place]["at"]
	return Vector2(at[0], at[1])


func _load(folder: String) -> void:
	chapter = _read(folder, "chapter.json")
	places = _read(folder, "places.json")
	people = _read(folder, "people.json")
	_check_places()
	_check_people()
	if chapter.is_empty():
		return
	for key: String in ["id", "title", "map"]:
		if not _is_text(chapter.get(key)):
			errors.append("chapter.json: '%s' is missing" % key)
	var listed: Variant = chapter.get("missions")
	if not listed is Array or (listed as Array).is_empty():
		errors.append("chapter.json: 'missions' must be a list of mission names")
		return
	for entry: Variant in listed as Array:
		if not _is_text(entry) or not String(entry).is_valid_filename():
			errors.append("chapter.json: %s is no mission name" % str(entry))
			continue
		var id: String = entry
		var file: String = id + ".json"
		if not FileAccess.file_exists(folder.path_join(file)):
			notes.append("mission %s is not written yet" % id)
			continue
		var before: int = errors.size()
		var mission: Dictionary = _read(folder, file)
		if not mission.is_empty():
			_check_mission(id, mission, listed)
		if errors.size() == before:
			missions[id] = mission


func _read(folder: String, file: String) -> Dictionary:
	var path: String = folder.path_join(file)
	if not FileAccess.file_exists(path):
		errors.append("%s: the file is missing" % file)
		return {}
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.size() > MAX_BYTES or bytes.has(0) or not SafeFile.is_valid_utf8(bytes):
		errors.append("%s: too big or not a text file" % file)
		return {}
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK:
		errors.append("%s: line %d: %s" % [file, json.get_error_line() + 1, json.get_error_message()])
		return {}
	if not json.data is Dictionary or (json.data as Dictionary).is_empty():
		errors.append("%s: must hold an object with something in it" % file)
		return {}
	return json.data


func _check_places() -> void:
	for id: String in places.keys():
		var place: Variant = places[id]
		if not place is Dictionary or not _is_pair((place as Dictionary).get("at")) \
				or (place as Dictionary).has("face") and not _is_pair(place["face"]):
			errors.append("places.json: %s needs 'at' as [x, z], and 'face' likewise if given" % id)
			places.erase(id)


func _check_people() -> void:
	for id: String in people.keys():
		var person: Variant = people[id]
		if not person is Dictionary:
			errors.append("people.json: %s is no object" % id)
			people.erase(id)
			continue
		var before: int = errors.size()
		# A thing that moves, such as a boat, has a kind and no age.
		var thing: bool = person.has("kind")
		for key: String in ["name", "kind", "home"] if thing else ["name", "role", "model", "home"]:
			if not _is_text(person.get(key)):
				errors.append("people.json: %s has no '%s'" % [id, key])
		if _is_text(person.get("home")) and not places.has(person["home"]):
			errors.append("people.json: %s lives at unknown place %s" % [id, person["home"]])
		if not thing and (not _is_number(person.get("age")) or float(person["age"]) < ADULT):
			errors.append("people.json: %s must have an age of %d or more" % [id, ADULT])
		if errors.size() > before:
			people.erase(id)


func _check_mission(id: String, mission: Dictionary, listed: Array) -> void:
	var file: String = id + ".json"
	if not (mission.get("id") is String and mission["id"] == id):
		errors.append("%s: 'id' must be %s" % [file, id])
	if not _is_text(mission.get("title")):
		errors.append("%s: 'title' is missing" % file)
	if not _is_number(mission.get("pay")):
		errors.append("%s: 'pay' must be a number" % file)
	if not mission.get("needs") is Array:
		errors.append("%s: 'needs' must be a list of missions" % file)
	else:
		for needed: Variant in mission["needs"]:
			if not needed is String or not listed.has(needed) or needed == id:
				errors.append("%s: 'needs' names no other mission of the chapter: %s" % [file, str(needed)])
	var steps: Variant = mission.get("steps")
	if not steps is Dictionary or (steps as Dictionary).is_empty():
		errors.append("%s: 'steps' is missing" % file)
		return
	var first: Variant = mission.get("start")
	if not (first is String and (steps as Dictionary).has(first)):
		errors.append("%s: 'start' names unknown step %s" % [file, str(first)])
	for name: String in (steps as Dictionary):
		_check_step(file, name, steps[name], steps)
	if first is String and (steps as Dictionary).has(first):
		_check_ways(file, first, steps)


func _check_step(file: String, name: String, value: Variant, steps: Dictionary) -> void:
	var here: String = "%s: step %s" % [file, name]
	if not value is Dictionary:
		errors.append("%s is no object" % here)
		return
	var step: Dictionary = value
	var kind: Variant = step.get("kind")
	if not (kind is String and KINDS.has(kind)):
		errors.append("%s has unknown kind %s" % [here, str(kind)])
		return
	var needed: Array = NEEDED[kind]
	var may: Array = MAY.get(kind, [])
	# A misspelled key would otherwise be passed over in silence.
	for key: String in step:
		if not (EVERY_STEP.has(key) or needed.has(key) or may.has(key)):
			errors.append("%s: '%s' means nothing for %s" % [here, key, kind])
	for key: String in needed:
		if not step.has(key):
			errors.append("%s leads nowhere: no 'next'" % here if key == "next" else "%s: '%s' is missing" % [here, key])
	for key: String in ["next", "lose"]:
		if step.has(key) and not (step[key] is String and steps.has(step[key])):
			errors.append("%s: '%s' names unknown step %s" % [here, key, str(step[key])])
	for key: String in ["at", "from"]:
		if step.has(key):
			_check_place(here, step[key])
	if step.has("who") and not (step["who"] is String and people.has(step["who"])):
		errors.append("%s: unknown person %s" % [here, str(step["who"])])
	for key: String in ["within", "limit_s", "seconds", "far", "lost_s"]:
		if step.has(key) and not (_is_number(step[key]) and float(step[key]) > 0.0):
			errors.append("%s: '%s' must be a number above 0" % [here, key])
	if step.has("goal"):
		_check_text(here + ": goal", step["goal"], MAX_GOAL)
	if step.has("what") and not _is_text(step["what"]):
		errors.append("%s: 'what' must name a thing" % here)
	if step.has("save") and not step["save"] is bool:
		errors.append("%s: 'save' must be true or false" % here)
	if step.has("lines"):
		_check_lines(here, step["lines"])
	match kind:
		"go":
			if step.has("by") and not (step["by"] is String and BY.has(step["by"])):
				errors.append("%s: 'by' must be foot, bike, boat or any" % here)
			if step.has("gentle"):
				_check_gentle(here, step["gentle"], steps)
		"branch":
			_check_branch(here, step, steps)
		"talk":
			_check_talk(here, step, steps)
		"ride_with":
			if step.has("least") and not (_is_number(step["least"]) and float(step["least"]) >= 0.0 and float(step["least"]) <= 1.0):
				errors.append("%s: 'least' must be from 0.0 to 1.0" % here)
		"follow":
			if not (_is_number(step.get("near")) and _is_number(step.get("far")) and float(step["near"]) >= 0.0 and float(step["near"]) < float(step["far"])):
				errors.append("%s: 'near' must be a number below 'far'" % here)
			var route: Variant = step.get("route")
			if step.has("route") and not (route is Array and not (route as Array).is_empty()):
				errors.append("%s: 'route' must be a list of places" % here)
			elif route is Array:
				for place: Variant in route:
					_check_place(here, place)
		"wait":
			if step.has("hour") == step.has("seconds"):
				errors.append("%s: give either 'hour' or 'seconds'" % here)
			if step.has("hour") and not (step["hour"] is String and HOURS.has(step["hour"])):
				errors.append("%s: 'hour' must be day, dusk or night" % here)
		"end":
			if step.has("result") and not (step["result"] is String and ["won", "lost"].has(step["result"])):
				errors.append("%s: 'result' must be won or lost" % here)


func _check_gentle(here: String, value: Variant, steps: Dictionary) -> void:
	if not (value is Dictionary and (value as Dictionary).keys().all(func(key: String) -> bool: return key == "least" or key == "else")):
		errors.append("%s: 'gentle' must hold 'least' and 'else'" % here)
		return
	if not (_is_number(value.get("least")) and float(value["least"]) >= 0.0 and float(value["least"]) <= 1.0):
		errors.append("%s: 'least' must be from 0.0 to 1.0" % here)
	if not (value.get("else") is String and steps.has(value["else"])):
		errors.append("%s: 'else' names unknown step %s" % [here, str(value.get("else"))])


func _check_branch(here: String, step: Dictionary, steps: Dictionary) -> void:
	var ways: Variant = step.get("ways")
	if not (ways is Array and not (ways as Array).is_empty()):
		errors.append("%s: 'ways' must be a list" % here)
		return
	for way: Variant in ways as Array:
		if not (way is Dictionary and (way as Dictionary).size() == 2 and way.has("needs") and way.has("next")):
			errors.append("%s: a way is {needs, next}" % here)
			continue
		# Nothing asked would always be met, and the ways after it never taken.
		if way["needs"] is Dictionary and (way["needs"] as Dictionary).is_empty():
			errors.append("%s: a way needs something" % here)
		else:
			_check_needs(here, way["needs"])
		if not (way["next"] is String and steps.has(way["next"])):
			errors.append("%s: a way names unknown step %s" % [here, str(way["next"])])


func _check_needs(here: String, needs: Variant) -> void:
	if not (_is_text(needs) or _is_memory(needs)):
		errors.append("%s: 'needs' must be a remembered name, or names with values" % here)


func _check_talk(here: String, step: Dictionary, steps: Dictionary) -> void:
	var answers: Variant = step.get("answers")
	if not step.has("answers"):
		if not step.has("next"):
			errors.append("%s leads nowhere: no 'next' and no answers" % here)
		return
	if not (answers is Array and not (answers as Array).is_empty()):
		errors.append("%s: 'answers' must be a list" % here)
		return
	var always: bool = false
	var free: bool = false
	for value: Variant in answers as Array:
		if not value is Dictionary:
			errors.append("%s: an answer is no object" % here)
			continue
		var answer: Dictionary = value
		for key: String in answer:
			if not ["say", "next", "money", "remember", "needs"].has(key):
				errors.append("%s: '%s' means nothing in an answer" % [here, key])
		_check_text(here + ": answer", answer.get("say"), MAX_SAY)
		if not answer.has("next"):
			errors.append("%s: answer without 'next'" % here)
		elif not (answer["next"] is String and steps.has(answer["next"])):
			errors.append("%s: answer names unknown step %s" % [here, str(answer["next"])])
		if answer.has("money") and not _is_number(answer["money"]):
			errors.append("%s: 'money' must be a number" % here)
		if answer.has("remember") and not _is_memory(answer["remember"]):
			errors.append("%s: 'remember' must be names with true, false or short words" % here)
		if not answer.has("needs"):
			always = true
			free = free or not (_is_number(answer.get("money")) and float(answer["money"]) < 0.0)
		else:
			_check_needs(here, answer["needs"])
	# If every answer hangs on something remembered, there can be a moment with none to give.
	if not always and not step.has("next"):
		errors.append("%s leads nowhere when no answer's 'needs' is met: add 'next' or a free answer" % here)
	# Somebody with an empty purse must still be able to say something.
	elif always and not free:
		errors.append("%s: every free answer costs money: give one that does not" % here)


## Every step must be reachable from the start, and from every such step an end must be.
func _check_ways(file: String, first: String, steps: Dictionary) -> void:
	var from_start: Dictionary = {first: true}
	var queue: Array[String] = [first]
	while not queue.is_empty():
		for to: String in _ways_from(steps[queue.pop_back()], steps):
			if not from_start.has(to):
				from_start[to] = true
				queue.append(to)
	for name: String in steps:
		if not from_start.has(name):
			errors.append("%s: step %s can never be reached" % [file, name])
	# Branches take no time: a ring of them alone would never come back to the game.
	for name: String in steps:
		if _is_branch(steps[name]) and _rings(name, name, steps, {}):
			errors.append("%s: step %s is in a ring of branches" % [file, name])
	var ending: Dictionary = {}
	for name: String in steps:
		var step: Variant = steps[name]
		if step is Dictionary and step.get("kind") is String and step["kind"] == "end":
			ending[name] = true
	var grown: bool = true
	while grown:
		grown = false
		for name: String in steps:
			if not ending.has(name) and _ways_from(steps[name], steps).any(func(to: String) -> bool: return ending.has(to)):
				ending[name] = true
				grown = true
	for name: String in from_start:
		if not ending.has(name):
			errors.append("%s: step %s leads nowhere: no end can be reached from it" % [file, name])


static func _is_branch(step: Variant) -> bool:
	return step is Dictionary and step.get("kind") is String and step["kind"] == "branch"


func _rings(from: String, home: String, steps: Dictionary, seen: Dictionary) -> bool:
	for to: String in _ways_from(steps[from], steps):
		if to == home:
			return true
		if _is_branch(steps[to]) and not seen.has(to):
			seen[to] = true
			if _rings(to, home, steps, seen):
				return true
	return false


func _ways_from(step: Variant, steps: Dictionary) -> Array[String]:
	var found: Array[String] = []
	if not step is Dictionary:
		return found
	var targets: Array = [step.get("next"), step.get("lose")]
	if step.get("gentle") is Dictionary:
		targets.append(step["gentle"].get("else"))
	for list: Variant in [step.get("answers"), step.get("ways")]:
		if not list is Array:
			continue
		for answer: Variant in list:
			if answer is Dictionary:
				targets.append(answer.get("next"))
	for to: Variant in targets:
		if to is String and steps.has(to):
			found.append(to)
	return found


func _check_place(here: String, place: Variant) -> void:
	if not (place is String and places.has(place)):
		errors.append("%s: unknown place %s" % [here, str(place)])


func _check_lines(here: String, lines: Variant) -> void:
	if not lines is Array:
		errors.append("%s: 'lines' must be a list of [who, words]" % here)
		return
	for line: Variant in lines as Array:
		if not (line is Array and ((line as Array).size() == 2 or (line as Array).size() == 3)):
			errors.append("%s: a line must be [who, words] or [who, words, needs]" % here)
			continue
		if not (line[0] is String and people.has(line[0])):
			errors.append("%s: unknown person %s" % [here, str(line[0])])
		_check_text(here + ": line", line[1], MAX_LINE)
		if line.size() == 3:
			_check_needs(here, line[2])


func _check_text(here: String, text: Variant, longest: int) -> void:
	if not _is_text(text):
		errors.append("%s has no words" % here)
	elif String(text).length() > longest:
		errors.append("%s is too long (%d letters, at most %d): %s" % [here, String(text).length(), longest, text])


static func _is_text(value: Variant) -> bool:
	return value is String and not (value as String).is_empty()


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func _is_pair(value: Variant) -> bool:
	return value is Array and (value as Array).size() == 2 and _is_number(value[0]) and _is_number(value[1])


static func _is_memory(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	for key: Variant in value:
		if not (key is String and (value[key] is bool or value[key] is String and (value[key] as String).length() <= MAX_WORD)):
			return false
	return true
