extends TestCase
## The beach at Diani: dry sand for boats and riders, water where the sea is.


func test_the_beach_and_the_boats() -> void:
	var map := RegionMap.new(&"diani")
	tree.root.add_child(map)
	await tree.process_frame
	var place: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/places/diani/place.json"))
	var level: float = place["lake"]["level"]
	for spot: Array in place["boats"]["beached"]:
		var high: float = map.height_at(Vector3(spot[0], 0.0, spot[1])) - level
		check(high > 0.2 and high < 2.5, "a boat lies on the sand at %s, %.2f m over the sea" % [spot, high])
	for middle: Array in place["boats"]["sailing"]:
		for turn: int in 8:
			var at := Vector3(middle[0], 0.0, middle[1]) + Vector3(cos(turn * TAU / 8.0), 0.0, sin(turn * TAU / 8.0)) * FishingBoats.ROUND
			check(map.height_at(at) < level - 1.0, "deep enough to sail at %s" % at)
	check(map.get_node(^"BeachedBoats").get_child_count() == (place["boats"]["beached"] as Array).size(), "every boat is there")
	check((map.get_node(^"FishingBoats") as FishingBoats).boats.size() == (place["boats"]["sailing"] as Array).size(), "and every sail")
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/places/diani/map_data/map.json"))
	var wet: int = 0
	for point: Array in info["trail"]:
		if float(point[1]) < level + 0.1:
			wet += 1
	check(wet == 0, "%d points of the trail lie in the sea" % wet)
	map.free()
