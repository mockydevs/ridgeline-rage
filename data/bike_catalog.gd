class_name BikeCatalog
extends RefCounted
## Every bike in data/bikes and every part in data/parts. Treat what it returns as read-only.

static var _bikes: Dictionary[StringName, BikeModel] = {}
static var _parts: Dictionary[StringName, BikePart] = {}
static var _loaded: bool = false


static func bikes() -> Array[BikeModel]:
	_load()
	var list: Array[BikeModel] = _bikes.values()
	list.sort_custom(func(a: BikeModel, b: BikeModel) -> bool:
		return a.price < b.price if a.price != b.price else String(a.id) < String(b.id))
	return list


static func bike(id: StringName) -> BikeModel:
	_load()
	return _bikes.get(id)


static func parts(slot: StringName = &"") -> Array[BikePart]:
	_load()
	var list: Array[BikePart] = _parts.values()
	if slot != &"":
		list = list.filter(func(p: BikePart) -> bool: return p.slot == slot)
	list.sort_custom(func(a: BikePart, b: BikePart) -> bool:
		return a.price < b.price if a.price != b.price else String(a.id) < String(b.id))
	return list


static func part(id: StringName) -> BikePart:
	_load()
	return _parts.get(id)


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	# list_directory also works in exported games, where files are renamed.
	for file: String in ResourceLoader.list_directory("res://data/bikes"):
		var model: BikeModel = load("res://data/bikes/" + file) as BikeModel if file.ends_with(".tres") else null
		if model != null:
			_bikes[model.id] = model
	for file: String in ResourceLoader.list_directory("res://data/parts"):
		var item: BikePart = load("res://data/parts/" + file) as BikePart if file.ends_with(".tres") else null
		if item != null:
			_parts[item.id] = item
