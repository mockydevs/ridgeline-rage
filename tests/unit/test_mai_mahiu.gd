extends TestCase
## The Mai Mahiu map: behaviour a wrong build would fail. One map is shared by every test.

const SEA_LEVEL_OF_Y0: float = 1750.0
## Posts read straight from the SRTM tile (x, metres above sea level, z), well away from the trail.
const SRTM: Array[Vector3] = [
	Vector3(-1707.3, 2050, -1695.0), Vector3(-810.7, 2118, -1510.7), Vector3(-6.8, 2189, -1203.5),
	Vector3(1693.7, 2412, -589.2), Vector3(-903.4, 2022, 885.1), Vector3(302.4, 2206, 1100.1),
	Vector3(1013.5, 2264, 792.9), Vector3(-1212.6, 2047, -589.2), Vector3(-192.3, 2094, 1499.4),
]

static var shared: MaiMahiu


func after_file() -> void:
	if is_instance_valid(shared):
		shared.free()


func _map() -> MaiMahiu:
	if not is_instance_valid(shared):
		shared = MaiMahiu.new()
		var start: int = Time.get_ticks_msec()
		tree.root.add_child(shared)
		print("     Mai Mahiu load: %d ms" % (Time.get_ticks_msec() - start))
		shared.finish_collision()
		await physics_steps(2)
	return shared


## Height of the first thing on the ground layer that belongs to the ground itself, or NAN.
func _ray(map: MaiMahiu, x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 900.0, z), Vector3(x, -100.0, z), 1)
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	for attempt: int in 8:
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			return NAN
		if map.get_node("Ground").is_ancestor_of(hit["collider"]):
			return (hit["position"] as Vector3).y
		# A boulder or the guard rail: look underneath it.
		var exclude: Array[RID] = query.exclude
		exclude.append(hit["rid"])
		query.exclude = exclude
	return NAN


func test_heights_follow_srtm() -> void:
	var map: MaiMahiu = await _map()
	var total: float = 0.0
	for post: Vector3 in SRTM:
		var height: float = map.height_at(Vector3(post.x, 0.0, post.z)) + SEA_LEVEL_OF_Y0
		total += absf(height - post.y)
		check_near(height, post.y, 6.0, "ground at %.0f, %.0f" % [post.x, post.z])
	check(total / SRTM.size() < 3.0, "mean difference from SRTM %.2f m" % (total / SRTM.size()))


func test_collision_matches_queries() -> void:
	var map: MaiMahiu = await _map()
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var worst_trail: float = 0.0
	var lines: Array[Curve3D] = map.shortcuts()
	lines.append(map.trail())
	for line: Curve3D in lines:
		for n: int in 400:
			var offset: float = rng.randf() * line.get_baked_length()
			var frame: Transform3D = line.sample_baked_with_rotation(offset)
			var at: Vector3 = frame.origin + frame.basis.x * rng.randf_range(-1.2, 1.2)
			var hit: float = _ray(map, at.x, at.z)
			check(not is_nan(hit), "ray hits at %.1f, %.1f" % [at.x, at.z])
			worst_trail = maxf(worst_trail, absf(hit - map.height_at(at)))
	check(worst_trail < 0.02, "worst difference on the trails %.4f m" % worst_trail)
	var worst: float = 0.0
	var worst_normal: float = 1.0
	for n: int in 600:
		var x: float = rng.randf_range(-1999.0, 1999.0)
		var z: float = rng.randf_range(-1999.0, 1999.0)
		var hit: float = _ray(map, x, z)
		check(not is_nan(hit), "ray hits at %.1f, %.1f" % [x, z])
		worst = maxf(worst, absf(hit - map.height_at(Vector3(x, 0.0, z))))
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, hit + 0.5, z), Vector3(x, hit - 0.5, z), 1)
		var found: Dictionary = map.get_world_3d().direct_space_state.intersect_ray(query)
		if not found.is_empty() and map.get_node("Ground").is_ancestor_of(found["collider"]):
			# Away from the edges of the triangles, where either side would be right.
			var fx: float = fposmod(x, 1.0)
			var fz: float = fposmod(z, 1.0)
			if minf(minf(fx, 1.0 - fx), minf(fz, 1.0 - fz)) > 0.05 and absf(fx - fz) > 0.05:
				worst_normal = minf(worst_normal, (found["normal"] as Vector3).dot(map.normal_at(Vector3(x, 0.0, z))))
	check(worst < 0.05, "worst difference anywhere %.4f m" % worst)
	check(worst_normal > 0.995, "queried normals are those of the collision, worst dot %.4f" % worst_normal)


