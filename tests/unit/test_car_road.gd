extends TestCase
## The computer driver takes each car along the real escarpment road of Mai Mahiu, hairpins and all.

const LENGTH: float = 1500.0
## The map's roads: the tertiary one climbs the wall, the only tarmac here with hairpins.
const ROAD_KIND: String = "tertiary"

static var map: MaiMahiu
static var lane: PackedVector3Array = []


func _load_map() -> void:
	if is_instance_valid(map):
		return
	map = MaiMahiu.new()
	tree.root.add_child(map)
	share(map)
	map.finish_collision()
	await physics_steps(2)
	lane = _lane_with_hairpins()


## A stretch of one lane of the road, chosen to hold its tightest bends.
func _lane_with_hairpins() -> PackedVector3Array:
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MaiMahiu.DATA_DIR.path_join("map.json")))
	var road: Dictionary = {}
	for entry: Dictionary in info["roads"]:
		if entry["kind"] == ROAD_KIND and entry["points"].size() > road.get("points", []).size():
			road = entry
	var net := RoadNet.new()
	net.build([road], map.height_at)
	var whole: RoadNet.Lane = net.lanes[0]
	var count: int = roundi(LENGTH / whole.step)
	var best_from: int = 0
	var best: int = -1
	for from: int in range(20, whole.points.size() - count - 20, 10):
		var tight: int = 0
		for i: int in range(from, from + count):
			tight += int(whole.radius[i] < 25.0)
		if tight > best:
			best = tight
			best_from = from
	return whole.points.slice(best_from, best_from + count + 1)


func test_follows_the_highway_in_its_lane() -> void:
	await _load_map()
	var tightest: float = INF
	for i: int in range(3, lane.size() - 3):
		var a := Vector2(lane[i - 3].x, lane[i - 3].z)
		var b := Vector2(lane[i].x, lane[i].z)
		var c := Vector2(lane[i + 3].x, lane[i + 3].z)
		var area: float = absf((b - a).cross(c - a))
		if area > 0.001:
			tightest = minf(tightest, (b - a).length() * (c - a).length() * (c - b).length() / (2.0 * area))
	check(tightest < 20.0, "no hairpin on the stretch: tightest %.0f m" % tightest)
	for id: StringName in CarSpec.IDS:
		var car := Car.new()
		car.setup(CarSpec.of(id))
		car.ground = map
		tree.root.add_child(car)
		var way: Vector3 = (lane[4] - lane[0]) * Vector3(1.0, 0.0, 1.0)
		car.place(Transform3D(Basis.looking_at(way.normalized()), lane[0]))
		var follower := CarFollower.new(lane, 20.0)
		var widest: float = 0.0
		var sunk: float = 0.0
		var deepest: float = 0.0
		var least_up: float = 1.0
		var cost: PackedInt32Array = []
		var quickest_yard: float = INF
		var steps: int = 0
		var tarmac: int = 0
		var rays := PhysicsRayQueryParameters3D.new()
		while not follower.done() and steps < 300 * 120:
			car.input = follower.drive(car)
			await tree.physics_frame
			steps += 1
			cost.append(car.last_step_usec)
			if steps % 10 == 0:
				quickest_yard = minf(quickest_yard, yard())
			if steps > 120:
				widest = maxf(widest, absf(follower.offset))
			least_up = minf(least_up, car.global_basis.y.y)
			tarmac += int(car.wheels[Car.FL].surface_id == &"tarmac")
			for wheel: WheelProbe in car.wheels:
				deepest = maxf(deepest, wheel.compression - wheel.travel)
				# The underside of the tyre against the ground below its hub.
				var hub: Vector3 = car.global_transform * (wheel.hub + Vector3.UP * minf(wheel.compression, wheel.travel))
				sunk = maxf(sunk, map.height_at(hub) - (hub.y - wheel.radius))
		var time: float = steps / 120.0
		var pace: float = LENGTH / time * 3.6
		print("     %s: %.0f m in %.0f s (%.0f km/h), widest %.2f m from the lane middle, tyre %.3f m into the ground, %.3f m past full travel, tightest bend %.0f m, tarmac %.0f%%" % [
				id, LENGTH, time, pace, widest, sunk, deepest, tightest, 100.0 * tarmac / steps])
		cost.sort()
		# The other programs on the machine only ever add to a step's time: the quicker steps say what it costs.
		var usual: float = cost[cost.size() / 2]
		var quick: float = cost[cost.size() / 10]
		print("     %s physics cost per step: median %.3f ms, quickest tenth %.3f ms" % [id, usual / 1000.0, quick / 1000.0])
		check(follower.done(), "%s got only to point %d of %d" % [id, follower.index, lane.size()])
		check(pace > 35.0, "%s averaged %.0f km/h" % [id, pace])
		check(widest < 0.5, "%s strayed %.2f m from the middle of its lane" % [id, widest])
		check(least_up > 0.8, "%s came up to %.0f degrees" % [id, rad_to_deg(acos(least_up))])
		# Flat rays against triangles: a few centimetres on a camber are no wheel through the road.
		check(sunk < 0.06 and deepest < 0.02, "%s: wheel %.3f m into the ground, %.3f m past travel" % [id, sunk, deepest])
		# Only players drive these; traffic has its own simple cars. The bike it replaces may cost 400.
		check(quick < 250.0 * slower(quickest_yard), "%s costs %.0f us a step" % [id, quick])
		car.free()
