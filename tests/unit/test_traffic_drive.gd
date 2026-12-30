extends TestCase
## How drivers behave: bikes in the road, fallen riders, the trail, stops and the trailer.

const DT: float = 1.0 / 60.0


func _straight(kind: String = "trunk") -> TrafficRig:
	return TrafficRig.new(self, [TrafficRig.road(kind, [[0.0, 0.0], [700.0, 0.0]])])


func test_stops_for_a_bike_standing_in_the_lane() -> void:
	for kind: StringName in [&"saloon", &"matatu", &"lorry"]:
		for speed: float in [12.0, 20.0, 25.0]:
			var rig: TrafficRig = _straight()
			var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
			var v: TrafficVehicle = rig.traffic.spawn(kind, lane["lane"], lane["s"], speed)
			v.stop_at = -1.0
			# The shortest it can be stopped in, a tenth of a second to see it and 7 m to spare.
			var room: float = speed * speed / (2.0 * v.kind.brake) + speed * 0.1 + 7.0
			var at := Vector3(v.position.x + v.kind.length * 0.5 + 1.1 + room, 0.0, -2.2)
			rig.bike(at)
			var stopped: bool = false
			var hit: bool = false
			for step: int in 900:
				rig.traffic.step(DT)
				hit = hit or TrafficRig.hits(v, at, Vector2(1.1, 0.4))
				if v.speed < 0.1:
					stopped = true
					break
			check(stopped and not hit, "%s at %.0f m/s with %.0f m: stopped %s, hit %s" % [kind, speed, room, stopped, hit])
			check(v.position.x < at.x, "%s at %.0f m/s went past without stopping" % [kind, speed])
			rig.close()


func test_never_drives_over_a_fallen_rider() -> void:
	var rig: TrafficRig = _straight()
	var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"lorry", lane["lane"], lane["s"], 17.0)
	var ragdoll := RiderRagdoll.new()
	var pelvis := RigidBody3D.new()
	pelvis.gravity_scale = 0.0
	ragdoll.add_child(pelvis)
	ragdoll.bodies.append(pelvis)
	tree.root.add_child(ragdoll)
	var at := Vector3(110.0, 0.2, -2.6)
	pelvis.global_position = at
	var hit: bool = false
	var stopped: bool = false
	for step: int in 2400:
		rig.traffic.step(DT)
		hit = hit or TrafficRig.hits(v, at, Vector2(0.8, 0.5))
		stopped = stopped or v.speed < 0.1
	check(stopped, "the lorry never stopped for the rider on the ground")
	check(not hit, "the lorry went over the rider")
	ragdoll.free()
	rig.close()


func test_sounds_the_horn_and_creeps_round_when_the_other_lane_is_clear() -> void:
	var rig: TrafficRig = _straight()
	var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"saloon", lane["lane"], lane["s"], 15.0)
	var at := Vector3(260.0, 0.0, -2.2)
	rig.bike(at)
	var stopped: bool = false
	var horn: bool = false
	var hit: bool = false
	var fastest_past: float = 0.0
	for step: int in 2400:
		rig.traffic.step(DT)
		stopped = stopped or v.speed < 0.1
		horn = horn or (stopped and v.horn > 0.0)
		hit = hit or TrafficRig.hits(v, at, Vector2(1.1, 0.4))
		if absf(v.position.x - at.x) < 3.0:
			fastest_past = maxf(fastest_past, v.speed)
	check(stopped and horn, "stopped %s, horn %s" % [stopped, horn])
	check(v.position.x > at.x + 20.0, "still held up at x = %.0f" % v.position.x)
	check(not hit, "touched the bike on the way round")
	check(fastest_past < 6.0, "passed it at %.1f m/s" % fastest_past)
	check_near(v.position.z, -2.2, 0.3, "back in its lane afterwards")
	rig.close()


func test_waits_behind_a_bike_while_somebody_is_coming_the_other_way() -> void:
	var rig: TrafficRig = _straight()
	var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"saloon", lane["lane"], lane["s"], 12.0)
	rig.bike(Vector3(100.0, 0.0, -2.2))
	var other: Dictionary = rig.lane_at(600.0, 2.2, Vector3.LEFT)
	var oncoming: Array[TrafficVehicle] = []
	for k: int in 6:
		oncoming.append(rig.traffic.spawn(&"lorry", other["lane"], other["s"] + k * 45.0, 14.0))
	var met: bool = false
	for step: int in 3000:
		rig.traffic.step(DT)
		for o: TrafficVehicle in oncoming:
			met = met or TrafficRig.collide(v, o)
	check(not met, "pulled out into somebody coming the other way")
	check(v.position.x > 120.0, "never got by: x = %.0f" % v.position.x)
	rig.close()


