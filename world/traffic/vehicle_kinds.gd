class_name VehicleKinds
extends RefCounted
## What drives the roads, all of it data: one row of TABLE per kind. A new vehicle needs a row here,
## its model in assets/vehicles and its entry in vehicles.json there, whose sizes and mass override
## the row's. Nothing else names a kind.
##
## Row: class; share {road kind: weight}; modern (see MODERN_SHARE); size [length, width, height,
## wheelbase, track, wheel radius] m; mass and usual load kg; power kW that gets to the road;
## top speed km/h; cruise m/s wished for on the highway; accel, brake (hardest), sideways (in bends)
## m/s^2; descent 0 to 1, how warily it goes downhill; sound (&"petrol", &"diesel", &"big_diesel",
## &"electric"); tows [trailer kinds]; coupling [x, y, z] of a fifth wheel or hitch; lamps_on when
## it drives with its headlights lit.

const DIR: String = "res://assets/vehicles"
## Share of the vehicles of each road that are modern ones, once there are modern rows for it.
const MODERN_SHARE: Dictionary = {&"trunk": 1.0, &"tertiary": 1.0, &"unclassified": 1.0,
		&"high_street": 1.0, &"street": 1.0, &"alley": 1.0}
## Share of a kind's highway pace that this road is driven at.
const PACE: Dictionary = {&"trunk": 1.0, &"tertiary": 0.68, &"unclassified": 0.48,
		&"high_street": 0.52, &"street": 0.36, &"alley": 0.22}
## How many times its daytime weight each class has at night, outside towns and in them: freight and
## the night coaches have the highway, while most of the short trips are over. Our own estimate; there is no count.
const AT_NIGHT: Dictionary = {&"tractor": 2.4, &"coach": 2.0, &"lorry": 0.9, &"bus": 0.5, &"matatu": 0.55, &"car": 0.45,
		&"pickup": 0.45, &"tuktuk": 0.2, &"boda": 0.25}
const AT_NIGHT_IN_TOWN: Dictionary = {&"car": 1.5, &"lorry": 0.8, &"bus": 0.6, &"matatu": 0.7, &"tuktuk": 0.7, &"boda": 0.85}
## The shares of the streets of a town (RoadNet.TOWN), where long lorries and coaches do not go.
const IN_TOWN: Dictionary = {
	&"high_street": {&"saloon": 14, &"hatch": 8, &"estate": 12, &"pickup": 10, &"matatu": 20, &"minibus": 4, &"lorry": 4,
			&"tuktuk": 10, &"suv_ev": 5, &"hatch_ev": 4, &"hatch_new": 14, &"saloon_new": 12, &"pickup_new": 14,
			&"matatu_new": 22, &"box_truck": 3, &"box_truck_beba": 3, &"bus_ev": 4},
	&"street": {&"saloon": 14, &"hatch": 10, &"estate": 14, &"pickup": 10, &"matatu": 8, &"tuktuk": 13,
			&"suv_ev": 4, &"hatch_ev": 4, &"hatch_new": 14, &"saloon_new": 10, &"pickup_new": 10, &"matatu_new": 6, &"box_truck": 2},
	&"alley": {&"saloon": 10, &"hatch": 12, &"tuktuk": 12, &"hatch_new": 12, &"hatch_ev": 4},
}

