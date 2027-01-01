extends TestCase
## The small ponds: nothing of the land grows in them, and reeds stand in their shallows.


func test_no_plant_of_the_land_stands_in_a_pond() -> void:
	var map := RegionMap.new(&"nyeri_muranga")
	tree.root.add_child(map)
	var planting: MapPlanting = map.plants().planting
	var wet: int = 0
	var dry: int = 0
	var around: int = 0
	for pond: Dictionary in map.ponds():
		var middle := Vector2.ZERO
		for at: Vector2 in pond["ring"]:
			middle += at / pond["ring"].size()
		for n: int in 400:
			var at: Vector2 = middle + Vector2.from_angle(n * 2.4) * sqrt(n) * 7.0
			var deep: float = float(pond["level"]) - map.height_at(Vector3(at.x, 0.0, at.y))
			var inside: bool = Geometry2D.is_point_in_polygon(at, pond["ring"])
			if inside and deep > 0.1:
				wet += 1
				check(planting.in_pond(at.x, float(pond["level"]) - deep, at.y), "%s is under water" % at)
			elif deep < -0.3:
				dry += 1
				around += int(planting.in_pond(at.x, float(pond["level"]) - deep, at.y))
	check(wet > 50 and dry > 50, "%d places in the water and %d on land" % [wet, dry])
	check(around == 0, "%d places on land are taken for water" % around)
	map.free()


func test_reeds_stand_in_the_shallows() -> void:
	var map := RegionMap.new(&"karura")
	tree.root.add_child(map)
	var ponds: Array[Dictionary] = map.ponds()
	var chunks: Dictionary = PondReeds.plan(map, ponds, 0.55)
	var count: int = 0
	var wrong: int = 0
	for places: Array in chunks.values():
		for place: Transform3D in places:
			count += 1
			var near: bool = false
			for pond: Dictionary in ponds:
				var deep: float = float(pond["level"]) - map.height_at(place.origin)
				near = near or deep > -0.13 and deep < 0.91
			wrong += int(not near)
	check(count > 300, "%d clumps of reeds" % count)
	check(wrong == 0, "%d of them on dry land or in deep water" % wrong)
	check(PondReeds.plan(map, [], 0.55).is_empty(), "no pond, no reeds")
	map.free()
