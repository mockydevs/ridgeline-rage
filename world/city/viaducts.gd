class_name Viaducts
extends Node3D
## Motorways on piers over the streets of a city, and the slip roads that come down from them. Told by "viaducts" of
## city_map.json: {link, up, layer, width, line}. Where slip roads end nothing says how high they are: the
## motorway is as high as its layer, a loose end lies on the ground, and between them they fall evenly.

const STEP: float = 6.0 ## m from point to point
const LEVEL: float = 6.6 ## m for each layer over the streets
const THICK: float = 1.7 ## m of the box under the deck
const WALL: float = 1.0 ## m
const PIERS: float = 34.0 ## m
const CELL: float = 150.0 ## m of deck in one mesh
const CONCRETE := Color(0.40, 0.385, 0.36)
const TARMAC := Color(0.035, 0.035, 0.036)
const WHITE := Color(0.55, 0.55, 0.52)
const YELLOW := Color(0.60, 0.38, 0.03)

var _map: CityMap
var _heights: Array[PackedVector3Array] = [] ## by line, for tests and whoever drives there


static func put_on(map: CityMap, lines: Array) -> Viaducts:
	var made := Viaducts.new()
	made.name = "Viaducts"
	map.add_child(made)
	made.build(map, lines)
	return made


func lines() -> Array[PackedVector3Array]:
	return _heights


func build(map: CityMap, roads: Array) -> void:
	_map = map
	var edge: float = map.extent().x * 0.5 - 2.0
	var kept: Array[Dictionary] = []
	for road: Dictionary in roads:
		var line := PackedVector2Array()
		for p: Array in road["line"]:
			line.append(Vector2(p[0], p[1]))
		for part: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(line, PackedVector2Array([Vector2(-edge, -edge), Vector2(edge, -edge), Vector2(edge, edge), Vector2(-edge, edge)])):
			kept.append({"road": road, "flat": _even(part)})
	_find_heights(kept)
	for one: Dictionary in kept:
		var points: PackedVector3Array = one["points"]
		_heights.append(points)
		var pieces: int = maxi(roundi(points.size() * STEP / CELL), 1)
		for n: int in pieces:
			var from: int = (points.size() - 1) * n / pieces
			var to: int = (points.size() - 1) * (n + 1) / pieces
			if to > from:
				_deck(points, from, to, float(one["road"]["width"]) * 0.5, bool(one["road"]["link"]))


static func _even(line: PackedVector2Array) -> PackedVector2Array:
	var long: float = 0.0
	for n: int in line.size() - 1:
		long += line[n].distance_to(line[n + 1])
	var count: int = maxi(roundi(long / STEP), 1)
	var made := PackedVector2Array([line[0]])
	var at: int = 0
	var gone: float = 0.0
	for k: int in range(1, count):
		var want: float = long * k / count
		while at < line.size() - 2 and gone + line[at].distance_to(line[at + 1]) < want:
			gone += line[at].distance_to(line[at + 1])
			at += 1
		made.append(line[at].lerp(line[at + 1], clampf((want - gone) / maxf(line[at].distance_to(line[at + 1]), 0.01), 0.0, 1.0)))
	made.append(line[-1])
	return made


