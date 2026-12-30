class_name PlayerProfile
extends RefCounted
## What one player keeps between sessions: a build per bike, the bike in use, rider colours and
## the assist level. Stored as JSON. The file is untrusted: anything wrong in it becomes a default.

const VERSION: int = 1
const DEFAULT_PATH: String = "user://profile.json"
const DEFAULT_BIKE: StringName = &"savanna_450"
const MAX_FILE_BYTES: int = 262144
const MAX_ENTRIES: int = 64 ## per dictionary or list in the rider data
const MAX_TEXT: int = 128
const MAX_DEPTH: int = 4
const EXPLORE: StringName = &"explore" ## the mode of the open world
const MOTORBIKE: StringName = &"bike"

var builds: Dictionary[StringName, BikeBuild] = {}
var selected: StringName = DEFAULT_BIKE
## Free-form rider appearance, for example {"jacket": "ff8800"}. JSON types only.
var rider: Dictionary = {}
var assist: int = 1 ## Bike.Assist
## The last ride chosen. Profiles written before these existed simply lack them, and code that
## does not know them ignores them, so the version has not changed.
var map: StringName = MapCatalog.TEST_PARK
var mode: StringName = &"free" ## "free", "race" or EXPLORE
var rival_skill: StringName = &"normal"
var time: StringName = TimeOfDay.DAY
## What to travel in: MOTORBIKE, or the id of a car.
var vehicle: StringName = MOTORBIKE
# The truck budget is independent of bike builds. A trade returns the full
# price, so derive the available balance from ownership instead of saving it twice.
const TRUCK_BUDGET := 7500000
var equipment: Dictionary[StringName, Array] = {}
var fleet: Dictionary[StringName, int] = {} # owned truck -> interior finish
var car_view: int = 0 ## DriveSession.View last chosen
var traffic: StringName = &"busy" ## one of Traffic.LEVELS
var best_run: int = 0 ## RoadPoints
var trip_to: StringName = &"" ## where the player is travelling to in the open world; empty for nowhere
var trip_mode: Route.Mode = Route.Mode.FASTEST ## the roads chosen for it
var place: StringName = &"" ## where in the open world the player was last; empty before the first journey
var has_ridden_choice: bool = false ## false until a map has been chosen: a menu then offers its own
## Where this profile was loaded from. Empty for one made in code, which screens then do not save.
var path: String = ""
var names: CastNames = CastNames.new() ## of the player and the rivals


## A copy of the saved build, or the stock bike. Null for an unknown model.
func build_for(model_id: StringName) -> BikeBuild:
	var saved: BikeBuild = builds.get(model_id)
	return BikeBuild.from_dict(saved.to_dict()) if saved != null else BikeBuild.stock(model_id)


func store(build: BikeBuild) -> void:
	builds[build.model_id] = BikeBuild.from_dict(build.to_dict())


static func load_from(p_path: String = DEFAULT_PATH) -> PlayerProfile:
	var data: Variant = _read(p_path)
	if data == null:
		data = _read(p_path + ".bak")
	var profile := PlayerProfile.new()
	profile.path = p_path
	if data != null:
		profile._apply(data)
	profile.names = CastNames.load_data(data.get("names") if data != null else null)
	return profile


## Writes a temporary file and then swaps it in, so a crash never leaves a half written profile.
## The previous good file is kept as <path>.bak.
func save_to(p_path: String = DEFAULT_PATH) -> bool:
	var text: String = JSON.stringify(_to_data(), "\t")
	if text.to_utf8_buffer().size() > MAX_FILE_BYTES:
		return false
	var temp: String = p_path + ".tmp"
	var file: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	var written: bool = file.store_string(text)
	file.close()
	if not written or _read(temp) == null:
		DirAccess.remove_absolute(temp)
		return false
	# A damaged file must not overwrite the good backup.
	if _read(p_path) != null and DirAccess.copy_absolute(p_path, p_path + ".bak") != OK:
		return false
	return DirAccess.rename_absolute(temp, p_path) == OK


