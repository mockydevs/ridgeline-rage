extends TestCase
## Every place in world/places passes the same checks. One map of each is shared by all tests.

const BYTES: int = 8_000_000
const APPROVED: Array[StringName] = [&"hells_gate", &"nairobi_park"] ## judged by its pictures, so on the start screen
## Flat survey posts read straight from the SRTM tile, not through the bake (x, metres above sea level, z).
const SURVEY: Dictionary = {
	&"hells_gate": [
		Vector3(235.1, 1982, -1506.6), Vector3(-1929.4, 2012, -1291.6), Vector3(-1713.0, 1953, -861.6),
		Vector3(-1713.0, 1961, -646.6), Vector3(-1929.4, 1970, -431.6), Vector3(1533.9, 2017, -431.6),
		Vector3(-1496.5, 1958, -1.6), Vector3(-197.8, 1738, 858.4),
	],
	&"nairobi_park": [
		Vector3(-535.2, 1659, -1640.8), Vector3(-1184.5, 1653, -903.4), Vector3(-71.4, 1650, -811.2),
		Vector3(670.8, 1648, -258.2), Vector3(-1648.4, 1651, 387.0), Vector3(-164.1, 1641, 479.2),
		Vector3(763.5, 1632, 755.7), Vector3(-999.0, 1638, 1216.6),
	],
}
const CENTRES: Dictionary = {&"hells_gate": Vector2(-0.92307, 36.32011), &"nairobi_park": Vector2(-1.35983, 36.84147)} ## latitude, longitude
## Somewhere the ground beside the trail must stand as a cliff: metres of climb within 330 m.
const WALLS: Dictionary = {&"hells_gate": [[&"narrows", 110.0], [&"red_walls", 140.0]]}

static var shared: Dictionary = {}


func _places() -> Array[StringName]:
	var result: Array[StringName] = []
	for folder: String in DirAccess.get_directories_at(RegionMap.PLACES):
		result.append(StringName(folder))
	check(result.size() >= 1, "there are places")
	return result


func _map(id: StringName) -> RegionMap:
	if not is_instance_valid(shared.get(id)):
		var map := RegionMap.new(id)
		var start: int = Time.get_ticks_msec()
		tree.root.add_child(map)
		share(map)
		shared[id] = map
		print("     %s load: %d ms" % [id, Time.get_ticks_msec() - start])
		map.finish_collision()
		await physics_steps(2)
	return shared[id]


func _ray(map: RegionMap, x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 4000.0, z), Vector3(x, -500.0, z), 1)
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	for attempt: int in 8:
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return NAN
		if map.get_node("Ground").is_ancestor_of(hit["collider"]):
			return (hit["position"] as Vector3).y
		var exclude: Array[RID] = query.exclude
		exclude.append(hit["rid"])
		query.exclude = exclude
	return NAN


func test_catalog_offers_only_approved_places() -> void:
	for id: StringName in _places():
		var entry: MapCatalog.Info = MapCatalog.info(id)
		check(entry != null, "%s is in the catalog" % id)
		check(entry.listed == APPROVED.has(id) and MapCatalog.all().has(entry) == entry.listed, "%s: offered though not approved, or the other way round" % id)
	check(MapCatalog.all().size() == 2 + APPROVED.size(), "the menu has Mai Mahiu, the approved places and the test park")


func test_heights_follow_the_survey() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var zero: float = JSON.parse_string(FileAccess.get_file_as_string(RegionMap.PLACES.path_join(id).path_join("place.json")))["zero"]
		check(SURVEY.has(id), "%s has survey posts to compare with" % id)
		var total: float = 0.0
		for post: Vector3 in SURVEY[id]:
			var height: float = map.height_at(Vector3(post.x, 0.0, post.z)) + zero
			total += absf(height - post.y)
			check_near(height, post.y, 7.0, "%s at %.0f, %.0f" % [id, post.x, post.z])
		check(total / SURVEY[id].size() < 3.0, "%s: mean difference %.2f m" % [id, total / SURVEY[id].size()])


func test_place_knows_where_it_is_in_kenya() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var centre: Vector2 = CENTRES[id]
		# A degree on the ground near the equator, from tables.
		var plain := Vector2((centre.y - 37.0) * 111320.0, -centre.x * 110574.0)
		check(map.offset().distance_to(plain) < plain.length() * 0.01, "%s: %s against %s" % [id, map.offset(), plain])
		var extent: Vector2 = map.extent()
		check(int(extent.x) % 1024 == 0 and int(extent.y) % 1024 == 0, "%s measures whole regions" % id)


