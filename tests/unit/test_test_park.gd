extends TestCase

const PARK: String = "res://world/test_park.tscn"
## Areas with shape to them, so sampling is not dominated by flat ground.
const FEATURES: Array[Rect2] = [
	Rect2(48, -148, 24, 116), ## bumps
	Rect2(-95, -26, 30, 170), ## jumps
	Rect2(-230, -218, 158, 160), ## hill
	Rect2(90, -226, 80, 40), ## berm
	Rect2(112, -108, 56, 56), ## rocks
	Rect2(-255, -255, 510, 14), ## rim
	Rect2(-250, -250, 500, 500), ## anywhere
]


func _spawn_park() -> TestPark:
	var park: TestPark = (load(PARK) as PackedScene).instantiate()
	tree.root.add_child(park)
	await physics_steps(2)
	return park


func _free_park(park: TestPark) -> void:
	park.queue_free()
	await physics_steps(1)


## Height of the collision surface, or NAN on a miss.
func _ray(park: TestPark, x: float, z: float) -> float:
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, 100.0, z), Vector3(x, -20.0, z), 1)
	var hit: Dictionary = park.get_world_3d().direct_space_state.intersect_ray(query)
	return NAN if hit.is_empty() else (hit["position"] as Vector3).y


func _map(park: TestPark) -> PackedFloat32Array:
	return ((park.get_node("Ground/Collider") as CollisionShape3D).shape as HeightMapShape3D).map_data


func test_surface_catalogue() -> void:
	var grips: Dictionary = {&"hardpack": 0.85, &"dry_rock": 0.80, &"dry_murram": 0.70,
		&"loose_dirt": 0.65, &"gravel": 0.60, &"grass": 0.55, &"wet_rock": 0.50,
		&"wet_murram": 0.42, &"mud": 0.40, &"snow": 0.30}
	check(Surfaces.ids().size() == grips.size(), "ten surfaces")
	for id: StringName in grips:
		check(Surfaces.ids().has(id), "has %s" % id)
		check(Surfaces.get_surface(id).id == id, "%s returns itself" % id)
		check_near(Surfaces.get_surface(id).grip, grips[id], 0.001, "%s grip" % id)
		if id != &"mud":
			check(Surfaces.get_surface(id).rolling_resistance < Surfaces.get_surface(&"mud").rolling_resistance,
				"mud drags more than %s" % id)
	check(Surfaces.get_surface(&"mud") == Surfaces.get_surface(&"mud"), "instances are cached")
	check(Surfaces.get_surface(&"lava").id == &"hardpack", "unknown id falls back to hardpack")


func test_builds_quickly_and_only_once() -> void:
	var start: int = Time.get_ticks_msec()
	var park: TestPark = (load(PARK) as PackedScene).instantiate()
	tree.root.add_child(park)
	var elapsed: int = Time.get_ticks_msec() - start
	print("     park build: %d ms" % elapsed)
	check(elapsed < 2000, "build took %d ms" % elapsed)
	var children: int = park.get_child_count()
	park.request_ready()
	tree.root.remove_child(park)
	tree.root.add_child(park)
	check(park.get_child_count() == children, "second _ready adds nothing")
	await _free_park(park)


func test_collision_matches_height_at() -> void:
	var park: TestPark = await _spawn_park()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var worst: float = 0.0
	var worst_normal: float = 0.0
	var highest: float = 0.0
	for i: int in 200:
		var area: Rect2 = FEATURES[i % FEATURES.size()]
		var x: float = rng.randf_range(area.position.x, area.end.x)
		var z: float = rng.randf_range(area.position.y, area.end.y)
		var hit: float = _ray(park, x, z)
		check(not is_nan(hit), "ray hits at %.1f, %.1f" % [x, z])
		var expected: float = park.height_at(Vector3(x, 0, z))
		worst = maxf(worst, absf(hit - expected))
		highest = maxf(highest, expected)
		# The normal must describe the surface that is really there.
		var normal: Vector3 = park.normal_at(Vector3(x, 0, z))
		var step: float = 0.001
		var slope_x: float = (park.height_at(Vector3(x + step, 0, z)) - expected) / step
		# Away from cell edges and diagonals, where the finite difference would straddle two faces.
		if absf(fposmod(x, 1.0) - 0.5) < 0.45 and absf(fposmod(x + z, 1.0) - 0.5) < 0.45:
			worst_normal = maxf(worst_normal, absf(-normal.x / normal.y - slope_x))
	check(worst < 0.05, "worst ray/query difference %.4f m" % worst)
	check(worst_normal < 0.02, "worst normal slope error %.4f" % worst_normal)
	check(highest > 10.0, "samples reached high ground")
	await _free_park(park)


