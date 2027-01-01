extends TestCase
## Mangroves and reeds that stand where the map data draws them: the bake tells the planting in which strips.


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


func test_reeds_fill_the_swamp_and_nothing_beside_it() -> void:
	var size: int = 256
	var heights := PackedFloat32Array()
	var cover := PackedByteArray()
	var control := PackedInt32Array()
	heights.resize(size * size)
	heights.fill(100.0)
	control.resize(size * size)
	cover.resize(size * size * 4)
	cover.fill(255) # far from any bare earth
	for i: int in size * size:
		cover[i * 4] = 0
	var road := PackedVector3Array([Vector3(-120, 100, 0), Vector3(120, 100, 0)])
	var planting := MapPlanting.new()
	planting.setup({"heights": heights, "cover": cover, "control": control, "surfaces": [],
			"rules": {"seed": 5, "rock": {"surfaces": [], "slope_deg": [40, 60]},
					"marsh": {"kinds": {"napier": 1}, "step": 1.7, "size": [1.1, 1.6], "tints": [[1, 1, 1]], "land": range(-64, 64, 4).map(func(north: int) -> Array: return [-80, north, 0])}},
			"lines": [{"points": road, "half": PackedFloat32Array([3.0, 3.0])}]})
	var tile := MapPlanting._Tile.new(planting, Rect2(-96, -96, 192, 192))
	planting._marsh_reeds(tile)
	var stand: int = 0
	for cell: Vector2i in tile.cells:
		for key: int in tile.cells[cell]:
			for at: Transform3D in MapPlanting.transforms(PackedFloat32Array(tile.cells[cell][key])):
				stand += 1
				check(Rect2(-82, -66, 84, 132).has_point(Vector2(at.origin.x, at.origin.z)), "in the swamp: %s" % at.origin)
				check(planting.clearance(at.origin.x, at.origin.z) >= 2.4, "clear of the road: %s" % at.origin)
	check(stand > 1500, "a closed bed of reeds: %d" % stand)


func test_the_swamp_of_rumuruti() -> void:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/places/rumuruti/map_data/map.json"))
	var half: Vector2 = Vector2(info["size"][0], info["size"][1]) * 0.5
	var area: float = 0.0
	for line: Array in info["marsh"]: # west, north and east
		var strip := Rect2(line[0], line[1], line[2] - line[0], MapPlanting.LAND)
		check(strip.has_area() and Rect2(-half, half * 2.0).encloses(strip), "inside the map: %s" % strip)
		area += strip.get_area()
	check_between(area / 1e6, 1.0, 20.0, "km2 of reeds")
