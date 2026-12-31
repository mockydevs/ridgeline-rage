extends TestCase
## Unit tests for RouteGuidance and GuidanceHud (G6b): rotating minimap alignment, off-route
## rerouting within 2 s and max 1 search/s, wrong-way, arrival, and Kisumu per-frame cost.


func test_minimap_turns_with_car_and_compass_north() -> void:
	var d: float = 200.0
	var rad: float = 200.0
	var car_xz := Vector2(100.0, 100.0)
	var car_dot := Vector2(d * 0.5, d * 0.5 * (1.0 + GuidanceHud.CAR_CENTER_DROP))

	# Facing North (0, -1): North is UP, East is RIGHT.
	var p_n: Vector2 = GuidanceHud.world_to_minimap(car_xz + Vector2(0.0, -50.0), car_xz, Vector2(0.0, -1.0), d, rad)
	var p_e: Vector2 = GuidanceHud.world_to_minimap(car_xz + Vector2(50.0, 0.0), car_xz, Vector2(0.0, -1.0), d, rad)
	check(p_n.x == car_dot.x and p_n.y < car_dot.y, "facing N: point ahead is UP")
	check(p_e.x > car_dot.x and absf(p_e.y - car_dot.y) < 0.01, "facing N: east is RIGHT")
	check(GuidanceHud.north_screen_dir(Vector2(0.0, -1.0)).distance_to(Vector2(0.0, -1.0)) < 0.001, "N badge UP")

	# Facing East (1, 0): East is UP, South is RIGHT, North is LEFT.
	var p_east_ahead: Vector2 = GuidanceHud.world_to_minimap(car_xz + Vector2(50.0, 0.0), car_xz, Vector2(1.0, 0.0), d, rad)
	var p_south_right: Vector2 = GuidanceHud.world_to_minimap(car_xz + Vector2(0.0, 50.0), car_xz, Vector2(1.0, 0.0), d, rad)
	check(absf(p_east_ahead.x - car_dot.x) < 0.01 and p_east_ahead.y < car_dot.y, "facing E: east is UP")
	check(p_south_right.x > car_dot.x and absf(p_south_right.y - car_dot.y) < 0.01, "facing E: south is RIGHT")
	check(GuidanceHud.north_screen_dir(Vector2(1.0, 0.0)).distance_to(Vector2(-1.0, 0.0)) < 0.001, "N badge LEFT when facing E")

	# Facing South (0, 1): North badge is DOWN.
	check(GuidanceHud.north_screen_dir(Vector2(0.0, 1.0)).distance_to(Vector2(0.0, 1.0)) < 0.001, "N badge DOWN when facing S")
	# Facing West (-1, 0): North badge is RIGHT.
	check(GuidanceHud.north_screen_dir(Vector2(-1.0, 0.0)).distance_to(Vector2(1.0, 0.0)) < 0.001, "N badge RIGHT when facing W")


