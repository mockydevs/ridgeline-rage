class_name LandmarkParts
extends RefCounted
## What the landmarks of a city are put together from: walls, panes, fins, bands, roofs, gables and domes on an outline.
## An outline runs so that its edges have the open air at (edge.y, -edge.x), as the footprints of the map do.

var stone := SurfaceTool.new()
var glass := SurfaceTool.new()
var faces := PackedVector3Array() ## to run into


func _init() -> void:
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)


static func up(at: Vector2, y: float) -> Vector3:
	return Vector3(at.x, y, at.y)


static func turned_right(ring: PackedVector2Array) -> PackedVector2Array:
	var area: float = 0.0
	for i: int in ring.size():
		area += ring[i].cross(ring[(i + 1) % ring.size()])
	if area < 0.0:
		ring.reverse()
	return ring


## Edges: 0 on the side of -across, 1 of +along, 2 of +across, 3 of -along.
static func block(centre: Vector2, along: Vector2, half_long: float, half_wide: float) -> PackedVector2Array:
	var u: Vector2 = along.normalized() * half_long
	var v: Vector2 = Vector2(-along.y, along.x).normalized() * half_wide
	return PackedVector2Array([centre - u - v, centre + u - v, centre + u + v, centre - u + v])


static func circle(centre: Vector2, radius: float, sides: int) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for n: int in sides:
		ring.append(centre + Vector2.from_angle(TAU * n / sides) * radius)
	return ring


static func out_of(ring: PackedVector2Array, i: int) -> Vector2:
	var edge: Vector2 = ring[(i + 1) % ring.size()] - ring[i]
	return Vector2(edge.y, -edge.x).normalized()


## The outline `far` metres further out, corner for corner.
static func grown(ring: PackedVector2Array, far: float) -> PackedVector2Array:
	var wider := PackedVector2Array()
	for i: int in ring.size():
		var before: Vector2 = out_of(ring, (i + ring.size() - 1) % ring.size())
		var after: Vector2 = out_of(ring, i)
		var half: Vector2 = (before + after).normalized()
		wider.append(ring[i] + half * far / maxf(half.dot(after), 0.45))
	return wider


static func scaled(ring: PackedVector2Array, by: float) -> PackedVector2Array:
	var smaller := PackedVector2Array()
	for at: Vector2 in ring:
		smaller.append(at * by)
	return smaller


func wall(ring: PackedVector2Array, from: float, to: float, colour: Color, only: Array = []) -> void:
	for i: int in ring.size():
		if only.is_empty() or only.has(i):
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % ring.size()]
			ParkMesh.quad(stone, up(a, from), up(b, from), up(b, to), up(a, to), up(out_of(ring, i), 0.0), colour)


func roof(ring: PackedVector2Array, y: float, colour: Color, way: Vector3 = Vector3.UP) -> void:
	var parts: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
	for n: int in range(0, parts.size(), 3):
		ParkMesh.triangle(stone, up(ring[parts[n]], y), up(ring[parts[n + 1]], y), up(ring[parts[n + 2]], y), way, colour)


## A plate on the outline.
func slab(ring: PackedVector2Array, from: float, to: float, colour: Color) -> void:
	wall(ring, from, to, colour)
	roof(ring, to, colour.lightened(0.05))
	roof(ring, from, colour.darkened(0.3), Vector3.DOWN)


## Windows in a wall: `storey` metres high and about `bay` wide.
func panes(ring: PackedVector2Array, from: float, to: float, storey: float, bay: float, tint: Color, only: Array = []) -> void:
	for i: int in ring.size():
		if only.is_empty() or only.has(i):
			var a: Vector2 = ring[i]
			var b: Vector2 = ring[(i + 1) % ring.size()]
			var many: float = maxf(roundf(a.distance_to(b) / bay), 1.0)
			pane([up(a, from), up(b, from), up(b, to), up(a, to)], up(out_of(ring, i), 0.0),
					[Vector2(i * 31.0, 0.0), Vector2(i * 31.0 + many, 0.0), Vector2(i * 31.0 + many, (to - from) / storey), Vector2(i * 31.0, (to - from) / storey)], tint)


func pane(at: Array, out: Vector3, uv: Array, tint: Color) -> void:
	ParkMesh.triangle(glass, at[0], at[1], at[2], out, tint, uv[0], uv[1], uv[2])
	ParkMesh.triangle(glass, at[0], at[2], at[3], out, tint, uv[0], uv[2], uv[3])