## The player at the back of a queue is no breakdown: whoever pulled out round them would find no gap to come back into.
func test_stays_behind_a_bike_that_waits_in_a_queue() -> void:
	var rig: TrafficRig = _straight()
	var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"saloon", lane["lane"], lane["s"], 12.0)
	rig.bike(Vector3(200.0, 0.0, -2.2))
	var queue: Array[TrafficVehicle] = []
	for x: float in [206.0, 214.0, 222.0]:
		var place: Dictionary = rig.lane_at(x, -2.2, Vector3.RIGHT)
		queue.append(rig.traffic.spawn(&"saloon", place["lane"], place["s"], 0.0))
	var widest: float = 0.0
	for step: int in 3000:
		for other: TrafficVehicle in queue:
			other.halt = 5.0 if step < 2000 else 0.0
		rig.traffic.step(DT)
		if step < 2000:
			widest = maxf(widest, v.lateral)
	check(widest < 0.6, "pulled out %.1f m beside a queue" % widest)
	check(v.position.x > 220.0, "goes round once the queue has gone: x = %.0f" % v.position.x)
	rig.close()


func test_gives_way_where_the_trail_crosses() -> void:
	var rig: TrafficRig = _straight("tertiary")
	rig.traffic.net.add_crossings(PackedVector3Array([Vector3(200, 0, -80), Vector3(200, 0, 80)]))
	var lane: Dictionary = rig.lane_at(110.0, -1.4, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"pickup", lane["lane"], lane["s"], 14.0)
	var bike := rig.bike(Vector3(200.0, 0.0, -48.0), true) as RigidBody3D
	bike.linear_velocity = Vector3(0.0, 0.0, 8.0)
	var early: float = 0.0
	var went_first: bool = false
	for step: int in 1500:
		bike.global_position += bike.linear_velocity * DT
		rig.traffic.step(DT)
		if bike.global_position.z < -16.0:
			early = v.speed
		if bike.global_position.z < 3.0 and v.position.x + 2.5 > 197.5:
			went_first = true
	check(early < 11.0, "had not begun to slow while the bike was still 16 m off: %.1f m/s" % early)
	check(not went_first, "drove over the crossing in front of the bike")
	check(v.position.x > 220.0, "never carried on: x = %.0f" % v.position.x)
	rig.close()


func test_matatu_pulls_in_for_passengers_and_goes_on() -> void:
	var rig: TrafficRig = _straight()
	var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"matatu", lane["lane"], lane["s"], 15.0)
	v.stop_at = 100.0
	var waited: float = 0.0
	var side: float = 0.0
	var signalled: bool = false
	for step: int in 2400:
		rig.traffic.step(DT)
		if v.speed < 0.05:
			waited += DT
			side = v.position.z
			signalled = signalled or v.indicator == -1
		# Back up to speed, and well before the next halt can be due.
		if v.position.x > 260.0:
			break
	check_between(waited, 4.0, 13.0, "seconds at the roadside")
	check(side < -2.9, "did not pull over to the left: z = %.2f" % side)
	check(signalled, "no indicator while pulling in")
	check(v.speed > 8.0 and absf(v.position.z + 2.2) < 0.2, "did not go on in its lane")
	rig.close()


func test_trailer_stays_by_its_lane_round_hairpins() -> void:
	for radius: float in [12.0, 16.0]:
		var rig := TrafficRig.new(self, [TrafficRig.hairpin("tertiary", radius)])
		var lanes: Array = [rig.lane_at(-1.4, -20.0, Vector3.FORWARD), rig.lane_at(radius * 2.0 - 1.4, -20.0, Vector3.FORWARD)]
		for found: Dictionary in lanes:
			check(not found.is_empty(), "no lane")
			var v: TrafficVehicle = rig.traffic.spawn(&"truck", found["lane"], found["s"], 5.0)
			var line: PackedVector3Array = rig.traffic.net.lanes[found["lane"]].points
			var worst: float = 0.0
			var turned: float = 0.0
			for step: int in 2400:
				rig.traffic.step(DT)
				if v.route[0] != found["lane"]:
					break
				var axle: Vector3 = v.trailer_position + v.trailer_basis.z * (v.hitch.z + v.trailer_reach)
				var off: float = INF
				for i: int in line.size() - 1:
					var p: Vector3 = Geometry3D.get_closest_point_to_segment(axle, line[i], line[i + 1])
					off = minf(off, Vector2(p.x - axle.x, p.z - axle.z).length())
				# The first metres are only the trailer settling where the test put it.
				if v.odometer > 15.0:
					worst = maxf(worst, off)
					turned = maxf(turned, absf(v.forward().x))
				# And it stays on its coupling.
				if step % 60 == 0:
					var coupling: Vector3 = v.position + v.basis * v.fifth
					check_near(coupling.distance_to(v.trailer_position + v.trailer_basis * v.hitch), 0.0, 0.01, "coupled")
			check(turned > 0.95, "never got round the bend")
			rig.traffic.remove(v)
			check(worst < 1.0, "R %.0f: trailer %.2f m off its lane" % [radius, worst])
		rig.close()