func test_mesh_matches_collision() -> void:
	var park: TestPark = await _spawn_park()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var chunks: int = 0
	var worst: float = 0.0
	var area_covered: float = 0.0
	for child: Node in park.get_children():
		if not child is MeshInstance3D:
			continue
		chunks += 1
		var arrays: Array = (child as MeshInstance3D).mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		@warning_ignore("integer_division")
		var triangles: int = indices.size() / 3
		area_covered += triangles * 0.5
		for i: int in 40:
			var t: int = rng.randi_range(0, triangles - 1) * 3
			var a: Vector3 = vertices[indices[t]]
			var b: Vector3 = vertices[indices[t + 1]]
			var c: Vector3 = vertices[indices[t + 2]]
			check((b - a).cross(c - a).y < 0.0, "triangle faces up (clockwise from above)")
			var middle: Vector3 = (a + b + c) / 3.0
			worst = maxf(worst, absf(_ray(park, middle.x, middle.z) - middle.y))
		# Feature cells are rare in random picks, so also check every triangle's centre by query.
		for t: int in range(0, indices.size(), 3):
			var middle: Vector3 = (vertices[indices[t]] + vertices[indices[t + 1]] + vertices[indices[t + 2]]) / 3.0
			worst = maxf(worst, absf(park.height_at(middle) - middle.y))
	check(chunks > 1, "mesh is chunked")
	check_near(area_covered, 512.0 * 512.0, 1.0, "mesh covers the park")
	check(worst < 0.05, "worst mesh/collision difference %.4f m" % worst)
	await _free_park(park)


func test_flat_and_spawn() -> void:
	var park: TestPark = await _spawn_park()
	var lowest: float = INF
	var highest: float = -INF
	for x: int in range(-30, 31, 3):
		for z: int in range(-150, 151, 5):
			var hit: float = _ray(park, x + 0.3, z + 0.6)
			lowest = minf(lowest, hit)
			highest = maxf(highest, hit)
			check(park.surface_at(Vector3(x, 0, z)).id == &"hardpack", "flat is hardpack at %d, %d" % [x, z])
	check(highest - lowest < 0.01, "flat varies by %.4f m" % (highest - lowest))
	var spawn: Transform3D = park.spawn_transform()
	check_near(spawn.origin.y, _ray(park, spawn.origin.x, spawn.origin.z), 0.01, "spawn on the ground")
	check((-spawn.basis.z).is_equal_approx(Vector3.FORWARD), "spawn faces -Z")
	check(spawn.origin.z > 100.0, "spawn is at the +Z end")
	check(park.surface_at(spawn.origin).id == &"hardpack", "spawn is on hardpack")
	check(park.normal_at(spawn.origin).is_equal_approx(Vector3.UP), "spawn ground is level")
	await _free_park(park)


func test_surface_strips() -> void:
	var park: TestPark = await _spawn_park()
	for id: StringName in Surfaces.ids():
		var centre: Vector3 = park.strip_center(id)
		for dx: float in [-5.0, 0.0, 5.0]:
			for dz: float in [-30.0, 0.0, 30.0]:
				var at: Vector3 = centre + Vector3(dx, 0, dz)
				check(park.surface_at(at).id == id, "strip %s at offset %.0f, %.0f" % [id, dx, dz])
				check_near(_ray(park, at.x, at.z), 0.0, 0.01, "strip %s is flat" % id)
	await _free_park(park)