const TABLE: Dictionary = {
	&"saloon": {"class": &"car", "share": {&"trunk": 12, &"tertiary": 14, &"unclassified": 10},
			"size": [4.3, 1.7, 1.45, 2.55, 1.48, 0.31], "mass": 1300, "load": 200, "power": 75, "top": 160,
			"cruise": 24.0, "accel": 2.0, "brake": 8.0, "sideways": 3.0, "descent": 0.1, "sound": &"petrol"},
	&"hatch": {"class": &"car", "share": {&"trunk": 6, &"tertiary": 5},
			"size": [3.7, 1.65, 1.5, 2.4, 1.44, 0.3], "mass": 1100, "load": 200, "power": 55, "top": 150,
			"cruise": 22.0, "accel": 1.8, "brake": 8.0, "sideways": 3.0, "descent": 0.15, "sound": &"petrol"},
	&"estate": {"class": &"car", "share": {&"trunk": 8, &"tertiary": 14, &"unclassified": 14},
			"size": [4.45, 1.7, 1.5, 2.6, 1.48, 0.31], "mass": 1350, "load": 300, "power": 70, "top": 160,
			"cruise": 23.0, "accel": 1.8, "brake": 8.0, "sideways": 2.9, "descent": 0.15, "sound": &"petrol"},
	&"pickup": {"class": &"pickup", "share": {&"trunk": 9, &"tertiary": 26, &"unclassified": 34},
			"size": [5.1, 1.8, 1.75, 3.05, 1.55, 0.37], "mass": 1900, "load": 600, "power": 80, "top": 150,
			"cruise": 22.0, "accel": 1.6, "brake": 7.5, "sideways": 2.6, "descent": 0.25, "sound": &"diesel"},
	&"matatu": {"class": &"matatu", "share": {&"trunk": 16, &"tertiary": 22, &"unclassified": 18},
			"size": [4.9, 1.75, 2.1, 2.6, 1.5, 0.33], "mass": 2200, "load": 1000, "power": 85, "top": 140,
			"cruise": 26.0, "accel": 1.8, "brake": 7.5, "sideways": 2.9, "descent": 0.3, "sound": &"diesel"},
	&"minibus": {"class": &"bus", "share": {&"trunk": 7},
			"size": [7.6, 2.2, 3.0, 4.2, 1.8, 0.42], "mass": 6000, "load": 2500, "power": 110, "top": 110,
			"cruise": 22.0, "accel": 1.1, "brake": 6.5, "sideways": 2.2, "descent": 0.6, "sound": &"diesel"},
	&"coach": {"class": &"coach", "share": {&"trunk": 8},
			"size": [11.0, 2.5, 3.4, 5.6, 2.05, 0.5], "mass": 14000, "load": 4000, "power": 230, "top": 110,
			"cruise": 23.0, "accel": 0.9, "brake": 6.0, "sideways": 2.0, "descent": 0.7, "sound": &"big_diesel",
			"lamps_on": true},
	&"lorry": {"class": &"lorry", "share": {&"trunk": 16, &"tertiary": 5, &"unclassified": 4},
			"size": [6.4, 2.2, 2.8, 3.5, 1.8, 0.45], "mass": 9000, "load": 7000, "power": 110, "top": 90,
			"cruise": 17.0, "accel": 0.8, "brake": 5.5, "sideways": 1.9, "descent": 0.9, "sound": &"big_diesel"},
	&"truck": {"class": &"tractor", "share": {&"trunk": 18},
			"size": [6.0, 2.5, 3.4, 3.4, 2.05, 0.52], "mass": 8000, "load": 0, "power": 260, "top": 80,
			"cruise": 16.0, "accel": 0.7, "brake": 5.0, "sideways": 1.7, "descent": 1.0, "sound": &"big_diesel",
			"tows": [&"trailer_box", &"trailer_tank"], "coupling": [0.0, 1.25, 1.6], "lamps_on": true},
	&"tuktuk": {"class": &"tuktuk", "modern": true, "share": {&"tertiary": 8, &"unclassified": 15},
			"size": [2.75, 1.35, 1.8, 1.95, 1.15, 0.2], "mass": 600, "load": 250, "power": 7, "top": 45,
			"cruise": 11.0, "accel": 1.2, "brake": 6.0, "sideways": 2.0, "descent": 0.6, "sound": &"petrol"},
	# The motorcycle taxi. Its share is apart, in "taxi": the fraction of a road's vehicles that are
	# one. It has no model file here: BodaMeshes puts it together from the parts in assets/boda.
	&"boda": {"class": &"boda", "taxi": {&"trunk": 0.12, &"tertiary": 0.2, &"unclassified": 0.25,
			&"high_street": 0.22, &"street": 0.28, &"alley": 0.35},
			"size": [2.05, 0.8, 1.75, 1.29, 0.0, 0.3], "mass": 122, "load": 150, "power": 8, "top": 85,
			"cruise": 14.0, "accel": 1.6, "brake": 6.5, "sideways": 2.8, "descent": 0.3, "sound": &"small_petrol"},
	&"trailer_box": {"class": &"trailer", "size": [12.4, 2.5, 3.9, 8.6, 2.05, 0.52], "mass": 20000, "load": 12000,
			"coupling": [0.0, 1.25, -8.6]},
	&"trailer_tank": {"class": &"trailer", "size": [12.4, 2.5, 3.5, 8.6, 2.05, 0.52], "mass": 24000, "load": 12000,
			"coupling": [0.0, 1.25, -8.6]},
	# ---- the 2020s fleet, our own makes (assets/vehicles/source/modern_*.py)
	&"tractor_kifaru": {"class": &"tractor", "modern": true, "share": {&"trunk": 11},
			"size": [6.62, 2.5, 3.9, 3.9, 2.1, 0.52], "mass": 8900, "load": 0, "power": 340, "top": 90,
			"cruise": 18.0, "accel": 0.8, "brake": 5.5, "sideways": 1.8, "descent": 0.95, "sound": &"big_diesel",
			"tows": [&"trailer_box", &"trailer_tank", &"trailer_curtain", &"trailer_flat", &"trailer_covered", &"trailer_cold"], "coupling": [0.0, 1.25, 1.75], "lamps_on": true},
	&"tractor_nyati": {"class": &"tractor", "modern": true, "share": {&"trunk": 9},
			"size": [6.62, 2.5, 3.82, 3.9, 2.1, 0.52], "mass": 8600, "load": 0, "power": 300, "top": 85,
			"cruise": 17.0, "accel": 0.75, "brake": 5.5, "sideways": 1.8, "descent": 0.95, "sound": &"big_diesel",
			"tows": [&"trailer_box", &"trailer_tank", &"trailer_curtain", &"trailer_flat", &"trailer_covered", &"trailer_cold"], "coupling": [0.0, 1.25, 1.75], "lamps_on": true},
	&"suv_ev": {"class": &"car", "modern": true, "share": {&"trunk": 4, &"tertiary": 3},
			"size": [4.54, 1.9, 1.68, 2.9, 1.64, 0.4], "mass": 2050, "load": 250, "power": 160, "top": 170,
			"cruise": 26.0, "accel": 2.8, "brake": 8.5, "sideways": 3.0, "descent": 0.1, "sound": &"electric"},
	&"hatch_ev": {"class": &"car", "modern": true, "share": {&"trunk": 3, &"tertiary": 2},
			"size": [3.75, 1.74, 1.56, 2.55, 1.52, 0.32], "mass": 1350, "load": 200, "power": 80, "top": 140,
			"cruise": 22.0, "accel": 2.4, "brake": 8.0, "sideways": 3.0, "descent": 0.15, "sound": &"electric"},
	&"suv_4x4": {"class": &"car", "modern": true, "share": {&"trunk": 10, &"tertiary": 18, &"unclassified": 28},
			"size": [4.95, 1.98, 1.98, 2.86, 1.7, 0.41], "mass": 2500, "load": 400, "power": 150, "top": 170,
			"cruise": 25.0, "accel": 2.0, "brake": 7.8, "sideways": 2.7, "descent": 0.2, "sound": &"diesel"},
	&"hatch_new": {"class": &"car", "modern": true, "share": {&"trunk": 7, &"tertiary": 10, &"unclassified": 4},
			"size": [4.28, 1.8, 1.47, 2.66, 1.58, 0.33], "mass": 1300, "load": 200, "power": 90, "top": 180,
			"cruise": 25.0, "accel": 2.3, "brake": 8.5, "sideways": 3.2, "descent": 0.1, "sound": &"petrol"},
	&"saloon_new": {"class": &"car", "modern": true, "share": {&"trunk": 7, &"tertiary": 8},
			"size": [4.75, 1.84, 1.45, 2.82, 1.6, 0.34], "mass": 1500, "load": 250, "power": 110, "top": 190,
			"cruise": 26.0, "accel": 2.3, "brake": 8.5, "sideways": 3.2, "descent": 0.1, "sound": &"petrol"},
	&"pickup_new": {"class": &"pickup", "modern": true, "share": {&"trunk": 10, &"tertiary": 24, &"unclassified": 34},
			"size": [5.3, 1.89, 1.9, 3.2, 1.66, 0.4], "mass": 2100, "load": 600, "power": 120, "top": 165,
			"cruise": 23.0, "accel": 2.0, "brake": 7.8, "sideways": 2.7, "descent": 0.2, "sound": &"diesel"},
	&"matatu_new": {"class": &"matatu", "modern": true, "share": {&"trunk": 14, &"tertiary": 22, &"unclassified": 20},
			"size": [5.4, 1.95, 2.55, 3.33, 1.7, 0.36], "mass": 2800, "load": 1100, "power": 110, "top": 140,
			"cruise": 26.0, "accel": 1.9, "brake": 7.5, "sideways": 2.9, "descent": 0.3, "sound": &"diesel"},
	&"coach_new": {"class": &"coach", "modern": true, "share": {&"trunk": 3},
			"size": [12.1, 2.55, 3.73, 6.4, 2.14, 0.52], "mass": 14500, "load": 4500, "power": 300, "top": 110,
			"cruise": 24.0, "accel": 1.0, "brake": 6.5, "sideways": 2.1, "descent": 0.7, "sound": &"big_diesel", "lamps_on": true},
	&"coach_upepo": {"class": &"coach", "modern": true, "share": {&"trunk": 3},
			"size": [12.1, 2.55, 3.73, 6.4, 2.14, 0.52], "mass": 14500, "load": 4500, "power": 300, "top": 110,
			"cruise": 24.0, "accel": 1.0, "brake": 6.5, "sideways": 2.1, "descent": 0.7, "sound": &"big_diesel", "lamps_on": true},
	&"coach_savanna": {"class": &"coach", "modern": true, "share": {&"trunk": 3},
			"size": [12.1, 2.55, 3.73, 6.4, 2.14, 0.52], "mass": 14500, "load": 4500, "power": 300, "top": 110,
			"cruise": 24.0, "accel": 1.0, "brake": 6.5, "sideways": 2.1, "descent": 0.7, "sound": &"big_diesel", "lamps_on": true},
	&"box_truck": {"class": &"lorry", "modern": true, "share": {&"trunk": 4, &"tertiary": 2, &"unclassified": 2},
			"size": [7.3, 2.5, 3.3, 4.4, 2.1, 0.52], "mass": 9000, "load": 6000, "power": 180, "top": 100,
			"cruise": 19.0, "accel": 0.9, "brake": 6.0, "sideways": 2.0, "descent": 0.85, "sound": &"big_diesel"},
	&"box_truck_beba": {"class": &"lorry", "modern": true, "share": {&"trunk": 3, &"tertiary": 2, &"unclassified": 2},
			"size": [7.3, 2.5, 3.3, 4.4, 2.1, 0.52], "mass": 9000, "load": 6000, "power": 180, "top": 100,
			"cruise": 19.0, "accel": 0.9, "brake": 6.0, "sideways": 2.0, "descent": 0.85, "sound": &"big_diesel"},
	&"box_truck_rift": {"class": &"lorry", "modern": true, "share": {&"trunk": 3, &"tertiary": 1},
			"size": [7.3, 2.5, 3.3, 4.4, 2.1, 0.52], "mass": 9000, "load": 6000, "power": 180, "top": 100,
			"cruise": 19.0, "accel": 0.9, "brake": 6.0, "sideways": 2.0, "descent": 0.85, "sound": &"big_diesel"},
	&"tipper": {"class": &"lorry", "modern": true, "share": {&"trunk": 5, &"tertiary": 8, &"unclassified": 10},
			"size": [8.85, 2.5, 3.2, 5.9, 2.1, 0.52], "mass": 14000, "load": 16000, "power": 290, "top": 85,
			"cruise": 16.0, "accel": 0.65, "brake": 5.0, "sideways": 1.7, "descent": 1.0, "sound": &"big_diesel"},
	&"bus_ev": {"class": &"bus", "modern": true, "share": {&"trunk": 1},
			"size": [10.9, 2.55, 3.34, 5.6, 2.14, 0.48], "mass": 13000, "load": 3500, "power": 250, "top": 90,
			"cruise": 20.0, "accel": 1.3, "brake": 6.5, "sideways": 2.1, "descent": 0.6, "sound": &"electric", "lamps_on": true},
	&"trailer_curtain": {"class": &"trailer", "size": [12.4, 2.5, 3.9, 8.6, 1.92, 0.52], "mass": 19000, "load": 12000,
			"coupling": [0.0, 1.25, -8.6]},
	&"trailer_cold": {"class": &"trailer", "size": [12.4, 2.5, 3.9, 8.6, 1.92, 0.52], "mass": 20500, "load": 12000,
			"coupling": [0.0, 1.25, -8.6]},
	&"trailer_flat": {"class": &"trailer", "size": [12.4, 2.5, 3.9, 8.6, 1.92, 0.52], "mass": 22000, "load": 12000,
			"coupling": [0.0, 1.25, -8.6]},
	&"trailer_covered": {"class": &"trailer", "size": [12.4, 2.5, 3.8, 8.6, 1.92, 0.52], "mass": 23000, "load": 12000,
			"coupling": [0.0, 1.25, -8.6]},
}