func test_drawn_terrain_matches_queries() -> void:
	var map: MaiMahiu = await _map()
	var terrain: Terrain3D = map.get_node("Terrain")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst: float = 0.0
	var points: PackedVector3Array = map.trail().get_baked_points()
	for n: int in 500:
		var point: Vector3 = points[rng.randi_range(0, points.size() - 1)] if n < 250 \
				else Vector3(rng.randf_range(-1999.0, 1999.0), 0.0, rng.randf_range(-1999.0, 1999.0))
		var post := Vector3(roundf(point.x), 0.0, roundf(point.z))
		worst = maxf(worst, absf(terrain.data.get_height(post) - map.height_at(post)))
	check(worst < 0.01, "worst difference between drawn posts and queries %.4f m" % worst)


func test_no_hole_or_step_where_tiles_meet() -> void:
	var map: MaiMahiu = await _map()
	var worst: float = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	# Collision tiles start every 255 m from the corner and are 256 m wide, exact blocks meet every
	# 64 m and terrain regions every 1024 m: rays go straight down every such edge.
	var edges: Array[int] = []
	edges.assign(range(-1984, 1985, 64))
	for tile: int in 16:
		edges.append(-2048 + tile * 255)
		edges.append(-2048 + tile * 255 + 256)
	for edge: int in edges:
		if absi(edge) > 2000:
			continue
		for n: int in 5:
			var along: float = rng.randf_range(-1999.0, 1999.0)
			for across_x: bool in [true, false]:
				var a := Vector3(edge - 0.02, 0.0, along) if across_x else Vector3(along, 0.0, edge - 0.02)
				var b := Vector3(edge + 0.02, 0.0, along) if across_x else Vector3(along, 0.0, edge + 0.02)
				var on := Vector3(edge, 0.0, along) if across_x else Vector3(along, 0.0, edge)
				var hit: float = _ray(map, on.x, on.z)
				check(not is_nan(hit), "no hole at %.1f, %.1f" % [on.x, on.z])
				worst = maxf(worst, absf(_ray(map, a.x, a.z) - _ray(map, b.x, b.z)))
	# The steepest rock rises about 3 m in a metre, so 4 cm across it is at most 12 cm.
	check(worst < 0.2, "largest step across an edge %.3f m" % worst)


