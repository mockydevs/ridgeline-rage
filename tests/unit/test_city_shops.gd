extends TestCase
## The shops in the ground floors of a big city: every one has a board, neighbours are not namesakes, and nothing
## that hangs over the pavement hangs over the road.


func test_there_is_a_board_for_every_shop() -> void:
	var trades: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/names/nairobi_shops.json"))
	check(trades.size() == 12, "%d trades and 12 windows" % trades.size())
	var names: Dictionary = {}
	for trade: Dictionary in trades:
		check(trade["names"].size() == CityTowers.SIGNS / 12, "%s: %d names" % [trade["trade"], trade["names"].size()])
		for one: Array in trade["names"]:
			names[one[0]] = true
	check(names.size() == CityTowers.SIGNS, "%d different names" % names.size())


func test_shops_side_by_side_have_names_of_their_own() -> void:
	for number: int in range(0, 4000, 37):
		for side: int in [1, 2, 7]:
			var many: int = 1 + number % 14
			var bay: int = 0
			var seen: Dictionary = {}
			while bay < many:
				var shop: Vector4i = CityTowers.shop_at(number, side, bay, many)
				check(shop.x == bay and shop.x + shop.y <= many, "house %d: a shop from bay %d to %d of %d" % [number, shop.x, shop.x + shop.y, many])
				check(shop.z >= 0 and shop.z < CityTowers.SIGNS and not seen.has(shop.z), "house %d has board %d twice" % [number, shop.z])
				check(CityTowers.shop_at(number, side, bay + shop.y - 1, many) == shop, "house %d: two halves of a shop differ" % number)
				seen[shop.z] = true
				bay += shop.y


func test_on_a_hill_every_shop_stands_on_the_pavement() -> void:
	var rise := Vector2(0.0, 2.0)
	for bay: int in 10:
		var shop: Vector4i = CityTowers.shop_at(12, 1, bay, 10)
		var high: float = CityTowers.floor_of(rise, shop, 10)
		check(absf(high - 0.2 * (shop.x + shop.y)) < 0.001, "the shop in bay %d has its floor at %.2f m" % [bay, high])


func test_awnings_hang_over_the_pavement() -> void:
	var map := CityMap.new(&"nairobi")
	tree.root.add_child(map)
	var awnings: int = 0
	for index: int in map.buildings().size():
		var building: Dictionary = map.buildings()[index]
		if not CityTowers.is_one(building):
			continue
		var a := Vector2(building["shape"][0][0], building["shape"][0][1])
		var b := Vector2(building["shape"][1][0], building["shape"][1][1])
		if a.distance_to(b) < 6.0:
			continue
		var ring := PackedVector2Array()
		for corner: Array in building["shape"]:
			ring.append(Vector2(corner[0], corner[1]))
		var out: Vector2 = CityMap.outward(ring, 0)
		var rest := SurfaceTool.new()
		rest.begin(Mesh.PRIMITIVE_TRIANGLES)
		var foot: float = map.ground_at((a + b) * 0.5) + CityMap.KERB
		CityTowers._shade(rest, map, a, b, out, foot, Vector3.ZERO, building["seed"], 1, Color.WHITE, Vector2(0.5, 0.1))
		var made: Array = rest.commit_to_arrays()
		if made.is_empty() or made[Mesh.ARRAY_VERTEX] == null:
			continue
		awnings += 1
		for point: Vector3 in made[Mesh.ARRAY_VERTEX]:
			check(point.y > foot + 2.3, "house %d: an awning %.2f m over the pavement" % [index, point.y - foot])
			check(map.road_clearance(point) > 0.0, "house %d: an awning over the road" % index)
	check(awnings > 60, "only %d walls with an awning" % awnings)
	map.free()
