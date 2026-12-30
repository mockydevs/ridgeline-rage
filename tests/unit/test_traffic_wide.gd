extends TestCase
## A highway with a carriageway each way and three lanes on either: who may go where, and changing lanes.

const DT: float = 1.0 / 60.0


static func _wide(from: Array, to: Array) -> Dictionary:
	var road: Dictionary = TrafficRig.road("trunk", [from, to])
	road["lanes"] = 3
	road["gap"] = 5.5
	return road


func test_three_lanes_each_way_beside_one_another() -> void:
	var rig := TrafficRig.new(self, [_wide([0.0, 0.0], [1000.0, 0.0])])
	var lanes: Array = rig.traffic.net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.node < 0)
	check(lanes.size() == 6, "%d lanes" % lanes.size())
	for lane: RoadNet.Lane in lanes:
		var z: float = lane.point(500.0).z
		var out: float = [11.5, 8.0, 4.5][lane.rank]
		# East: left of travel is north, -z.
		check(absf(z + out * signf(lane.heading(500.0).x)) < 0.05, "lane %d lies at %.2f" % [lane.id, z])
		check((lane.inner < 0) == (lane.rank == 2) and (lane.outer < 0) == (lane.rank == 0), "neighbours of rank %d" % lane.rank)
		if lane.inner >= 0:
			check(rig.traffic.net.lanes[lane.inner].point(500.0).distance_to(lane.point(500.0)) < 3.6, "not beside it")
	rig.close()


func test_a_small_road_meets_only_its_own_side() -> void:
	var side: Dictionary = TrafficRig.road("tertiary", [[500.0, -200.0], [500.0, 0.0]])
	var rig := TrafficRig.new(self, [_wide([0.0, 0.0], [1000.0, 0.0]), side])
	var net: RoadNet = rig.traffic.net
	var joins: int = 0
	for link: RoadNet.Lane in net.lanes:
		if link.node < 0 or link.turnback:
			continue
		var from: Array = net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.next.has(link.id))
		var to: RoadNet.Lane = net.lanes[link.next[0]]
		if from[0].kind != to.kind:
			joins += 1
			for lane: RoadNet.Lane in [from[0], to]:
				if lane.rank >= 0:
					check(lane.rank == 0 and lane.heading(5.0).x > 0.9, "a side road from the north joined to lane %d" % lane.id)
		else:
			check(from[0].rank == to.rank and from[0].heading(0.0).dot(to.heading(0.0)) > 0.9, "straight on changes lane")
	check(joins == 2, "%d ways between the side road and the highway, not one in and one out" % joins)
	rig.close()


func test_a_car_goes_past_a_lorry_in_the_next_lane_and_comes_back() -> void:
	var rig := TrafficRig.new(self, [_wide([0.0, 0.0], [1600.0, 0.0])])
	var there: Dictionary = rig.lane_at(95.0, -11.5, Vector3.RIGHT)
	var lorry: TrafficVehicle = rig.traffic.spawn(&"lorry", there["lane"], there["s"], 6.0)
	lorry.eagerness = 0.4
	there = rig.lane_at(60.0, -11.5, Vector3.RIGHT)
	var car: TrafficVehicle = rig.traffic.spawn(&"saloon", there["lane"], there["s"], 12.0)
	lorry.stop_at = -1.0
	car.stop_at = -1.0
	var touched: bool = false
	var inside: bool = false
	var jump: float = 0.0
	var before: Vector3 = car.position
	var walker: Node3D = rig.bike(Vector3(60.0, 0.0, 30.0)) # somebody near, so that every step is taken
	for step: int in 2400:
		rig.traffic.step(DT)
		touched = touched or TrafficRig.collide(car, lorry)
		inside = inside or rig.traffic.net.lanes[car.route[0]].rank > 0
		jump = maxf(jump, absf(car.position.z - before.z))
		before = car.position
		walker.global_position = car.position + Vector3(0.0, 0.0, 40.0)
		if car.position.x > 1300.0:
			break
	check(inside, "never went in to pass")
	check(not touched, "touched the lorry")
	check(car.position.x > lorry.position.x + 10.0, "still behind it")
	check(absf(car.position.z + 11.5) < 0.3, "not back in the outer lane: z %.1f" % car.position.z)
	check(jump < 0.05, "jumped %.2f m sideways in one step" % jump)
	rig.close()