func truck_balance() -> int:
	var balance := TRUCK_BUDGET
	for id in fleet:
		balance -= CarSpec.PRICES[id]
	return balance


func change_truck(id: StringName, finish: int, parts: Array = []) -> bool:
	if not parts.is_empty() and (not valid_parts(parts) or (parts.size() == 7 and id not in CarSpec.HAULERS)):
		return false
	if id not in CarSpec.TRUCKS or finish < -1 or finish >= CarSpec.FINISHES.size():
		return false
	var old := fleet.duplicate()
	var prior := equipment.duplicate()
	if finish == -1:
		equipment.erase(id)
		if not fleet.erase(id):
			return false
	else:
		if not fleet.has(id) and truck_balance() < CarSpec.PRICES[id]:
			return false
		fleet[id] = finish
		if not parts.is_empty():
			equipment[id] = parts.duplicate()
	if not path.is_empty() and not save_to(path):
		fleet = old
		equipment = prior
		return false
	return true


func fit_parts(id: StringName, choices: Array) -> bool:
	if not fleet.has(id) or not valid_parts(choices):
		return false
	return change_truck(id, fleet[id], choices)


static func valid_parts(choices: Array) -> bool:
	if choices.size() not in [5, 7]:
		return false
	for i in choices.size():
		var option: Variant = choices[i]
		if not (option is int or option is float) or not (option >= 0 and option < (CarSpec.PARTS + CarSpec.SLEEPER_PARTS)[i].size() and option == int(option)):
			return false
	return true


func _to_data() -> Dictionary:
	var saved: Dictionary = {}
	for id: StringName in builds:
		saved[String(id)] = builds[id].to_dict()
	var data: Dictionary = {"version": VERSION, "selected": String(selected), "assist": assist,
			"rider": _clean(rider, 0), "builds": saved, "names": names.to_dict()}
	if not fleet.is_empty():
		data["fleet"] = fleet.duplicate()
		data["equipment"] = equipment.duplicate(true)
	if place != &"":
		data["place"] = String(place)
	if trip_to != &"":
		data["trip"] = {"to": String(trip_to), "mode": int(trip_mode)}
	if has_ridden_choice:
		data["map"] = String(map)
		data["mode"] = String(mode)
		data["rival_skill"] = String(rival_skill)
		data["time"] = String(time)
		data["vehicle"] = String(vehicle)
		data["car_view"] = car_view
		data["traffic"] = String(traffic)
		data["best_run"] = best_run
	return data


