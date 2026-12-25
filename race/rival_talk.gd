class_name RivalTalk
extends RefCounted
## What the rivals say before and after a race: one of them on the grid, and the one who came nearest
## to the player when it is over. The words are in data/story/rivals.json.

const FILE: String = "res://data/story/rivals.json"

static var _said: Dictionary = {}


static func on_grid(race: RivalRace) -> String:
	if race.rivals.is_empty():
		return ""
	return _line(race, absi(race.race_seed + race.starts) % race.rivals.size(), "pre_race")


static func at_end(race: RivalRace) -> String:
	var list: Array[RivalRace.Standing] = race.standings()
	var mine: int = -1
	for i: int in list.size():
		if list[i].rider == 0:
			mine = i
	if mine < 0 or list.size() < 2:
		return ""
	if mine == 0:
		return _line(race, list[1].rider - 1, "player_won_rough" if race.rough else "player_won_clean")
	return _line(race, list[mine - 1].rider - 1, "player_lost")


static func _line(race: RivalRace, i: int, when: String) -> String:
	if _said.is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		_said = (read as Dictionary).get("rivals", {}) if read is Dictionary else {}
	var lines: Array = (_said.get(String(race.characters[i].id), {}) as Dictionary).get(when, [])
	if lines.is_empty():
		return ""
	return "%s: \"%s\"" % [race.name_of(i + 1), str(lines[absi(race.race_seed + race.starts) % lines.size()])]