func test_leaving_route_reroutes_within_2s_and_never_more_than_once_a_second() -> void:
	var city := CityMap.new(&"kisumu")
	tree.root.add_child(city)
	var net := RoadNet.new()
	net.build(city.roads(), city.height_at)
	var guidance := RouteGuidance.new(net)

	var open: Array[RoadNet.Lane] = []
	for lane: RoadNet.Lane in net.lanes:
		if lane.node < 0 and not lane.closed and lane.length > 60.0:
			open.append(lane)
	var a: RoadNet.Lane = open[0]
	var b: RoadNet.Lane = open[open.size() - 1]
	var ok: bool = guidance.set_destination_at(b.point(b.length * 0.5), a.point(a.length * 0.5), a.heading(a.length * 0.5), 0.0)
	if not ok:
		for candidate: RoadNet.Lane in open:
			if candidate != a and guidance.set_destination_at(candidate.point(candidate.length * 0.5), a.point(a.length * 0.5), a.heading(a.length * 0.5), 0.0):
				b = candidate
				ok = true
				break
	check(ok and guidance.has_route(), "initial Kisumu route created")
	if not ok:
		city.free()
		return

	# Drive 45 m perpendicular off the starting point and tick at 60 Hz for 2.0 s.
	var start_p: Vector3 = a.point(a.length * 0.5)
	var fwd: Vector3 = a.heading(a.length * 0.5)
	var side: Vector3 = Vector3(-fwd.z, 0.0, fwd.x).normalized()
	var off_pos: Vector3 = start_p + side * 45.0
	var t: float = 0.0
	var rerouted_at: float = -1.0
	for frame: int in 120:
		t += 1.0 / 60.0
		guidance.update(off_pos, fwd, t)
		if guidance.reroute_count >= 1 and rerouted_at < 0.0:
			rerouted_at = t
	check(guidance.reroute_count >= 1, "leaving route triggers a new route")
	check(rerouted_at > 0.0 and rerouted_at <= 2.0, "reroute happened within 2 s (%.2f s)" % rerouted_at)
	check(guidance.reroute_count <= 2, "at most 1 automatic search per second in 2 s (got %d)" % guidance.reroute_count)

	# Force a permanently off-route position and verify EVERY pair of automatic reroutes is >= 1.0 s apart.
	var base_count: int = guidance.reroute_count
	var reroute_times: Array[float] = []
	var prev_rc: int = guidance.reroute_count
	var far_off: Vector3 = Vector3(start_p.x + 80.0, 0.0, start_p.z + 80.0)
	for frame: int in 192: # 3.2 s at 60 Hz
		t += 1.0 / 60.0
		guidance.update(far_off, fwd, t)
		if guidance.reroute_count > prev_rc:
			reroute_times.append(t)
			prev_rc = guidance.reroute_count
	var extra: int = guidance.reroute_count - base_count
	check(extra <= 4, "rate limit kept automatic reroutes <= 4 fenceposts in 3.2 s (got %d)" % extra)
	for i: int in range(1, reroute_times.size()):
		var gap: float = reroute_times[i] - reroute_times[i - 1]
		check(gap >= 0.99, "consecutive reroutes spaced >= 1.0 s apart (gap=%.3f s)" % gap)
	city.free()


func test_wrong_way_arrival_and_hud_turn_card() -> void:
	var net := RoadNet.new()
	net.build([{"kind": "trunk", "points": [[0, 0], [500, 0]]}], func(_p: Vector3) -> float: return 0.0)
	var guidance := RouteGuidance.new(net)
	var hud := GuidanceHud.new()
	hud.setup(500.0, false, guidance)
	tree.root.add_child(hud)
	await tree.process_frame

	hud.update_view(Vector3(30, 0, 2.2), Vector3.RIGHT, guidance, 0.0)
	check(not hud.turn_card.visible, "turn card hidden with no active route")

	var ok: bool = guidance.set_destination_at(Vector3(420, 0, 2.2), Vector3(30, 0, 2.2), Vector3.RIGHT, 0.0)
	check(ok, "straight route created")
	hud.update_view(Vector3(30, 0, 2.2), Vector3.RIGHT, guidance, 0.1)
	check(hud.turn_card.visible, "turn card visible with route")
	check(not hud.turn_distance_label.text.is_empty(), "distance to next turn shown")
	check(not hud.eta_label.text.is_empty(), "distance and time left shown")

	# Face backwards along the route.
	guidance.update(Vector3(60, 0, 2.2), Vector3.LEFT, 0.2)
	check(guidance.progress != null and guidance.progress.wrong_way, "wrong way detected")
	hud.update_view(Vector3(60, 0, 2.2), Vector3.LEFT, guidance, 0.2)
	check(hud.turn_distance_label.text == MapText.t(&"status_wrong_way"), "HUD asks driver to turn round")

	# Arrive at destination.
	guidance.update(Vector3(418, 0, 2.2), Vector3.RIGHT, 1.0)
	check(guidance.status == &"arrived" and not guidance.has_destination, "arrived clears route")
	hud.update_view(Vector3(418, 0, 2.2), Vector3.RIGHT, guidance, 1.0)
	check(hud.turn_card.visible and hud.turn_distance_label.text == MapText.t(&"status_arrived"), "HUD shows Arrived")

	hud.free()


