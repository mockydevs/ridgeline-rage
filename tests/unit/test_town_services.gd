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
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


func test_a_town_without_a_list_has_none() -> void:
	var map := CityMap.new(&"mbita")
	tree.root.add_child(map)
	check(TownServices.houses(map).is_empty(), "Mbita has somebody of Kisumu")
	map.get_parent().remove_child(map) # waits for its threads, or it is locked
	map.free()


func test_a_doctor_helps_and_whoever_faints_wakes_up_there() -> void:
	var lake := LakeSession.new()
	lake.sampling = false
	lake.place = &"kisumu"
	tree.root.add_child(lake)
	await physics_steps(10)
	var services := lake.map.get_node(^"Services") as TownServices
	var own: Dictionary = services.nearest("hospital", Vector3(440.0, 0.0, 0.0), "public")
	check(own["title"] == "Kisumu County Referral Hospital", "it is called %s" % own["title"])
	lake.walker.place(lake.map.to_global(own["door"]) + Vector3.UP * 0.05, own["out"])
	await physics_steps(5)
	check(lake.offer().is_empty() or lake.offer()[0] != &"doctor", "a doctor for somebody who is well")
	# Without any money, at the public hospital.
	lake.vitals.health = 35.0
	lake.money = 40
	check(lake.offer().size() == 2 and lake.offer()[0] == &"doctor", "no doctor, but %s" % [lake.offer()])
	lake._see_doctor()
	await _until_walking(lake)
	check(lake.vitals.health >= Vitals.FULL and lake.money == 0, "health %.0f, %d shillings left" % [lake.vitals.health, lake.money])
	check(lake._whose_ambulance(lake.map.to_global(own["door"])) == &"ambulance", "a private ambulance from the county's hospital")
	# A private one costs more, and sends nobody away either.
	var private: Dictionary = services.nearest("hospital", Vector3(540.0, 0.0, -350.0), "private")
	lake.walker.place(lake.map.to_global(private["door"]) + Vector3.UP * 0.05, private["out"])
	check(lake._whose_ambulance(lake.map.to_global(private["door"])) == &"private_ambulance", "the county's ambulance from %s" % private["title"])
	lake.vitals.health = 35.0
	lake.money = 1000
	lake._see_doctor()
	await _until_walking(lake)
	check(lake.vitals.health >= Vitals.FULL and lake.money == 1000 - LakeSession.DOCTOR["private"], "health %.0f, %d shillings" % [lake.vitals.health, lake.money])
	# Who faints near the port wakes up at the nearest one, whole, and can walk away.
	lake.money = 1000
	lake._stand_on_pier()
	lake._carried_home("You were beaten")
	await _until_walking(lake)
	var near: Dictionary = services.nearest("hospital", lake.map.to_local(lake.walker.global_position), "public")
	check(lake.walker.global_position.distance_to(lake.map.to_global(near["door"])) < 2.5, "wakes up %.0f m from a hospital" % lake.walker.global_position.distance_to(lake.map.to_global(near["door"])))
	check(lake.vitals.health >= Vitals.FULL and lake.money == 1000 - LakeSession.CARE, "health %.0f, %d shillings" % [lake.vitals.health, lake.money])
	for place: Dictionary in services.places:
		var spot := Vector2(place["door"].x, place["door"].z)
		check(lake.map.ground_at(spot) > 0.3, "%s stands in the water" % place["id"])
	lake.free()


func _until_walking(lake: LakeSession) -> void:
	for n: int in 1500:
		await tree.physics_frame
		if lake.mode == LakeSession.Mode.WALK and lake._black.modulate.a < 0.02:
			return
