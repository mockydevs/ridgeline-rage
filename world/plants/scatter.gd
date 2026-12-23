class_name PlantScatter
extends RefCounted
## Seeded placement on any ground: the same options always give the same transforms.


## area is in the XZ plane (Rect2 y is world Z). Options, all optional:
##   seed: int
##   count: int, or density: float (per 100 m2)
##   height: Callable(x: float, z: float) -> float, ground height (default flat at 0)
##   max_slope_deg, min_slope_deg, min_height, max_height: float
##   spacing: float, least distance between origins
##   clusters: int, cluster_radius: float, cluster_fraction: float (share placed in clumps)
##   keep_out: Array of Curve3D or PackedVector3Array polylines, keep_out_distance: float
##   avoid: PackedVector3Array of taken spots, avoid_distance: float
##   scale_min, scale_max: float
##   align: float, 0 stands upright, 1 follows the ground normal
##   sink: float, metres pushed into the ground
## Fewer than count come back when the rules leave too little room.
static func scatter(area: Rect2, options: Dictionary) -> Array[Transform3D]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = int(options.get("seed", 1))
	var count: int = int(options.get("count", roundi(area.get_area() * float(options.get("density", 1.0)) / 100.0)))
	var height: Callable = options.get("height", Callable())
	var max_slope: float = float(options.get("max_slope_deg", 90.0))
	var min_slope: float = float(options.get("min_slope_deg", 0.0))
	var min_height: float = float(options.get("min_height", -INF))
	var max_height: float = float(options.get("max_height", INF))
	var spacing: float = float(options.get("spacing", 0.0))
	var keep_distance: float = float(options.get("keep_out_distance", 0.0))
	var avoid: PackedVector3Array = options.get("avoid", PackedVector3Array())
	var avoid_distance: float = float(options.get("avoid_distance", spacing))
	var lines: Array[PackedVector3Array] = []
	for line: Variant in options.get("keep_out", []):
		lines.append((line as Curve3D).get_baked_points() if line is Curve3D else line as PackedVector3Array)
	var centres: Array[Vector2] = []
	for i: int in int(options.get("clusters", 0)):
		centres.append(area.position + area.size * Vector2(rng.randf(), rng.randf()))
	var cluster_radius: float = float(options.get("cluster_radius", 6.0))
	var cluster_fraction: float = float(options.get("cluster_fraction", 0.7))

	var placed: Array[Transform3D] = []
	var cells: Dictionary = {}
	var cell: float = maxf(spacing, 0.5)
	for attempt: int in count * 12:
		if placed.size() >= count:
			break
		var at: Vector2 = area.position + area.size * Vector2(rng.randf(), rng.randf())
		if not centres.is_empty() and rng.randf() < cluster_fraction:
			var centre: Vector2 = centres[rng.randi_range(0, centres.size() - 1)]
			at = centre + Vector2.from_angle(rng.randf() * TAU) * cluster_radius * rng.randf()
		# Drawn before any rejection so that changing one rule does not reshuffle everything.
		var yaw: float = rng.randf() * TAU
		var size: float = lerpf(float(options.get("scale_min", 0.85)), float(options.get("scale_max", 1.15)), rng.randf())
		if not area.has_point(at) or _near_line(at, lines, keep_distance):
			continue
		var y: float = height.call(at.x, at.y) if height.is_valid() else 0.0
		if y < min_height or y > max_height:
			continue
		var normal: Vector3 = Vector3.UP
		if height.is_valid():
			var dx: float = float(height.call(at.x + 0.5, at.y)) - float(height.call(at.x - 0.5, at.y))
			var dz: float = float(height.call(at.x, at.y + 0.5)) - float(height.call(at.x, at.y - 0.5))
			normal = Vector3(-dx, 1.0, -dz).normalized()
		var slope: float = rad_to_deg(normal.angle_to(Vector3.UP))
		if slope > max_slope or slope < min_slope:
			continue
		var key: Vector2i = Vector2i(floori(at.x / cell), floori(at.y / cell))
		if spacing > 0.0 and _crowded(at, key, cells, spacing):
			continue
		var taken: bool = false
		for other: Vector3 in avoid:
			if Vector2(other.x, other.z).distance_to(at) < avoid_distance:
				taken = true
				break
		if taken:
			continue
		if not cells.has(key):
			cells[key] = []
		(cells[key] as Array).append(at)
		var up: Vector3 = Vector3.UP.lerp(normal, float(options.get("align", 0.0))).normalized()
		var basis: Basis = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
		basis = basis.scaled_local(Vector3.ONE * size)
		placed.append(Transform3D(basis, Vector3(at.x, y - float(options.get("sink", 0.0)) * size, at.y)))
	return placed


static func _crowded(at: Vector2, key: Vector2i, cells: Dictionary, spacing: float) -> bool:
	for x: int in range(key.x - 1, key.x + 2):
		for y: int in range(key.y - 1, key.y + 2):
			for other: Vector2 in cells.get(Vector2i(x, y), []):
				if other.distance_to(at) < spacing:
					return true
	return false


static func _near_line(at: Vector2, lines: Array[PackedVector3Array], distance: float) -> bool:
	if distance <= 0.0:
		return false
	for line: PackedVector3Array in lines:
		for i: int in line.size():
			var a: Vector2 = Vector2(line[i].x, line[i].z)
			var next: Vector3 = line[mini(i + 1, line.size() - 1)]
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(at, a, Vector2(next.x, next.z))
			if closest.distance_to(at) < distance:
				return true
	return false
