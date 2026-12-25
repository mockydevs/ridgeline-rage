class_name Roadbook
extends RefCounted
## The Unfinished Roadbook: story pages pinned to real Kenyan places, local rumours,
## human mission framing, a small Swahili phrasebook, and the player's own margin notes.
## Plain data + state with no scene dependency.

const DATA_PATH: String = "res://data/story/roadbook.json"
const MAX_NOTE_LEN: int = 180
const MAX_NAME_LEN: int = 40
const MAX_COURTESY: int = 100
const MIN_COURTESY: int = -100

var title: String = "The Unfinished Roadbook"
var epigraph: String = ""
var discovered: Dictionary = {} ## place StringName -> true
var notes: Dictionary = {} ## place StringName -> String
var learned_phrases: Dictionary = {} ## word StringName -> true
var heard_rumours: Dictionary = {} ## rumour id StringName -> true
var signed_by: String = ""
var courtesy: int = 0 ## gentle memory of kindness / care along the road (-100..100)

var _pages: Array[Dictionary] = []
var _by_place: Dictionary = {}
var _rumours: Dictionary = {}
var _missions: Dictionary = {}
var _phrases: Array[Dictionary] = []
var _phrases_by_word: Dictionary = {}


func _init(path: String = DATA_PATH) -> void:
	_load(path)


func _load(path: String) -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		push_error("Roadbook: missing data file %s" % path)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("Roadbook: failed to parse JSON Dictionary from %s" % path)
		return
	var data: Dictionary = parsed
	title = String(data.get("title", title))
	epigraph = String(data.get("epigraph", ""))
	var raw_pages: Variant = data.get("pages")
	if raw_pages is Array:
		for item: Variant in raw_pages:
			if item is Dictionary and item.has("place"):
				var page: Dictionary = (item as Dictionary).duplicate(true)
				_pages.append(page)
				_by_place[StringName(page["place"])] = page
	var raw_rumours: Variant = data.get("rumours")
	if raw_rumours is Dictionary:
		_rumours = (raw_rumours as Dictionary).duplicate(true)
	var raw_missions: Variant = data.get("missions")
	if raw_missions is Dictionary:
		_missions = (raw_missions as Dictionary).duplicate(true)
	var raw_phrases: Variant = data.get("phrases")
	if raw_phrases is Array:
		for item: Variant in raw_phrases:
			if item is Dictionary and item.has("word"):
				var entry: Dictionary = (item as Dictionary).duplicate(true)
				_phrases.append(entry)
				_phrases_by_word[StringName(entry["word"])] = entry


func pages() -> Array[Dictionary]:
	return _pages.duplicate(true)


func page_for(place: StringName) -> Dictionary:
	if _by_place.has(place):
		return (_by_place[place] as Dictionary).duplicate(true)
	return {}


## Marks a place's roadbook page discovered. Returns true only the first time.
func discover(place: StringName) -> bool:
	if not _by_place.has(place) or discovered.has(place):
		return false
	discovered[place] = true
	return true


func is_discovered(place: StringName) -> bool:
	return discovered.has(place)


func discovered_count() -> int:
	return discovered.size()


## Saves a short human margin note for a known place, stripping control and markup characters.
func add_note(place: StringName, text: String) -> bool:
	if not _by_place.has(place):
		return false
	var cleaned: String = clean_text(text, MAX_NOTE_LEN)
	if cleaned.is_empty():
		return false
	notes[place] = cleaned
	return true


func note_for(place: StringName) -> String:
	return String(notes.get(place, ""))


## Signs the blank last page with whoever made the long road feel short.
func sign_last_page(companion_name: String) -> bool:
	var cleaned: String = clean_text(companion_name, MAX_NAME_LEN)
	if cleaned.is_empty():
		return false
	signed_by = cleaned
	discover(&"mombasa")
	return true


func is_finished() -> bool:
	return not signed_by.is_empty()


## Gently remembers care on the road (slowing for wildlife, intact parcels, good goodbyes).
func note_courtesy(delta: int) -> void:
	courtesy = clampi(courtesy + delta, MIN_COURTESY, MAX_COURTESY)


func rumours_for(place: StringName) -> Array[Dictionary]:
	var key: String = String(place)
	var list: Variant = _rumours.get(key, _rumours.get("default", []))
	var out: Array[Dictionary] = []
	if list is Array:
		for item: Variant in list:
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out