func test_guidance_cost_under_0_2_ms_in_kisumu() -> void:
	var city := CityMap.new(&"kisumu")
	tree.root.add_child(city)
	var net := RoadNet.new()
	net.build(city.roads(), city.height_at)
	var guidance := RouteGuidance.new(net)

	# Find a long route across Kisumu (>= 600 m).
	var open: Array[RoadNet.Lane] = []
	for lane: RoadNet.Lane in net.lanes:
		if lane.node < 0 and not lane.closed and lane.length > 20.0:
			open.append(lane)
	var chosen: bool = false
	for i: int in 40:
		var a: RoadNet.Lane = open[i]
		var b: RoadNet.Lane = open[open.size() - 1 - i]
		if a.point(0.0).distance_to(b.point(0.0)) < 500.0:
			continue
		if guidance.set_destination_at(b.point(b.length * 0.5), a.point(a.length * 0.5), a.heading(a.length * 0.5), 0.0):
			if guidance.route.length >= 600.0:
				chosen = true
				break
	check(chosen, "found a long Kisumu route (>= 600 m)")
	if not chosen:
		city.free()
		return

	var route: Route = guidance.route
	var samples: int = 500
	var total_usec: int = 0
	var t: float = 0.0
	for k: int in samples:
		var d: float = (float(k) / float(samples)) * (route.length - 40.0)
		var pos: Vector3 = route.point_at(d)
		var fwd: Vector3 = route.heading_at(d)
		t += 1.0 / 60.0
		var t0: int = Time.get_ticks_usec()
		guidance.update(pos, fwd, t)
		total_usec += Time.get_ticks_usec() - t0

	var avg_ms: float = (float(total_usec) / float(samples)) / 1000.0
	print("     Kisumu guidance update avg: %.4f ms/frame over %d frames (route=%.0f m, %d pts)" % [avg_ms, samples, route.length, route.points.size()])
	check(avg_ms < 0.2, "guidance average cost under 0.2 ms/frame (got %.4f ms)" % avg_ms)
	city.free()


func test_the_small_map_looks_only_at_the_route_close_by() -> void:
	var route := Route.new()
	for n: int in 4000:
		route.points.append(Vector3(sin(n * 0.01) * 300.0, 0.0, n * 3.0))
	var overlay := GuidanceHud.MinimapOverlay.new(null)
	var at := Vector2(0.0, 6000.0)
	var parts: Array[Vector2i] = overlay.near_parts(route, at, 300.0)
	var looked: Dictionary = {}
	for part: Vector2i in parts:
		for n: int in range(part.x, part.y + 1):
			looked[n] = true
	check(looked.size() < 500, "%d points looked at" % looked.size())
	for n: int in route.points.size():
		if Vector2(route.points[n].x, route.points[n].z).distance_to(at) < 300.0:
			check(looked.has(n), "point %d is close and not drawn" % n)
	overlay.free()


## The line on the round map runs where the route does, and never over the rim.
func test_the_small_map_cuts_the_route_at_its_rim() -> void:
	var route := Route.new()
	for n: int in 2000:
		route.points.append(Vector3(sin(n * 0.01) * 300.0, 0.0, n * 3.0))
	var overlay := GuidanceHud.MinimapOverlay.new(null)
	var at := Vector2(-150.0, 3000.0)
	var forward := Vector2(0.6, 0.8)
	var lines: Array[PackedVector2Array] = overlay.lines_inside(route, at, forward, 200.0, 300.0, 95.0)
	check(lines.size() >= 1, "no line")
	for line: PackedVector2Array in lines:
		for p: Vector2 in line:
			check(p.distance_to(Vector2(100.0, 100.0)) < 95.2, "%s is over the rim" % p)
	var inside: int = 0
	for point: Vector3 in route.points:
		var there: Vector2 = GuidanceHud.world_to_minimap(Vector2(point.x, point.z), at, forward, 200.0, 300.0)
		if there.distance_to(Vector2(100.0, 100.0)) < 90.0:
			inside += 1
			var off: float = INF
			for line: PackedVector2Array in lines:
				for i: int in line.size() - 1:
					off = minf(off, Geometry2D.get_closest_point_to_segment(there, line[i], line[i + 1]).distance_to(there))
			check(off < 0.5, "a point at %s is %.1f from the line" % [there, off])
	check(inside > 50, "only %d points looked at" % inside)
	overlay.free()
