class_name CastNames
extends RefCounted
## The names of the player and the rivals, as the profile keeps them. A rival with no entry is known
## by the nickname in its data (RivalCharacter.shown_name). No community is stored.

var player: CharacterName = CharacterName.new() ## empty: the player is "You"
var rivals: Dictionary[StringName, CharacterName] = {}
var fresh: bool = false ## load_data drew a name, so the file does not hold it yet

static var _found: Array[RivalCharacter] = []


## The rivals there are. Looked up once: listing their folder is slow.
static func _riders() -> Array[RivalCharacter]:
	if _found.is_empty():
		_found = RivalCharacter.roster()
	return _found


func of(character: RivalCharacter) -> CharacterName:
	var saved: CharacterName = rivals.get(character.id)
	return saved if saved != null and not saved.is_empty() else classic(character)


static func classic(character: RivalCharacter) -> CharacterName:
	return CharacterName.make("", "", character.shown_name)


## The key()s of the short names everyone but `except` goes by. `except` is a rival's id, or &""
## for the player.
func taken(except: StringName) -> PackedStringArray:
	var out: PackedStringArray = []
	if except != &"":
		out.append(CharacterName.key("You" if player.is_empty() else player.short()))
	for character: RivalCharacter in _riders():
		if character.id != except:
			out.append(CharacterName.key(of(character).short()))
	return out


## A short name that two riders share, or "".
func clash() -> String:
	var seen: Dictionary = {}
	var names: Array[CharacterName] = []
	names.append(player if not player.is_empty() else CharacterName.make("You", ""))
	for character: RivalCharacter in _riders():
		names.append(of(character))
	for one: CharacterName in names:
		var key: String = CharacterName.key(one.short())
		if seen.has(key):
			return one.short()
		seen[key] = true
	return ""


## A new first and last name for a rival, unlike the others'. The nickname stays.
func draw(character: RivalCharacter, rng: RandomNumberGenerator, community: String = "") -> void:
	var one: CharacterName = CharacterName.random(rng, character.body, community, taken(character.id))
	one.nickname = of(character).nickname
	rivals[character.id] = one


func copy() -> CastNames:
	var out := CastNames.new()
	out.player = player.copy()
	for id: StringName in rivals:
		out.rivals[id] = rivals[id].copy()
	return out


func to_dict() -> Dictionary:
	var saved: Dictionary = {}
	for id: StringName in rivals:
		saved[String(id)] = rivals[id].to_dict()
	return {"player": player.to_dict(), "rivals": saved}


## The data is untrusted. A rival whose name is missing, wrong or the same as another rider's is
## drawn a new one, from across all communities.
static func load_data(data: Variant, rng: RandomNumberGenerator = null) -> CastNames:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var out := CastNames.new()
	var saved: Variant = null
	if data is Dictionary:
		out.player = CharacterName.from_dict(data.get("player"))
		saved = data.get("rivals")
	var used: Dictionary = {CharacterName.key("You" if out.player.is_empty() else out.player.short()): true}
	var roster: Array[RivalCharacter] = _riders()
	var missing: Array[RivalCharacter] = []
	for character: RivalCharacter in roster:
		var one: CharacterName = CharacterName.from_dict(saved.get(String(character.id)) if saved is Dictionary else null)
		if one.is_empty() or used.has(CharacterName.key(one.short())):
			missing.append(character)
		else:
			out.rivals[character.id] = one
			used[CharacterName.key(one.short())] = true
	# Drawn once the kept names are known, so that a new one never pushes out a saved one.
	for character: RivalCharacter in missing:
		var one: CharacterName = CharacterName.random(rng, character.body, "", PackedStringArray(used.keys()))
		one.nickname = character.shown_name
		out.rivals[character.id] = one
		used[CharacterName.key(one.short())] = true
		out.fresh = true
	return out
