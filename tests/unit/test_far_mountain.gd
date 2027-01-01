extends TestCase
## Kilimanjaro on the horizon has its real heights, and stands where it should from the places that see it.


func test_its_heights() -> void:
	check(absf(_highest(Vector2(-300, 900), 1500) - 5895.0) < 30.0, "Kibo is %.0f m high" % _highest(Vector2(-300, 900), 1500))
	check(absf(_highest(Vector2(11000, 2700), 1500) - 5149.0) < 110.0, "Mawenzi is %.0f m high" % _highest(Vector2(11000, 2700), 1500))
	var saddle: float = FarMountain.height(6500.0, 1500.0)
	check(saddle > 4200.0 and saddle < 4600.0, "the saddle between them lies at %.0f m" % saddle)
	check(FarMountain.height(0.0, -33900.0) < 1300.0, "and the plains lie at its foot")


func _highest(at: Vector2, reach: int) -> float:
	var top: float = 0.0
	for x: int in range(-reach, reach + 1, 100):
		for z: int in range(-reach, reach + 1, 100):
			top = maxf(top, FarMountain.height(at.x + x, at.y + z))
	return top


func test_where_it_stands() -> void:
	for place: StringName in [&"amboseli", &"chyulu", &"taita"]:
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/places/%s/place.json" % place))
		var at: Array = info["look"]["mountain"]["at"]
		var degrees := Vector2(37.3556 - float(info["centre"][1]), -3.0674 - float(info["centre"][0]))
		var real := Vector2(degrees.x * 111170.0, -degrees.y * 110574.0)
		check(real.distance_to(Vector2(at[0], at[1])) < 300.0, "%s: %s, really %s" % [place, at, real])
