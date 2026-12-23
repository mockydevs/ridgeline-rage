class_name MapCatalog
extends RefCounted
## Every map a ride can take place in: its id, the name shown and how to make it. A map is a node
## offering height_at, normal_at, surface_at, spawn_transform, zones and zone_center; one with
## trail() can be raced on. Map packs will add their entries here.

const TEST_PARK: StringName = &"test_park"
const MAI_MAHIU: StringName = &"mai_mahiu"


class Info extends RefCounted:
	var id: StringName
	var title: String
	var half_extent: float ## m from the origin to the map's edge, in x and in z
	var has_trail: bool
	var make: Callable ## returns a new map node, not yet in the tree

	func _init(p_id: StringName, p_title: String, p_half_extent: float, p_has_trail: bool, p_make: Callable) -> void:
		id = p_id
		title = p_title
		half_extent = p_half_extent
		has_trail = p_has_trail
		make = p_make


static var _maps: Array[Info] = []


## In the order a menu shows them.
static func all() -> Array[Info]:
	if _maps.is_empty():
		_maps.append(Info.new(MAI_MAHIU, "Mai Mahiu escarpment", 2048.0, true,
				func() -> Node3D: return MaiMahiu.new()))
		_maps.append(Info.new(TEST_PARK, "Test park", 256.0, false, func() -> Node3D: return TestPark.new()))
	return _maps


## Null for an unknown id.
static func info(id: StringName) -> Info:
	for entry: Info in all():
		if entry.id == id:
			return entry
	return null