## The player has parked in the lane by the verge: everybody goes by in the next one.
func test_nobody_waits_behind_who_stands_in_one_of_several_lanes() -> void:
	var rig := TrafficRig.new(self, [_wide([0.0, 0.0], [1000.0, 0.0])])
	var at := Vector3(400.0, 0.0, -11.5)
	rig.bike(at)
	var all: Array[TrafficVehicle] = []
	var kinds: Array[StringName] = [&"saloon", &"boda", &"lorry", &"saloon"]
	for n: int in kinds.size():
		var there: Dictionary = rig.lane_at(280.0 - n * 40.0, -11.5, Vector3.RIGHT)
		all.append(rig.traffic.spawn(kinds[n], there["lane"], there["s"], 12.0))
		all[-1].stop_at = -1.0
	var touched: bool = false
	var by: Dictionary = {}
	for step: int in 3600:
		rig.traffic.step(DT)
		for v: TrafficVehicle in all:
			touched = touched or TrafficRig.hits(v, at, Vector2(1.1, 0.4))
			if v.position.x > at.x + 30.0:
				by[v.id] = true
	check(by.size() == all.size(), "%d of %d went by" % [by.size(), all.size()])
	check(not touched, "nobody touched who stood there")
	rig.close()


func test_full_lanes_flow_without_touching() -> void:
	var rig := TrafficRig.new(self, [_wide([0.0, 0.0], [2400.0, 0.0])])
	var all: Array[TrafficVehicle] = []
	# Heavy ones only outside: they are never put in the innermost lane.
	var kinds: Array = [&"lorry", &"matatu", &"saloon", &"coach", &"pickup", &"hatch"]
	for n: int in 36:
		var there: Dictionary = rig.lane_at(40.0 + (n / 3) * 42.0, [-11.5, -8.0, -4.5][n % 3], Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(kinds[n % 6], there["lane"], there["s"], 12.0)
		check(v != null, "no room for %d" % n)
		all.append(v)
	var changes: int = 0
	var touches: int = 0
	var was: Array = all.map(func(v: TrafficVehicle) -> int: return v.route[0])
	for step: int in 3000:
		rig.traffic.step(DT)
		for n: int in all.size():
			if all[n].route[0] != was[n]:
				changes += 1
				was[n] = all[n].route[0]
		if step % 6 == 0:
			for i: int in all.size():
				for j: int in i:
					if all[i].position.distance_squared_to(all[j].position) < 400.0 and TrafficRig.collide(all[i], all[j]):
						touches += 1
	check(changes > 5, "only %d changes of lane" % changes)
	check(touches == 0, "%d touches" % touches)
	rig.close()


func test_the_highway_goes_over_a_small_road_on_its_bridge() -> void:
	var road: Dictionary = _wide([0.0, 0.0], [1000.0, 0.0])
	road["decks"] = [[[460.0, 6.7, 0.0], [500.0, 6.7, 0.0], [540.0, 6.7, 0.0]]]
	var below: Dictionary = TrafficRig.road("tertiary", [[500.0, -300.0], [500.0, 300.0]])
	var rig := TrafficRig.new(self, [road, below])
	var there: Dictionary = rig.lane_at(440.0, -11.5, Vector3.RIGHT)
	var above: TrafficVehicle = rig.traffic.spawn(&"saloon", there["lane"], there["s"], 12.0)
	there = rig.lane_at(501.4, -60.0, Vector3.FORWARD)
	if there.is_empty():
		there = rig.lane_at(498.6, -60.0, Vector3.FORWARD)
	var under: TrafficVehicle = rig.traffic.spawn(&"saloon", there["lane"], there["s"], 10.0)
	above.stop_at = -1.0
	under.stop_at = -1.0
	rig.bike(Vector3(500.0, 0.0, -40.0))
	for lane: RoadNet.Lane in rig.traffic.net.lanes:
		check(lane.cuts.is_empty(), "roads one above the other are said to cross")
	var high: float = 0.0
	var low: float = 0.0
	for step: int in 900:
		rig.traffic.step(DT)
		if absf(above.position.x - 500.0) < 30.0:
			high = maxf(high, above.position.y)
			check(above.position.y > 6.0, "fell through the bridge at %s" % above.position)
		low = maxf(low, absf(under.position.y))
	check(high > 6.6, "never on the bridge: %.1f m" % high)
	check(low < 0.1, "the car below was lifted %.1f m" % low)
	rig.close()


func test_a_matatu_halts_at_the_stage_and_nowhere_else() -> void:
	var road: Dictionary = _wide([0.0, 0.0], [1600.0, 0.0])
	road["footbridges"] = [[900.0, 0.0]]
	var rig := TrafficRig.new(self, [road])
	check(rig.traffic.net.has_stages, "no stages")
	var there: Dictionary = rig.lane_at(60.0, -11.5, Vector3.RIGHT)
	var matatu: TrafficVehicle = rig.traffic.spawn(&"matatu", there["lane"], there["s"], 12.0)
	matatu.stop_at = 150.0
	var walker: Node3D = rig.bike(Vector3(60.0, 0.0, 40.0))
	var halts: PackedFloat32Array = []
	var before: float = 0.0
	for step: int in 9000:
		rig.traffic.step(DT)
		walker.global_position = matatu.position + Vector3(0.0, 0.0, 40.0)
		if matatu.stopping > 0.0 and before <= 0.0:
			halts.append(matatu.position.x)
		before = matatu.stopping
		if matatu.position.x > 1300.0:
			break
	check(halts.size() == 1 and absf(halts[0] - (900.0 - FootBridges.STAGE)) < 5.0, "halted at %s" % halts)
	rig.close()


func test_who_waits_outside_gives_its_turn_to_who_stands_in_a_junction() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("tertiary", [[-300.0, 0.0], [300.0, 0.0]]), TrafficRig.road("tertiary", [[0.0, -300.0], [0.0, 0.0]])])
	var net: RoadNet = rig.traffic.net
	var link: RoadNet.Lane = net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.node >= 0 and not l.conflicts.is_empty())[0]
	var into: Array = net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.node < 0 and not l.next.is_empty())
	var outside: TrafficVehicle = rig.traffic.spawn(&"saloon", into[0].id, 50.0, 0.0)
	var inside: TrafficVehicle = rig.traffic.spawn(&"boda", into[1].id, 50.0, 0.0)
	inside.route = PackedInt32Array([link.id])
	rig.traffic._hold(outside, link)
	inside.standing = 20.0
	check(not rig.traffic._gives_up(outside, link.id, inside), "gave up its turn without having stood")
	outside.standing = 20.0
	outside.idle = 1.0
	check(not rig.traffic._gives_up(outside, link.id, inside), "loses a turn it has only just been given")
	outside.idle = 20.0
	var further: RoadNet.Lane = net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.node >= 0 and l.id != link.id)[0]
	rig.traffic._hold(outside, further)
	check(outside.idle == 0.0, "has no time to use a new turn")
	outside.idle = 20.0
	check(rig.traffic._gives_up(outside, link.id, inside), "keeps a turn it cannot use")
	check(outside.holds.is_empty(), "keeps half of its turn")
	check(not outside.holds.has(link.id) and not rig.traffic._holds[link.node].any(func(e: Array) -> bool: return e[0] == outside), "its turn is still noted")
	rig.close()


