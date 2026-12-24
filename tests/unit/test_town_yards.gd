extends TestCase

## The yards of a lake town: nothing stands in a house, on a street or in the water, the landing
## stays open, and the town is the same every time.


func test_everything_stands_where_it_may() -> void:
	for id: StringName in [&"homa_bay", &"mbita"]:
		var map := CityMap.new(id)
		tree.root.add_child(map)
		map.show_blocks()
		var yards: TownYards = map.get_node("Yards")
		var stand: Vector3 = Landings.ALL[id]["stand"]
		var count: int = 0
		var wrong: int = 0
		for kind: StringName in yards._trees:
			for at: Transform3D in yards.plants.instances(kind):
				var here := Vector2(at.origin.x, at.origin.z)
				count += 1
				if map.street_clearance(at.origin) < 0.0 or map.water_depth(at.origin) > 0.0 or here.distance_to(Vector2(stand.x, stand.z)) < 30.0:
					wrong += 1
				for index: int in yards._rings.size():
					if yards._boxes[index].has_point(here) and Geometry2D.is_point_in_polygon(here, yards._rings[index]):
						wrong += 1
		check(count > 800, "%s has %d plants" % [id, count])
		check(wrong == 0, "%s: %d of %d plants stand in the way" % [id, wrong, count])
		var again := TownYards.new()
		tree.root.add_child(again)
		again.setup(map)
		check(again.plants.instances(&"banana") == yards.plants.instances(&"banana"), "%s is the same every time" % id)
		again.free()
		map.free()