## Two junctions with less road between them than a vehicle is long: whoever enters the one must be able to leave the
## other, or two that come from both sides stand in each other's way for ever.
func test_nobody_is_caught_between_two_junctions_close_together() -> void:
	var caught: int = 0
	var met: int = 0
	for trial: int in 60:
		var apart: float = 14.0 + trial % 5 * 3.0
		var rig := TrafficRig.new(self, [
			TrafficRig.road("trunk", [[-260.0, 0.0], [0.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [apart, 0.0]]),
			TrafficRig.road("trunk", [[apart, 0.0], [apart + 260.0, 0.0]]),
			TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, -260.0]]),
			TrafficRig.road("unclassified", [[apart, 0.0], [apart, 260.0]])], TrafficRig.flat, trial + 1)
		var starts: Array = [[-120.0, 0.0, Vector3.RIGHT], [apart + 120.0, 0.0, Vector3.LEFT], [0.0, -90.0, Vector3.BACK], [apart, 90.0, Vector3.FORWARD]]
		for from: Array in starts:
			var lane: Dictionary = rig.lane_at(from[0], from[1], from[2])
			var kind: StringName = [&"lorry", &"matatu", &"saloon"][(trial + met) % 3]
			if not lane.is_empty() and rig.traffic.spawn(kind, lane["lane"], lane["s"]) != null:
				met += 1
		for step: int in 1500:
			rig.traffic.step(1.0 / 30.0)
			for v: TrafficVehicle in rig.traffic.vehicles:
				v.stop_at = -1.0
		for v: TrafficVehicle in rig.traffic.vehicles:
			caught += 1 if v.standing > 25.0 else 0
		rig.close()
	print("CLOSE JUNCTIONS: %d met, %d caught" % [met, caught])
	check(met > 200, "%d vehicles met" % met)
	check(caught == 0, "%d stand there for ever" % caught)


## Tractors with a trailer belong on the highway: they do not turn into a lane while the highway goes on.
func test_long_lorries_keep_to_the_highway() -> void:
	var lanes: int = 0
	var straight: int = 0
	var small: int = 0
	for trial: int in 40:
		var rig := TrafficRig.new(self, [
			TrafficRig.road("trunk", [[-300.0, 0.0], [0.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [300.0, 0.0]]),
			TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, 300.0]]),
			TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, -300.0]])], TrafficRig.flat, trial + 1)
		var from: Dictionary = rig.lane_at(-60.0, 0.0, Vector3.RIGHT)
		for id: StringName in [&"truck", &"saloon"]:
			var v: TrafficVehicle = rig.traffic.spawn(id, from["lane"], from["s"], 0.0)
			var kinds: Array = Array(v.route).map(func(k: int) -> StringName: return rig.traffic.net.lanes[k].kind if rig.traffic.net.lanes[k].node < 0 else &"trunk")
			var turns: bool = kinds.any(func(kind: StringName) -> bool: return kind != &"trunk")
			if id == &"truck":
				lanes += 1 if turns else 0
				straight += 1 if v.route.size() > 1 else 0
			else:
				small += 1 if turns else 0
			rig.traffic.remove(v)
		rig.close()
	check(straight == 40, "%d of 40 lorries had a way on" % straight)
	check(lanes == 0, "%d of 40 lorries turned into a lane" % lanes)
	check(small > 5, "cars still turn off: %d of 40" % small)


## At the end of the highway a trailer may take the lane there is: it does not stand there for ever.
func test_a_long_lorry_takes_the_lane_where_there_is_nothing_better() -> void:
	var rig := TrafficRig.new(self, [
		TrafficRig.road("trunk", [[-300.0, 0.0], [0.0, 0.0]]), TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, 300.0]]),
		TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, -300.0]])], TrafficRig.flat)
	var from: Dictionary = rig.lane_at(-60.0, 0.0, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"truck", from["lane"], from["s"], 0.0)
	check(v.route.size() >= 3, "it has a way on: %s" % v.route)
	rig.close()