func test_a_fallen_boda_does_not_keep_its_turn_at_the_junction() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("tertiary", [[-300.0, 0.0], [300.0, 0.0]]), TrafficRig.road("tertiary", [[0.0, -300.0], [0.0, 300.0]])])
	var net: RoadNet = rig.traffic.net
	var there: Dictionary = rig.lane_at(-20.0, -1.4, Vector3.RIGHT)
	if there.is_empty():
		there = rig.lane_at(-20.0, 1.4, Vector3.RIGHT)
	var boda: TrafficVehicle = rig.traffic.spawn(&"boda", there["lane"], there["s"], 0.0)
	var link: RoadNet.Lane = net.lanes[net.lanes[boda.route[0]].next[0]]
	boda.route = PackedInt32Array([boda.route[0], link.id])
	rig.traffic._hold(boda, link)
	rig.traffic.knock_over(boda)
	check(boda.holds.is_empty() and not rig.traffic._holds[link.node].any(func(e: Array) -> bool: return e[0] == boda), "keeps its turn lying down")
	check(not rig.traffic._request(boda, 1), "asks for it again")
	rig.close()


func test_who_is_stuck_while_passing_keeps_only_the_road_it_stands_on() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[-300.0, 0.0], [0.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [300.0, 0.0]]), TrafficRig.road("tertiary", [[0.0, 0.0], [0.0, 300.0]])])
	var net: RoadNet = rig.traffic.net
	var there: Dictionary = rig.lane_at(-60.0, -1.75, Vector3.RIGHT)
	var passes: TrafficVehicle = rig.traffic.spawn(&"saloon", there["lane"], there["s"], 0.0)
	var other: TrafficVehicle = rig.traffic.spawn(&"saloon", rig.lane_at(100.0, 1.75, Vector3.LEFT)["lane"], 50.0, 0.0)
	var opposite: int = net.lanes[passes.route[0]].twin
	var link: RoadNet.Lane = net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.node >= 0 and l.next[0] == opposite)[0]
	passes.twin = opposite
	passes.passing_left = 60.0
	rig.traffic._occupants[opposite].append(passes)
	check(not rig.traffic._room_beyond(other, link), "drives at somebody who is passing")
	passes.standing = 20.0
	check(rig.traffic._room_beyond(other, link), "waits for ever for somebody who is stuck")
	rig.traffic._occupants[opposite].erase(passes)
	passes.twin = -1
	rig.close()


