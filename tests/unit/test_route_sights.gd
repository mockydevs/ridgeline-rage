extends TestCase
## The scenic way at Naivasha goes down to the lake; the others go straight on.

const FROM := Vector3(1628.7, 0.0, 1984.1)
const TO := Vector3(104.1, 0.0, -1984.1)


var _made: Array[Node] = []


func _guidance() -> RouteGuidance:
	var ride := RideMap.new(&"naivasha")
	tree.root.add_child(ride.node)
	_made = [ride.node]
	var traffic: Traffic = Traffic.for_map(ride, 0.3, 1, false)
	tree.root.add_child(traffic)
	_made.append(traffic)
	var guidance := RouteGuidance.new(NavNet.for_map(ride, traffic))
	guidance.sights = (ride.node as RegionMap).sights()
	return guidance


func test_scenic_goes_past_the_lake() -> void:
	var guidance: RouteGuidance = _guidance()
	check(guidance.sights.size() >= 1, "Naivasha has a sight")
	check(guidance.set_destination_at(TO, FROM, Vector3.ZERO), "there is a way")
	var straight: float = guidance.route.length
	check(guidance._past.is_empty(), "the fastest way goes past nothing")
	guidance.set_mode(Route.Mode.SCENIC, FROM, Vector3.ZERO)
	check(guidance.has_route() and guidance._past.size() >= 1, "the scenic way goes past the lake")
	check(guidance.route.length > straight and guidance.route.length <= straight * 1.9 + 1.0, "%.0f m, straight on %.0f m" % [guidance.route.length, straight])
	var lake: Vector3 = guidance._past[0].position
	var near: float = INF
	for at: Vector3 in guidance.route.points:
		near = minf(near, Vector2(at.x - lake.x, at.z - lake.z).length())
	check(near < 30.0, "it comes within %.0f m of the place by the lake" % near)
	check(guidance.ordered_stop_indices().is_empty(), "a sight is no stop of the player's")
	guidance.update(lake, Vector3.FORWARD, 100.0)
	check(guidance._past.is_empty(), "once there, it has been seen")
	guidance.set_mode(Route.Mode.TARMAC_ONLY, FROM, Vector3.ZERO)
	check(guidance._past.is_empty(), "on tarmac only, nothing is gone past")
	for node: Node in _made:
		node.queue_free()
