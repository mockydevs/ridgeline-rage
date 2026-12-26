extends TestCase
## Overtaking on the open highway, and giving way where a side road runs over it.

const DT: float = 1.0 / 60.0


func _rig(points: Array = [[0.0, 0.0], [1400.0, 0.0]], others: Array = []) -> TrafficRig:
	return TrafficRig.new(self, [TrafficRig.road("trunk", points)] + others)


## A car behind a lorry that crawls. Returns [car, lorry].
func _held_up(rig: TrafficRig, x: float = 60.0) -> Array:
	var behind: Dictionary = rig.lane_at(x, -2.2, Vector3.RIGHT)
	var ahead: Dictionary = rig.lane_at(x + 35.0, -2.2, Vector3.RIGHT)
	var lorry: TrafficVehicle = rig.traffic.spawn(&"lorry", ahead["lane"], ahead["s"], 6.0)
	lorry.eagerness = 0.4
	var car: TrafficVehicle = rig.traffic.spawn(&"saloon", behind["lane"], behind["s"], 10.0)
	car.eagerness = 1.0
	for v: TrafficVehicle in [car, lorry]:
		v.stop_at = -1.0
	return [car, lorry]


func test_a_car_held_up_by_a_lorry_passes_it_on_the_right_and_comes_back() -> void:
	var rig: TrafficRig = _rig()
	var both: Array = _held_up(rig)
	var car: TrafficVehicle = both[0]
	var lorry: TrafficVehicle = both[1]
	var furthest: float = 0.0
	var signalled: bool = false
	var touched: bool = false
	for step: int in 2400:
		rig.traffic.step(DT)
		furthest = maxf(furthest, car.lateral)
		signalled = signalled or car.over and car.indicator == 1
		touched = touched or TrafficRig.collide(car, lorry)
	check(car.position.x > lorry.position.x + 10.0, "still behind it after 40 s")
	check(furthest > 1.8, "only %.1f m out" % furthest)
	check(signalled, "pulled out without a signal")
	check(not touched, "touched the lorry")
	check(not car.over and absf(car.lateral) < 0.1, "not back in its lane: %.1f m" % car.lateral)
	rig.close()


func test_waits_while_somebody_is_coming() -> void:
	var rig: TrafficRig = _rig()
	var both: Array = _held_up(rig)
	var coming: Dictionary = rig.lane_at(330.0, 2.2, Vector3.LEFT)
	var other: TrafficVehicle = rig.traffic.spawn(&"saloon", coming["lane"], coming["s"], 20.0)
	var early: bool = false
	var touched: bool = false
	for step: int in 2400:
		rig.traffic.step(DT)
		if other.position.x > both[0].position.x:
			early = early or both[0].over
		touched = touched or TrafficRig.collide(both[0], other)
	check(not early, "pulled out towards somebody coming")
	check(not touched, "met it head on")
	check(both[0].position.x > both[1].position.x, "never passed once the road was free")
	rig.close()


func test_never_starts_over_an_unbroken_line() -> void:
	# One bend after another, all tighter than the paint allows passing on.
	var points: Array = [[0.0, 0.0]]
	for i: int in 90:
		var a: float = i * 0.12
		points.append([12.0 + i * 11.0, 40.0 * sin(a) * 1.4])
	var rig: TrafficRig = TrafficRig.new(self, [{"kind": "trunk", "points": TrafficRig.road_dense(points)}])
	var solid: int = 0
	var starts: int = 0
	var behind: Dictionary = rig.lane_at(40.0, points[4][1] - 2.0, Vector3.RIGHT)
	if behind.is_empty():
		behind = {"lane": 0, "s": 40.0}
	var lorry: TrafficVehicle = rig.traffic.spawn(&"lorry", behind["lane"], float(behind["s"]) + 35.0, 6.0)
	lorry.eagerness = 0.4
	lorry.stop_at = -1.0
	var car: TrafficVehicle = rig.traffic.spawn(&"saloon", behind["lane"], behind["s"], 8.0)
	var was: bool = false
	for step: int in 3000:
		rig.traffic.step(DT)
		if car.over and not was:
			starts += 1
			if rig.traffic.overtaking.open_at(car.route[0], car.s) <= 0.0:
				solid += 1
		was = car.over
	check(solid == 0, "%d of %d starts over the unbroken line" % [solid, starts])
	rig.close()


func test_heavy_vehicles_and_those_with_trailers_stay_behind() -> void:
	for id: StringName in [&"lorry", &"truck", &"coach_new"]:
		var rig: TrafficRig = _rig()
		var both: Array = _held_up(rig)
		rig.traffic.remove(both[0])
		var lane: Dictionary = rig.lane_at(50.0, -2.2, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(id, lane["lane"], lane["s"], 8.0)
		v.stop_at = -1.0
		var out: bool = false
		for step: int in 1500:
			rig.traffic.step(DT)
			out = out or v.over
		check(not out, "%s pulled out" % id)
		rig.close()


func test_a_side_road_over_the_highway_gives_way() -> void:
	var rig: TrafficRig = _rig([[0.0, 0.0], [900.0, 0.0]], [TrafficRig.road("unclassified", [[450.0, -200.0], [450.0, 200.0]])])
	var side: Dictionary = rig.lane_at(451.4, -80.0, Vector3.BACK)
	if side.is_empty():
		side = rig.lane_at(448.6, -80.0, Vector3.BACK)
	check(not side.is_empty(), "no lane on the side road")
	if side.is_empty():
		rig.close()
		return
	var cuts: int = 0
	for lane: RoadNet.Lane in rig.traffic.net.lanes:
		cuts += lane.cuts.size()
	check(cuts == 8, "%d places where they cross, not 8" % cuts)
	var crossing: TrafficVehicle = rig.traffic.spawn(&"saloon", side["lane"], side["s"], 8.0)
	var highway: Array[TrafficVehicle] = []
	for x: float in [120.0, 200.0, 280.0, 340.0]:
		var lane: Dictionary = rig.lane_at(x, -2.2, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(&"saloon", lane["lane"], lane["s"], 20.0)
		v.eagerness = 1.0
		highway.append(v)
	var touched: bool = false
	var slowest: float = INF
	for step: int in 2400:
		rig.traffic.step(DT)
		for v: TrafficVehicle in highway:
			touched = touched or TrafficRig.collide(crossing, v)
			if v.position.x < 445.0:
				slowest = minf(slowest, v.speed)
	check(not touched, "drove through one another")
	check(crossing.position.z > 20.0, "never got across: at %s" % crossing.position.round())
	check(slowest > 10.0, "the highway had to slow to %.0f km/h" % (slowest * 3.6))
	rig.close()