func test_nobody_turns_across_a_highway_that_goes_on_not_even_into_another_big_road() -> void:
	# A big road comes in at a flat angle from the south; the traffic keeps left, so that is the side of those going west.
	var rig := TrafficRig.new(self, [_wide([0.0, 0.0], [500.0, 0.0]), _wide([500.0, 0.0], [1000.0, 0.0]), TrafficRig.road("trunk", [[500.0, 0.0], [900.0, 150.0]])])
	var net: RoadNet = rig.traffic.net
	var ways: int = 0
	for link: RoadNet.Lane in net.lanes:
		if link.node < 0 or link.turnback:
			continue
		var from: RoadNet.Lane = net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.next.has(link.id))[0]
		var to: RoadNet.Lane = net.lanes[link.next[0]]
		if (from.rank >= 0) == (to.rank >= 0):
			continue
		ways += 1
		var big: RoadNet.Lane = from if from.rank >= 0 else to
		check(big.rank == 0 and big.heading(5.0).x < -0.9, "joined to lane %d, rank %d, across the highway" % [big.id, big.rank])
	check(ways > 0, "the other road is not joined at all")
	rig.close()
	# Where the two carriageways end, every lane has its way out.
	rig = TrafficRig.new(self, [_wide([0.0, 0.0], [500.0, 0.0]), TrafficRig.road("trunk", [[500.0, 0.0], [1000.0, 0.0]])])
	for lane: RoadNet.Lane in rig.traffic.net.lanes:
		if lane.node < 0 and lane.rank >= 0 and lane.heading(5.0).x > 0.9:
			check(not lane.next.is_empty(), "no way out of rank %d where the highway ends" % lane.rank)
	rig.close()


func test_who_stands_with_a_mirror_over_the_middle_does_not_close_the_other_lane() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("tertiary", [[-300.0, 0.0], [300.0, 0.0]])])
	var there: Dictionary = rig.lane_at(0.0, -1.4, Vector3.RIGHT)
	var stands: TrafficVehicle = rig.traffic.spawn(&"saloon", there["lane"], there["s"], 0.0)
	var lane: RoadNet.Lane = rig.traffic.net.lanes[stands.route[0]]
	stands.lateral = lane.offset - stands.kind.width * 0.5 + 0.2
	rig.traffic._claim_other_lane(stands)
	check(stands.twin == lane.twin, "somebody going round something does not count in the other lane")
	stands.standing = 20.0
	rig.traffic._claim_other_lane(stands)
	check(stands.twin < 0 and not rig.traffic._occupants[lane.twin].has(stands), "a mirror closes the other lane")
	stands.lateral += 0.6
	rig.traffic._claim_other_lane(stands)
	check(stands.twin == lane.twin, "half a car in the other lane is overlooked")
	rig.close()