## Upright ribs along the walls, one at every corner of a long edge and the rest evenly between.
func fins(ring: PackedVector2Array, from: float, to: float, apart: float, wide: float, deep: float, colour: Color, only: Array = []) -> void:
	for i: int in ring.size():
		if not only.is_empty() and not only.has(i):
			continue
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var long: float = a.distance_to(b)
		if long < wide * 1.2:
			wall(grown(ring, deep * 0.4), from, to, colour, [i])
			continue
		var along: Vector2 = (b - a) / long
		var out: Vector2 = out_of(ring, i)
		var many: int = maxi(roundi((long - wide) / apart), 1)
		for n: int in many + 1:
			fin(a + along * (wide * 0.5 + (long - wide) * n / many), along, out, from, to, wide, deep, colour)


func fin(at: Vector2, along: Vector2, out: Vector2, from: float, to: float, wide: float, deep: float, colour: Color) -> void:
	var side: Vector2 = along * wide * 0.5
	var front: Vector2 = out * deep
	ParkMesh.quad(stone, up(at - side + front, from), up(at + side + front, from), up(at + side + front, to), up(at - side + front, to), up(out, 0.0), colour)
	for hand: float in [1.0, -1.0]:
		ParkMesh.quad(stone, up(at + side * hand, from), up(at + side * hand + front, from), up(at + side * hand + front, to), up(at + side * hand, to), up(along * hand, 0.0), colour.darkened(0.1))
	ParkMesh.quad(stone, up(at - side, to), up(at + side, to), up(at + side + front, to), up(at - side + front, to), Vector3.UP, colour.lightened(0.08))


## Level belts round the walls, one every `apart` metres.
func bands(ring: PackedVector2Array, from: float, to: float, apart: float, high: float, deep: float, colour: Color, only: Array = []) -> void:
	var wider: PackedVector2Array = grown(ring, deep)
	for n: int in roundi((to - from) / apart):
		var y: float = from + n * apart
		wall(wider, y, y + high, colour, only)
		for i: int in ring.size():
			if only.is_empty() or only.has(i):
				var next: int = (i + 1) % ring.size()
				ParkMesh.quad(stone, up(ring[i], y + high), up(ring[next], y + high), up(wider[next], y + high), up(wider[i], y + high), Vector3.UP, colour.lightened(0.06))
				ParkMesh.quad(stone, up(ring[i], y), up(ring[next], y), up(wider[next], y), up(wider[i], y), Vector3.DOWN, colour.darkened(0.35))


## Turned on a wheel: points (metres from the middle, height) from the bottom up.
func lathe(centre: Vector2, line: Array, sides: int, colour: Color) -> void:
	for n: int in sides:
		var a: Vector2 = Vector2.from_angle(TAU * n / sides)
		var b: Vector2 = Vector2.from_angle(TAU * (n + 1) / sides)
		for k: int in line.size() - 1:
			var low: Vector2 = line[k]
			var top: Vector2 = line[k + 1]
			var out: Vector3 = up((a + b) * (top.y - low.y), (low.x - top.x) * 2.0)
			ParkMesh.quad(stone, up(centre + a * low.x, low.y), up(centre + b * low.x, low.y), up(centre + b * top.x, top.y), up(centre + a * top.x, top.y), out, colour)


func dome(centre: Vector2, foot: float, radius: float, colour: Color) -> void:
	var line: Array = [Vector2(radius * 0.94, foot), Vector2(radius * 0.94, foot + radius * 0.28)]
	for n: int in 9:
		var angle: float = lerpf(-0.12, PI * 0.5, n / 8.0)
		line.append(Vector2(cos(angle) * radius * 1.02, foot + radius * (0.42 + sin(angle) * 1.02)))
	line.append(Vector2(0.0, foot + radius * 1.56))
	lathe(centre, line, 24, colour)
	lathe(centre, [Vector2(0.05 * radius, foot + radius * 1.4), Vector2(0.02 * radius, foot + radius * 1.95), Vector2(0.0, foot + radius * 2.0)], 6, Color(0.62, 0.48, 0.16))