func test_trail_shape() -> void:
	var map: MaiMahiu = await _map()
	var trail: Curve3D = map.trail()
	var length: float = trail.get_baked_length()
	check_between(length, 4000.0, 5000.0, "trail length")
	check(trail.sample_baked(0.0).y - trail.sample_baked(length).y > 400.0, "drops from the rim to the valley")
	var steepest_climb: float = 0.0
	var steepest: float = 0.0
	var off_ground: float = 0.0
	var narrowest: float = INF
	var widest: float = 0.0
	var s: float = 0.0
	while s < length - 20.0:
		var here: Vector3 = trail.sample_baked(s)
		var on: Vector3 = trail.sample_baked(s + 20.0)
		var run: float = Vector2(on.x - here.x, on.z - here.z).length()
		var rise: float = map.height_at(on) - map.height_at(here)
		steepest_climb = maxf(steepest_climb, rad_to_deg(atan(rise / run)))
		steepest = maxf(steepest, rad_to_deg(atan(absf(rise) / run)))
		off_ground = maxf(off_ground, absf(here.y - map.height_at(here)))
		var width: float = map.trail_half_width(s) * 2.0
		narrowest = minf(narrowest, width)
		widest = maxf(widest, width)
		check(map.surface_at(here).id in [&"hardpack", &"gravel", &"loose_dirt", &"dry_rock", &"tarmac",
				&"dry_murram"], "a riding surface at %.0f m" % s)
		s += 5.0
	# The trail does not cross or circle back on itself.
	var points: PackedVector2Array = []
	s = 0.0
	while s < length:
		var p: Vector3 = trail.sample_baked(s)
		points.append(Vector2(p.x, p.z))
		s += 3.0
	var closest: float = INF
	for i: int in points.size():
		for j: int in range(i + 14, points.size()):
			closest = minf(closest, points[i].distance_to(points[j]))
	check(closest > 7.0, "parts of the trail far apart along it are %.1f m apart" % closest)
	check(steepest_climb < 20.0, "steepest sustained climb %.1f deg" % steepest_climb)
	check(steepest < 22.0, "steepest sustained grade either way %.1f deg" % steepest)
	check(off_ground < 0.1, "the curve lies on the ground, worst %.3f m" % off_ground)
	check(narrowest >= 3.0 and widest <= 5.2, "width %.1f to %.1f m" % [narrowest, widest])
	# The bench is really cut: level enough across that a bike is not tipped off it.
	var worst_cross: float = 0.0
	s = 20.0
	while s < length - 20.0:
		var frame: Transform3D = trail.sample_baked_with_rotation(s)
		var left: float = map.height_at(frame.origin - frame.basis.x * 1.2)
		var right: float = map.height_at(frame.origin + frame.basis.x * 1.2)
		worst_cross = maxf(worst_cross, rad_to_deg(atan(absf(right - left) / 2.4)))
		s += 7.0
	check(worst_cross < 15.0, "steepest cross slope %.1f deg" % worst_cross)


func test_trail_keeps_clear_of_buildings() -> void:
	var map: MaiMahiu = await _map()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/mai_mahiu/map_data/map.json"))
	var buildings: Array = info["buildings"]
	check(buildings.size() > 500, "the building list is there, %d" % buildings.size())
	var lines: Array[Curve3D] = map.shortcuts()
	lines.append(map.trail())
	var nearest: float = INF
	for line: Curve3D in lines:
		var points: PackedVector3Array = line.get_baked_points()
		for building: Array in buildings:
			var at := Vector2(building[0], building[1])
			var near: Vector3 = line.get_closest_point(Vector3(at.x, points[0].y, at.y))
			if Vector2(near.x, near.z).distance_to(at) < 150.0:
				for point: Vector3 in points:
					nearest = minf(nearest, Vector2(point.x, point.z).distance_to(at))
	check(nearest >= 60.0, "nearest building is %.0f m from a trail" % nearest)


func test_jumps_and_shortcuts() -> void:
	var map: MaiMahiu = await _map()
	var trail: Curve3D = map.trail()
	var jumps: PackedFloat32Array = map.jumps()
	check(jumps.size() >= 5, "at least five jumps, got %d" % jumps.size())
	for lip: float in jumps:
		# Above the straight line from the run-up to the far side: there is something to leave the ground from.
		var before: float = map.height_at(trail.sample_baked(lip - 9.0))
		var after: float = map.height_at(trail.sample_baked(lip + 15.0))
		var top: float = map.height_at(trail.sample_baked(lip))
		check_between(top - lerpf(before, after, 9.0 / 24.0), 0.35, 1.6, "height of the jump at %.0f m" % lip)
	var lines: Array[Curve3D] = map.shortcuts()
	check(lines.size() >= 2, "two shortcuts")
	for line: Curve3D in lines:
		var length: float = line.get_baked_length()
		var start: Vector3 = line.sample_baked(0.0)
		var finish: Vector3 = line.sample_baked(length)
		var from: float = map.trail_progress(start)
		var to: float = map.trail_progress(finish)
		check(start.distance_to(trail.sample_baked(from)) < 1.5, "leaves from the trail")
		check(finish.distance_to(trail.sample_baked(to)) < 1.5, "rejoins the trail")
		check(length < (to - from) - 80.0, "shorter: %.0f m against %.0f m" % [length, to - from])
		var direct: float = (start.y - finish.y) / length
		var long_way: float = (start.y - finish.y) / (to - from)
		check(direct > long_way, "steeper than the long way round")