func test_whoever_waits_beside_a_highway_met_at_a_flat_angle_stays_clear_of_it() -> void:
	# The highway, and a side road that crosses it at some 14 degrees and one that does so squarely.
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[-300.0, 0.0], [300.0, 0.0]]),
			TrafficRig.road("tertiary", [[-160.0, -40.0], [160.0, 40.0]]), TrafficRig.road("tertiary", [[200.0, -100.0], [200.0, 100.0]])])
	var flat: int = 0
	for lane: RoadNet.Lane in rig.traffic.net.lanes:
		for cut: RoadNet.Cut in lane.cuts:
			if absf(lane.point(cut.s).x) > 100.0:
				check(is_equal_approx(cut.clear, 4.0), "%.1f m at a square crossing" % cut.clear)
				continue
			flat += 1
			var nose: Vector3 = lane.point(cut.s - cut.clear)
			var other: RoadNet.Lane = rig.traffic.net.lanes[cut.lane]
			var least: float = INF
			for k: int in range(-30, 31):
				least = minf(least, nose.distance_to(other.point(cut.there + k)))
			check(least > 2.4, "sticks out: %.1f m from the middle of the other lane" % least)
	check(flat == 8, "%d flat crossings, not 8" % flat)
	rig.close()


func test_nobody_with_the_turn_lets_across_who_waits_for_that_turn() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("tertiary", [[-300.0, 0.0], [300.0, 0.0]]), TrafficRig.road("tertiary", [[0.0, -300.0], [0.0, 0.0]])])
	var net: RoadNet = rig.traffic.net
	var into: Array = net.lanes.filter(func(l: RoadNet.Lane) -> bool: return l.node < 0 and l.point(l.length).length() < 30.0 and not l.next.is_empty())
	var waits: TrafficVehicle = rig.traffic.spawn(&"saloon", into[0].id, into[0].length - 12.0, 0.0)
	var goes: TrafficVehicle = rig.traffic.spawn(&"saloon", into[1].id, into[1].length - 60.0, 0.0)
	waits.route = PackedInt32Array([into[0].id, into[0].next[0]])
	waits.standing = 30.0
	var cut := RoadNet.Cut.new()
	cut.lane = into[0].id
	cut.there = into[0].length - 2.0
	check(rig.traffic._cut_taken(goes, cut, 5.0, true), "does not let across who has waited long")
	rig.traffic._hold(goes, net.lanes[into[1].next[0]])
	check(not rig.traffic._cut_taken(goes, cut, 5.0, true), "waits for the one who waits for its turn")
	rig.close()


static func _crossroads() -> Array:
	return [[-300.0, 0.0], [300.0, 0.0], [0.0, -300.0], [0.0, 300.0]].map(func(far: Array) -> Dictionary: return TrafficRig.road("tertiary", [far, [0.0, 0.0]]))


## The lanes that end at the junction nearest to a point.
static func _into(net: RoadNet, at: Vector3) -> Array:
	return net.lanes.filter(func(l: RoadNet.Lane) -> bool:
		return l.node < 0 and l.point(l.length).distance_to(at) < 20.0 and l.point(0.0).distance_to(at) > 50.0 and not l.next.is_empty())


func test_nobody_drives_round_and_round_while_there_is_another_way() -> void:
	var rig := TrafficRig.new(self, _crossroads())
	var net: RoadNet = rig.traffic.net
	var from: RoadNet.Lane = _into(net, Vector3.ZERO)[0]
	var car: TrafficVehicle = rig.traffic.spawn(&"saloon", from.id, from.length - 60.0, 0.0)
	var out: Array = Array(from.next).filter(func(id: int) -> bool: return not net.leads_nowhere(id)).map(func(id: int) -> int: return net.lanes[id].next[0])
	check(out.size() == 3, "%d ways on, not 3" % out.size())
	for free: int in out:
		car.been = PackedInt32Array(out.filter(func(id: int) -> bool: return id != free))
		for n: int in 8:
			car.route = PackedInt32Array([from.id])
			rig.traffic._extend(car)
			check(car.route[2] == free, "drives where it has just been, with another way open")
	# Been everywhere: it still goes on.
	car.been = PackedInt32Array(out)
	car.route = PackedInt32Array([from.id])
	rig.traffic._extend(car)
	check(car.route.size() > 2, "stops where it knows every way")
	rig.close()


