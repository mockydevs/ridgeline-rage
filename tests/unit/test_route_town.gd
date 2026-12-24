extends TestCase
## Finding the way through a whole town: Kisumu, with its one-way streets.

const JOURNEYS: int = 400


func test_the_way_through_kisumu() -> void:
	var city := CityMap.new(&"kisumu")
	tree.root.add_child(city)
	var net := RoadNet.new()
	net.build(city.roads(), city.height_at)
	var began: int = Time.get_ticks_usec()
	var finder := RouteFinder.new(net)
	var setup_ms: float = (Time.get_ticks_usec() - began) / 1000.0
	var open: Array[int] = []
	for lane: RoadNet.Lane in net.lanes:
		if lane.node < 0 and not lane.closed and lane.length > 5.0:
			open.append(lane.id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var times: Array[int] = []
	var lost: int = 0
	for i: int in JOURNEYS:
		var from: RoadNet.Lane = net.lanes[open[rng.randi_range(0, open.size() - 1)]]
		var to: RoadNet.Lane = net.lanes[open[rng.randi_range(0, open.size() - 1)]]
		var route: Route = finder.find_route_lanes(from.id, from.length * 0.5, to.id, to.length * 0.5, Route.Mode.FASTEST, true)
		times.append(route.search_usec)
		if not route.valid:
			lost += 1
			continue
		var straight: float = from.point(from.length * 0.5).distance_to(to.point(to.length * 0.5))
		check(route.length >= straight - 12.0, "route %d is shorter than a straight line" % i)
		# Every step follows on from the one before: nobody is sent up a one-way street.
		for k: int in range(1, route.segments.size()):
			var a: Route.Segment = route.segments[k - 1]
			var b: Route.Segment = route.segments[k]
			check(a.lane_id == b.lane_id or a.is_mid_u_turn or b.is_mid_u_turn or net.lanes[a.lane_id].next.has(b.lane_id),
					"route %d goes from lane %d to %d, which does not follow it" % [i, a.lane_id, b.lane_id])
	times.sort()
	print("     set up in %.0f ms; %d of %d without a way; median %.2f ms, worst %.2f ms" % [setup_ms, lost, JOURNEYS, times[JOURNEYS / 2] / 1000.0, times[-1] / 1000.0])
	check(lost <= JOURNEYS / 50, "%d of %d journeys have no way" % [lost, JOURNEYS])
	check(times[JOURNEYS / 2] < 15000, "half the searches take over 15 ms")
	city.free()