func _find_heights(all: Array[Dictionary]) -> void:
	# The motorway first: the streets under it, evened out over some 200 m, and its layer.
	for one: Dictionary in all:
		var flat: PackedVector2Array = one["flat"]
		var highs := PackedFloat32Array()
		for at: Vector2 in flat:
			highs.append(_map.ground_at(at) + LEVEL * maxi(int(one["road"]["layer"]), 1))
		for turn: int in 160:
			var next: PackedFloat32Array = highs.duplicate()
			for n: int in range(1, highs.size() - 1):
				next[n] = (highs[n - 1] + 2.0 * highs[n] + highs[n + 1]) * 0.25
			highs = next
		one["highs"] = highs
	var big: Array = all.filter(func(one: Dictionary) -> bool: return not one["road"]["link"])
	# Two ends of the motorway that meet: one height, and both come to it gently.
	for a: Dictionary in big:
		for b: Dictionary in big:
			if a != b and (a["flat"][-1] as Vector2).distance_to(b["flat"][0]) < 1.0:
				var mean: float = (a["highs"][-1] + b["highs"][0]) * 0.5
				_draw_to(a, true, mean)
				_draw_to(b, false, mean)
	# Then the slip roads: their ends are held, the rest hangs between them.
	var links: Array = all.filter(func(one: Dictionary) -> bool: return one["road"]["link"])
	var held: Dictionary[Vector2i, float] = {}
	var ends: Dictionary[Vector2i, int] = {}
	for one: Dictionary in links:
		for at: Vector2 in [one["flat"][0], one["flat"][-1]]:
			var key := Vector2i(at.round())
			ends[key] = ends.get(key, 0) + 1
			for road: Dictionary in big:
				for n: int in (road["flat"] as PackedVector2Array).size():
					if (road["flat"][n] as Vector2).distance_to(at) < STEP:
						held[key] = road["highs"][n]
	for one: Dictionary in links:
		for at: Vector2 in [one["flat"][0], one["flat"][-1]]:
			var key := Vector2i(at.round())
			if ends[key] == 1 and not held.has(key):
				held[key] = _map.ground_at(at) + 0.05
	var joints: Dictionary[Vector2i, float] = held.duplicate()
	for turn: int in 200:
		var sums: Dictionary[Vector2i, Vector2] = {}
		for one: Dictionary in links:
			var a := Vector2i((one["flat"][0] as Vector2).round())
			var b := Vector2i((one["flat"][-1] as Vector2).round())
			var weight: float = 1.0 / maxf(STEP * (one["flat"].size() - 1), 1.0)
			sums[a] = sums.get(a, Vector2.ZERO) + Vector2(joints.get(b, _map.ground_at(b) + LEVEL * 0.5), 1.0) * weight
			sums[b] = sums.get(b, Vector2.ZERO) + Vector2(joints.get(a, _map.ground_at(a) + LEVEL * 0.5), 1.0) * weight
		for key: Vector2i in sums:
			if not held.has(key):
				joints[key] = sums[key].x / sums[key].y
	for one: Dictionary in links:
		var a: float = joints[Vector2i((one["flat"][0] as Vector2).round())]
		var b: float = joints[Vector2i((one["flat"][-1] as Vector2).round())]
		var count: int = one["highs"].size()
		for n: int in count:
			one["highs"][n] = maxf(lerpf(a, b, float(n) / (count - 1)), _map.ground_at(one["flat"][n]) + 0.05)
	for one: Dictionary in all:
		var points := PackedVector3Array()
		for n: int in one["flat"].size():
			points.append(Vector3(one["flat"][n].x, one["highs"][n], one["flat"][n].y))
		one["points"] = points


static func _draw_to(one: Dictionary, last: bool, high: float) -> void:
	var highs: PackedFloat32Array = one["highs"]
	var by: float = high - (highs[-1] if last else highs[0])
	var reach: int = mini(40, highs.size())
	for n: int in reach:
		highs[highs.size() - 1 - n if last else n] += by * smoothstep(float(reach), 0.0, float(n))
	one["highs"] = highs


