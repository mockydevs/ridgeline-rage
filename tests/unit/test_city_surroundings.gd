extends TestCase
## What lies round the cities: it joins their edge, its houses on their land are solid and stand in no street.


func test_the_country_joins_every_city() -> void:
	for id: StringName in [&"nairobi", &"kisumu", &"mombasa_city", &"homa_bay", &"mbita"]:
		var city := CityMap.new(id)
		tree.root.add_child(city)
		var country: CitySurroundings = city.get_node_or_null("Surroundings")
		check(country != null, "%s: something lies round it" % id)
		if country == null:
			city.free()
			continue
		check(country.houses > 3000 and country.trees > 1500, "%s: %d houses, %d trees" % [id, country.houses, country.trees])
		var half: float = city.extent().x * 0.5
		var worst: float = 0.0
		var highest: float = 0.0
		for n: int in 200:
			var along: float = (n / 100.0 - 1.0) * (half - 2.0)
			for at: Vector2 in [Vector2(along, half), Vector2(along, -half), Vector2(half, along), Vector2(-half, along)]:
				worst = maxf(worst, absf(country.height(at.x, at.y) - city._land(at.x, at.y)))
				highest = maxf(highest, absf(country.height(at.x * 1.15, at.y * 1.15) - city._land(at.x, at.y)))
		check(worst < 0.05, "%s: %.2f m of a step at its edge" % [id, worst])
		check(highest < 60.0, "%s: %.0f m higher or lower just outside" % [id, highest])
		var on_road: int = 0
		for house: Array in country.inner:
			on_road += int(city.road_clearance(Vector3(house[0], 0.0, house[1])) < 0.0)
			check(city.outer_house_at(Vector2(house[0], house[1]), 0.0), "%s: the house at %d, %d is known" % [id, house[0], house[1]])
		check(on_road == 0, "%s: %d houses in a street" % [id, on_road])
		city.free()


func test_one_cannot_walk_through_a_house_of_the_belt() -> void:
	var city := CityMap.new(&"kisumu")
	tree.root.add_child(city)
	await tree.physics_frame
	var country: CitySurroundings = city.get_node("Surroundings")
	var space: PhysicsDirectSpaceState3D = city.get_world_3d().direct_space_state
	var open: int = 0
	for n: int in range(0, country.inner.size(), 9):
		var house: Array = country.inner[n]
		var middle := Vector3(house[0], city.height_at(Vector3(house[0], 0.0, house[1])) + 1.0, house[1])
		var out := Vector3.RIGHT * (Vector2(house[3], house[4]).length() * 0.5 + 1.0)
		open += int(space.intersect_ray(PhysicsRayQueryParameters3D.create(middle + out, middle, 1)).is_empty())
	check(open == 0, "%d houses without walls" % open)
	city.queue_free()
