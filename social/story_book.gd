class_name StoryBook
extends Roadbook
## The player's own roadbook: the story with what they have seen and heard of it, kept on disk between rides.

const FILE: String = "user://roadbook.json"

var path: String = "" ## empty: nothing is kept


## The book on disk, for a player with a garage of their own.
func open(p_path: String = FILE) -> void:
	path = p_path
	from_dict(SafeFile.read(path))


func keep() -> void:
	if not path.is_empty() and not SafeFile.write(path, to_dict()):
		push_warning("The roadbook could not be saved")


## The title of the page found by coming to a place for the first time, else nothing.
func arrive(place: StringName) -> String:
	if not discover(place):
		return ""
	keep()
	return String(page_for(place).get("title", ""))


## What somebody who was helped has to tell: a rumour of this place and a word of Swahili.
func hear(place: StringName, number: int) -> String:
	var told: Dictionary = pick_rumour(place, number)
	for phrase: Dictionary in phrases():
		if learn_phrase(StringName(String(phrase.get("word", "")))):
			break
	keep()
	return String(told.get("line", ""))
