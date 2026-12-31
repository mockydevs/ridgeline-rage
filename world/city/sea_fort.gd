class_name SeaFort
extends Node3D
## An old fort by the sea on the outline of the real one: thick walls that lean inwards, with a walk along their top
## behind round-headed battlements, small turrets on the points, one gate, and dull red houses round the court.
## city.json: "fort": {ring, top: m, low: {edge: top}, gate: [x, z], turrets, houses: [{ring, high}], cannons: [[x, z, towards x, towards z]], stairs}.

const THICK: float = 4.2 ## m from the face of the wall to the court
const PARAPET: float = 0.8 ## m
const WALK: float = 1.35 ## m from the walk up to the foot of the battlements
const LEANS: float = 0.9 ## m that the foot stands out
const RISER: float = 0.19 ## m
const TREAD: float = 0.30 ## m
const STAIR: float = 1.8 ## m wide
const GATE := Vector2(3.4, 4.2) ## m: wide, high
const OCHRE := Color(0.52, 0.325, 0.165)
const RED := Color(0.42, 0.150, 0.110)
const IRON := Color(0.10, 0.10, 0.105)

var _map: CityMap
var _face := SurfaceTool.new() # old plaster
var _plain := SurfaceTool.new()
var _hits := PackedVector3Array()


func build(map: CityMap, plan: Dictionary) -> void:
	name = "SeaFort"
	_map = map
	_face.begin(Mesh.PRIMITIVE_TRIANGLES)
	_plain.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: PackedVector2Array = LandmarkParts.turned_right(_ring(plan["ring"]))
	_walls(ring, plan)
	for spot: Array in plan.get("turrets", []):
		_turret(ring, Vector2(spot[0], spot[1]), float(plan["top"]))
	for house: Dictionary in plan.get("houses", []):
		_house(LandmarkParts.turned_right(_ring(house["ring"])), float(house["high"]))
	for spot: Array in plan.get("stairs", []):
		_stairs(ring, Vector2(spot[0], spot[1]), float(plan["top"]) - WALK)
	for gun: Array in plan.get("cannons", []):
		_cannon(Vector2(gun[0], gun[1]), Vector2(gun[2], gun[3]))
	var old := ShaderMaterial.new()
	old.shader = preload("res://world/city/fort_wall.gdshader")
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.9
	var mesh: ArrayMesh = _face.commit()
	mesh.surface_set_material(0, old)
	_plain.commit(mesh)
	mesh.surface_set_material(1, paint)
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	add_child(shown)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	faces.backface_collision = true
	faces.set_faces(_hits)
	shape.shape = faces
	body.add_child(shape)
	add_child(body)


static func _ring(points: Array) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for at: Array in points:
		ring.append(Vector2(at[0], at[1]))
	return ring


## Old plaster between four points: across from u0 to u1 metres, and as deep under the top as they lie.
func _old(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, u0: float, u1: float, top: float, colour: Color, hit: bool = true) -> void:
	var ua := Vector2(u0, top - a.y)
	var ub := Vector2(u1, top - b.y)
	var uc := Vector2(u1, top - c.y)
	var ud := Vector2(u0, top - d.y)
	ParkMesh.triangle(_face, a, b, c, out, colour, ua, ub, uc)
	ParkMesh.triangle(_face, a, c, d, out, colour, ua, uc, ud)
	if hit:
		_hits.append_array([a, b, c, a, c, d])