class Kind extends RefCounted:
	var alone: bool = false ## nobody inside but the driver
	var id: StringName
	var group: StringName ## the row's class
	var share: Dictionary = {}
	var modern: bool = false
	var length: float
	var width: float
	var height: float
	var wheelbase: float
	var track: float
	var wheel_radius: float
	var mass: float ## empty
	var gross: float ## as usually driven, trailer included
	var power: float ## W
	var pace: float ## desired speed on the highway, m/s
	var accel: float ## m/s^2
	var brake: float ## hardest, m/s^2
	var sideways: float ## m/s^2 taken in bends
	var descent: float
	var engine: StringName
	var tows: Array = []
	var lamps_on: bool = false
	var coupling: Vector3 ## a tractor unit's fifth wheel or a trailer's hitch, in its own space


static var _cache: Dictionary = {}
static var _mixes: Dictionary = {} ## [road, hour] -> mix()
static var _tallest: float = 0.0
static var _hurried: Dictionary = {}


static func of(id: StringName) -> Kind:
	if _cache.is_empty():
		_load()
	return _cache[id]


## m: the height of the tallest kind there is, for whatever must hide any of them.
static func tallest() -> float:
	if _tallest <= 0.0:
		if _cache.is_empty():
			_load()
		for kind: Kind in _cache.values():
			_tallest = maxf(_tallest, kind.height)
	return _tallest


