extends TestCase
## Highways of two carriageways in the country towns: each goes one way, with a kerbed island between them.


static func _line(from: Vector2, to: Vector2) -> Array:
	var points: Array = []
	var count: int = roundi(from.distance_to(to) / 3.0)
	for n: int in count + 1:
		var at: Vector2 = from.lerp(to, float(n) / count)
		points.append([at.x, at.y])
	return points


## Two ways along x, so far apart, and a small road across both in the middle.
static func _pair(apart: float) -> Array:
	return [{"kind": "trunk", "one": true, "points": _line(Vector2(-300.0, 0.0), Vector2(300.0, 0.0))},
			{"kind": "trunk", "one": true, "points": _line(Vector2(300.0, apart), Vector2(-300.0, apart))},
			{"kind": "tertiary", "points": _line(Vector2(0.0, -100.0), Vector2(0.0, 100.0))}]


static func _step(at: Vector3) -> float:
	return 0.4 if at.z < 5.0 else 0.0


func test_island_between_two_ways_and_open_for_a_road() -> void:
	var runs: Array = KerbIslands.plan(_pair(11.0), _step)
	check(runs.size() == 2, "%d islands, one on each side of the road across" % runs.size())
	var long: float = 0.0
	for run: Array in runs:
		long += (run.size() - 1) * KerbIslands.STEP
		for section: Array in run:
			var at: Vector2 = section[0]
			check(absf(at.y - 5.5) < 0.1, "in the middle: %.2f" % at.y)
			check(5.5 - float(section[2]) >= KerbIslands.DRIVEN, "the way is left free")
			check(absf(at.x) > 3.4 + 2.0, "nothing stands in the road across: %.1f" % at.x)
			check(KerbIslands._top(section).y > 0.5, "over the higher of the two")
	check(long > 540.0, "%.0f m of island" % long)


func test_none_where_there_is_no_room_or_no_pair() -> void:
	check(KerbIslands.plan(_pair(6.0), _step).is_empty(), "too close")
	check(KerbIslands.plan(_pair(20.0), _step).is_empty(), "too far apart")
	var both: Array = _pair(11.0)
	for road: Dictionary in both:
		road.erase("one")
	check(KerbIslands.plan(both, _step).is_empty(), "two roads that both go both ways")


func test_nobody_drives_against_the_others() -> void:
	var net := RoadNet.new()
	net.build(_pair(11.0), func(_at: Vector3) -> float: return 0.0)
	var seen: int = 0
	for lane: RoadNet.Lane in net.lanes:
		if lane.kind != &"trunk" or lane.node >= 0:
			continue
		seen += 1
		var way: Vector3 = lane.heading(lane.length * 0.5)
		check(way.x > 0.9 if lane.point(lane.length * 0.5).z < 5.5 else way.x < -0.9, "with the others of its side")
		check(lane.twin < 0, "nobody comes the other way")
	check(seen == 2, "%d lanes" % seen)


## On the real maps: the towns have their islands, and from every highway lane one can go on.
func test_islands_of_the_towns() -> void:
	for id: String in ["eldoret", "naivasha_town"]:
		var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/places/%s/map_data/map.json" % id))
		var long: float = 0.0
		for run: Array in KerbIslands.plan(map["roads"], func(_at: Vector3) -> float: return 0.0):
			long += (run.size() - 1) * KerbIslands.STEP
		check(long > 500.0, "%s: %.0f m of island" % [id, long])
		var net := RoadNet.new()
		net.build(map["roads"], func(_at: Vector3) -> float: return 0.0)
		var edge: Vector2 = Vector2(map["size"][0], map["size"][1]) * 0.5 - Vector2.ONE * 30.0
		for lane: RoadNet.Lane in net.lanes:
			if lane.kind == &"trunk" and lane.node < 0 and lane.next.is_empty():
				var end: Vector3 = lane.point(lane.length)
				check(absf(end.x) > edge.x or absf(end.z) > edge.y, "%s: a lane ends at %s" % [id, end])