func _walls(ring: PackedVector2Array, plan: Dictionary) -> void:
	var foot: PackedVector2Array = LandmarkParts.grown(ring, LEANS)
	var behind: PackedVector2Array = LandmarkParts.grown(ring, -PARAPET)
	var court: PackedVector2Array = LandmarkParts.grown(ring, -THICK)
	var gate := Vector2(plan["gate"][0], plan["gate"][1])
	var tops: Array[float] = []
	var gated: int = 0
	var least: float = INF
	for i: int in ring.size():
		var next: int = (i + 1) % ring.size()
		var middle: Vector2 = (ring[i] + ring[next]) * 0.5
		var top: float = plan["top"]
		for low: Array in plan.get("low", []):
			if middle.distance_to(Vector2(low[0], low[1])) < 6.0:
				top = low[2]
		tops.append(top)
		var far: float = gate.distance_to(Geometry2D.get_closest_point_to_segment(gate, ring[i], ring[next]))
		if far < least:
			least = far
			gated = i
	var along: float = 0.0
	for i: int in ring.size():
		var next: int = (i + 1) % ring.size()
		var long: float = ring[i].distance_to(ring[next])
		var out := LandmarkParts.up(LandmarkParts.out_of(ring, i), 0.0)
		var top: float = tops[i]
		var cuts: Array[float] = [0.0]
		var opens: float = -1.0
		if i == gated:
			opens = clampf((gate - ring[i]).dot((ring[next] - ring[i]) / long) / long, 0.2, 0.8)
			cuts.append_array([opens - GATE.x * 0.5 / long, opens + GATE.x * 0.5 / long])
		else:
			for n: int in range(1, ceili(long / 7.0)):
				cuts.append(n / ceilf(long / 7.0))
		cuts.append(1.0)
		for n: int in cuts.size() - 1:
			var s: float = cuts[n]
			var t: float = cuts[n + 1]
			var open: bool = i == gated and n == 1
			var ends: Array = []
			for part: float in [s, t]:
				var at: Vector2 = ring[i].lerp(ring[next], part)
				if i == gated and part > 0.0 and part < 1.0:
					# The passage runs straight through the wall.
					var square: Vector2 = LandmarkParts.out_of(ring, i)
					ends.append([at + square * LEANS, at, at - square * PARAPET, at - square * THICK])
				else:
					ends.append([foot[i].lerp(foot[next], part), at, behind[i].lerp(behind[next], part), court[i].lerp(court[next], part)])
			_piece(ends[0], ends[1],
					out, top, along + s * long, along + t * long, open)
		if i == gated:
			_gate(ring[i].lerp(ring[next], opens), ring[i].lerp(ring[next], opens) + LandmarkParts.out_of(ring, i) * LEANS, (ring[next] - ring[i]).normalized(), LandmarkParts.out_of(ring, i))
		elif long > 14.0:
			_gun_ports(ring[i], ring[next], LandmarkParts.out_of(ring, i), top)
		_battlements(ring[i], ring[next], LandmarkParts.out_of(ring, i), top, along)
		# Where the next wall is lower, the end of this one shows.
		var other: float = tops[next]
		if absf(other - top) > 0.1:
			var high: float = maxf(other, top)
			var low: float = minf(other, top) - WALK
			for side: float in [1.0, -1.0]:
				var way := LandmarkParts.up((ring[next] - ring[i]).normalized(), 0.0) * side
				_old(LandmarkParts.up(ring[next], low), LandmarkParts.up(court[next], low), LandmarkParts.up(court[next], high - WALK), LandmarkParts.up(ring[next], high), way, 0.0, THICK, high, OCHRE, side > 0.0)
		along += long