func _deck(points: PackedVector3Array, from: int, to: int, half: float, link: bool) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var home: Vector3 = points[(from + to) / 2]
	for n: int in range(from, to):
		var a: Vector3 = points[n] - home
		var b: Vector3 = points[n + 1] - home
		var ra: Vector3 = _side(points, n)
		var rb: Vector3 = _side(points, n + 1)
		var up := Vector3.UP
		_face(tool, faces, a - ra * half, b - rb * half, b + rb * half, a + ra * half, up, TARMAC)
		var free: float = minf(points[n].y - _map.ground_at(Vector2(points[n].x, points[n].z)), points[n + 1].y - _map.ground_at(Vector2(points[n + 1].x, points[n + 1].z)))
		# The slab out to its edges, and the box under its middle; low down it is a wall to the ground.
		var deep: float = THICK if free > THICK + 2.5 else maxf(free, 0.2) + 0.4
		var foot: float = half * 0.45 if free > THICK + 2.5 else half
		for side: float in [-1.0, 1.0]:
			var out_a: Vector3 = a + ra * half * side
			var out_b: Vector3 = b + rb * half * side
			_face(tool, faces, out_a - up * 0.35, out_b - up * 0.35, out_b, out_a, ra * side, CONCRETE)
			_face(tool, faces, a + ra * foot * side - up * deep, b + rb * foot * side - up * deep, out_b - up * 0.35, out_a - up * 0.35, (ra * side - up).normalized(), CONCRETE.darkened(0.12))
			var in_a: Vector3 = a + ra * (half - 0.3) * side
			var in_b: Vector3 = b + rb * (half - 0.3) * side
			if free > 0.6:
				_face(tool, faces, out_a, out_b, out_b + up * WALL, out_a + up * WALL, ra * side, CONCRETE.lightened(0.06))
				_face(tool, faces, in_a, in_b, in_b + up * WALL, in_a + up * WALL, -ra * side, CONCRETE.lightened(0.10))
				_face(tool, faces, in_a + up * WALL, in_b + up * WALL, out_b + up * WALL, out_a + up * WALL, up, CONCRETE.lightened(0.16))
			var lift := up * 0.025
			var line_a: Vector3 = a + ra * (half - 0.75) * side + lift
			var line_b: Vector3 = b + rb * (half - 0.75) * side + lift
			ParkMesh.quad(tool, line_a, line_b, line_b + rb * 0.14 * side, line_a + ra * 0.14 * side, up, YELLOW if side > 0.0 else WHITE)
		if not link and n % 2 == 0:
			var lift := up * 0.025
			ParkMesh.quad(tool, a - ra * 0.07 + lift, a.lerp(b, 0.6) - ra * 0.07 + lift, a.lerp(b, 0.6) + ra * 0.07 + lift, a + ra * 0.07 + lift, up, WHITE)
		if free > THICK + 2.5:
			ParkMesh.quad(tool, a - ra * foot - up * deep, b - rb * foot - up * deep, b + rb * foot - up * deep, a + ra * foot - up * deep, Vector3.DOWN, CONCRETE.darkened(0.25))
	var every: int = roundi(PIERS / STEP)
	for n: int in range(from + (every - from % every) % every, to, every):
		_pier(tool, faces, points, n, half, home)
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.roughness = 0.88
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	shown.material_override = look
	shown.position = home
	add_child(shown)
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var hold := CollisionShape3D.new()
	hold.shape = shape
	var body := StaticBody3D.new()
	body.add_child(hold)
	body.position = home
	add_child(body)


## One round column with a head as wide as the box; it moves along a little to stand off the streets.
func _pier(tool: SurfaceTool, faces: PackedVector3Array, points: PackedVector3Array, n: int, half: float, home: Vector3) -> void:
	for off: int in [0, 1, -1, 2, -2]:
		var k: int = clampi(n + off, 0, points.size() - 1)
		var at: Vector3 = points[k]
		var ground: float = _map.ground_at(Vector2(at.x, at.z))
		if at.y - ground < THICK + 3.0:
			return
		if _map.street_clearance(at) < 1.0:
			continue
		var top: float = at.y - THICK
		var side: Vector3 = _side(points, k)
		var turned := Basis.looking_at(Vector3(side.z, 0.0, -side.x))
		ParkMesh.box(tool, Vector3(at.x, top - 0.6, at.z) - home, Vector3(half * 1.2, 1.2, 2.0), CONCRETE.darkened(0.05), turned)
		ParkMesh.post(tool, Vector3(at.x, ground - 0.5, at.z) - home, top - ground - 0.6, 0.95, 0.95, 14, CONCRETE)
		for i: int in 8:
			var a := Vector3(cos(TAU * i / 8.0), 0.0, sin(TAU * i / 8.0)) * 0.95 + Vector3(at.x, ground - 0.5, at.z) - home
			var b := Vector3(cos(TAU * (i + 1) / 8.0), 0.0, sin(TAU * (i + 1) / 8.0)) * 0.95 + Vector3(at.x, ground - 0.5, at.z) - home
			var up := Vector3.UP * (top - ground)
			faces.append_array([a, b, b + up, a, b + up, a + up])
		return


static func _face(tool: SurfaceTool, faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, colour: Color) -> void:
	ParkMesh.quad(tool, a, b, c, d, out, colour)
	faces.append_array([a, b, c, a, c, d])


static func _side(points: PackedVector3Array, n: int) -> Vector3:
	var along: Vector3 = points[mini(n + 1, points.size() - 1)] - points[maxi(n - 1, 0)]
	return Vector3(-along.z, 0.0, along.x).normalized()
