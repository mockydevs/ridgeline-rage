extends TestCase
## The painted boards on the shops of the country towns.


## [boards, corners that lie behind the front of their shop] of one house with its front to the south.
static func _of(floors: int, shop: int, n: int) -> Array:
	var house := RegionHouses.House.new([100.0, 50.0, 0.0, 20.0, 8.0, floors, shop], func(_at: Vector3) -> float: return 3.0, n)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made: int = RegionHouses._add_boards(tool, house, Vector2.ZERO) if house.shop else 0
	var behind: int = 0
	if made > 0:
		for at: Vector3 in tool.commit_to_arrays()[Mesh.ARRAY_VERTEX]:
			if at.z < 54.0 or absf(at.x - 100.0) > 10.0 or at.y < 3.0 + 2.3 or at.y > house.roof():
				behind += 1
	return [made, behind]


func test_boards_hang_on_the_front_of_shops() -> void:
	var all: int = 0
	for n: int in 40:
		for floors: int in [1, 3]:
			var found: Array = _of(floors, 1, n)
			all += found[0]
			check(found[0] <= 6, "one to a shop at most: %d" % found[0])
			check(found[1] == 0, "%d corners in the wall, beside the house or over its roof" % found[1])
	check(all > 200, "%d boards on 80 houses" % all)
	check(_of(1, 0, 3)[0] == 0, "none where nothing is sold")


func test_words_are_read_from_outside() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	TownYards.board(tool, Vector2(1.0, 0.0), Vector2(-1.0, 0.0), 2.0, 2.5, Vector2.ZERO, Vector2(0.0, 1.0))
	var arrays: Array = tool.commit_to_arrays()
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Who looks at it from the south has its left where x is least; front faces run clockwise.
	check(at[0].x < at[2].x and arrays[Mesh.ARRAY_TEX_UV][0].x < arrays[Mesh.ARRAY_TEX_UV][2].x, "from left to right")
	check((at[1] - at[0]).cross(at[2] - at[0]).z < 0.0, "its front is outside")
