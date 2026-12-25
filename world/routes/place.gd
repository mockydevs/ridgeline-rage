class_name Place
extends Resource
## A point of interest beside a road that a player can route to or stop at along a journey.

enum Kind { VIEW, FOOD, FUEL, STORY, ANIMALS }

const KIND_IDS: Dictionary = {
	Kind.VIEW: &"view",
	Kind.FOOD: &"food",
	Kind.FUEL: &"fuel",
	Kind.STORY: &"story",
	Kind.ANIMALS: &"animals",
}

@export var id: StringName = &""
@export var name: String = ""
@export var kind: Kind = Kind.VIEW
@export var position: Vector3 = Vector3.ZERO ## world position beside the road, m
@export var minutes: float = 10.0 ## typical time spent stopped here
@export var note: String = ""
@export var discovered: bool = false


static func make(p_id: StringName, p_name: String, p_kind: Kind, p_position: Vector3,
		p_minutes: float = 10.0, p_note: String = "", p_discovered: bool = false) -> Place:
	var place := Place.new()
	place.id = p_id
	place.name = p_name
	place.kind = p_kind
	place.position = p_position
	place.minutes = maxf(p_minutes, 0.0)
	place.note = p_note
	place.discovered = p_discovered
	return place


func kind_id() -> StringName:
	return KIND_IDS.get(kind, &"view")


static func parse_kind(value: String) -> Kind:
	var normalized: String = value.strip_edges().to_lower()
	match normalized:
		"view":
			return Kind.VIEW
		"food":
			return Kind.FOOD
		"fuel":
			return Kind.FUEL
		"story":
			return Kind.STORY
		"animals":
			return Kind.ANIMALS
		_:
			return Kind.VIEW


static func is_valid_kind_name(value: String) -> bool:
	var normalized: String = value.strip_edges().to_lower()
	return normalized in ["view", "food", "fuel", "story", "animals"]


func is_valid() -> bool:
	return not name.strip_edges().is_empty() and minutes >= 0.0 and position.is_finite()


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"name": name,
		"kind": String(kind_id()),
		"position": [position.x, position.y, position.z],
		"minutes": minutes,
		"note": note,
		"discovered": discovered,
	}


static func from_dict(data: Dictionary) -> Place:
	var pos_raw: Variant = data.get("position", [0.0, 0.0, 0.0])
	var pos := Vector3.ZERO
	if pos_raw is Array and (pos_raw as Array).size() >= 3:
		var arr: Array = pos_raw
		pos = Vector3(SafeFile.number(arr[0], 0.0), SafeFile.number(arr[1], 0.0), SafeFile.number(arr[2], 0.0))
	elif pos_raw is Vector3 and (pos_raw as Vector3).is_finite():
		pos = pos_raw
	var minutes_val: float = maxf(SafeFile.number(data.get("minutes", 10.0), 10.0), 0.0)
	var id_raw: Variant = data.get("id", "")
	var id_val := StringName(String(id_raw)) if (id_raw is String or id_raw is StringName) else &""
	var name_raw: Variant = data.get("name", "")
	var name_val: String = String(name_raw) if (name_raw is String or name_raw is StringName) else ""
	var kind_raw: Variant = data.get("kind", "view")
	var kind_val: Kind = parse_kind(String(kind_raw) if (kind_raw is String or kind_raw is StringName) else "view")
	var note_raw: Variant = data.get("note", "")
	var note_val: String = String(note_raw) if (note_raw is String or note_raw is StringName) else ""
	var discovered_raw: Variant = data.get("discovered", false)
	var discovered_val: bool = discovered_raw if discovered_raw is bool else false
	return make(id_val, name_val, kind_val, pos, minutes_val, note_val, discovered_val)
