class_name PlantBiome
extends RefCounted
## Fills a PlantField the way the country grows: trees and rocks first, shrubs and tall grass
## gathered round them, open grass between, and thin low growth beside the trail.
## Biomes: &"savanna" is the open valley floor; &"escarpment" is the thick green bush of the Rift
## wall, where crowns touch and tall grass lines the trail.
## The same seed and options always give the same plants.

## Plants per 100 m2 of kinds placed loose over the area, with the least distance between them.
const SAVANNA_TREES: Dictionary = {
	&"acacia_a": 0.08, &"acacia_b": 0.055, &"acacia_c": 0.035,
	&"euphorbia_a": 0.012, &"euphorbia_b": 0.008, &"dead_tree": 0.015,
}
const SAVANNA_ROCKS: Dictionary = {
	&"boulder_a": 0.25, &"boulder_b": 0.09, &"boulder_c": 0.045, &"boulder_d": 0.016,
	&"boulder_e": 0.006, &"rock_slab": 0.02, &"stones": 0.35, &"outcrop": 0.003,
}
const SAVANNA_SHRUBS: Dictionary = {
	&"leleshwa_a": 0.38, &"leleshwa_b": 0.14, &"thorn_scrub": 0.55, &"whistling_thorn": 0.35,
	&"aloe": 0.12, &"sisal": 0.02, &"prickly_pear": 0.02,
}
## Tufts that grow together: each patch of ground takes one mix.
const GRASS_MIXES: Array[Array] = [
	[&"grass_red_oat", &"grass_red_oat", &"grass_oat_pale", &"grass_straw"],
	[&"grass_straw", &"grass_straw", &"grass_oat_pale", &"grass_dry"],
	[&"grass_grey", &"grass_grey", &"grass_dry", &"grass_tuft"],
	[&"grass_oat_pale", &"grass_red_oat", &"grass_grey", &"grass_tuft"],
]
const GRASS_STEP: float = 0.88
const GROUND_STEP: float = 1.4
const LINE_CELL: float = 8.0
const BLOCK_CELL: float = 6.0
## How far beyond the keep-out distance the trail still thins the grass.
const VERGE: float = 3.0
## What the terrain should wear in the open patches and under the verge, so grass fades into it.
const GLADE_COLOUR: Color = Color(0.27, 0.29, 0.11)


## area is in the XZ plane (Rect2 y is world Z). Options, all optional:
##   seed: int
##   height: Callable(x: float, z: float) -> float
##   keep_out: Array of Curve3D or PackedVector3Array polylines (the trail)
##   keep_out_distance: float, half the clear strip: metres nothing solid may come within (default 2)
##   density: float, multiplies every count
## Replaces whatever the field already held of each kind. Returns kind -> number placed.
static func fill(field: PlantField, biome: StringName, area: Rect2, options: Dictionary = {}) -> Dictionary:
	if biome != &"savanna" and biome != &"escarpment":
		push_error("PlantBiome: unknown biome %s" % biome)
		return {}
	var run: _Run = _Run.new(area, options)
	if biome == &"escarpment":
		run.escarpment()
	else:
		run.loose(SAVANNA_TREES, 6.0, true)
		run.loose(SAVANNA_ROCKS, 0.0, false)
		run.shrubs()
		run.debris()
		run.grass()
		run.ground()
	var counts: Dictionary = {}
	for kind: StringName in PlantLibrary.kinds():
		var list: Array[Transform3D] = []
		var colours: PackedColorArray = PackedColorArray()
		if run.placed.has(kind):
			list.assign(run.placed[kind])
			colours = PackedColorArray(run.colours[kind])
		field.set_instances(kind, list, colours)
		if not list.is_empty():
			counts[kind] = list.size()
	return counts


