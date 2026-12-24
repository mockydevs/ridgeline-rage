class_name TrickCatalog
extends RefCounted
## Loads all trick definitions from res://tricks/data/ and maps input directions to tricks.

const DIRECTION_DEADZONE: float = 0.35

static var _tricks: Dictionary[StringName, TrickDef] = {}
static var _loaded: bool = false


static func all() -> Array[TrickDef]:
	_load()
	var list: Array[TrickDef] = _tricks.values()
	list.sort_custom(func(a: TrickDef, b: TrickDef) -> bool:
		if a.min_air_time != b.min_air_time:
			return a.min_air_time < b.min_air_time
		return String(a.id) < String(b.id))
	return list


static func trick(id: StringName) -> TrickDef:
	_load()
	return _tricks.get(id, null)


## Returns the trick whose canonical direction best matches `dir`, or null inside deadzone.
static func pick_for_direction(dir: Vector2) -> TrickDef:
	_load()
	if dir.length() < DIRECTION_DEADZONE:
		return null
	var unit: Vector2 = dir.normalized()
	var best: TrickDef = null
	var best_dot: float = 0.85 ## ~31 deg cone so cardinal/diagonal tricks stay unambiguous
	for item: TrickDef in _tricks.values():
		if item.direction.length_squared() < 0.01:
			continue
		var d: float = unit.dot(item.direction.normalized())
		if d > best_dot:
			best_dot = d
			best = item
	return best


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for file: String in ResourceLoader.list_directory("res://tricks/data"):
		if not file.ends_with(".tres"):
			continue
		var item: TrickDef = load("res://tricks/data/" + file) as TrickDef
		if item != null and item.id != &"":
			_tricks[item.id] = item
