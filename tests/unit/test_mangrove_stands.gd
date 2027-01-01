extends TestCase
## Mangroves that stand where the map data draws them: the bake tells the planting in which strips.


func test_the_strips_of_mida_creek() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/places/watamu/map_data/map.json"))
	var half: Vector2 = Vector2(info["size"][0], info["size"][1]) * 0.5
	var all := Rect2(-half, half * 2.0)
	var strips: Array[Rect2] = []
	var area: float = 0.0
	for box: Array in info["mangroves"]:
		var strip := Rect2(box[0], box[1], box[2] - box[0], box[3] - box[1])
		check(strip.has_area() and all.encloses(strip), "inside the map: %s" % strip)
		for other: Rect2 in strips:
			check(not other.intersects(strip), "no ground is planted twice: %s" % strip)
		strips.append(strip)
		area += strip.get_area()
	check_between(area / 1e6, 4.0, 14.0, "km2 of squares with mangroves")
