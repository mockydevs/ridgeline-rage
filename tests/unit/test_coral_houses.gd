extends TestCase
## The houses of Lamu: flat roofs, palm thatch and some iron, none of it inside out.


func test_shares_of_the_roofs() -> void:
	var seen: Array[int] = [0, 0, 0]
	for n: int in 2000:
		seen[CoralHouses.kind(_house(n), {"flat": 0.45, "thatch": 0.33})] += 1
	check_between(seen[CoralHouses.FLAT], 780, 1020, "flat")
	check_between(seen[CoralHouses.THATCH], 540, 780, "thatched")
	check(CoralHouses.kind(_house(5), {}) == CoralHouses.IRON, "elsewhere all have iron sheets")


func test_roofs_are_seen_from_above() -> void:
	for n: int in 12:
		var house: RegionHouses.House = _house(n)
		var plaster := SurfaceTool.new()
		plaster.begin(Mesh.PRIMITIVE_TRIANGLES)
		var straw := SurfaceTool.new()
		straw.begin(Mesh.PRIMITIVE_TRIANGLES)
		CoralHouses.flat_roof(plaster, house, Vector2.ZERO)
		CoralHouses.thatch_roof(straw, plaster, house, Vector2.ZERO)
		var points: PackedVector3Array = plaster.commit_to_arrays()[Mesh.ARRAY_VERTEX]
		var ways: PackedVector3Array = plaster.commit_to_arrays()[Mesh.ARRAY_NORMAL]
		var wrong: int = 0
		for i: int in range(0, points.size(), 3):
			# Godot's fronts go round with the clock.
			if (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).dot(ways[i]) <= 0.0:
				wrong += 1
		check(wrong == 0, "%d of %d faces are inside out" % [wrong, points.size() / 3])
		var highest: float = -INF
		for p: Vector3 in straw.commit_to_arrays()[Mesh.ARRAY_VERTEX]:
			highest = maxf(highest, p.y)
		check_between(highest, house.roof() + 1.0, house.roof() + CoralHouses.RISE_MOST + 0.2, "the ridge")


func _house(n: int) -> RegionHouses.House:
	return RegionHouses.House.new([100.0 + n * 3.0, 50.0, n * 0.7, 9.0 + n % 5, 8.0, 1 + n % 3, 0], func(_at: Vector3) -> float: return 3.0, n)