## A hall under a gabled roof, its ridge along `along`: piers with tall windows between them, and gables with upright ribs.
func hall(centre: Vector2, along: Vector2, half_long: float, half_wide: float, eave: float, ridge: float, look: Dictionary) -> void:
	var ring: PackedVector2Array = block(centre, along, half_long, half_wide)
	var u: Vector2 = along.normalized()
	var v := Vector2(-u.y, u.x)
	panes(ring, 0.0, eave, eave / 4.0, 1.3, look["glass"], [0, 2])
	fins(ring, 0.0, eave, 2.6, 1.0, 1.1, look["wall"], [0, 2])
	for end: float in [1.0, -1.0]:
		var middle: Vector2 = centre + u * half_long * end
		var out: Vector3 = up(u * end, 0.0)
		# The end wall stands back; a frame in the shape of the gable stands before it.
		var deep: Vector2 = -u * end * 1.0
		pane([up(middle + deep - v * half_wide, 0.0), up(middle + deep + v * half_wide, 0.0), up(middle + deep + v * half_wide, eave), up(middle + deep - v * half_wide, eave)], out,
				[Vector2.ZERO, Vector2(12.0, 0.0), Vector2(12.0, 4.0), Vector2(0.0, 4.0)], look["glass"])
		ParkMesh.triangle(stone, up(middle + deep - v * half_wide, eave), up(middle + deep + v * half_wide, eave), up(middle + deep, ridge), out, (look["wall"] as Color).darkened(0.25))
		var many: int = 11
		for n: int in many:
			var x: float = lerpf(-0.78, 0.78, n / float(many - 1)) * half_wide
			fin(middle + deep + v * x, v, u * end, 0.0, lerpf(ridge, eave, absf(x) / half_wide) - 0.8, 0.55, 0.7, look["rib"])
		for hand: float in [1.0, -1.0]:
			fin(middle + deep + v * hand * (half_wide - 0.9), v, u * end, 0.0, eave, 1.8, 1.5, look["wall"])
	var over: float = half_long + 0.8
	var low: float = eave - (ridge - eave) * 0.9 / half_wide
	for hand: float in [1.0, -1.0]:
		var foot: Vector2 = v * hand * (half_wide + 0.9)
		var out: Vector3 = up(v * hand * (ridge - eave), half_wide)
		for y: float in [0.0, 0.55]:
			ParkMesh.quad(stone, up(centre - u * over, ridge + y), up(centre + u * over, ridge + y), up(centre + u * over + foot, low + y), up(centre - u * over + foot, low + y), out if y > 0.0 else -out, look["roof"])
		ParkMesh.quad(stone, up(centre - u * over + foot, low), up(centre + u * over + foot, low), up(centre + u * over + foot, low + 0.55), up(centre - u * over + foot, low + 0.55), up(v * hand, 0.0), look["wall"])
		for end: float in [1.0, -1.0]:
			ParkMesh.quad(stone, up(centre + u * over * end, ridge), up(centre + u * over * end + foot, low), up(centre + u * over * end + foot, low + 0.55), up(centre + u * over * end, ridge + 0.55), up(u * end, 0.0), look["wall"])


## A wall of rough blocks, no two quite alike. slope: metres it narrows on either side from bottom to top, for gables.
func blocks(a: Vector2, b: Vector2, from: float, to: float, colour: Color, out: Vector2, slope: float = 0.0) -> void:
	var way: Vector2 = (b - a).normalized()
	var rows: int = maxi(roundi((to - from) / 0.6), 1)
	for row: int in rows:
		var low: float = lerpf(from, to, row / float(rows))
		var top: float = lerpf(from, to, (row + 1) / float(rows))
		var ends: Array[Vector2] = [a + way * slope * row / rows, b - way * slope * row / rows, a + way * slope * (row + 1) / rows, b - way * slope * (row + 1) / rows]
		var many: int = maxi(roundi(ends[0].distance_to(ends[1]) / 1.5), 1)
		for n: int in many:
			var u: float = (n + (0.35 if row % 2 == 1 and n > 0 else 0.0)) / many
			var v: float = (n + 1 + (0.35 if row % 2 == 1 and n < many - 1 else 0.0)) / many
			var shade: float = (hash(Vector3i(roundi(a.x + b.y), row, n)) % 100) / 100.0
			ParkMesh.quad(stone, up(ends[0].lerp(ends[1], u), low), up(ends[0].lerp(ends[1], v), low), up(ends[2].lerp(ends[3], v), top), up(ends[2].lerp(ends[3], u), top),
					up(out, 0.0), colour.darkened(0.20 * (shade - 0.35)) if shade > 0.35 else colour.lightened(0.10 * shade))


## Walls and a lid for wheels and people to run into.
func solid(ring: PackedVector2Array, from: float, to: float) -> void:
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		faces.append_array([up(a, from), up(b, from), up(b, to), up(a, from), up(b, to), up(a, to)])
	var parts: PackedInt32Array = Geometry2D.triangulate_polygon(ring)
	for n: int in parts:
		faces.append(up(ring[n], to))
