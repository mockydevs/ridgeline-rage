extends TestCase
## Tests for Place data, Route polyline/progress queries, turns and detour calculations.


static func _cross_roads() -> Array:
	# RoadNet only splits roads where another road's endpoint meets it, so terminate the side legs at (0, 0).
	return [
		TrafficRig.road("trunk", [[-200.0, 0.0], [200.0, 0.0]]),
		TrafficRig.road("tertiary", [[0.0, 0.0], [0.0, -200.0]]),
		TrafficRig.road("tertiary", [[0.0, 0.0], [0.0, 200.0]]),
	]


func test_place_kinds_validation_and_dict_roundtrip() -> void:
	var expected: Array[Array] = [
		[Place.Kind.VIEW, &"view", "view"],
		[Place.Kind.FOOD, &"food", "food"],
		[Place.Kind.FUEL, &"fuel", "fuel"],
		[Place.Kind.STORY, &"story", "story"],
		[Place.Kind.ANIMALS, &"animals", "animals"],
	]
	for row: Array in expected:
		var k: Place.Kind = row[0]
		var kid: StringName = row[1]
		var raw: String = row[2]
		var p: Place = Place.make(kid, "Test " + raw, k, Vector3(12.5, 4.0, -30.0), 15.0, "A note", true)
		check(p.is_valid(), "%s should be valid" % raw)
		check(p.kind_id() == kid, "kind_id mismatch for %s" % raw)
		check(Place.is_valid_kind_name(raw.to_upper()), "is_valid_kind_name failed for %s" % raw)
		check(Place.parse_kind("  " + raw.to_upper() + " ") == k, "parse_kind failed for %s" % raw)

		var d: Dictionary = p.to_dict()
		var back: Place = Place.from_dict(d)
		check(back.id == p.id, "roundtrip id mismatch")
		check(back.name == p.name, "roundtrip name mismatch")
		check(back.kind == p.kind, "roundtrip kind mismatch")
		check(back.position.distance_to(p.position) < 0.001, "roundtrip position mismatch")
		check_near(back.minutes, 15.0, 0.001, "roundtrip minutes")
		check(back.note == p.note, "roundtrip note mismatch")
		check(back.discovered == true, "roundtrip discovered mismatch")

	check(not Place.is_valid_kind_name("airport"), "unknown kind must be rejected")
	var empty_name: Place = Place.make(&"bad", "   ", Place.Kind.VIEW, Vector3.ZERO, 5.0)
	check(not empty_name.is_valid(), "blank name must be invalid")
	var clamped: Place = Place.make(&"zero", "Stop", Place.Kind.FUEL, Vector3.ZERO, -20.0)
	check_near(clamped.minutes, 0.0, 0.001, "negative minutes clamped to zero")
	var nan_pos: Place = Place.make(&"nan", "Bad", Place.Kind.VIEW, Vector3(NAN, 0.0, 0.0), 5.0)
	check(not nan_pos.is_valid(), "non-finite position must be invalid")


