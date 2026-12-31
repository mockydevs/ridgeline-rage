class_name KerbIslands
extends Node3D
## The raised strip between the two carriageways of a highway in a town: kerbs painted black and white with earth
## between them, and lamp posts with an arm over each way. On the map these are two roads that go one way each, a few
## metres apart; one seldom lies as high as the other, and the island takes up the step. It is left open wherever a
## road comes through. (A highway that is one road with a gap has a WideRoad.)

const STEP: float = 2.0 ## m between two cross sections; each has a black and a white stone
const TIGHT: float = 7.8 ## m between the middles of the two ways: nearer, there is no room for a kerb
const APART: float = 15.0 ## further, the ground between them is wide enough to be seen as ground
const WAY: float = 4.6 ## m from the middle of a carriageway to its edge
const DRIVEN: float = 3.5 ## m from its middle that are always left to it
const LEAST: float = 0.6 ## m, half an island where the two ways touch
const KERB: float = 0.17 ## m over the higher of the two
const STONE: float = 0.18 ## m across
const OPEN: float = 2.4 ## m left free beside a road that comes through
const SHORTEST: float = 10.0 ## m of island worth building
const CELL: float = 24.0
const CHUNK: int = 40 ## cross sections to one mesh
const SEEN_TO: float = 700.0 ## m
const LAMPS: float = 40.0 ## m from one post to the next
const LAMP_ROOM: float = 0.75 ## m, half an island that has them
const PAINT: Array[Color] = [Color(0.10, 0.10, 0.10), Color(0.80, 0.79, 0.74)]
const EARTH := Color(0.42, 0.31, 0.20)
const DRY := Color(0.52, 0.46, 0.28)


## Where they stand: runs of [middle, towards the right, half as wide, height of the ground on the left, on the right,
## in the middle]. height: Callable(Vector3) -> float. Reads nothing else, so it may be done on another core.
static func plan(roads: Array, height: Callable) -> Array:
	var ways: Array[int] = []
	var others: Dictionary = {} # Vector2i -> Array of [from, to, half as wide]
	var halves: Dictionary = {} # Vector2i -> Array of [from, to, number of the road]
	var lines: Dictionary = {}
	for n: int in roads.size():
		var road: Dictionary = roads[n]
		var one: bool = road["kind"] == "trunk" and road.get("one", false)
		if one:
			ways.append(n)
			lines[n] = RoadMarkings._even(RoadNet.centre_line(road["points"]), STEP)
	if ways.is_empty():
		return []
	# The highways first: of the small roads only what lies about them is of use.
	var order: Array = ways + range(roads.size()).filter(func(n: int) -> bool: return not lines.has(n))
	for n: int in order:
		var road: Dictionary = roads[n]
		var kind := StringName(road["kind"])
		if not lines.has(n) and not RoadsidePlaces.ROAD_HALF.has(kind):
			continue
		var half: float = RoadNet.half_of(road, float(RoadsidePlaces.ROAD_HALF.get(kind, WAY)))
		var line: PackedVector2Array = lines[n] if lines.has(n) else _flat(road["points"])
		for i: int in line.size() - 1:
			var box: Rect2 = Rect2(line[i], Vector2.ZERO).expand(line[i + 1]).grow(APART if lines.has(n) else half + OPEN + 3.5)
			for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				for z: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
					if lines.has(n):
						(halves.get_or_add(Vector2i(x, z), []) as Array).append([line[i], line[i + 1], n])
					elif halves.has(Vector2i(x, z)):
						(others.get_or_add(Vector2i(x, z), []) as Array).append([line[i], line[i + 1], half])
	var runs: Array = []
	for n: int in ways:
		var line: PackedVector2Array = lines[n]
		var run: Array = []
		var mine: bool = false # each is found from both sides: the road that comes first in the list has it
		for i: int in range(1, line.size()):
			var last: bool = i == line.size() - 1
			var found: Array = [] if last else _between(line[i], (line[i + 1] - line[i - 1]).normalized(), n, halves, others)
			if not found.is_empty():
				var goes: bool = n < int(found[3])
				if goes or mine: # one more where the other goes on, so that they meet
					run.append(_section(found, height))
				mine = goes
			if found.is_empty() or not mine:
				_keep(run, runs)
				run = []
				mine = false
	return runs


