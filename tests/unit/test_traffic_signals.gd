extends TestCase
## What the other drivers show: indicators before and during a pull-in or a turn and not after, and
## lamps that can be picked out on every kind.

const DT: float = 1.0 / 60.0


## A highway running east with a side road coming up to it from the south at 200 m.
func _junction() -> TrafficRig:
	return TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [500.0, 0.0]]),
			TrafficRig.road("tertiary", [[200.0, 0.0], [200.0, 250.0]])])


## A car on the side road that will leave the junction heading `way`.
func _turner(rig: TrafficRig, way: Vector3) -> TrafficVehicle:
	var from: Dictionary = rig.lane_at(198.6, 110.0, Vector3.FORWARD)
	var lane: RoadNet.Lane = rig.traffic.net.lanes[from["lane"]]
	for connector: int in lane.next:
		var out: int = rig.traffic.net.lanes[connector].next[0]
		if rig.traffic.net.lanes[out].heading(20.0).dot(way) < 0.8:
			continue
		var v: TrafficVehicle = rig.traffic.spawn(&"saloon", lane.id, from["s"], 8.0)
		for id: int in v.route:
			rig.traffic._occupants[id].erase(v)
		v.route = PackedInt32Array([lane.id, connector, out])
		for id: int in v.route:
			rig.traffic._occupants[id].append(v)
		return v
	return null


func test_indicates_before_and_through_a_turn_and_not_after() -> void:
	for expected: Array in [[Vector3.LEFT, -1], [Vector3.RIGHT, 1]]:
		var rig: TrafficRig = _junction()
		var v: TrafficVehicle = _turner(rig, expected[0])
		check(v != null, "no way %s from the side road" % expected[0])
		if v == null:
			rig.close()
			continue
		var early: bool = false # 15 to 30 m short of the junction
		var silent_far: bool = false
		var missing: int = 0
		var after: int = 0
		var through: bool = false
		for step: int in 2400:
			rig.traffic.step(DT)
			var on: RoadNet.Lane = rig.traffic.net.lanes[v.route[0]]
			var short: float = v.position.z - 11.0
			if on.node >= 0:
				through = true
				missing += int(v.indicator != expected[1])
			elif not through:
				if short > 70.0:
					silent_far = silent_far or v.indicator == 0
				elif short > 8.0 and short < 25.0:
					early = true
					missing += int(v.indicator != expected[1])
			elif absf(v.position.x - 200.0) > 30.0:
				after += int(v.indicator != 0)
			if absf(v.position.x - 200.0) > 60.0:
				break
		check(through and early, "did not drive the turn %s" % expected[1])
		check(silent_far, "indicating 70 m and more before the junction")
		check(missing == 0, "turn %d: %d steps without its indicator before or in the turn" % [expected[1], missing])
		check(after == 0, "turn %d: still indicating 30 m past it, %d steps" % [expected[1], after])
		rig.close()


func test_going_straight_through_a_junction_shows_nothing() -> void:
	var rig: TrafficRig = _junction()
	var lane: Dictionary = rig.lane_at(100.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"saloon", lane["lane"], lane["s"], 15.0)
	for id: int in v.route:
		rig.traffic._occupants[id].erase(v)
	var first: RoadNet.Lane = rig.traffic.net.lanes[lane["lane"]]
	for connector: int in first.next:
		var out: int = rig.traffic.net.lanes[connector].next[0]
		if rig.traffic.net.lanes[out].heading(20.0).dot(Vector3.RIGHT) > 0.8:
			v.route = PackedInt32Array([first.id, connector, out])
	for id: int in v.route:
		rig.traffic._occupants[id].append(v)
	var shown: int = 0
	for step: int in 900:
		rig.traffic.step(DT)
		shown += int(v.indicator != 0)
	check(v.position.x > 250.0, "never got through: x %.0f" % v.position.x)
	check(shown == 0, "indicated for %d steps going straight on" % shown)
	rig.close()