func test_who_lets_a_boda_go_first_keeps_its_place_in_the_queue() -> void:
	var rig := TrafficRig.new(self, _crossroads())
	var traffic: Traffic = rig.traffic
	var net: RoadNet = traffic.net
	var into: Array = _into(net, Vector3.ZERO)
	var cars: Array[TrafficVehicle] = []
	for n: int in 3:
		var car: TrafficVehicle = traffic.spawn(&"saloon", into[n].id, into[n].length - 12.0, 0.0)
		var ahead: Array = Array(into[n].next).filter(func(id: int) -> bool: return not net.lanes[id].turnback)
		car.route = PackedInt32Array([into[n].id, ahead[0], net.lanes[ahead[0]].next[0]])
		cars.append(car)
	var node: int = net.lanes[cars[0].route[1]].node
	# Somebody has the whole junction.
	for id: int in into[2].next:
		traffic._hold(cars[2], net.lanes[id])
	for lane: RoadNet.Lane in net.lanes:
		if lane.node == node and not cars[2].holds.has(lane.id):
			traffic._hold(cars[2], lane)
	check(not traffic._request(cars[0], 1) and not traffic._request(cars[1], 1), "drives into somebody")
	var number: int = cars[0].number
	check(cars[1].number > number, "the second to ask has no later number")
	var boda: TrafficVehicle = traffic.spawn(&"boda", into[0].id, into[0].length - 4.0, 0.0)
	boda.route = cars[0].route.duplicate()
	traffic._request(boda, 1)
	traffic._request(cars[0], 1)
	var order: Array = traffic._queues[node].map(func(entry: Array) -> TrafficVehicle: return entry[0])
	check(order == [boda, cars[1]], "the boda that came past does not go when the one behind it would have")
	traffic._leave_queues(boda)
	traffic._occupants[into[0].id].erase(boda)
	traffic._request(cars[0], 1)
	order = traffic._queues[node].map(func(entry: Array) -> TrafficVehicle: return entry[0])
	check(order == [cars[0], cars[1]] and cars[0].number == number, "it has to queue up again behind all the others")
	rig.close()


func test_in_a_town_too_who_lets_a_boda_go_first_keeps_its_place() -> void:
	var rig := TrafficRig.new(self, _crossroads())
	var traffic: Traffic = rig.traffic
	var net: RoadNet = traffic.net
	net.town = true
	var into: Array = _into(net, Vector3.ZERO)
	var cars: Array[TrafficVehicle] = []
	for n: int in 3:
		var car: TrafficVehicle = traffic.spawn(&"saloon", into[n].id, into[n].length - 12.0, 0.0)
		var ahead: Array = Array(into[n].next).filter(func(id: int) -> bool: return not net.lanes[id].turnback)
		car.route = PackedInt32Array([into[n].id, ahead[0], net.lanes[ahead[0]].next[0]])
		cars.append(car)
	var node: int = net.lanes[cars[0].route[1]].node
	for lane: RoadNet.Lane in net.lanes:
		if lane.node == node:
			traffic._hold(cars[2], lane)
	traffic._request(cars[0], 1)
	traffic._request(cars[1], 1)
	var number: int = cars[0].number
	var boda: TrafficVehicle = traffic.spawn(&"boda", into[0].id, into[0].length - 4.0, 0.0)
	boda.route = cars[0].route.duplicate()
	traffic._request(boda, 1)
	traffic._request(cars[0], 1)
	traffic._leave_queues(boda)
	traffic._occupants[into[0].id].erase(boda)
	traffic._request(cars[0], 1)
	var order: Array = traffic._queues[node].map(func(entry: Array) -> TrafficVehicle: return entry[0])
	check(order == [cars[0], cars[1]] and cars[0].number == number, "it has to queue up again behind all the others")
	rig.close()