## One stretch of wall: s and t are its two ends, each [foot, face, back of the parapet, court].
func _piece(s: Array, t: Array, out: Vector3, top: float, u0: float, u1: float, open: bool) -> void:
	var walk: float = top - WALK
	var foot_s := LandmarkParts.up(s[0], minf(_map.ground_at(s[0]), _map.ground_at(s[1])) - 0.8)
	var foot_t := LandmarkParts.up(t[0], minf(_map.ground_at(t[0]), _map.ground_at(t[1])) - 0.8)
	var in_s := LandmarkParts.up(s[3], _map.ground_at(s[3]) - 0.8)
	var in_t := LandmarkParts.up(t[3], _map.ground_at(t[3]) - 0.8)
	if open:
		var over: float = maxf(_map.ground_at(s[0]), _map.ground_at(s[3])) + GATE.y
		var part: float = clampf((over - foot_s.y) / (top - foot_s.y), 0.0, 1.0)
		for pair: Array in [[s, foot_s, in_s, 1.0], [t, foot_t, in_t, -1.0]]:
			var side: Array = pair[0]
			var sill: Vector3 = (pair[1] as Vector3).lerp(LandmarkParts.up(side[1], top), part)
			var way := LandmarkParts.up(((t[1] as Vector2) - (s[1] as Vector2)).normalized(), 0.0) * float(pair[3])
			_old(pair[1], pair[2], LandmarkParts.up(side[3], over), sill, way, 0.0, THICK + 1.0, top, OCHRE.darkened(0.25))
		foot_s = foot_s.lerp(LandmarkParts.up(s[1], top), part)
		foot_t = foot_t.lerp(LandmarkParts.up(t[1], top), part)
		in_s.y = over
		in_t.y = over
		_old(foot_s, foot_t, in_t, in_s, Vector3.DOWN, u0, u1, top, OCHRE.darkened(0.45))
	_old(foot_s, foot_t, LandmarkParts.up(t[1], top), LandmarkParts.up(s[1], top), out, u0, u1, top, OCHRE)
	_old(LandmarkParts.up(s[2], walk), LandmarkParts.up(t[2], walk), LandmarkParts.up(t[2], top), LandmarkParts.up(s[2], top), -out, u0, u1, top + 0.8, OCHRE.darkened(0.2))
	_old(LandmarkParts.up(s[1], top), LandmarkParts.up(t[1], top), LandmarkParts.up(t[2], top), LandmarkParts.up(s[2], top), Vector3.UP, u0, u1, top + 1.0, OCHRE.darkened(0.3))
	_old(LandmarkParts.up(s[2], walk), LandmarkParts.up(t[2], walk), LandmarkParts.up(t[3], walk), LandmarkParts.up(s[3], walk), Vector3.UP, u0, u1, top + 4.0, Color(0.36, 0.31, 0.24))
	_old(in_s, in_t, LandmarkParts.up(t[3], walk), LandmarkParts.up(s[3], walk), -out, u0, u1, top, OCHRE.darkened(0.12))


## Round heads side by side along the outer edge.
func _battlements(a: Vector2, b: Vector2, out: Vector2, top: float, along: float) -> void:
	var long: float = a.distance_to(b)
	var way: Vector2 = (b - a) / long
	var many: int = maxi(roundi((long - 1.0) / 1.45), 1)
	for n: int in many:
		var at: Vector2 = a + way * (0.5 + (long - 1.0) * (n + 0.5) / many) - out * PARAPET * 0.5
		var half: float = 0.52
		var line := PackedVector2Array([Vector2(half, 0.0)])
		for k: int in 7:
			line.append(Vector2(cos(PI * k / 6.0) * half, 0.42 + sin(PI * k / 6.0) * 0.48))
		line.append(Vector2(-half, 0.0))
		var deep: Vector2 = out * PARAPET * 0.42
		for k: int in line.size() - 1:
			var p: Vector2 = at + way * line[k].x
			var q: Vector2 = at + way * line[k + 1].x
			var normal: Vector2 = Vector2(line[k + 1].y - line[k].y, line[k].x - line[k + 1].x)
			_old(LandmarkParts.up(p + deep, top + line[k].y), LandmarkParts.up(p - deep, top + line[k].y), LandmarkParts.up(q - deep, top + line[k + 1].y), LandmarkParts.up(q + deep, top + line[k + 1].y),
					LandmarkParts.up(way * normal.x, normal.y), along, along + 0.7, top + 1.0, OCHRE.darkened(0.2), false)
			for side: float in [1.0, -1.0]:
				var u: float = along + (at - a).dot(way)
				ParkMesh.triangle(_face, LandmarkParts.up(at + deep * side, top), LandmarkParts.up(p + deep * side, top + line[k].y), LandmarkParts.up(q + deep * side, top + line[k + 1].y),
						LandmarkParts.up(out * side, 0.0), OCHRE.darkened(0.1), Vector2(u, 0.9), Vector2(u + line[k].x, 0.9 - line[k].y), Vector2(u + line[k + 1].x, 0.9 - line[k + 1].y))
	_hits.append_array([LandmarkParts.up(a, top), LandmarkParts.up(b, top), LandmarkParts.up(b, top + 0.8), LandmarkParts.up(a, top), LandmarkParts.up(b, top + 0.8), LandmarkParts.up(a, top + 0.8)])