func _apply(data: Dictionary) -> void:
	var trucks: Variant = data.get("fleet")
	if trucks is Dictionary:
		for id in CarSpec.TRUCKS:
			var finish: Variant = trucks.get(String(id))
			if (finish is int or finish is float) and finish >= 0 and finish < CarSpec.FINISHES.size() \
					and finish == int(finish) and truck_balance() >= CarSpec.PRICES[id]:
				fleet[id] = int(finish)
	var kits: Variant = data.get("equipment")
	if kits is Dictionary:
		for id in fleet:
			var values: Variant = kits.get(String(id))
			if values is Array and valid_parts(values) and (values.size() == 5 or id in CarSpec.HAULERS):
				equipment[id] = values.map(func(v: Variant) -> int: return int(v))
	var saved: Variant = data.get("builds")
	if saved is Dictionary:
		# Looked up by catalog id, so junk keys cost nothing.
		for model: BikeModel in BikeCatalog.bikes():
			var entry: Variant = saved.get(String(model.id))
			if entry is Dictionary:
				var copy: Dictionary = entry.duplicate()
				copy["model"] = String(model.id)
				builds[model.id] = BikeBuild.from_dict(copy)
	var chosen: Variant = data.get("selected")
	if chosen is String and chosen.length() <= MAX_TEXT and BikeCatalog.bike(StringName(chosen)) != null:
		selected = StringName(chosen)
	var level: Variant = data.get("assist")
	if (level is float or level is int) and (level == 0 or level == 1 or level == 2):
		assist = int(level)
	var last: Variant = data.get("place")
	if last is String and last.length() <= MAX_TEXT and Journeys.known(StringName(last)):
		place = StringName(last)
	var trip: Variant = data.get("trip")
	if trip is Dictionary:
		var goal: Variant = (trip as Dictionary).get("to")
		var how: Variant = (trip as Dictionary).get("mode")
		if goal is String and goal.length() <= MAX_TEXT and Journeys.known(StringName(goal)):
			trip_to = StringName(goal)
			if (how is float or how is int) and int(how) in Route.Mode.values():
				trip_mode = int(how) as Route.Mode
	var ridden: Variant = data.get("map")
	if ridden is String and ridden.length() <= MAX_TEXT and MapCatalog.info(StringName(ridden)) != null:
		map = StringName(ridden)
		has_ridden_choice = true
	var kind: Variant = data.get("mode")
	if kind is String and (kind == "free" or kind == "race" or kind == String(EXPLORE)):
		mode = StringName(kind)
	var level_name: Variant = data.get("rival_skill")
	if level_name is String and level_name.length() <= MAX_TEXT and RivalRace.SKILLS.has(StringName(level_name)):
		rival_skill = StringName(level_name)
	var hour: Variant = data.get("time")
	if hour is String and hour.length() <= MAX_TEXT and TimeOfDay.known(StringName(hour)):
		time = StringName(hour)
	var travel: Variant = data.get("vehicle")
	if travel is String and travel.length() <= MAX_TEXT and (CarSpec.IDS.has(StringName(travel)) or CarSpec.TRUCKS.has(StringName(travel))):
		vehicle = StringName(travel)
	var seen: Variant = data.get("car_view")
	if (seen is float or seen is int) and seen >= 0 and seen < DriveSession.View.size() and seen == floorf(seen):
		car_view = int(seen)
	var full: Variant = data.get("traffic")
	if full is String and full.length() <= MAX_TEXT and Traffic.LEVELS.has(StringName(full)):
		traffic = StringName(full)
	var run: Variant = data.get("best_run")
	if (run is float or run is int) and run >= 0 and run < 1.0e9:
		best_run = int(run)
	var looks: Variant = data.get("rider")
	if looks is Dictionary:
		rider = _clean(looks, 0)


## The parsed file, or null when it is missing, too big or not a profile.
static func _read(p_path: String) -> Variant:
	var file: FileAccess = FileAccess.open(p_path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		return null
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	# Zero bytes and invalid UTF-8 are what a crash often leaves behind.
	if bytes.has(0) or not SafeFile.is_valid_utf8(bytes):
		return null
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return null
	var version: Variant = json.data.get("version")
	if not (version is float or version is int) or not version >= 1:
		return null
	return json.data


## Keeps JSON types of modest size; everything else is dropped.
static func _clean(value: Variant, depth: int) -> Variant:
	if value is bool or value is int:
		return value
	if value is float:
		return value if is_finite(value) else null
	if value is String or value is StringName:
		return String(value).left(MAX_TEXT)
	if depth >= MAX_DEPTH:
		return null
	if value is Dictionary:
		var out: Dictionary = {}
		for key: Variant in value:
			if out.size() >= MAX_ENTRIES:
				break
			if key is String or key is StringName:
				var item: Variant = _clean(value[key], depth + 1)
				if item != null:
					out[String(key).left(MAX_TEXT)] = item
		return out
	if value is Array:
		var list: Array = []
		for entry: Variant in value.slice(0, MAX_ENTRIES):
			var item: Variant = _clean(entry, depth + 1)
			if item != null:
				list.append(item)
		return list
	return null