func test_progress_and_spawn() -> void:
	var map: MaiMahiu = await _map()
	var trail: Curve3D = map.trail()
	for s: float in [0.0, 700.0, 2500.0, 4700.0]:
		check_near(map.trail_progress(trail.sample_baked(s) + Vector3(0.0, 1.0, 0.0)), s, 3.0, "progress")
	var spawn: Transform3D = map.spawn_transform()
	check(spawn.basis.y.is_equal_approx(Vector3.UP), "spawn is upright")
	check_near(spawn.origin.y, _ray(map, spawn.origin.x, spawn.origin.z), 0.02, "spawn on the ground")
	var s: float = map.trail_progress(spawn.origin)
	check(s < 40.0, "spawn is at the start, %.0f m" % s)
	check(spawn.origin.distance_to(trail.sample_baked(s)) < 0.3, "spawn is on the trail")
	var ahead: Vector3 = (trail.sample_baked(s + 8.0) - trail.sample_baked(s)) * Vector3(1.0, 0.0, 1.0)
	check((-spawn.basis.z).dot(ahead.normalized()) > 0.97, "spawn faces down the trail")


func test_surfaces_and_zones() -> void:
	var map: MaiMahiu = await _map()
	var known: Array[StringName] = Surfaces.ids()
	known.append_array(Surfaces.paved_ids())
	var seen: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for n: int in 6000:
		var id: StringName = map.surface_at(Vector3(rng.randf_range(-2000.0, 2000.0), 0.0,
				rng.randf_range(-2000.0, 2000.0))).id
		seen[id] = true
	for id: StringName in seen:
		check(known.has(id), "surface %s exists" % id)
	for id: StringName in [&"grass", &"dry_rock", &"dry_murram", &"gravel"]:
		check(seen.has(id), "%s is found on the map" % id)
	check(Surfaces.get_surface(&"tarmac").id == &"tarmac", "tarmac exists")
	check(Surfaces.get_surface(&"tarmac").grip > Surfaces.get_surface(&"hardpack").grip, "tarmac grips more")
	check(Surfaces.get_surface(&"tarmac").rolling_resistance
			< Surfaces.get_surface(&"hardpack").rolling_resistance, "tarmac rolls more freely")
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/mai_mahiu/map_data/map.json"))
	var tarmac: int = 0
	var sampled: int = 0
	for road: Dictionary in info["roads"]:
		if road["kind"] != "trunk":
			continue
		for point: Array in road["points"]:
			sampled += 1
			if map.surface_at(Vector3(point[0], 0.0, point[1])).id == &"tarmac":
				tarmac += 1
	check(sampled > 200, "the highway is there, %d points" % sampled)
	check(tarmac >= sampled * 0.99, "tarmac under the highway at %d of %d points" % [tarmac, sampled])
	for zone: StringName in map.zones():
		var centre: Vector3 = map.zone_center(zone)
		check_near(centre.y, _ray(map, centre.x, centre.z), 0.05, "%s centre on the ground" % zone)
	check(map.surface_at(map.zone_center(&"highway")).id == &"tarmac", "highway zone is on tarmac")


func test_bush_cover() -> void:
	var map: MaiMahiu = await _map()
	var lines: Array[Curve3D] = map.shortcuts()
	lines.append(map.trail())
	var on_trail: float = 0.0
	for line: Curve3D in lines:
		var s: float = 0.0
		while s < line.get_baked_length():
			var frame: Transform3D = line.sample_baked_with_rotation(s)
			# The narrowest half width of any trail here is 1.25 m, and 1.5 m beyond the edge is bare.
			for side: float in [-2.7, 0.0, 2.7]:
				on_trail = maxf(on_trail, map.bush_cover(frame.origin + frame.basis.x * side))
			s += 9.0
	check(on_trail == 0.0, "no bush on the trails or beside them, %.2f" % on_trail)
	check(map.bush_cover(map.zone_center(&"highway")) == 0.0, "no bush on the highway")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var total: float = 0.0
	var thick: int = 0
	var outside: int = 0
	for n: int in 4000:
		var cover: float = map.bush_cover(Vector3(rng.randf_range(-2000.0, 2000.0), 0.0,
				rng.randf_range(-2000.0, 2000.0)))
		total += cover
		thick += 1 if cover > 0.7 else 0
		outside += 1 if cover < 0.0 or cover > 1.0 else 0
	check(outside == 0, "cover stays within 0 and 1")
	check_between(total / 4000.0, 0.35, 0.8, "the escarpment is mostly under bush")
	check(thick > 800, "much of it thick, %d of 4000" % thick)


