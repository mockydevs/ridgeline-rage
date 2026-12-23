class_name VehicleKinds
extends RefCounted
## What drives the roads: sizes, how each is driven and what drives where. The models' own list
## (assets/vehicles/vehicles.json) overrides the sizes when it is there.

const DIR: String = "res://assets/vehicles"


class Kind extends RefCounted:
	var id: StringName
	var length: float
	var width: float
	var height: float
	var wheelbase: float
	var track: float
	var wheel_radius: float
	var mass: float
	var pace: float ## desired speed on the highway, m/s
	var accel: float ## m/s^2
	var brake: float ## hardest, m/s^2
	var sideways: float ## m/s^2 taken in bends
	var heavy: float ## 0 to 1: how much hills hold it back
	var engine: StringName
	var coupling: Vector3 ## a tractor unit's fifth wheel or a trailer's hitch, in its own space


## id: length, width, height, wheelbase, track, wheel radius, mass, pace, accel, brake, sideways,
## heavy, engine
const _DATA: Dictionary = {
	&"saloon": [4.3, 1.7, 1.45, 2.55, 1.48, 0.31, 1300, 24.0, 2.0, 8.0, 3.0, 0.1, &"petrol"],
	&"hatch": [3.7, 1.65, 1.5, 2.4, 1.44, 0.3, 1100, 22.0, 1.8, 8.0, 3.0, 0.15, &"petrol"],
	&"estate": [4.45, 1.7, 1.5, 2.6, 1.48, 0.31, 1350, 23.0, 1.8, 8.0, 2.9, 0.15, &"petrol"],
	&"pickup": [5.1, 1.8, 1.75, 3.05, 1.55, 0.37, 1900, 22.0, 1.6, 7.5, 2.6, 0.25, &"diesel"],
	&"matatu": [4.9, 1.75, 2.1, 2.6, 1.5, 0.33, 2200, 26.0, 1.8, 7.5, 2.9, 0.3, &"diesel"],
	&"minibus": [7.6, 2.2, 3.0, 4.2, 1.8, 0.42, 6000, 22.0, 1.1, 6.5, 2.2, 0.6, &"diesel"],
	&"coach": [11.0, 2.5, 3.4, 5.6, 2.05, 0.5, 14000, 23.0, 0.9, 6.0, 2.0, 0.7, &"big_diesel"],
	&"lorry": [6.4, 2.2, 2.8, 3.5, 1.8, 0.45, 9000, 17.0, 0.8, 5.5, 1.9, 0.9, &"big_diesel"],
	&"truck": [6.0, 2.5, 3.4, 3.4, 2.05, 0.52, 8000, 16.0, 0.7, 5.0, 1.7, 1.0, &"big_diesel"],
	&"tuktuk": [2.75, 1.35, 1.8, 1.95, 1.15, 0.2, 600, 11.0, 1.2, 6.0, 2.0, 0.6, &"petrol"],
	&"trailer_box": [12.4, 2.5, 3.9, 8.6, 2.05, 0.52, 20000, 0.0, 0.0, 0.0, 0.0, 1.0, &""],
	&"trailer_tank": [12.4, 2.5, 3.5, 8.6, 2.05, 0.52, 24000, 0.0, 0.0, 0.0, 0.0, 1.0, &""],
}

## What is met on each kind of road, by weight.
const MIX: Dictionary = {
	&"trunk": {&"lorry": 16, &"truck": 18, &"coach": 8, &"minibus": 7, &"matatu": 16, &"saloon": 12,
			&"estate": 8, &"hatch": 6, &"pickup": 9},
	&"tertiary": {&"pickup": 26, &"matatu": 22, &"tuktuk": 14, &"saloon": 14, &"estate": 14, &"hatch": 5,
			&"lorry": 5},
	&"unclassified": {&"pickup": 34, &"matatu": 18, &"tuktuk": 20, &"saloon": 10, &"estate": 14, &"lorry": 4},
}
## Share of a kind's highway pace that this road is driven at.
const PACE: Dictionary = {&"trunk": 1.0, &"tertiary": 0.68, &"unclassified": 0.48}

static var _cache: Dictionary = {}


static func of(id: StringName) -> Kind:
	if _cache.is_empty():
		_load()
	return _cache[id]


static func _load() -> void:
	for id: StringName in _DATA:
		var row: Array = _DATA[id]
		var kind := Kind.new()
		kind.id = id
		kind.length = row[0]
		kind.width = row[1]
		kind.height = row[2]
		kind.wheelbase = row[3]
		kind.track = row[4]
		kind.wheel_radius = row[5]
		kind.mass = row[6]
		kind.pace = row[7]
		kind.accel = row[8]
		kind.brake = row[9]
		kind.sideways = row[10]
		kind.heavy = row[11]
		kind.engine = row[12]
		if id == &"truck":
			kind.coupling = Vector3(0.0, 1.25, 1.6)
		elif id in [&"trailer_box", &"trailer_tank"]:
			kind.coupling = Vector3(0.0, 1.25, -8.6)
		_cache[id] = kind
	var path: String = DIR.path_join("vehicles.json")
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary and data.has("vehicles"):
		data = data["vehicles"]
	if data is Array:
		var by_id: Dictionary = {}
		for entry: Dictionary in data:
			by_id[entry.get("id", "")] = entry
		data = by_id
	if not data is Dictionary:
		return
	for id: StringName in _cache:
		var entry: Variant = data.get(String(id))
		if not entry is Dictionary:
			continue
		for field: String in ["length", "width", "height", "wheelbase", "track", "wheel_radius", "mass"]:
			if entry.get(field) is float:
				_cache[id].set(field, entry[field])
		var at: Variant = entry.get("fifth", entry.get("hitch"))
		if at is Array:
			_cache[id].coupling = Vector3(at[0], at[1], at[2])


## One of the kinds of a road, by weight.
static func pick(road: StringName, rng: RandomNumberGenerator) -> Kind:
	var mix: Dictionary = MIX[road]
	var total: int = 0
	for weight: int in mix.values():
		total += weight
	var roll: int = rng.randi_range(1, total)
	for id: StringName in mix:
		roll -= mix[id]
		if roll <= 0:
			return of(id)
	return of(&"pickup")