func test_indicates_before_during_and_until_it_is_back_from_a_pull_in() -> void:
	var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [700.0, 0.0]])])
	var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
	var v: TrafficVehicle = rig.traffic.spawn(&"matatu", lane["lane"], lane["s"], 15.0)
	v.stop_at = 100.0
	var before: bool = false
	var standing: bool = false
	var leaving: bool = false
	var left_stop: bool = false
	for step: int in 2400:
		rig.traffic.step(DT)
		if v.speed < 0.05:
			left_stop = true
			standing = standing or v.indicator == -1
			leaving = leaving or v.indicator == 1
		elif not left_stop:
			# Moving, and already drawing in.
			before = before or (v.indicator == -1 and v.position.z < -2.4)
		if v.position.x > 260.0:
			break
	check(before, "nothing shown while drawing in")
	check(standing, "nothing shown at the roadside")
	check(leaving, "no right indicator before pulling out")
	check(v.indicator == 0 and absf(v.position.z + 2.2) < 0.2, "still indicating back in its lane: %d" % v.indicator)
	rig.close()


func test_a_lit_lamp_can_be_seen_from_far_off_on_every_kind_that_drives() -> void:
	var ids: Dictionary = {}
	for road: StringName in VehicleKinds.PACE:
		for id: StringName in VehicleKinds.mix(road):
			ids[id] = true
	for id: StringName in ids:
		var v := TrafficVehicle.new()
		v.kind = VehicleKinds.of(id)
		if not v.kind.tows.is_empty():
			v.trailer = VehicleKinds.of(v.kind.tows[0])
		var view := VehicleView.new()
		tree.root.add_child(view)
		view.build(v)
		v.indicator = 1
		v.braking = true
		# The first tenth of a second of the blink.
		view.show_vehicle(v, 120.0, Vector3.ZERO, 0.1)
		var seen: Dictionary = {}
		for node: Node in view.find_children("Glow_*", "MeshInstance3D", true, false):
			var glow := node as MeshInstance3D
			if glow.visible and glow.visibility_range_begin <= 120.0 and glow.visibility_range_end >= 120.0:
				var label: String = glow.name.get_slice("@", 0).trim_prefix("Glow_").rstrip("0123456789")
				seen[label] = true
				if label == "light_turn_R":
					check(glow.mesh.get_aabb().end.x > 0.0, "%s: right indicator on the left" % id)
		check(seen.has("light_turn_R"), "%s: right indicator not seen at 120 m" % id)
		check(seen.has("light_brake"), "%s: brake lamps not seen at 120 m" % id)
		check(not seen.has("light_turn_L"), "%s: left indicator lit while turning right" % id)
		view.free()


## Somebody held up behind a slow rider flashes now and then, and so does one who meets a rider coming
## the wrong way; nobody does with a free road.
func test_flashes_to_pass_and_to_warn() -> void:
	for row: Array in [["held up", 25.0, 6.0, 20.0], ["wrong way", 180.0, -9.0, 8.0], ["free road", 260.0, 14.0, 8.0]]:
		var rig := TrafficRig.new(self, [TrafficRig.road("trunk", [[0.0, 0.0], [900.0, 0.0]])])
		var lane: Dictionary = rig.lane_at(40.0, -2.2, Vector3.RIGHT)
		var v: TrafficVehicle = rig.traffic.spawn(&"saloon_new", lane["lane"], lane["s"], 14.0)
		v.flash_wait = 0.0
		var bike: RigidBody3D = rig.bike(v.position + v.forward() * float(row[1]) + Vector3.UP * 0.6, true)
		bike.freeze = true
		var flashes: int = 0
		var was: float = 0.0
		for step: int in int(float(row[3]) / DT):
			bike.linear_velocity = v.forward() * float(row[2])
			bike.global_position += v.forward() * float(row[2]) * DT
			rig.traffic.step(DT)
			flashes += int(v.flash > was)
			was = v.flash
		if row[0] == "free road":
			check(flashes == 0, "flashed %d times at nobody" % flashes)
		else:
			check(flashes >= 1 and flashes <= 4, "%s: flashed %d times" % [row[0], flashes])
		rig.close()