static func _flat(points: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p: Array in points:
		line.append(Vector2(p[0], p[1]))
	return line


static func _keep(run: Array, runs: Array) -> void:
	if (run.size() - 1) * STEP >= SHORTEST:
		runs.append(run)


## [middle, towards the right, half as wide, the other road], or nothing where none can stand.
static func _between(at: Vector2, ahead: Vector2, road: int, halves: Dictionary, others: Dictionary) -> Array:
	var right := Vector2(-ahead.y, ahead.x)
	var near: float = APART
	var to := Vector2.ZERO
	var other: int = -1
	var about: Array = halves.get(Vector2i((at / CELL).floor()), [])
	for piece: Array in about: # Kenya drives on the left: those who come the other way are on the right
		if piece[2] == road or ((piece[1] as Vector2) - piece[0]).normalized().dot(ahead) > -0.7:
			continue
		var on: Vector2 = Geometry2D.get_closest_point_to_segment(at, piece[0], piece[1])
		var off: float = on.distance_to(at)
		if off < near and (on - at).dot(right) > off * 0.95:
			near = off
			to = on
			other = piece[2]
	if other < 0 or near < TIGHT:
		return []
	var middle: Vector2 = (at + to) * 0.5
	var half: float = maxf(near * 0.5 - WAY + 0.4, minf(LEAST, near * 0.5 - DRIVEN))
	for piece: Array in about: # a third way, as at a roundabout
		if piece[2] != road and piece[2] != other and Geometry2D.get_closest_point_to_segment(middle, piece[0], piece[1]).distance_to(middle) < near * 0.5 - 0.3:
			return []
	for piece: Array in others.get(Vector2i((middle / CELL).floor()), []):
		if Geometry2D.get_closest_point_to_segment(middle, piece[0], piece[1]).distance_to(middle) < float(piece[2]) + OPEN:
			return []
	return [middle, (to - at) / near, half, other]


static func _section(found: Array, height: Callable) -> Array:
	var middle: Vector2 = found[0]
	var out: Vector2 = (found[1] as Vector2) * (float(found[2]) + 0.35)
	var ground: Array[float] = []
	for at: Vector2 in [middle - out, middle + out, middle]:
		ground.append(float(height.call(Vector3(at.x, 0.0, at.y))))
	return [middle, found[1], found[2], ground[0], ground[1], ground[2]]


## Circles (x, z, radius) in which nothing grows.
static func bare(runs: Array) -> PackedVector3Array:
	var spots := PackedVector3Array()
	for run: Array in runs:
		for n: int in run.size():
			var half: float = run[n][2]
			if n % 2 == 0 or half < 1.2:
				spots.append(Vector3(run[n][0].x, run[n][0].y, half + 1.3))
	return spots


static func put_on(region: Node3D, runs: Array) -> KerbIslands:
	if runs.is_empty():
		return null
	var made := KerbIslands.new()
	made.name = "KerbIslands"
	made.build(runs)
	region.add_child(made)
	return made


func build(runs: Array) -> void:
	var body := StaticBody3D.new()
	add_child(body)
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.9
	var posts: Array[Transform3D] = []
	for run: Array in runs:
		for start: int in range(0, run.size() - 1, CHUNK):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			var home := _top(run[start])
			_draw(tool, run, start, mini(start + CHUNK, run.size() - 1), home)
			var shown := MeshInstance3D.new()
			shown.mesh = tool.commit()
			shown.position = home
			shown.material_override = look
			shown.visibility_range_end = SEEN_TO
			add_child(shown)
			var solid := CollisionShape3D.new()
			solid.shape = shown.mesh.create_trimesh_shape()
			solid.position = home
			body.add_child(solid)
		var every: int = roundi(LAMPS / STEP)
		for n: int in range(every / 4, run.size() - 2, every):
			if float(run[n][2]) >= LAMP_ROOM:
				var right: Vector2 = run[n][1]
				posts.append(Transform3D(Basis(Vector3.UP, atan2(-right.y, right.x)), _top(run[n])))
	if not posts.is_empty() and DisplayServer.get_name() != "headless":
		WideRoad.stand(self, posts, 8)


static func _top(section: Array) -> Vector3:
	return Vector3(section[0].x, maxf(maxf(section[3], section[4]) + KERB, float(section[5]) + 0.04), section[0].y)


static func _draw(tool: SurfaceTool, run: Array, from: int, to: int, home: Vector3) -> void:
	for n: int in range(from, to):
		var a: Vector3 = _top(run[n]) - home
		var b: Vector3 = _top(run[n + 1]) - home
		var ra := Vector3(run[n][1].x, 0.0, run[n][1].y)
		var rb := Vector3(run[n + 1][1].x, 0.0, run[n + 1][1].y)
		# It begins and ends in a blunt point.
		var ha: float = float(run[n][2]) * (0.5 if n == 0 else 1.0)
		var hb: float = float(run[n + 1][2]) * (0.5 if n + 1 == run.size() - 1 else 1.0)
		var earth: Color = EARTH.lerp(DRY, 0.45 + 0.12 * sin(n * 0.7) + 0.08 * sin(n * 1.9))
		for side: float in [-1.0, 1.0]:
			var low: int = 3 if side < 0.0 else 4
			var foot_a: Vector3 = Vector3(0.0, float(run[n][low]) - home.y - 0.25 - a.y, 0.0)
			var foot_b: Vector3 = Vector3(0.0, float(run[n + 1][low]) - home.y - 0.25 - b.y, 0.0)
			for stone: int in 2:
				var s: float = stone * 0.5
				var p: Vector3 = (a + ra * ha * side).lerp(b + rb * hb * side, s)
				var q: Vector3 = (a + ra * ha * side).lerp(b + rb * hb * side, s + 0.5)
				var in_p: Vector3 = p - ra.lerp(rb, s) * STONE * side
				var in_q: Vector3 = q - ra.lerp(rb, s + 0.5) * STONE * side
				var out: Vector3 = ra * side
				var lean: Vector3 = out * 0.05
				ParkMesh.quad(tool, p + foot_a.lerp(foot_b, s) + lean, q + foot_a.lerp(foot_b, s + 0.5) + lean, q, p, out, PAINT[stone])
				ParkMesh.quad(tool, p, q, in_q, in_p, Vector3.UP, PAINT[stone])
			var edge_a: Vector3 = a + ra * (ha - STONE) * side
			var edge_b: Vector3 = b + rb * (hb - STONE) * side
			var rise := Vector3.UP * 0.05
			ParkMesh.quad(tool, edge_a, edge_b, b + rise, a + rise, Vector3.UP, earth)
		for end: bool in [true, false]:
			if n == 0 if end else n + 1 == run.size() - 1:
				var at: Vector3 = a if end else b
				var right: Vector3 = ra * ha if end else rb * hb
				var section: Array = run[0 if end else -1]
				var down := Vector3.UP * (minf(section[3], section[4]) - home.y - 0.25 - at.y)
				ParkMesh.quad(tool, at - right + down, at + right + down, at + right, at - right, (a - b) if end else (b - a), PAINT[1])