## The same model as a kind of the traffic, in more of a hurry: `faster` times its pace, and harder in
## bends and on the brakes. Not one of the kinds that just drive by.
static func hurried(id: StringName, faster: float) -> Kind:
	if not _hurried.has(id):
		var one: Kind = from_row(id, TABLE[id])
		var like: Kind = of(id)
		for field: String in ["length", "width", "height", "wheelbase", "track", "wheel_radius", "mass", "gross"]:
			one.set(field, like.get(field))
		one.alone = true # who comes with it gets out by itself
		one.pace *= faster
		one.accel *= 1.0 + (faster - 1.0) * 1.5
		one.brake *= 1.09
		one.sideways *= 1.0 + (faster - 1.0) * 0.7
		_hurried[id] = one
	return _hurried[id]


## The fraction of a road's vehicles that are motorcycle taxis.
static func taxi_share(road: StringName, hour: StringName = TimeOfDay.current) -> float:
	return float((TABLE[&"boda"]["taxi"] as Dictionary).get(road, 0.0)) * by_hour(&"boda", road, hour)


## How many times its daytime weight a class has on a road at an hour.
static func by_hour(group: StringName, road: StringName, hour: StringName) -> float:
	if hour != TimeOfDay.NIGHT:
		return 1.0
	return (AT_NIGHT_IN_TOWN if IN_TOWN.has(road) else AT_NIGHT).get(group, 1.0)