func test_zones() -> void:
	var park: TestPark = await _spawn_park()
	for zone: StringName in [&"flat", &"bumps", &"jumps", &"hill", &"berm", &"surface_strips", &"rocks"]:
		check(park.zones().has(zone), "has zone %s" % zone)
		var centre: Vector3 = park.zone_center(zone)
		check_near(centre.y, _ray(park, centre.x, centre.z), 0.05, "%s centre on the ground" % zone)

	# Whoops: count crests and their size along the lane.
	var crests: PackedFloat32Array = []
	for z: int in range(-149, -32):
		var h: float = park.height_at(Vector3(60, 0, z))
		if h > park.height_at(Vector3(60, 0, z - 1)) and h >= park.height_at(Vector3(60, 0, z + 1)):
			crests.append(z)
			check_between(h, 0.3, 0.6, "whoop height at z=%d" % z)
	check(crests.size() >= 10, "many whoops, got %d" % crests.size())
	for i: int in range(1, crests.size()):
		check_between(crests[i] - crests[i - 1], 4.0, 6.0, "whoop spacing")

	# Jumps: three table tops of rising height.
	var tops: PackedFloat32Array = []
	var peak: float = 0.0
	for z: int in range(170, -50, -1):
		var h: float = park.height_at(Vector3(-80, 0, z))
		peak = maxf(peak, h)
		if h < 0.01 and peak > 0.0:
			tops.append(peak)
			peak = 0.0
	check(tops.size() == 3, "three jumps, got %d" % tops.size())
	for i: int in tops.size():
		check_near(tops[i], i + 1.0, 0.1, "jump %d height" % (i + 1))

	# Hill: about 25 m, a gentle side and a steep side.
	var z_hill: float = park.zone_center(&"hill").z
	check_between(park.zone_center(&"hill").y, 23.0, 27.0, "hill height")
	var west: float = 0.0
	var east: float = 0.0
	for x: int in range(-236, -60):
		var angle: float = rad_to_deg(atan(park.height_at(Vector3(x + 1, 0, z_hill)) - park.height_at(Vector3(x, 0, z_hill))))
		west = maxf(west, angle)
		east = maxf(east, -angle)
	check_between(west, 28.0, 32.0, "steep side")
	check_between(east, 13.0, 17.0, "gentle side")

	# Berm: the outside of the curve is higher than the riding line and the inside.
	var inside: float = park.height_at(Vector3(130, 0, -205))
	var line: float = park.height_at(Vector3(130, 0, -213))
	var outside: float = park.height_at(Vector3(130, 0, -217))
	check(outside > line + 0.5 and line > inside, "berm is banked: %.2f %.2f %.2f" % [inside, line, outside])
	await _free_park(park)


func test_no_cliffs_and_rim() -> void:
	var park: TestPark = await _spawn_park()
	var map: PackedFloat32Array = _map(park)
	var rocks := Rect2(110, -110, 60, 60)
	var inner_worst: float = 0.0
	var rim_worst: float = 0.0
	var rock_step: float = 0.0
	for z: int in 512:
		for x: int in 512:
			var i: int = z * 513 + x
			# Gradients of the two triangles in this cell.
			var a: float = map[i]
			var b: float = map[i + 1]
			var c: float = map[i + 513]
			var d: float = map[i + 514]
			var slope: float = maxf((b - a) * (b - a) + (c - a) * (c - a), (d - c) * (d - c) + (d - b) * (d - b))
			if rocks.has_point(Vector2(x - 256, z - 256)):
				rock_step = maxf(rock_step, maxf(absf(b - a), absf(c - a)))
			elif maxi(absi(x - 256), absi(z - 256)) < 240:
				inner_worst = maxf(inner_worst, slope)
			else:
				rim_worst = maxf(rim_worst, slope)
	check(rad_to_deg(atan(sqrt(inner_worst))) < 35.0, "steepest inner slope %.1f deg" % rad_to_deg(atan(sqrt(inner_worst))))
	check(rad_to_deg(atan(sqrt(rim_worst))) < 62.0, "steepest rim slope %.1f deg" % rad_to_deg(atan(sqrt(rim_worst))))
	check_between(rock_step, 0.15, 0.301, "rock steps")
	for edge: Vector2 in [Vector2(255, 0), Vector2(-255, 0), Vector2(0, 255), Vector2(0, -255), Vector2(255, 255)]:
		check(_ray(park, edge.x, edge.y) > 8.0, "rim raised at %s" % edge)
	await _free_park(park)