func test_route_progress_wrong_way_off_route_and_overlap_hint() -> void:
	var net := RoadNet.new()
	net.build(_cross_roads(), TrafficRig.flat)
	var finder := RouteFinder.new(net)
	# Drive east along the trunk, north up the tertiary, then stop.
	var route: Route = finder.find_route(Vector3(-120.0, 0.0, -2.2), Vector3(1.0, 0.0, 0.0),
			Vector3(-1.4, 0.0, -120.0), Vector3.ZERO, Route.Mode.FASTEST, 40.0, "North View")
	check(route.valid, "route should be valid: %s" % route.failure_reason)
	if not route.valid:
		return

	var start_p: Route.Progress = route.progress(route.point_at(10.0), route.heading_at(10.0), 15.0)
	check(start_p.on_route and not start_p.off_route, "vehicle on route must report on_route")
	check(not start_p.wrong_way, "aligned heading must not be wrong_way")
	check_near(start_p.route_distance, 10.0, 1.0, "route_distance at 10 m")
	check_near(start_p.remaining_distance, route.length - 10.0, 1.0, "remaining_distance at 10 m")
	check(start_p.remaining_time_s > 0.0 and start_p.remaining_time_s < route.time_s, "remaining_time_s bounds")
	check(start_p.next_turn != null, "must report next_turn")

	var wrong_p: Route.Progress = route.progress(route.point_at(40.0), -route.heading_at(40.0), 15.0)
	check(wrong_p.on_route and wrong_p.wrong_way, "reversed heading on route must flag wrong_way")

	var off_p: Route.Progress = route.progress(route.point_at(40.0) + Vector3(0.0, 0.0, 35.0),
			route.heading_at(40.0), 15.0)
	check(off_p.off_route and not off_p.on_route, "35 m sideways must flag off_route")
	check(off_p.off_route_distance > 30.0, "off_route_distance should reflect sideways offset")

	var end_p: Route.Progress = route.progress(route.points[-1], route.heading_at(route.length), 15.0, -1.0, 12.0)
	check(end_p.reached_end, "vehicle at destination must set reached_end")
	check(route.turns[-1].text.contains("North View"), "arrive text should name destination")

	# Out-and-back overlapping route: hint_distance picks the outbound vs return leg.
	var out_back: Route = finder.find_route(Vector3(-120.0, 0.0, -2.2), Vector3(1.0, 0.0, 0.0),
			Vector3(-120.0, 0.0, 2.2), Vector3(-1.0, 0.0, 0.0), Route.Mode.FASTEST, 40.0)
	check(out_back.valid, "out-and-back route should be valid")
	var mid_out: Vector3 = Vector3(-60.0, 0.0, -2.2)
	var p_early: Route.Progress = out_back.progress(mid_out, Vector3(1.0, 0.0, 0.0), 20.0, 50.0)
	var p_late: Route.Progress = out_back.progress(mid_out + Vector3(0.0, 0.0, 4.4), Vector3(-1.0, 0.0, 0.0), 20.0, out_back.length - 60.0)
	check(p_early.route_distance < out_back.length * 0.4, "early progress should stay on outbound leg")
	check(p_late.route_distance > out_back.length * 0.6, "late progress should stay on return leg")


func test_place_stop_minutes_and_detour_cost() -> void:
	var net := RoadNet.new()
	net.build(_cross_roads(), TrafficRig.flat)
	var finder := RouteFinder.new(net)
	var start := Vector3(-150.0, 0.0, -2.2)
	var start_h := Vector3(1.0, 0.0, 0.0)
	var goal := Vector3(150.0, 0.0, -2.2)
	var base: Route = finder.find_route(start, start_h, goal)
	check(base.valid, "base route valid")

	# Place fuel directly along the eastbound trunk clear of the trimmed junction at (0, 0).
	var roadside_fuel: Place = Place.make(&"fuel1", "Valley Fuel", Place.Kind.FUEL,
			Vector3(-60.0, 0.0, -3.0), 6.0)
	var side_view: Place = Place.make(&"view1", "North Ridge", Place.Kind.VIEW,
			Vector3(1.4, 0.0, -140.0), 12.0)

	var det_on: Dictionary = finder.evaluate_detour(base, roadside_fuel, start, start_h, goal)
	var det_off: Dictionary = finder.evaluate_detour(base, side_view, start, start_h, goal)
	check(bool(det_on["reachable"]) and bool(det_off["reachable"]), "both detours reachable")
	check_near(float(det_on["stop_minutes"]), 6.0, 0.001, "fuel stop minutes")
	check_near(float(det_off["stop_minutes"]), 12.0, 0.001, "view stop minutes")
	check(float(det_off["extra_drive_s"]) > float(det_on["extra_drive_s"]) + 10.0,
			"side-road detour must cost more driving time than on-route stop")
	var det_route: Route = det_off["route"]
	check_near(det_route.stop_minutes, 12.0, 0.001, "route stop_minutes matches Place")
	check_near(det_route.total_time_with_stops_s(), det_route.time_s + 720.0, 0.01, "total time includes stop")


func test_place_from_dict_sanitizes_bad_fields() -> void:
	var p: Place = Place.from_dict({
		"id": [1, 2],
		"name": {},
		"kind": null,
		"position": ["bad", NAN, {}],
		"minutes": NAN,
		"note": 123,
		"discovered": "yes",
	})
	check(p.position.is_finite() and p.position == Vector3.ZERO, "bad position sanitized")
	check(is_finite(p.minutes) and p.minutes == 10.0, "NaN minutes sanitized")
	check(p.id == &"" and p.name == "" and p.note == "" and not p.discovered, "bad non-strings sanitized")