func test_a_long_lorry_that_waits_for_two_junctions_is_seen_at_both() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("tertiary", [[-300.0, 0.0], [300.0, 0.0]]),
			TrafficRig.road("tertiary", [[0.0, -300.0], [0.0, 0.0]]), TrafficRig.road("tertiary", [[30.0, -300.0], [30.0, 0.0]])])
	var traffic: Traffic = rig.traffic
	var net: RoadNet = traffic.net
	var from: RoadNet.Lane = _into(net, Vector3.ZERO).filter(func(l: RoadNet.Lane) -> bool: return l.point(0.0).x < -100.0)[0]
	var route := PackedInt32Array([from.id])
	for n: int in 2:
		var on: RoadNet.Lane = traffic._straight_on(net.lanes[route[-1]])
		route.append_array([on.id, on.next[0]])
	var lorry: TrafficVehicle = traffic.spawn(&"lorry", from.id, from.length - 20.0, 0.0)
	lorry.back = 30.0
	lorry.route = route
	lorry.standing = 30.0
	# The second junction only: a car comes out of the side road there.
	var side: RoadNet.Lane = _into(net, Vector3(30.0, 0.0, 0.0)).filter(func(l: RoadNet.Lane) -> bool: return l.point(0.0).z < -100.0)[0]
	var turn: int = Array(side.next).filter(func(id: int) -> bool: return net.lanes[route[3]].conflicts.has(id))[0]
	var first: TrafficVehicle = traffic.spawn(&"saloon", side.id, side.length - 6.0, 0.0)
	first.route = PackedInt32Array([side.id, turn, net.lanes[turn].next[0]])
	traffic._hold(first, net.lanes[turn])
	check(not traffic._request(lorry, 1), "the lorry drives into the car")
	check(Array(lorry.wants) == [route[1], route[3]], "it waits for %s" % lorry.wants)
	first.holds.clear()
	traffic._release(first, turn)
	traffic._occupants[side.id].erase(first)
	var second: TrafficVehicle = traffic.spawn(&"saloon", side.id, side.length - 6.0, 0.0)
	second.route = first.route.duplicate()
	check(not traffic._request(second, 1), "one car after another takes the second junction from the lorry")
	check(traffic._request(lorry, 1), "nor does the lorry go")
	check(lorry.wants.is_empty() and lorry.holds.size() == 2, "it has %d of 2 turns" % lorry.holds.size())
	rig.close()


func test_only_as_many_as_fit_between_two_junctions_drive_in() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("tertiary", [[-300.0, 0.0], [300.0, 0.0]]),
			TrafficRig.road("tertiary", [[0.0, -300.0], [0.0, 0.0]]), TrafficRig.road("tertiary", [[30.0, -300.0], [30.0, 0.0]])])
	var traffic: Traffic = rig.traffic
	var net: RoadNet = traffic.net
	var from: RoadNet.Lane = _into(net, Vector3.ZERO).filter(func(l: RoadNet.Lane) -> bool: return l.point(0.0).x < -100.0)[0]
	var link: RoadNet.Lane = traffic._straight_on(from)
	var between: RoadNet.Lane = net.lanes[link.next[0]]
	var on: RoadNet.Lane = traffic._straight_on(between)
	var route := PackedInt32Array([from.id, link.id, between.id, on.id, on.next[0]])
	var cars: Array[TrafficVehicle] = []
	for n: int in 2:
		var car: TrafficVehicle = traffic.spawn(&"saloon", from.id, from.length - 8.0 - n * 8.0, 8.0)
		car.route = route
		for id: int in route:
			if not traffic._occupants[id].has(car):
				traffic._occupants[id].append(car)
		car.front = between.length * 0.2
		car.back = between.length * 0.2
		cars.append(car)
	check(traffic._room_beyond(cars[1], link), "no room where nobody is")
	traffic._hold(cars[0], link)
	check(not traffic._room_beyond(cars[1], link), "two drive in where one can wait")
	traffic._hold(cars[0], on)
	check(traffic._room_beyond(cars[1], link), "waits though the first one drives straight on")
	rig.close()
