extends TestCase
## Inside every place a road leads from each way in, from the start and from the goal to each way out.
## There are too many places for one machine: test_country_legs_b and _c look at the others.

const SHARES: int = 3
## Their streets have tests of their own.
const CITIES: Array[StringName] = [&"nairobi", &"kisumu", &"mombasa_city"]


func _share() -> int:
	return 0


func test_every_leg_can_be_driven() -> void:
	var dirt_ways: int = 0
	var places: Array[StringName] = []
	for way: StringName in Journeys.WAYS:
		if not Journeys.WAYS[way]["from"] in CITIES and not places.has(Journeys.WAYS[way]["from"]):
			places.append(Journeys.WAYS[way]["from"])
	places.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for n: int in places.size():
		if n % SHARES != _share():
			continue
		var place: StringName = places[n]
		var map := RideMap.new(place)
		tree.root.add_child(map.node)
		var net: RoadNet = NavNet.for_map(map, null)
		var finder := RouteFinder.new(net)
		var from: Dictionary = {&"spawn": map.spawn_transform().origin}
		for way: StringName in Journeys.WAYS:
			if Journeys.WAYS[way]["from"] == place:
				from[way] = Journeys.arrival(map, way)[0]
		if Journeys.GOALS.has(place):
			from[&"goal"] = Vector3(Journeys.GOALS[place].x, 0.0, Journeys.GOALS[place].y)
		for start: StringName in from:
			for way: StringName in Journeys.WAYS:
				if Journeys.WAYS[way]["from"] != place or not start in [&"spawn", &"goal"] and Journeys.WAYS[way]["end"] == Journeys.WAYS[start]["end"]:
					continue
				var at: Vector3 = from[start]
				at.y = map.height_at(at)
				if Journeys.side_of(place, at) != Journeys.side_at(way):
					continue
				var dirt: Array[float] = []
				var end: Vector3 = Journeys.exit(map, way)
				check(Vector2(end.x, end.z).distance_to(Journeys.WAYS[way]["end"]) < 20.0, "%s: led to the end of its road" % way)
				for mode: Route.Mode in [Route.Mode.FASTEST, Route.Mode.OFF_ROAD]:
					var route: Route = finder.find_route(at, Vector3.ZERO, end, Vector3.ZERO, mode, RouteGuidance.START_SNAP_REACH)
					check(route.valid, "%s: from %s to %s, mode %d" % [place, start, way, mode])
					var off: float = 0.0
					for part: Route.Segment in route.segments:
						off += part.distance if not finder.tarmac_kinds.get(part.kind, false) else 0.0
					dirt.append(off / maxf(route.length, 1.0))
					print("LEG %s %s -> %s %s: %.1f km, %.0f%% dirt" % [place, start, way, "off-road" if mode == Route.Mode.OFF_ROAD else "fastest", route.length / 1000.0, dirt[-1] * 100.0])
				check(dirt[1] >= dirt[0] - 0.02, "off-road has no less dirt")
				dirt_ways += 1 if dirt[1] > dirt[0] + 0.1 else 0
		map.node.free()
	check(dirt_ways > 0, "somewhere off-road is another way")
