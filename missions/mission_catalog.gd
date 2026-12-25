class_name MissionCatalog
extends RefCounted
## Loads mission definitions from res://missions/data/.

static var _missions: Dictionary[StringName, MissionDef] = {}
static var _loaded: bool = false


static func all() -> Array[MissionDef]:
	_load()
	var list: Array[MissionDef] = _missions.values()
	list.sort_custom(func(a: MissionDef, b: MissionDef) -> bool:
		return String(a.id) < String(b.id))
	return list


static func mission(id: StringName) -> MissionDef:
	_load()
	return _missions.get(id, null)


static func for_map(map_id: StringName) -> Array[MissionDef]:
	return all().filter(func(m: MissionDef) -> bool: return m.map_id == map_id)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	for file: String in ResourceLoader.list_directory("res://missions/data"):
		if not file.ends_with(".tres"):
			continue
		var def: MissionDef = load("res://missions/data/" + file) as MissionDef
		if def != null and def.id != &"":
			_missions[def.id] = def
