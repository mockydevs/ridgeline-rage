extends TestCase
## Kilimanjaro on the horizon has its real heights, and stands where it should from the places that see it.


func test_its_heights() -> void:
	var top: float = 0.0
	for x: int in range(-2000, 2001, 50):
		for z: int in range(-2000, 2001, 50):
			top = maxf(top, FarMountain.height(x, z))
	check(absf(top - 5895.0) < 60.0, "Kibo is %.0f m high" % top)
	check(absf(FarMountain.height(10800.0, 2600.0) - 5149.0) < 20.0, "Mawenzi is %.0f m high" % FarMountain.height(10800.0, 2600.0))
	check(FarMountain.height(33900.0, 0.0) < 1200.0, "and the plains lie at its foot")


func test_where_it_stands() -> void:
	for place: StringName in [&"amboseli", &"chyulu", &"taita"]:
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/places/%s/place.json" % place))
		var at: Array = info["look"]["mountain"]["at"]
		var degrees := Vector2(37.3556 - float(info["centre"][1]), -3.0674 - float(info["centre"][0]))
		var real := Vector2(degrees.x * 111170.0, -degrees.y * 110574.0)
		check(real.distance_to(Vector2(at[0], at[1])) < 300.0, "%s: %s, really %s" % [place, at, real])