## Square holes for the guns, each under a small sloping hood.
func _gun_ports(a: Vector2, b: Vector2, out: Vector2, top: float) -> void:
	var long: float = a.distance_to(b)
	var way: Vector2 = (b - a) / long
	for n: int in int(long / 9.0):
		var at: Vector2 = a + way * long * (n + 0.5) / int(long / 9.0) + out * 0.24
		var low: float = top - 2.7
		var side: Vector2 = way * 0.5
		ParkMesh.quad(_plain, LandmarkParts.up(at - side, low), LandmarkParts.up(at + side, low), LandmarkParts.up(at + side, low + 0.75), LandmarkParts.up(at - side, low + 0.75), LandmarkParts.up(out, 0.0), Color(0.045, 0.035, 0.03))
		var turned := Basis(LandmarkParts.up(way, 0.0), Vector3.UP, LandmarkParts.up(way, 0.0).cross(Vector3.UP))
		ParkMesh.box(_plain, LandmarkParts.up(at + out * 0.2, low + 0.86), Vector3(1.5, 0.16, 0.7), Color(0.36, 0.25, 0.15), turned.rotated(LandmarkParts.up(way, 0.0), 0.45 * signf(LandmarkParts.up(out, 0.0).dot(turned.z))))


## A frame of cut stone round the arch, and the two leaves of the door standing open.
func _gate(at: Vector2, foot: Vector2, way: Vector2, out: Vector2) -> void:
	var y: float = _map.ground_at(foot)
	var front: Vector2 = foot + out * 0.12
	var stone := Color(0.63, 0.56, 0.44)
	for hand: float in [1.0, -1.0]:
		ParkMesh.box(_plain, LandmarkParts.up(front + way * hand * (GATE.x * 0.5 + 0.35), y + 2.1), Vector3(0.7, 4.2, 0.5), stone, _turned(way))
		var inside: Vector2 = at - out * 1.2 + way * hand * (GATE.x * 0.5 - 0.12)
		ParkMesh.box(_plain, LandmarkParts.up(inside - out * 0.8, y + 1.9), Vector3(0.12, 3.6, 1.6), Color(0.20, 0.12, 0.07), _turned(way))
		for k: int in 12:
			ParkMesh.box(_plain, LandmarkParts.up(inside - out * (0.3 + 0.5 * (k % 3)) - way * hand * 0.08, y + 0.8 + 0.75 * (k / 3)), Vector3(0.08, 0.11, 0.11), Color(0.42, 0.33, 0.17), _turned(way))
	ParkMesh.box(_plain, LandmarkParts.up(front, y + 4.45), Vector3(GATE.x + 2.2, 0.55, 0.62), stone, _turned(way))
	ParkMesh.box(_plain, LandmarkParts.up(front - out * 0.05, y + 5.4), Vector3(2.0, 1.3, 0.4), stone.darkened(0.1), _turned(way))


static func _turned(way: Vector2) -> Basis:
	var x := Vector3(way.x, 0.0, way.y)
	return Basis(x, Vector3.UP, x.cross(Vector3.UP))