## Returns an unheard rumour for this place (marking it heard), or cycles deterministically.
func pick_rumour(place: StringName, seed_id: int = 0) -> Dictionary:
	var pool: Array[Dictionary] = rumours_for(place)
	if pool.is_empty():
		return {}
	for entry: Dictionary in pool:
		var rid := StringName(entry.get("id", ""))
		if not rid.is_empty() and not heard_rumours.has(rid):
			heard_rumours[rid] = true
			return entry
	var idx: int = (seed_id & 0x7FFFFFFF) % pool.size()
	return pool[idx]


## Human intro and outcome lines for a mission kind (warm, grounded, never robotic).
func mission_frame(kind: StringName, seed_id: int = 0) -> Dictionary:
	var raw: Variant = _missions.get(String(kind))
	if not (raw is Dictionary):
		return {}
	var data: Dictionary = raw
	var intros: Array = data.get("intros", []) if data.get("intros") is Array else []
	var intro: String = String(intros[(seed_id & 0x7FFFFFFF) % intros.size()]) if not intros.is_empty() else ""
	return {
		&"intro": intro,
		&"smooth": String(data.get("smooth", "")),
		&"rough": String(data.get("rough", "")),
		&"late": String(data.get("late", "")),
		&"very_late": String(data.get("very_late", "")),
	}


func phrases() -> Array[Dictionary]:
	return _phrases.duplicate(true)


func learn_phrase(word: StringName) -> bool:
	if not _phrases_by_word.has(word) or learned_phrases.has(word):
		return false
	learned_phrases[word] = true
	return true


func phrase_for(word: StringName) -> Dictionary:
	if _phrases_by_word.has(word):
		return (_phrases_by_word[word] as Dictionary).duplicate(true)
	return {}


func to_dict() -> Dictionary:
	var disc_list: Array[String] = []
	for p: StringName in discovered:
		disc_list.append(String(p))
	var note_map: Dictionary = {}
	for p: StringName in notes:
		note_map[String(p)] = String(notes[p])
	var phrase_list: Array[String] = []
	for w: StringName in learned_phrases:
		phrase_list.append(String(w))
	var rumour_list: Array[String] = []
	for r: StringName in heard_rumours:
		rumour_list.append(String(r))
	return {
		"discovered": disc_list,
		"notes": note_map,
		"learned_phrases": phrase_list,
		"heard_rumours": rumour_list,
		"signed_by": signed_by,
		"courtesy": courtesy,
	}


## Safely loads progress from untrusted/damaged save data without crashing on bad types.
func from_dict(data: Variant) -> void:
	discovered.clear()
	notes.clear()
	learned_phrases.clear()
	heard_rumours.clear()
	signed_by = ""
	courtesy = 0
	if not (data is Dictionary):
		return
	var map: Dictionary = data
	var raw_disc: Variant = map.get("discovered")
	if raw_disc is Array:
		for item: Variant in raw_disc:
			if item is String:
				discover(StringName(item))
	var raw_notes: Variant = map.get("notes")
	if raw_notes is Dictionary:
		for key: Variant in raw_notes:
			if key is String and raw_notes[key] is String:
				add_note(StringName(key), raw_notes[key])
	var raw_phrases: Variant = map.get("learned_phrases")
	if raw_phrases is Array:
		for item: Variant in raw_phrases:
			if item is String:
				learn_phrase(StringName(item))
	var raw_rumours: Variant = map.get("heard_rumours")
	if raw_rumours is Array:
		for item: Variant in raw_rumours:
			if item is String and not String(item).is_empty():
				heard_rumours[StringName(clean_text(item, 64))] = true
	var raw_signed: Variant = map.get("signed_by")
	if raw_signed is String:
		signed_by = clean_text(raw_signed, MAX_NAME_LEN)
	var raw_courtesy: Variant = map.get("courtesy")
	if (raw_courtesy is int or raw_courtesy is float) and is_finite(float(raw_courtesy)):
		courtesy = clampi(int(raw_courtesy), MIN_COURTESY, MAX_COURTESY)


## Strips control, bidi-override, and BBCode bracket characters, then trims and caps length.
static func clean_text(raw: String, max_len: int) -> String:
	var out: String = ""
	for i: int in raw.length():
		var code: int = raw.unicode_at(i)
		if code < 32 or code == 127:
			continue
		if code >= 0x202A and code <= 0x202E:
			continue
		if code >= 0x2066 and code <= 0x2069:
			continue
		if code == 91 or code == 93: # '[' or ']' to avoid BBCode injection
			continue
		out += raw[i]
		if out.length() >= max_len:
			break
	return out.strip_edges()