## A kind made from a row, not kept: what TABLE's rows are read by.
static func from_row(id: StringName, row: Dictionary) -> Kind:
	var kind := Kind.new()
	kind.id = id
	kind.group = row["class"]
	kind.share = (row.get("share", {}) as Dictionary).duplicate()
	for street: StringName in IN_TOWN:
		if IN_TOWN[street].has(id):
			kind.share[street] = IN_TOWN[street][id]
	kind.modern = row.get("modern", false)
	var size: Array = row["size"]
	kind.length = size[0]
	kind.width = size[1]
	kind.height = size[2]
	kind.wheelbase = size[3]
	kind.track = size[4]
	kind.wheel_radius = size[5]
	kind.mass = row["mass"]
	kind.power = float(row.get("power", 0.0)) * 1000.0
	kind.pace = minf(row.get("cruise", 0.0), float(row.get("top", 0.0)) / 3.6)
	kind.accel = row.get("accel", 0.0)
	kind.brake = row.get("brake", 0.0)
	kind.sideways = row.get("sideways", 0.0)
	kind.descent = row.get("descent", 0.0)
	kind.engine = row.get("sound", &"")
	kind.tows = row.get("tows", [])
	kind.lamps_on = row.get("lamps_on", false)
	var at: Array = row.get("coupling", [0.0, 1.25, 1.3])
	kind.coupling = Vector3(at[0], at[1], at[2])
	return kind


