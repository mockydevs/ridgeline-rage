extends TestCase
## The part catalog itself.

const ENUM_LOOKS: Array[StringName] = [&"engine", &"frame", &"tank", &"seat", &"front_fender", &"headlight",
	&"exhaust", &"wheels", &"wind", &"protection", &"luggage", &"tyre_tread", &"graphic"]


func test_every_slot_has_a_choice() -> void:
	for slot: StringName in BikePart.SLOTS:
		check(BikeCatalog.parts(slot).size() >= 2, "%s needs two parts" % slot)
		var for_savanna: int = 0
		for part: BikePart in BikeCatalog.parts(slot):
			for_savanna += 1 if BikeBuild.stock(&"savanna_450").can_fit(part) else 0
		check(for_savanna >= 2, "%s needs two parts for the starter bike" % slot)


func test_part_keys_name_real_things() -> void:
	var spec := BikeSpec.new()
	var looks: Dictionary = {}
	for property: Dictionary in BikeLook.new().get_property_list():
		looks[StringName(property["name"])] = property
	var categories: Array = _enum_values(BikeModel.new(), &"category")
	for part: BikePart in BikeCatalog.parts():
		check(part.id != &"" and not part.display_name.is_empty() and not part.description.is_empty(), "%s is named" % part.id)
		check(part.resource_path.get_file() == "%s.tres" % part.id, "%s matches its file name" % part.id)
		check(BikePart.SLOTS.has(part.slot), "%s has a known slot" % part.id)
		check(part.price > 0, "%s costs something" % part.id)
		for key: StringName in part.multiply:
			check(key in [&"torque", &"gearing"] or typeof(spec.get(key)) == TYPE_FLOAT, "%s multiplies unknown %s" % [part.id, key])
			check(part.multiply[key] > 0.0, "%s has a positive factor for %s" % [part.id, key])
		for key: StringName in part.add:
			check(typeof(spec.get(key)) == TYPE_FLOAT, "%s adds to unknown %s" % [part.id, key])
		for surface: StringName in part.surface_grip:
			check(BikeBuild.SURFACES.has(surface), "%s names unknown surface %s" % [part.id, surface])
		for category: StringName in part.categories:
			check(categories.has(String(category)), "%s names unknown category %s" % [part.id, category])
		for key: StringName in part.look:
			check(looks.has(key), "%s sets unknown look %s" % [part.id, key])
			if not looks.has(key):
				continue
			check(typeof(part.look[key]) == looks[key]["type"], "%s has the wrong type for %s" % [part.id, key])
			if ENUM_LOOKS.has(key):
				check(_enum_values(BikeLook.new(), key).has(part.look[key]), "%s has a bad value for %s" % [part.id, key])


func test_no_tyre_is_best_everywhere() -> void:
	var tyres: Array[BikePart] = BikeCatalog.parts(&"tyres")
	for tyre: BikePart in tyres:
		var loses_somewhere: bool = false
		var beaten_by_another: bool = false
		for surface: StringName in BikeBuild.SURFACES:
			var own: float = tyre.surface_grip.get(surface, 1.0)
			loses_somewhere = loses_somewhere or own < 1.0
			for other: BikePart in tyres:
				beaten_by_another = beaten_by_another or other.surface_grip.get(surface, 1.0) > own
		check(loses_somewhere, "%s is never worse than stock" % tyre.id)
		check(beaten_by_another, "%s beats every other tyre everywhere" % tyre.id)


func test_tyres_keep_their_character() -> void:
	var soft: BikePart = BikeCatalog.part(&"tyre_bogbiter")
	var road: BikePart = BikeCatalog.part(&"tyre_blacktop")
	for surface: StringName in [&"mud", &"loose_dirt", &"wet_murram"]:
		check(soft.surface_grip[surface] > 1.0 and road.surface_grip[surface] < 1.0, "soft knobby wins on %s" % surface)
	for surface: StringName in [&"hardpack", &"dry_rock"]:
		check(road.surface_grip[surface] > 1.0 and soft.surface_grip[surface] < 1.0, "road tyre wins on %s" % surface)


func _enum_values(object: Object, name: StringName) -> Array:
	for property: Dictionary in object.get_property_list():
		if property["name"] == String(name):
			return Array(String(property["hint_string"]).split(","))
	return []
