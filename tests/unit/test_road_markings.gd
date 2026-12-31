extends TestCase
## The paint on the highway: where the middle line may be crossed, and that paint lies on the road.

static var map: MaiMahiu


static func _flat(_at: Vector3) -> float:
	return 0.0


## Whether the line is unbroken at a distance along.
func _solid(judged: Dictionary, s: float) -> bool:
	var at: PackedFloat32Array = judged["at"]
	return judged["solid"][mini(at.bsearch(s), at.size() - 1)] == 1


## East for `run` m, round a bend of `radius` through 90 degrees, then on for `run` m.
func _bend(run: float, radius: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i: int in int(run / 3.0):
		line.append(Vector2(i * 3.0, 0.0))
	var steps: int = ceili(radius * PI * 0.5 / 3.0)
	for i: int in steps + 1:
		var a: float = PI * 0.5 * i / steps
		line.append(Vector2(run + radius * sin(a), radius - radius * cos(a)))
	for i: int in range(1, int(run / 3.0)):
		line.append(Vector2(run + radius, radius + i * 3.0))
	return line


func test_a_long_straight_may_be_overtaken_on_all_along() -> void:
	var line := PackedVector2Array()
	for i: int in 301:
		line.append(Vector2(i * 3.0, 0.0))
	var judged: Dictionary = RoadMarkings.analyse(line, _flat)
	for s: float in [5.0, 200.0, 450.0, 700.0, 890.0]:
		check(not _solid(judged, s), "unbroken at %.0f m of a flat straight" % s)


func test_the_line_is_unbroken_in_and_before_a_tight_bend_and_broken_well_clear_of_it() -> void:
	var judged: Dictionary = RoadMarkings.analyse(_bend(500.0, 60.0), _flat)
	check(_solid(judged, 547.0), "broken in the middle of a 60 m bend")
	check(_solid(judged, 485.0), "broken 15 m before the bend")
	check(_solid(judged, 610.0), "broken 15 m after the bend")
	check(not _solid(judged, 200.0), "unbroken 300 m before the bend")
	check(not _solid(judged, 900.0), "unbroken 300 m after the bend")
	# A gentle curve of the same turn hides nothing and is no bend.
	var wide: Dictionary = RoadMarkings.analyse(_bend(300.0, 900.0), _flat)
	check(not _solid(wide, 1000.0), "unbroken on a 900 m curve")


func test_a_crest_that_hides_the_road_ahead_makes_the_line_unbroken_before_it() -> void:
	var line := PackedVector2Array()
	for i: int in 301:
		line.append(Vector2(i * 3.0, 0.0))
	# Climbing 6 in 100 to a brow at 450 m, then down as steeply.
	var judged: Dictionary = RoadMarkings.analyse(line,
			func(at: Vector3) -> float: return 27.0 - absf(at.x - 450.0) * 0.06)
	check(_solid(judged, 420.0), "broken just short of the brow from the west")
	check(_solid(judged, 480.0), "broken just short of the brow from the east")
	check(not _solid(judged, 150.0), "unbroken 300 m short of the brow")
	check(not _solid(judged, 750.0), "unbroken 300 m past the brow")


func test_the_paint_lies_on_the_ground_over_the_whole_highway() -> void:
	map = MaiMahiu.new()
	tree.root.add_child(map)
	share(map)
	(map.find_child("Scenery", false, false) as MaiMahiuScenery).finish_markings()
	var paint: Node = map.find_child("RoadMarkings", true, false)
	check(paint != null, "no markings")
	if paint == null:
		return
	var samples: int = 0
	var off: int = 0
	var worst: float = 0.0
	var covered: float = 0.0
	for mesh: MeshInstance3D in paint.get_children():
		# Drawn by the distance to its middle, so a mesh spread over the map is never seen.
		var spread: float = mesh.mesh.get_aabb().size.length() * 0.5
		check(spread < mesh.visibility_range_end * 0.5, "%s reaches %.0f m from its middle" % [mesh.name, spread])
		var arrays: Array = mesh.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i: int in range(0, indices.size(), 3):
			var a: Vector3 = points[indices[i]]
			var b: Vector3 = points[indices[i + 1]]
			var c: Vector3 = points[indices[i + 2]]
			covered += (b - a).cross(c - a).length() * 0.5
			# Inside the triangle and along its sides, where a flat piece could stand off the ground.
			for p: Vector3 in [a, (a + b + c) / 3.0, a.lerp(b, 0.5), b.lerp(c, 0.5), c.lerp(a, 0.5),
					a.lerp(b, 0.25), b.lerp(c, 0.75)]:
				var gap: float = absf(p.y - map.height_at(p))
				samples += 1
				worst = maxf(worst, gap)
				if gap > 0.05:
					off += 1
	# Over 5 km of highway, 9.2 m wide.
	check(covered > 45000.0, "only %.0f m2 painted" % covered)
	check(worst < 0.09, "paint %.2f m off the ground at worst" % worst)
	check(off < samples / 5000, "%d of %d samples more than 5 cm off the ground" % [off, samples])


## Where main roads run into, over or right beside one another, neither paints its edge or its dust on the other's tarmac.
func test_no_edge_is_painted_across_another_main_road() -> void:
	var roads: Array = [{"kind": "trunk"}, {"kind": "trunk"}, {"kind": "trunk"}, {"kind": "trunk"}]
	var judged: Dictionary = {
		0: {"line": PackedVector2Array([Vector2(-200, 0), Vector2(200, 0)])}, # east
		1: {"line": PackedVector2Array([Vector2(200, 0), Vector2(400, 0)])}, # the same road going on
		2: {"line": PackedVector2Array([Vector2(0, 0), Vector2(0, 200)])}, # a road south from its middle
		3: {"line": PackedVector2Array([Vector2(-200, -10), Vector2(-60, -10)])}, # a second carriageway to the north
	}
	var main_roads: Dictionary = RoadMarkings._main_roads(roads, judged)
	var south := Vector2(0, 1)
	var gone := func(road: int, at: Vector2, right: Vector2) -> int: return RoadMarkings._gone([at, right, 0.0], main_roads, road)
	check(gone.call(0, Vector2(100, 0), south) == 0, "something is left out on an open stretch")
	check(gone.call(0, Vector2(199, 0), south) == 0, "something is left out where the same road goes on")
	check(gone.call(1, Vector2(201, 0), south) == 0, "something is left out where the same road came from")
	check(gone.call(0, Vector2(0, 0), south) & 15 == 2 | 8, "the edge runs over the mouth of the other road: %d" % gone.call(0, Vector2(0, 0), south))
	check(gone.call(2, Vector2(0, 1), Vector2(-1, 0)) & 31 == 31, "the other road paints inside the first: %d" % gone.call(2, Vector2(0, 1), Vector2(-1, 0)))
	check(gone.call(2, Vector2(0, 40), Vector2(-1, 0)) == 0, "it has no edges further on")
	check(gone.call(0, Vector2(-100, 0), south) == 1, "dust between two carriageways, or no line there: %d" % gone.call(0, Vector2(-100, 0), south))
