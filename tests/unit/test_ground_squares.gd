extends TestCase
## The drawn ground a square at a time: always the nearest squares, each on a layer of its own.


func _check_squares(squares: GroundSquares, at: Vector3, what: String) -> void:
	var layers: Array = squares._here.values()
	layers.sort()
	check(layers == range(mini(GroundSquares.HELD, squares._light.size())), "%s: layers %s" % [what, layers])
	check(squares._here.has(squares._under(at)), "%s: stands on a light mesh" % what)
	for square: Vector2i in squares._light:
		check((squares._light[square] as Node3D).visible != squares._here.has(square), "%s: %s is drawn twice or not at all" % [what, square])


func test_the_nearest_squares_are_there_wherever_the_camera_goes() -> void:
	var map := RegionMap.new(&"naivasha")
	tree.root.add_child(map)
	map.set_process(false)
	var squares: GroundSquares = map._squares
	check(squares._light.size() == 16, "%d squares" % squares._light.size())
	var at := Vector3(-1500.0, 0.0, -1500.0)
	squares.look_from(at)
	_check_squares(squares, at, "start")
	# On across the place, as fast as one drives.
	while at.x < 1900.0:
		at += Vector3(20.0, 0.0, 9.0)
		for frame: int in 8:
			squares.look_from(at)
			if squares._cut != null:
				squares._cut.result()
			if squares._cut == null:
				_check_squares(squares, at, "at %s" % at)
	# Far off at once, and out over the edge.
	for jump: Vector3 in [Vector3(-1900.0, 0.0, 1900.0), Vector3(2600.0, 0.0, -2600.0)]:
		squares.look_from(jump)
		_check_squares(squares, jump, "jump to %s" % jump)
	map.free()