## Steps along the inner side of the wall nearest to where they begin, up to its walk.
func _stairs(ring: PackedVector2Array, begin: Vector2, walk: float) -> void:
	var near: int = 0
	var least: float = INF
	for i: int in ring.size():
		var far: float = begin.distance_to(Geometry2D.get_closest_point_to_segment(begin, ring[i], ring[(i + 1) % ring.size()]))
		if far < least:
			least = far
			near = i
	var a: Vector2 = ring[near]
	var b: Vector2 = ring[(near + 1) % ring.size()]
	var out: Vector2 = LandmarkParts.out_of(ring, near)
	var way: Vector2 = (b - a).normalized()
	var from: Vector2 = Geometry2D.get_closest_point_to_segment(begin, a, b)
	if from.distance_to(a) > from.distance_to(b):
		way = -way
	from -= out * (THICK - 0.05)
	var low: float = _map.ground_at(from - out)
	var many: int = ceili((walk - low) / RISER)
	var rise: float = (walk - low) / many
	var wide: Vector2 = -out * STAIR
	var stone := Color(0.47, 0.41, 0.32)
	for n: int in many:
		var s: Vector2 = from + way * TREAD * n
		# The last step is a landing.
		var t: Vector2 = s + way * (TREAD if n < many - 1 else 2.2)
		var y: float = low + rise * (n + 1)
		ParkMesh.quad(_plain, LandmarkParts.up(s, y), LandmarkParts.up(t, y), LandmarkParts.up(t + wide, y), LandmarkParts.up(s + wide, y), Vector3.UP, stone)
		ParkMesh.quad(_plain, LandmarkParts.up(s, y - rise), LandmarkParts.up(s + wide, y - rise), LandmarkParts.up(s + wide, y), LandmarkParts.up(s, y), LandmarkParts.up(-way, 0.0), stone.darkened(0.2))
		_old(LandmarkParts.up(s + wide, low - 0.8), LandmarkParts.up(t + wide, low - 0.8), LandmarkParts.up(t + wide, y), LandmarkParts.up(s + wide, y), LandmarkParts.up(-out, 0.0), TREAD * n, TREAD * n + s.distance_to(t), walk + 1.5, OCHRE.darkened(0.12), false)
	var foot: Vector2 = from - way * TREAD * 0.5
	var head: Vector2 = from + way * TREAD * (many - 1)
	var end: Vector2 = head + way * 2.2
	_old(LandmarkParts.up(end, low - 0.8), LandmarkParts.up(end + wide, low - 0.8), LandmarkParts.up(end + wide, walk), LandmarkParts.up(end, walk), LandmarkParts.up(way, 0.0), 0.0, STAIR, walk + 1.5, OCHRE.darkened(0.12))
	# To the feet it is a ramp.
	var c: Array[Vector3] = [LandmarkParts.up(foot, low), LandmarkParts.up(foot + wide, low), LandmarkParts.up(head, walk), LandmarkParts.up(head + wide, walk), LandmarkParts.up(end, walk), LandmarkParts.up(end + wide, walk)]
	_hits.append_array([c[0], c[1], c[3], c[0], c[3], c[2], c[2], c[3], c[5], c[2], c[5], c[4]])
	var under := LandmarkParts.up(end + wide, low)
	_hits.append_array([c[1], under, c[3], under, c[5], c[3]])


## A sentry's round box on the point of a bastion, half out over the wall, under a stone cap.
func _turret(ring: PackedVector2Array, near: Vector2, top: float) -> void:
	var at: Vector2 = ring[0]
	for corner: Vector2 in ring:
		if corner.distance_to(near) < at.distance_to(near):
			at = corner
	var worn := Color(0.36, 0.29, 0.21)
	var parts := LandmarkParts.new()
	parts.stone = _plain
	parts.lathe(at, [Vector2(0.15, top - 3.2), Vector2(1.35, top - 1.5), Vector2(1.35, top + 1.7), Vector2(1.6, top + 1.75), Vector2(1.6, top + 1.95), Vector2(1.3, top + 2.4), Vector2(0.75, top + 3.2), Vector2(0.2, top + 3.6), Vector2(0.2, top + 3.9), Vector2(0.34, top + 4.1), Vector2(0.0, top + 4.6)], 14, worn)
	for n: int in 6:
		var out: Vector2 = Vector2.from_angle(TAU * n / 6.0)
		ParkMesh.box(_plain, LandmarkParts.up(at + out * 1.33, top + 0.7), Vector3(0.22, 0.8, 0.1), Color(0.04, 0.03, 0.03), _turned(Vector2(-out.y, out.x)))