class _Run:
	## Share of each kind among the bushes; which one a spot gets also follows the patch noise.
	const BUSHES: Array[StringName] = [&"bush_searsia", &"bush_croton", &"bush_sand_olive", &"bush_wild_olive",
			&"climber"]
	## rgb multipliers, so that a hillside reads as many species.
	const GREENS: Array[Color] = [Color(1.0, 1.0, 1.0), Color(1.12, 1.06, 0.82), Color(0.68, 0.8, 0.76),
			Color(1.06, 0.98, 0.78), Color(0.85, 1.02, 0.84), Color(0.9, 0.92, 0.95)]
	const BUSH_STEP: float = 2.35
	var uneven: bool = false

	var area: Rect2
	var height: Callable
	var keep: float
	var density: float
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var patches: FastNoiseLite = FastNoiseLite.new()
	var species: FastNoiseLite = FastNoiseLite.new()
	var placed: Dictionary = {} # kind -> Array of Transform3D
	var colours: Dictionary = {} # kind -> Array of Color
	var anchors: PackedVector2Array = PackedVector2Array() # trees and large rocks
	var _lines: Array[PackedVector3Array] = []
	var _segments: Dictionary = {} # cell -> Array of [Vector2, Vector2]
	var _blocks: Dictionary = {} # cell -> Array of Vector3(x, z, radius)

	func _init(where: Rect2, options: Dictionary) -> void:
		area = where
		height = options.get("height", Callable())
		keep = float(options.get("keep_out_distance", 2.0))
		density = float(options.get("density", 1.0))
		var seed_value: int = int(options.get("seed", 1))
		rng.seed = seed_value
		patches.seed = seed_value
		patches.frequency = 0.07
		species.seed = seed_value + 101
		species.frequency = 0.035
		for line: Variant in options.get("keep_out", []):
			_add_line((line as Curve3D).get_baked_points() if line is Curve3D else line as PackedVector3Array)

	func _add_line(points: PackedVector3Array) -> void:
		_lines.append(points)
		var reach: float = keep + 8.0
		for i: int in points.size():
			var next: Vector3 = points[mini(i + 1, points.size() - 1)]
			var a: Vector2 = Vector2(points[i].x, points[i].z)
			var b: Vector2 = Vector2(next.x, next.z)
			var low: Vector2 = a.min(b) - Vector2(reach, reach)
			var high: Vector2 = a.max(b) + Vector2(reach, reach)
			for x: int in range(floori(low.x / LINE_CELL), floori(high.x / LINE_CELL) + 1):
				for y: int in range(floori(low.y / LINE_CELL), floori(high.y / LINE_CELL) + 1):
					var key: Vector2i = Vector2i(x, y)
					if not _segments.has(key):
						_segments[key] = []
					(_segments[key] as Array).append([a, b])

	## Flat distance to the nearest trail; large when none is near.
	func trail_distance(at: Vector2) -> float:
		var best: float = 1000.0
		for segment: Array in _segments.get(Vector2i(floori(at.x / LINE_CELL), floori(at.y / LINE_CELL)), []):
			best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, segment[0], segment[1])))
		return best

	func _blocked(at: Vector2, radius: float) -> bool:
		var home: Vector2i = Vector2i(floori(at.x / BLOCK_CELL), floori(at.y / BLOCK_CELL))
		for x: int in range(home.x - 2, home.x + 3):
			for y: int in range(home.y - 2, home.y + 3):
				for other: Vector3 in _blocks.get(Vector2i(x, y), []):
					if at.distance_to(Vector2(other.x, other.y)) < other.z + radius:
						return true
		return false

	func _block(at: Vector2, radius: float) -> void:
		var key: Vector2i = Vector2i(floori(at.x / BLOCK_CELL), floori(at.y / BLOCK_CELL))
		if not _blocks.has(key):
			_blocks[key] = []
		(_blocks[key] as Array).append(Vector3(at.x, at.y, radius))

	func _height_at(x: float, z: float) -> float:
		return height.call(x, z) if height.is_valid() else 0.0

	func _add(kind: StringName, at: Vector2, size: float, align: float, sink: float, tint: Color) -> void:
		var up: Vector3 = Vector3.UP
		if align > 0.0 and height.is_valid():
			var dx: float = _height_at(at.x + 0.5, at.y) - _height_at(at.x - 0.5, at.y)
			var dz: float = _height_at(at.x, at.y + 0.5) - _height_at(at.x, at.y - 0.5)
			up = up.lerp(Vector3(-dx, 1.0, -dz).normalized(), align).normalized()
		var basis: Basis = Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
		if not placed.has(kind):
			placed[kind] = []
			colours[kind] = []
		var scale: Vector3 = Vector3.ONE * size
		if uneven and PlantLibrary.scene_info(kind)["category"] in [&"bush", &"tree", &"shrub"]:
			# Width and height vary apart, or a hillside looks like rows of balls.
			var width: float = size * rng.randf_range(0.82, 1.18)
			scale = Vector3(width, size * rng.randf_range(0.72, 1.3), width)
		(placed[kind] as Array).append(Transform3D(basis.scaled_local(scale),
				Vector3(at.x, _height_at(at.x, at.y) - sink * size, at.y)))
		var own: Color = PlantField.default_colour(Vector3(at.x, 0.0, at.y))
		(colours[kind] as Array).append(Color(own.r * tint.r, own.g * tint.g, own.b * tint.b, 1.0))

	## Places one tree, rock or shrub unless it would crowd the trail or another solid thing.
	func _try(kind: StringName, at: Vector2, size: float, gap: float, tint: Color = Color.WHITE) -> bool:
		if not area.has_point(at):
			return false
		var info: Dictionary = PlantLibrary.scene_info(kind)
		var collision: Dictionary = info["collision"]
		var solid: bool = collision["shape"] != null
		var reach: float = float(info["radius"]) * size
		if collision["type"] == &"cylinder":
			reach = (collision["shape"] as CylinderShape3D).radius * size
		# Soft bushes may lean over the verge; solid things stand wholly outside it.
		var room: float = keep + (reach if solid else reach * 0.6)
		if trail_distance(at) < room or _blocked(at, maxf(gap, reach * 0.6)):
			return false
		var is_rock: bool = info["category"] == &"rock"
		_add(kind, at, size, 0.6 if is_rock else 0.0, 0.06 if is_rock else 0.0, tint)
		if info["category"] == &"tree":
			_block(at, maxf(reach, 0.3))
			anchors.append(at)
		elif is_rock and reach > 0.35:
			_block(at, reach * 0.85)
			anchors.append(at)
		return true

	func _anywhere() -> Vector2:
		return area.position + area.size * Vector2(rng.randf(), rng.randf())

	func _beside(centre: Vector2, near: float, far: float) -> Vector2:
		return centre + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(near, far)

	func loose(table: Dictionary, gap: float, spread: bool) -> void:
		for kind: StringName in table:
			var wanted: int = roundi(area.get_area() / 100.0 * float(table[kind]) * density)
			var done: int = 0
			var last: Vector2 = _anywhere()
			for attempt: int in wanted * 6:
				if done >= wanted:
					break
				# Rocks lie in groups; trees mostly stand apart.
				var grouped: bool = not spread and done > 0 and rng.randf() < 0.65
				var at: Vector2 = _beside(last, 0.6, 5.0) if grouped else _anywhere()
				if _try(kind, at, rng.randf_range(0.8, 1.2), gap):
					done += 1
					last = at

	func shrubs() -> void:
		for kind: StringName in SAVANNA_SHRUBS:
			var wanted: int = roundi(area.get_area() / 100.0 * float(SAVANNA_SHRUBS[kind]) * density)
			var done: int = 0
			for attempt: int in wanted * 6:
				if done >= wanted:
					break
				var at: Vector2 = _anywhere()
				if not anchors.is_empty() and rng.randf() < 0.65:
					at = _beside(anchors[rng.randi_range(0, anchors.size() - 1)], 0.8, 5.5)
				if _try(kind, at, rng.randf_range(0.7, 1.15), 0.5):
					done += 1

	func debris() -> void:
		var wanted: int = roundi(area.get_area() / 100.0 * 0.15 * density)
		for i: int in wanted:
			if anchors.is_empty():
				break
			var at: Vector2 = _beside(anchors[rng.randi_range(0, anchors.size() - 1)], 1.0, 4.0)
			if area.has_point(at) and trail_distance(at) > keep + 1.5 and not _blocked(at, 0.4):
				_add(&"fallen_branch", at, rng.randf_range(0.6, 1.1), 1.0, 0.02, Color.WHITE)

	func grass() -> void:
		# Cells near a tree or rock, where grass grows thick and tall.
		var rich: Dictionary = {}
		for anchor: Vector2 in anchors:
			var home: Vector2i = Vector2i(floori(anchor.x / 2.0), floori(anchor.y / 2.0))
			for x: int in range(-1, 2):
				for y: int in range(-1, 2):
					rich[home + Vector2i(x, y)] = true
		var step: float = GRASS_STEP / sqrt(maxf(density, 0.01))
		for column: int in ceili(area.size.x / step):
			for row: int in ceili(area.size.y / step):
				var at: Vector2 = area.position + Vector2(column + rng.randf(), row + rng.randf()) * step
				var roll: float = rng.randf()
				var size: float = rng.randf_range(0.7, 1.25)
				var pick: int = rng.randi_range(0, 3)
				if not area.has_point(at):
					continue
				var cover: float = clampf(0.78 + patches.get_noise_2d(at.x, at.y) * 1.2, 0.12, 0.97)
				if rich.has(Vector2i(floori(at.x / 2.0), floori(at.y / 2.0))):
					cover = minf(cover + 0.3, 0.97)
					size *= 1.2
				var distance: float = trail_distance(at)
				if distance < keep * 0.7:
					continue
				var open: float = smoothstep(keep * 0.7, keep + VERGE, distance)
				if roll > cover * (0.45 + 0.55 * open) or _blocked(at, 0.0):
					continue
				var zone: float = species.get_noise_2d(at.x, at.y)
				var mix: Array = GRASS_MIXES[clampi(floori((zone + 0.6) / 1.2 * GRASS_MIXES.size()), 0,
						GRASS_MIXES.size() - 1)]
				var warm: float = species.get_noise_2d(at.y * 3.0, at.x * 3.0) * 0.16
				_add(mix[pick], at, size * (0.55 + 0.45 * open), 0.3, 0.01,
						Color(1.0 + warm, 1.0, 1.0 - warm))

	func ground() -> void:
		var step: float = GROUND_STEP / sqrt(maxf(density, 0.01))
		for column: int in ceili(area.size.x / step):
			for row: int in ceili(area.size.y / step):
				var at: Vector2 = area.position + Vector2(column + rng.randf(), row + rng.randf()) * step
				var roll: float = rng.randf()
				var size: float = rng.randf_range(0.75, 1.3)
				if not area.has_point(at):
					continue
				var distance: float = trail_distance(at)
				# Where the patch noise is low the soil shows through.
				var cover: float = clampf(0.72 + patches.get_noise_2d(at.x, at.y) * 1.2, 0.15, 0.97)
				if distance < keep * 0.75 or roll > cover * (0.4 + 0.6 * smoothstep(keep * 0.75, keep + 1.5, distance)):
					continue
				var twiggy: bool = patches.get_noise_2d(at.y * 2.0, at.x * 2.0) > 0.28
				_add(&"ground_litter" if twiggy else &"ground_cover", at, size, 1.0, 0.0, Color.WHITE)

	# -------- escarpment

	func escarpment() -> void:
		uneven = true
		var low: float = INF
		var high: float = -INF
		for i: int in 9:
			for j: int in 9:
				var p: Vector2 = area.position + area.size * Vector2(i / 8.0, j / 8.0)
				low = minf(low, _height_at(p.x, p.y))
				high = maxf(high, _height_at(p.x, p.y))
		_warm_rocks()
		_crown_trees(low, high)
		_thicket(low, high)
		_verges()

	func _slope(at: Vector2) -> float:
		var dx: float = (_height_at(at.x + 1.0, at.y) - _height_at(at.x - 1.0, at.y)) * 0.5
		var dz: float = (_height_at(at.x, at.y + 1.0) - _height_at(at.x, at.y - 1.0)) * 0.5
		return rad_to_deg(atan(Vector2(dx, dz).length()))

	## Positive in a gully, negative on a spur: how far the ground sits below its surroundings.
	func _hollow(at: Vector2) -> float:
		var round_about: float = _height_at(at.x + 8.0, at.y) + _height_at(at.x - 8.0, at.y) \
				+ _height_at(at.x, at.y + 8.0) + _height_at(at.x, at.y - 8.0)
		return round_about * 0.25 - _height_at(at.x, at.y)

	## Tan and orange boulders in groups, on spurs and steep faces above all.
	func _warm_rocks() -> void:
		var kinds: Array[StringName] = [&"boulder_b", &"boulder_c", &"boulder_d", &"boulder_d", &"boulder_e",
				&"rock_slab"]
		var cells: int = roundi(area.get_area() / 700.0 * density)
		for n: int in cells:
			var centre: Vector2 = _anywhere()
			var exposed: bool = _slope(centre) > 32.0 or _hollow(centre) < -0.4
			if rng.randf() > (0.55 if exposed else 0.08):
				continue
			for i: int in rng.randi_range(3, 9):
				var at: Vector2 = _beside(centre, 0.3, 5.5)
				var warm: Color = Color(rng.randf_range(1.35, 1.65), rng.randf_range(1.05, 1.2),
						rng.randf_range(0.7, 0.85))
				_try(kinds[rng.randi_range(0, kinds.size() - 1)], at, rng.randf_range(0.8, 1.7), 0.0, warm)

	func _crown_trees(low: float, high: float) -> void:
		var table: Dictionary = {&"tree_round_a": 0.2, &"tree_round_b": 0.11, &"tree_lone": 0.012}
		for kind: StringName in table:
			var wanted: int = roundi(area.get_area() / 100.0 * float(table[kind]) * density)
			var done: int = 0
			for attempt: int in wanted * 8:
				if done >= wanted:
					break
				var at: Vector2 = _anywhere()
				if kind == &"tree_lone":
					# It stands on the skyline: high up or out on a spur.
					var up: float = (_height_at(at.x, at.y) - low) / maxf(high - low, 1.0)
					if up < 0.6 and _hollow(at) > -0.3:
						continue
				elif rng.randf() > 0.45 + _hollow(at) * 0.5:
					continue
				if _try(kind, at, rng.randf_range(0.8, 1.15), 2.5, GREENS[rng.randi_range(0, GREENS.size() - 1)]):
					done += 1

	func _thicket(low: float, high: float) -> void:
		var step: float = BUSH_STEP / sqrt(maxf(density, 0.01))
		for column: int in ceili(area.size.x / step):
			for row: int in ceili(area.size.y / step):
				var at: Vector2 = area.position + Vector2(column + rng.randf_range(-0.1, 1.1),
						row + rng.randf_range(-0.1, 1.1)) * step
				var roll: float = rng.randf()
				var size: float = rng.randf_range(0.65, 1.3)
				var choice: float = rng.randf()
				var shade: int = rng.randi_range(0, GREENS.size() - 1)
				if not area.has_point(at):
					continue
				var distance: float = trail_distance(at)
				if distance < keep + 1.6:
					continue
				# A few open patches of grass break the bush.
				if patches.get_noise_2d(at.x * 0.8 + 90.0, at.y * 0.8) < -0.46 and distance > keep + VERGE:
					if roll < 0.9:
						_glade(at, step)
					continue
				var hollow: float = _hollow(at)
				var slope: float = _slope(at)
				if roll < clampf((slope - 36.0) / 30.0, 0.0, 0.7) - hollow * 0.2:
					continue
				var zone: float = species.get_noise_2d(at.x, at.y) * 2.2 + (choice - 0.5) * 1.1
				var kind: StringName = BUSHES[clampi(floori((zone + 0.9) / 1.8 * BUSHES.size()), 0, BUSHES.size() - 1)]
				var altitude: float = (_height_at(at.x, at.y) - low) / maxf(high - low, 1.0)
				if species.get_noise_2d(at.y * 1.7, at.x * 1.7) > altitude * 0.9 - 0.02:
					kind = &"leleshwa_a" if choice < 0.6 else &"leleshwa_b"
				if kind == &"climber" and choice > 0.6:
					kind = &"bush_searsia"
				size *= 1.0 + clampf(hollow * 0.18, -0.2, 0.3)
				var tint: Color = GREENS[shade]
				if kind == &"leleshwa_a" or kind == &"leleshwa_b":
					tint = Color(0.66, 0.75, 0.64) # dull grey-green, little lighter than its neighbours
					size *= 0.9
				elif hollow > 0.6:
					tint = Color(tint.r * 0.82, tint.g * 0.86, tint.b * 0.86)
				var reach: float = float(PlantLibrary.scene_info(kind)["radius"]) * size * 1.18
				if distance < keep + reach * 0.65 + 0.9 or _blocked(at, -0.2):
					continue
				_add(kind, at, size, 0.0, 0.12 + slope * 0.008, tint)

	## Open ground among the bush: short grass and seedlings. The seedlings are bushes, so they are
	## still there far off, where grass alone would fade and leave something like a lawn.
	func _glade(at: Vector2, step: float) -> void:
		for i: int in 9:
			var here: Vector2 = at + Vector2(rng.randf() - 0.5, rng.randf() - 0.5) * step * 1.5
			if not area.has_point(here) or _blocked(here, 0.0):
				continue
			if i < 3:
				var young: StringName = [&"bush_searsia", &"bush_sand_olive", &"leleshwa_b"][rng.randi_range(0, 2)]
				if trail_distance(here) > keep + 2.0:
					_add(young, here, rng.randf_range(0.2, 0.55), 0.0, 0.04, Color(0.86, 0.9, 0.72))
			else:
				var kind: StringName = [&"grass_verge_b", &"grass_tuft", &"grass_straw"][rng.randi_range(0, 2)]
				_add(kind, here, rng.randf_range(0.45, 0.8), 0.4, 0.04, Color(0.8, 0.92, 0.68))

	## A thick band of tall grass along both sides of every trail, broken by low bushes.
	func _verges() -> void:
		for line: PackedVector3Array in _lines:
			var walked: float = 0.0
			for i: int in line.size() - 1:
				var a: Vector2 = Vector2(line[i].x, line[i].z)
				var b: Vector2 = Vector2(line[i + 1].x, line[i + 1].z)
				var length: float = a.distance_to(b)
				var along: Vector2 = (b - a) / maxf(length, 0.001)
				var across: Vector2 = along.orthogonal()
				while walked < length:
					for side: float in [-1.0, 1.0]:
						for row: int in 5:
							var at: Vector2 = a + along * (walked + rng.randf_range(-0.25, 0.25)) \
									+ across * side * (keep + 0.25 + row * 0.5 + rng.randf_range(-0.2, 0.2))
							_verge_tuft(at, row)
						if rng.randf() < 0.17:
							var spot: Vector2 = a + along * walked + across * side * (keep + rng.randf_range(1.2, 2.4))
							var kind: StringName = [&"bush_searsia", &"bush_sand_olive"][rng.randi_range(0, 1)]
							_try(kind, spot, rng.randf_range(0.4, 0.65), 0.0,
									GREENS[rng.randi_range(0, GREENS.size() - 1)])
					walked += 0.55 / maxf(density, 0.1)
				walked -= length

	func _verge_tuft(at: Vector2, row: int) -> void:
		# Slow noise along the road: tall stretches, short ones and a few gaps.
		var swell: float = patches.get_noise_2d(at.x * 3.1, at.y * 3.1)
		var size: float = rng.randf_range(0.8, 1.2) * clampf(1.0 + swell * 1.1, 0.55, 1.4) * (0.65 if row == 0 else 1.0)
		var tall: bool = rng.randf() < (0.25 if row == 0 else 0.55)
		var thin: bool = rng.randf() < clampf(-swell * 2.2 - 0.25, 0.0, 0.85)
		var warm: float = species.get_noise_2d(at.y * 3.0, at.x * 3.0) * 0.08
		if not thin and area.has_point(at) and trail_distance(at) >= keep + 0.15 and not _blocked(at, -0.3):
			_add(&"grass_verge_a" if tall else &"grass_verge_b", at, size, 0.3, 0.02,
					Color(0.95 + warm, 1.0, 0.95 - warm))
