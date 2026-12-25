extends TestCase
## The real hospitals, offices, banks and phone shops of Kisumu are where they are, and can be read.


func test_each_is_named_at_its_own_building() -> void:
	var map := CityMap.new(&"kisumu")
	tree.root.add_child(map)
	map.show_blocks()
	var services := map.get_node(^"Services") as TownServices
	var yards := map.get_node(^"Yards") as TownYards
	var rows: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://world/cities/kisumu/services.json")) as Dictionary)["places"]
	var kinds: Dictionary = {}
	for row: Dictionary in rows:
		var found: Array = services.places.filter(func(place: Dictionary) -> bool: return place["id"] == row["id"])
		check(found.size() == 1, "%s stands %d times" % [row["id"], found.size()])
		check(row.has("osm"), "nobody can check where %s is" % row["id"])
		for tenant: Dictionary in row.get("tenants", []):
			check(String(tenant.get("source", "")) != "", "nobody can check that %s is there" % tenant["id"])
	for place: Dictionary in services.places:
		kinds["%s %s" % [place["kind"], place["run"]]] = true
		var door := Vector2(place["door"].x, place["door"].z)
		check(yards.house_at(door) < 0, "the door of %s is inside a house" % place["id"])
		check(map.water_depth(map.to_global(place["door"])) <= 0.0, "the door of %s is in the lake" % place["id"])
	for needed: String in ["hospital public", "hospital private", "county ", "bank ", "phones ", "police "]:
		check(kinds.has(needed), "there is no %s" % needed)
	# Nobody sells fish at the door of a hospital.
	for front: Array in yards._fronts:
		check(not TownServices.houses(map).has(front[5]), "building %d is a market shop as well" % front[5])
	map.free()


func test_a_town_without_a_list_has_none() -> void:
	var map := CityMap.new(&"mbita")
	tree.root.add_child(map)
	check(TownServices.houses(map).is_empty(), "Mbita has somebody of Kisumu")
	map.free()