static func _load() -> void:
	for id: StringName in TABLE:
		_cache[id] = from_row(id, TABLE[id])
	_read_models()
	for id: StringName in _cache:
		var kind: Kind = _cache[id]
		kind.gross = kind.mass + float(TABLE[id].get("load", 0.0))
		if not kind.tows.is_empty():
			var behind: float = 0.0
			for trailer: StringName in kind.tows:
				behind += (_cache[trailer] as Kind).mass + float(TABLE[trailer].get("load", 0.0))
			kind.gross += behind / kind.tows.size()


## The models' own list knows their real sizes.
static func _read_models() -> void:
	var path: String = DIR.path_join("vehicles.json")
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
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


## The share of each kind among the vehicles of a road, adding up to 1. Where modern kinds exist,
## they make up MODERN_SHARE between them.
static func mix(road: StringName, kinds: Array = [], hour: StringName = TimeOfDay.current) -> Dictionary:
	if kinds.is_empty():
		if _cache.is_empty():
			_load()
		kinds = _cache.values()
	var old: Dictionary = {}
	var modern: Dictionary = {}
	var totals: PackedFloat32Array = [0.0, 0.0]
	for kind: Kind in kinds:
		var weight: float = kind.share.get(road, 0.0) * by_hour(kind.group, road, hour)
		if weight <= 0.0:
			continue
		(modern if kind.modern else old)[kind.id] = weight
		totals[1 if kind.modern else 0] += weight
	var result: Dictionary = {}
	var share: float = MODERN_SHARE.get(road, 0.0)
	for id: StringName in old:
		result[id] = old[id] * ((1.0 - share) / totals[0] if totals[1] > 0.0 else 1.0 / totals[0])
	for id: StringName in modern:
		result[id] = modern[id] * (share / totals[1] if totals[0] > 0.0 else 1.0 / totals[1])
	return result


## One of the kinds of a road, by weight.
static func pick(road: StringName, rng: RandomNumberGenerator) -> Kind:
	# Asked for every place a vehicle might appear at: worked out once for each road and hour.
	var key: Array = [road, TimeOfDay.current]
	if not _mixes.has(key):
		_mixes[key] = mix(road)
	var weights: Dictionary = _mixes[key]
	var roll: float = rng.randf()
	for id: StringName in weights:
		roll -= weights[id]
		if roll <= 0.0:
			return of(id)
	return of(weights.keys()[-1])