## A thrown rider arrives fast. Something capsule-sized must not pass through the ground.
func test_nothing_falls_through_at_40_m_s() -> void:
	var map: MaiMahiu = await _map()
	var bodies: Array[RigidBody3D] = []
	for s: float in [30.0, 900.0, 2500.0, 3700.0, 4800.0]:
		var body := RigidBody3D.new()
		body.collision_mask = 1
		body.continuous_cd = true
		var shape := CapsuleShape3D.new()
		shape.radius = 0.2
		shape.height = 1.7
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		tree.root.add_child(body)
		body.global_position = map.trail().sample_baked(s) + Vector3(0.0, 6.0, 0.0)
		body.rotation.x = PI * 0.5
		body.linear_velocity = Vector3(0.0, -40.0, 0.0)
		bodies.append(body)
	await physics_steps(120)
	for body: RigidBody3D in bodies:
		var above: float = body.global_position.y - map.height_at(body.global_position)
		check(above > -0.1, "body is %.2f m above the ground" % above)
		body.queue_free()
	await physics_steps(1)


## The faults that throw a rider who did nothing wrong: a step or kerb in the riding line, a crest
## sharp enough to launch a bike where no jump is meant, something solid standing on a trail.
func test_no_unfair_ground_on_any_trail() -> void:
	var map: MaiMahiu = await _map()
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state
	var lines: Array[Curve3D] = [map.trail()]
	lines.append_array(map.shortcuts())
	for n: int in lines.size():
		var line: Curve3D = lines[n]
		var length: float = line.get_baked_length()
		# The shortcuts are meant to be rough.
		var most_step: float = 0.3 if n == 0 else 0.4
		var step: float = 0.0
		var step_at: float = 0.0
		var crest: float = 0.0
		var crest_at: float = 0.0
		var solid: PackedFloat32Array = []
		var s: float = 6.0
		while s < length - 6.0:
			var frames: Array[Transform3D] = [line.sample_baked_with_rotation(s - 0.5),
					line.sample_baked_with_rotation(s), line.sample_baked_with_rotation(s + 0.5)]
			for o: float in [-0.8, 0.0, 0.8]:
				var h: PackedFloat32Array = []
				for f: Transform3D in frames:
					h.append(map.height_at(f.origin + f.basis.x * o))
				if absf(h[0] - 2.0 * h[1] + h[2]) > step:
					step = absf(h[0] - 2.0 * h[1] + h[2])
					step_at = s
				var at: Vector3 = frames[1].origin + frames[1].basis.x * o * 1.5
				var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(
						at + Vector3(0.0, 4.0, 0.0), at - Vector3(0.0, 1.0, 0.0), 1))
				if not hit.is_empty() and not map.get_node("Ground").is_ancestor_of(hit["collider"]):
					solid.append(s)
			var near_jump: bool = false
			if n == 0:
				for lip: float in map.jumps():
					near_jump = near_jump or (s > lip - 15.0 and s < lip + 25.0)
			if not near_jump:
				var bend: float = (map.height_at(line.sample_baked(s - 6.0)) - 2.0 * map.height_at(line.sample_baked(s))
						+ map.height_at(line.sample_baked(s + 6.0))) / 36.0
				if bend < crest:
					crest = bend
					crest_at = s
			s += 0.5
		check(step < most_step, "line %d: a step of %.2f m at %.0f m" % [n, step, step_at])
		check(solid.is_empty(), "line %d: something solid on the trail at %s" % [n, solid.slice(0, 5)])
		# The shortcuts may drop away suddenly; the main trail may not.
		if n == 0:
			check(crest > -0.026, "line %d: a crest of %.3f per metre at %.0f m" % [n, crest, crest_at])