## A long lorry asks for two junctions at once where it has no room to wait between them; not for one that
## a shorter vehicle in front of it, which does wait there, has yet to go through: neither would ever move.
func test_a_long_lorry_leaves_the_junction_to_the_one_in_front_of_it() -> void:
	var caught: int = 0
	var met: int = 0
	for trial: int in 40:
		var apart: float = 20.0 + trial % 5 * 2.5
		var rig := TrafficRig.new(self, [
			TrafficRig.road("trunk", [[-260.0, 0.0], [0.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [apart, 0.0]]),
			TrafficRig.road("trunk", [[apart, 0.0], [apart + 260.0, 0.0]]),
			TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, -260.0]]),
			TrafficRig.road("unclassified", [[apart, 0.0], [apart, 260.0]])], TrafficRig.flat, trial + 1)
		for way: float in [1.0, -1.0]:
			var kinds: Array = [&"suv_4x4", &"truck", &"saloon", &"truck"]
			for n: int in kinds.size():
				var lane: Dictionary = rig.lane_at(-40.0 - n * 28.0 if way > 0.0 else apart + 40.0 + n * 28.0, 0.0, Vector3.RIGHT * way)
				if rig.traffic.spawn(kinds[n], lane["lane"], lane["s"], 8.0) != null:
					met += 1
		for step: int in 1500:
			rig.traffic.step(1.0 / 30.0)
			for v: TrafficVehicle in rig.traffic.vehicles:
				v.stop_at = -1.0
		for v: TrafficVehicle in rig.traffic.vehicles:
			caught += 1 if v.standing > 25.0 else 0
		rig.close()
	print("BEHIND ONE ANOTHER: %d met, %d caught" % [met, caught])
	check(met > 200, "%d vehicles met" % met)
	check(caught == 0, "%d stand there for ever" % caught)


## A car that has asked for the junction while it was overtaking, and then fell back behind the lorry, gives
## its turn to the lorry: in Salgaa both stood there for ever, and a hundred metres of others behind them.
func test_a_turn_is_given_back_behind_somebody_without_one() -> void:
	var rig := TrafficRig.new(self, [
		TrafficRig.road("trunk", [[-260.0, 0.0], [0.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [260.0, 0.0]]),
		TrafficRig.road("trunk", [[0.0, 0.0], [0.0, 260.0]]), TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, -260.0]])],
		TrafficRig.flat)
	var net: RoadNet = rig.traffic.net
	var front: Dictionary = rig.lane_at(-25.0, 0.0, Vector3.RIGHT)
	var back: Dictionary = rig.lane_at(-50.0, 0.0, Vector3.RIGHT)
	var lorry: TrafficVehicle = rig.traffic.spawn(&"truck", front["lane"], front["s"], 0.0)
	var car: TrafficVehicle = rig.traffic.spawn(&"saloon", back["lane"], back["s"], 0.0)
	var ways: Array = Array(net.lanes[front["lane"]].next)
	var pair: Array = []
	for a: int in ways:
		for b: int in ways:
			if a != b and net.lanes[a].conflicts.has(b) and pair.is_empty() and net.lanes[net.lanes[a].next[0]].kind == &"trunk":
				pair = [a, b]
	check(not pair.is_empty(), "two ways that cross")
	for one: Array in [[lorry, pair[0]], [car, pair[1]]]:
		var v: TrafficVehicle = one[0]
		for lane: int in v.route.slice(1):
			rig.traffic._occupants[lane].erase(v)
		v.route = PackedInt32Array([front["lane"], one[1], net.lanes[one[1]].next[0]])
		for lane: int in v.route.slice(1):
			rig.traffic._occupants[lane].append(v)
	rig.traffic._hold(car, net.lanes[pair[1]])
	for step: int in 1800:
		rig.traffic.step(1.0 / 60.0)
	for v: TrafficVehicle in [lorry, car]:
		check(not rig.traffic.vehicles.has(v) or v.route[0] != front["lane"], "%s is through after 30 s, stood %.0f s" % [v.kind.id, v.standing])
	rig.close()


