class_name CharacterName
extends RefCounted
## One person's name: first, last and an optional nickname. Riders now; police, traffic riders and
## people on foot later. Anything typed or read from a file goes through clean().

const MAX_PART: int = 20 ## characters in each part
const MAX_INPUT: int = 256 ## of what is read before giving up
const APOSTROPHES: String = "'\u2019\u2018\u02BC"
## Letters and marks that show as nothing.
const INVISIBLE: Array[int] = [0x034F, 0x115F, 0x1160, 0x3164, 0xFFA0]

var first: String = ""
var last: String = ""
var nickname: String = ""

static var _tag: RegEx = RegEx.create_from_string("\\[[^\\[\\]]{0,64}\\]")
static var _letter: RegEx = RegEx.create_from_string("^\\p{L}$")
static var _mark: RegEx = RegEx.create_from_string("^\\p{M}$")


static func make(p_first: String, p_last: String, p_nickname: String = "") -> CharacterName:
	var one := CharacterName.new()
	one.first = clean(p_first)
	one.last = clean(p_last)
	one.nickname = clean(p_nickname)
	return one


## Keeps letters of any script, single spaces, hyphens and apostrophes. Markup, format characters,
## control characters and direction marks are dropped. Empty when no letter is left.
static func clean(value: Variant) -> String:
	if not (value is String or value is StringName):
		return ""
	var text: String = _tag.sub(String(value).left(MAX_INPUT), "", true)
	var out: String = ""
	var marks: int = 0
	var has_letter: bool = false
	var after_letter: bool = false
	for i: int in text.length():
		if out.length() >= MAX_PART:
			break
		var character: String = text[i]
		var code: int = text.unicode_at(i)
		var letter: bool = false
		if code == 32 or (code >= 9 and code <= 13) or code == 0xA0 or code == 0x3000 \
				or (code >= 0x2000 and code <= 0x200A):
			if not out.is_empty() and not out.ends_with(" "):
				out += " "
		elif character == "-" or APOSTROPHES.contains(character):
			out += character
		elif code in INVISIBLE or (code >= 0xFE00 and code <= 0xFE0F) or (code >= 0x180B and code <= 0x180F) \
				or (code >= 0xE0000 and code <= 0xE01EF):
			continue
		elif _letter.search(character) != null:
			out += character
			has_letter = true
			letter = true
			marks = 0
		elif after_letter and marks < 2 and _mark.search(character) != null:
			out += character
			letter = true
			marks += 1
		else:
			continue
		after_letter = letter
	while out.begins_with("-") or out.begins_with(" "):
		out = out.substr(1)
	while out.ends_with("-") or out.ends_with(" "):
		out = out.left(-1)
	return out if has_letter else ""


func is_empty() -> bool:
	return first.is_empty() and last.is_empty() and nickname.is_empty()


## Such as: Faith "Radi" Chebet
func full() -> String:
	var parts: PackedStringArray = []
	if not first.is_empty():
		parts.append(first)
	if not nickname.is_empty():
		# A nickname on its own needs no quotes.
		parts.append(nickname if first.is_empty() and last.is_empty() else "\"%s\"" % nickname)
	if not last.is_empty():
		parts.append(last)
	return " ".join(parts)


## For the race readout: the last name, or the only name there is.
func short() -> String:
	if not last.is_empty():
		return last
	return first if not first.is_empty() else nickname


func copy() -> CharacterName:
	return make(first, last, nickname)


func to_dict() -> Dictionary:
	return {"first": first, "last": last, "nickname": nickname}


## The data is untrusted: anything wrong in it is left empty.
static func from_dict(data: Variant) -> CharacterName:
	if not data is Dictionary:
		return CharacterName.new()
	return make(clean(data.get("first")), clean(data.get("last")), clean(data.get("nickname")))


## How two short names are compared: capitals and the shape of an apostrophe make no difference.
static func key(name: String) -> String:
	var out: String = name.to_lower()
	for i: int in range(1, APOSTROPHES.length()):
		out = out.replace(APOSTROPHES[i], "'")
	return out


## A first and last name for a body ("man" or "woman"), from one community or, when that is empty,
## from any of them alike. `taken` holds key()s of short names already in use. Never a blocked name.
static func random(rng: RandomNumberGenerator, body: String, community: String = "",
		taken: PackedStringArray = []) -> CharacterName:
	var all: PackedStringArray = NameData.communities()
	var fixed: bool = NameData.COMMUNITIES.has(community)
	for attempt: int in 200:
		var from: String = community if fixed else all[rng.randi_range(0, all.size() - 1)]
		var firsts: Array = NameData.drawn_firsts(from, body)
		var lasts: Array = NameData.drawn_lasts(from, body)
		var one_first: String = firsts[rng.randi_range(0, firsts.size() - 1)]
		var one_last: String = lasts[rng.randi_range(0, lasts.size() - 1)]
		if one_first != one_last and not taken.has(key(one_last)) and not NameData.is_blocked(one_first, one_last):
			return make(one_first, one_last)
	# One community's names can all be taken: draw from everyone then.
	return random(rng, body, "", taken) if fixed else CharacterName.new()