func test_collision_matches_queries() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var rng := RandomNumberGenerator.new()
		rng.seed = 21
		var worst_trail: float = 0.0
		var lines: Array[Curve3D] = map.shortcuts()
		lines.append(map.trail())
		for line: Curve3D in lines:
			for n: int in 400:
				var frame: Transform3D = line.sample_baked_with_rotation(rng.randf() * line.get_baked_length())
				var at: Vector3 = frame.origin + frame.basis.x * rng.randf_range(-1.2, 1.2)
				var hit: float = _ray(map, at.x, at.z)
				check(not is_nan(hit), "%s: ray hits at %.1f, %.1f" % [id, at.x, at.z])
				worst_trail = maxf(worst_trail, absf(hit - map.height_at(at)))
		check(worst_trail < 0.02, "%s: worst difference on the trails %.4f m" % [id, worst_trail])
		var worst: float = 0.0
		var reach: Vector2 = map.extent() * 0.5 - Vector2(4.0, 4.0)
		for n: int in 600:
			var at := Vector3(rng.randf_range(-reach.x, reach.x), 0.0, rng.randf_range(-reach.y, reach.y))
			var hit: float = _ray(map, at.x, at.z)
			check(not is_nan(hit), "%s: ray hits at %s" % [id, at])
			worst = maxf(worst, absf(hit - map.height_at(at)))
		check(worst < 0.05, "%s: worst difference anywhere %.4f m" % [id, worst])


func test_trail_can_be_ridden() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var trail: Curve3D = map.trail()
		var length: float = trail.get_baked_length()
		check_between(length, 3000.0, 9000.0, "%s: trail length" % id)
		var reach: Vector2 = map.extent() * 0.5
		for s: int in range(0, int(length) - 10, 5):
			var a: Vector3 = trail.sample_baked(s)
			var b: Vector3 = trail.sample_baked(s + 10.0)
			check(absf(a.x) < reach.x - 30.0 and absf(a.z) < reach.y - 30.0, "%s: inside at %d m" % [id, s])
			check(absf(a.y - map.height_at(a)) < 0.25, "%s: on the ground at %d m (%.2f)" % [id, s, a.y - map.height_at(a)])
			var slope: float = (b.y - a.y) / Vector2(b.x - a.x, b.z - a.z).length()
			check(absf(slope) < 0.36, "%s: slope %.2f at %d m" % [id, slope, s])
			var side: Vector3 = (b - a).cross(Vector3.UP).normalized() * 1.2
			var tilt: float = absf(map.height_at(a + side) - map.height_at(a - side)) / 2.4
			check(tilt < 0.3, "%s: tilts %.2f across at %d m" % [id, tilt, s])


func test_zones_are_in_order_and_the_finish_is_at_the_end() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var before: float = -1.0
		for zone: StringName in map.zones():
			var at: Vector3 = map.zone_center(zone)
			check_near(at.y, map.height_at(at), 0.02, "%s: %s on the ground" % [id, zone])
			var along: float = map.trail_progress(at)
			check(along > before, "%s: %s after the one before it" % [id, zone])
			before = along
		check(map.zones()[-1] == &"finish", "%s: finish is last" % id)
		check_between(map.trail().get_baked_length() - before, 15.0, 60.0, "%s: finish near the end" % id)
		var spawn: Transform3D = map.spawn_transform()
		check(map.trail_progress(spawn.origin) < 20.0, "%s: starts at the start" % id)
		check(spawn.basis.y.dot(Vector3.UP) > 0.999, "%s: upright" % id)


func test_walls_stand_beside_the_trail() -> void:
	for id: StringName in WALLS:
		var map: RegionMap = await _map(id)
		for wall: Array in WALLS[id]:
			var at: Vector3 = map.zone_center(wall[0])
			var climb: float = 0.0
			var steepest: float = 0.0
			for n: int in 72:
				var way := Vector3(cos(n * TAU / 72.0), 0.0, sin(n * TAU / 72.0))
				var last: float = at.y
				for d: int in range(4, 332, 4):
					var y: float = map.height_at(at + way * d)
					climb = maxf(climb, y - at.y)
					steepest = maxf(steepest, (y - last) / 4.0)
					last = y
			check(climb > wall[1], "%s, %s: wall of %.0f m" % [id, wall[0], climb])
			check(steepest > tan(deg_to_rad(65.0)), "%s, %s: face of %.0f degrees" % [id, wall[0], rad_to_deg(atan(steepest))])