## A side road that leaves the highway at a flat angle runs over its other lane just past the junction. Who waits
## for the junction there leaves that place free, or whoever turns off waits for them and they for him.
func test_nobody_waits_where_a_side_road_runs_over() -> void:
	var caught: int = 0
	var met: int = 0
	var crossed: int = 0
	for trial: int in 60:
		var out: float = 9.0 + trial % 4 * 3.0
		var rig := TrafficRig.new(self, [
			TrafficRig.road("trunk", [[-260.0, 0.0], [0.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [260.0, 0.0]]),
			TrafficRig.road("unclassified", [[0.0, 0.0], [40.0, out], [80.0, 90.0], [80.0, 300.0]])], TrafficRig.flat, trial + 1)
		var lanes: Array = rig.traffic.net.lanes.filter(func(l: RoadNet.Lane) -> bool: return not l.cuts.is_empty())
		crossed += 1 if not lanes.is_empty() else 0
		for n: int in 4:
			for from: Array in [[-50.0 - n * 28.0, Vector3.RIGHT], [50.0 + n * 28.0, Vector3.LEFT]]:
				var lane: Dictionary = rig.lane_at(from[0], 0.0, from[1])
				if rig.traffic.spawn([&"tipper", &"boda", &"saloon"][(trial + n) % 3], lane["lane"], lane["s"], 8.0) != null:
					met += 1
		for step: int in 1500:
			rig.traffic.step(1.0 / 30.0)
			for v: TrafficVehicle in rig.traffic.vehicles:
				v.stop_at = -1.0
		for v: TrafficVehicle in rig.traffic.vehicles:
			caught += 1 if v.standing > 25.0 else 0
		rig.close()
	print("RUNS OVER: %d of 60 have such a place, %d met, %d caught" % [crossed, met, caught])
	check(crossed >= 30 and met > 300, "%d places, %d vehicles" % [crossed, met])
	check(caught == 0, "%d stand there for ever" % caught)


## Whoever turns across the highway lets the player's car on it go by first, as they do for one another: at Voi
## a box truck turned right in front of it, and saw it only when it stood in its lane.
func test_nobody_turns_in_front_of_the_players_car() -> void:
	var hit: int = 0
	var through: int = 0
	var met: int = 0
	for trial: int in 48:
		var rig := TrafficRig.new(self, [
			TrafficRig.road("trunk", [[-300.0, 0.0], [0.0, 0.0]]), TrafficRig.road("trunk", [[0.0, 0.0], [300.0, 0.0]]),
			TrafficRig.road("unclassified", [[0.0, 0.0], [0.0, 260.0]])], TrafficRig.flat, trial + 1)
		var net: RoadNet = rig.traffic.net
		var from_side: bool = trial % 2 == 1
		# Right off the highway, or out of the side road and right onto it; both cross the lane the car is in.
		var at: Dictionary = rig.lane_at(0.0, 70.0, Vector3.FORWARD) if from_side else rig.lane_at(-70.0, 0.0, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn([&"box_truck", &"saloon", &"tipper"][trial % 3], at["lane"], at["s"], 9.0)
		for lane: int in v.route.slice(1):
			rig.traffic._occupants[lane].erase(v)
		for a: int in net.lanes[at["lane"]].next:
			var on: RoadNet.Lane = net.lanes[net.lanes[a].next[0]]
			if on.heading(on.length * 0.5).dot(Vector3.RIGHT if from_side else Vector3.BACK) > 0.7:
				v.route = PackedInt32Array([at["lane"], a, on.id])
		check(v.route.size() == 3, "a way that turns right")
		for lane: int in v.route.slice(1):
			rig.traffic._occupants[lane].append(v)
		# The car comes along the lane they have to cross, and never brakes.
		var speed: float = 12.0 + trial % 4 * 4.0
		var car: RigidBody3D = rig.bike(Vector3(speed * (2.0 + trial / 4), 0.5, 2.2), true)
		met += 1
		var knocked: bool = false
		for step: int in 2700:
			car.global_position.x -= speed / 60.0
			car.linear_velocity = Vector3(-speed, 0.0, 0.0)
			rig.traffic.step(1.0 / 60.0)
			if not rig.traffic.vehicles.has(v):
				break
			knocked = knocked or TrafficRig.hits(v, car.global_position, Vector2(2.4, 0.95))
		hit += 1 if knocked else 0
		through += 1 if not rig.traffic.vehicles.has(v) or v.route[0] != at["lane"] else 0
		rig.close()
	print("IN FRONT OF THE CAR: %d met, %d hit, %d through" % [met, hit, through])
	check(hit == 0, "%d of %d drove in front of it" % [hit, met])
	check(through == met, "%d of %d got through afterwards" % [through, met])