## A house of the garrison: two storeys of red plaster under a low roof of sheets.
func _house(ring: PackedVector2Array, high: float) -> void:
	var low: float = INF
	var middle := Vector2.ZERO
	for corner: Vector2 in ring:
		low = minf(low, _map.ground_at(corner))
		middle += corner / ring.size()
	var top: float = low + high
	var along: float = 0.0
	var parts := LandmarkParts.new()
	parts.stone = _plain
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var out: Vector2 = LandmarkParts.out_of(ring, i)
		var long: float = a.distance_to(b)
		_old(LandmarkParts.up(a, low - 0.8), LandmarkParts.up(b, low - 0.8), LandmarkParts.up(b, top), LandmarkParts.up(a, top), LandmarkParts.up(out, 0.0), along, along + long, top + 1.2, RED)
		along += long
		var way: Vector2 = (b - a) / long
		var many: int = int(long / 4.2)
		for n: int in many:
			var at: Vector2 = a + way * long * (n + 0.5) / many + out * 0.04
			for y: float in ([0.0, 4.3] if high > 6.0 else [0.0]):
				var door: bool = y == 0.0 and n % 3 == 1
				var size := Vector2(1.1, 2.3) if door else Vector2(0.9, 1.1)
				ParkMesh.box(_plain, LandmarkParts.up(at, low + y + (size.y * 0.5 if door else 1.75)), Vector3(size.x + 0.24, size.y + 0.24, 0.10), Color(0.14, 0.085, 0.055), _turned(way))
				ParkMesh.box(_plain, LandmarkParts.up(at + out * 0.03, low + y + (size.y * 0.5 if door else 1.75)), Vector3(size.x, size.y, 0.10), Color(0.045, 0.035, 0.03), _turned(way))
	parts.slab(LandmarkParts.grown(ring, 0.5), top, top + 0.22, Color(0.27, 0.20, 0.16))


func _cannon(at: Vector2, to: Vector2) -> void:
	var y: float = _map.ground_at(at)
	var way: Vector2 = (to - at).normalized()
	var side := Vector2(-way.y, way.x)
	var wood := Color(0.24, 0.14, 0.085)
	for hand: float in [1.0, -1.0]:
		ParkMesh.beam(_plain, LandmarkParts.up(at + side * 0.3 * hand - way * 0.7, y + 0.35), LandmarkParts.up(at + side * 0.3 * hand + way * 0.6, y + 0.5), 0.2, wood)
		for end: float in [-0.5, 0.45]:
			ParkMesh.box(_plain, LandmarkParts.up(at + side * 0.45 * hand + way * end, y + 0.18), Vector3(0.12, 0.36, 0.36), wood, _turned(side))
	var from := LandmarkParts.up(at - way * 0.9, y + 0.72)
	var points: Array = [[0.0, 0.10], [0.05, 0.21], [0.9, 0.19], [1.5, 0.155], [2.2, 0.13], [2.25, 0.17], [2.4, 0.17]]
	var ahead: Vector3 = (LandmarkParts.up(way, 0.0) + Vector3.UP * 0.07).normalized()
	var over: Vector3 = ahead.cross(LandmarkParts.up(side, 0.0)).normalized()
	for n: int in points.size() - 1:
		for k: int in 12:
			var ring: Array[Vector3] = []
			for corner: Vector2i in [Vector2i(n, k), Vector2i(n, k + 1), Vector2i(n + 1, k + 1), Vector2i(n + 1, k)]:
				var angle: float = TAU * corner.y / 12.0
				ring.append(from + ahead * float(points[corner.x][0]) + (LandmarkParts.up(side, 0.0) * cos(angle) + over * sin(angle)) * float(points[corner.x][1]))
			ParkMesh.quad(_plain, ring[0], ring[1], ring[2], ring[3], (ring[0] + ring[1]) * 0.5 - (from + ahead * float(points[n][0])), IRON)