## The textures have their colour already: a strong tint is what made the first maps look painted.
func test_tint_stays_near_white() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var tint: PackedByteArray = map._picture("tint.bin", false).get_data()
		var low: int = 255
		for i: int in tint.size():
			if i % 4 != 3:
				low = mini(low, tint[i])
		check(low >= int(0.8 * 255.0), "%s: darkest tint %.2f" % [id, low / 255.0])


func test_small_enough_to_ship() -> void:
	for id: StringName in _places():
		var folder: String = RegionMap.PLACES.path_join(id).path_join("map_data")
		var total: int = 0
		for file: String in DirAccess.get_files_at(folder):
			total += FileAccess.get_file_as_bytes(folder.path_join(file)).size()
		check_between(total, 1_000_000, BYTES, "%s: bytes of map data" % id)


## A road may end up apart from the rest only when it leaves the place, where it goes on.
func test_cars_can_get_about() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var net := RoadNet.new()
		net.build(map.roads(), map.height_at)
		check(net.lanes.size() > 2, "%s: %d lanes" % [id, net.lanes.size()])
		var into: Array[PackedInt32Array] = []
		into.resize(net.lanes.size())
		for lane: RoadNet.Lane in net.lanes:
			for next: int in lane.next:
				into[next].append(lane.id)
		var best: Dictionary = {}
		for lane: RoadNet.Lane in net.lanes:
			if best.has(lane.id):
				continue
			var reached: Dictionary = {lane.id: true}
			var open: PackedInt32Array = [lane.id]
			while not open.is_empty():
				var from: int = open[-1]
				open.remove_at(open.size() - 1)
				for back: int in into[from]:
					if not reached.has(back):
						reached[back] = true
						open.append(back)
			if reached.size() > best.size():
				best = reached
		var reach: Vector2 = map.extent() * 0.5 - Vector2(12.0, 12.0)
		var apart: int = 0
		for lane: RoadNet.Lane in net.lanes:
			if best.has(lane.id) or lane.node >= 0:
				continue
			apart += 1
			var leaves: bool = false
			for end: Vector3 in [lane.points[0], lane.points[-1]]:
				leaves = leaves or absf(end.x) > reach.x or absf(end.z) > reach.y
			check(leaves, "%s: road at %s goes nowhere" % [id, lane.points[0].round()])
		print("     %s: %d lanes, %d of them on roads joined only outside" % [id, net.lanes.size(), apart])


func test_surfaces() -> void:
	for id: StringName in _places():
		var map: RegionMap = await _map(id)
		var trail: Curve3D = map.trail()
		var loose: int = 0
		for s: int in range(20, int(trail.get_baked_length()) - 20, 25):
			var at: Vector3 = trail.sample_baked(s)
			check(map.bush_cover(at) == 0.0, "%s: no bush on the trail at %d m" % [id, s])
			if map.surface_at(at).id in [&"loose_dirt", &"gravel", &"hardpack", &"dry_murram"]:
				loose += 1
		check(loose > trail.get_baked_length() / 25.0 * 0.9, "%s: the trail is earth" % id)
		for road: Dictionary in map.roads():
			if road["kind"] == "tertiary":
				var middle: Array = road["points"][road["points"].size() >> 1]
				check(map.surface_at(Vector3(middle[0], 0.0, middle[1])).id == &"tarmac", "%s: paved road" % id)


## Dams hold their water: the ground lies under it inside the shore and over it all round.
func test_water_stays_in_the_dams() -> void:
	var map: RegionMap = await _map(&"nairobi_park")
	check(map.ponds().size() == 3, "three dams")
	for pond: Dictionary in map.ponds():
		var ring: PackedVector2Array = pond["ring"]
		var inner: Array[PackedVector2Array] = Geometry2D.offset_polygon(ring, -5.0)
		check(not inner.is_empty(), "some of it is deep")
		for point: Vector2 in inner[0]:
			check(map.height_at(Vector3(point.x, 0.0, point.y)) < pond["level"], "wet inside the shore")
		var dry: int = 0
		var outer: PackedVector2Array = Geometry2D.offset_polygon(ring, 6.0)[0]
		for point: Vector2 in outer:
			dry += 1 if map.height_at(Vector3(point.x, 0.0, point.y)) > pond["level"] else 0
		check(dry >= outer.size() * 0.98, "%d of %d posts round it are dry" % [dry, outer.size()])
