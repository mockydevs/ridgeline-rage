class_name ParkMesh
extends RefCounted
## Flat-shaded solids for the park's buildings, put into a SurfaceTool that makes triangles. Every
## face is turned outwards here, so callers need not mind the winding.


static func triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, colour: Color,
		uv_a: Vector2 = Vector2.ZERO, uv_b: Vector2 = Vector2.ZERO, uv_c: Vector2 = Vector2.ZERO) -> void:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.length_squared() < 1e-12:
		return
	normal = normal.normalized()
	var points: Array[Vector3] = [a, b, c]
	var uvs: Array[Vector2] = [uv_a, uv_b, uv_c]
	# Godot's front faces run clockwise: their cross product points away from the viewer.
	if normal.dot(out) > 0.0:
		points = [a, c, b]
		uvs = [uv_a, uv_c, uv_b]
	else:
		normal = -normal
	for n: int in 3:
		tool.set_color(colour)
		tool.set_normal(normal)
		tool.set_uv(uvs[n])
		tool.add_vertex(points[n])


static func quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, colour: Color) -> void:
	triangle(tool, a, b, c, out, colour)
	triangle(tool, a, c, d, out, colour)


static func box(tool: SurfaceTool, at: Vector3, size: Vector3, colour: Color, turned: Basis = Basis.IDENTITY) -> void:
	for face: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var u: Vector3 = Vector3.UP if absf(face.y) < 0.5 else Vector3.BACK
		var v: Vector3 = face.cross(u)
		var middle: Vector3 = face * size * 0.5
		var corners: Array[Vector3] = []
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners.append(at + turned * (middle + u * size * 0.5 * corner.x + v * size * 0.5 * corner.y))
		quad(tool, corners[0], corners[1], corners[2], corners[3], turned * face, colour)


## A bar of square section from one point to another.
static func beam(tool: SurfaceTool, from: Vector3, to: Vector3, thick: float, colour: Color) -> void:
	var along: Vector3 = to - from
	var side: Vector3 = along.cross(Vector3.UP if absf(along.normalized().y) < 0.99 else Vector3.RIGHT).normalized()
	var turned := Basis(side, along.normalized().cross(side).normalized() * -1.0, along.normalized())
	box(tool, (from + to) * 0.5, Vector3(thick, thick, along.length()), colour, turned)


## A round (or many-sided) post or cone, standing on `foot`.
static func post(tool: SurfaceTool, foot: Vector3, high: float, low_radius: float, top_radius: float, sides: int, colour: Color) -> void:
	for n: int in sides:
		var a := Vector3(cos(TAU * n / sides), 0.0, sin(TAU * n / sides))
		var b := Vector3(cos(TAU * (n + 1) / sides), 0.0, sin(TAU * (n + 1) / sides))
		var up: Vector3 = foot + Vector3.UP * high
		quad(tool, foot + a * low_radius, foot + b * low_radius, up + b * top_radius, up + a * top_radius, a + b, colour)
		triangle(tool, up, up + a * top_radius, up + b * top_radius, Vector3.UP, colour)


## A shape drawn across (x, y) and pushed from z0 to z1, its ends closed.
static func extrude(tool: SurfaceTool, shape: PackedVector2Array, z0: float, z1: float, colour: Color) -> void:
	var turn: float = 0.0
	for n: int in shape.size():
		turn += shape[n].cross(shape[(n + 1) % shape.size()])
	for n: int in shape.size():
		var a: Vector2 = shape[n]
		var b: Vector2 = shape[(n + 1) % shape.size()]
		var edge: Vector2 = b - a
		var out := Vector3(edge.y, -edge.x, 0.0) * signf(turn)
		quad(tool, Vector3(a.x, a.y, z0), Vector3(b.x, b.y, z0), Vector3(b.x, b.y, z1), Vector3(a.x, a.y, z1), out, colour)
	var ends: PackedInt32Array = Geometry2D.triangulate_polygon(shape)
	for n: int in range(0, ends.size(), 3):
		for z: float in [z0, z1]:
			triangle(tool, Vector3(shape[ends[n]].x, shape[ends[n]].y, z), Vector3(shape[ends[n + 1]].x, shape[ends[n + 1]].y, z),
					Vector3(shape[ends[n + 2]].x, shape[ends[n + 2]].y, z), Vector3(0.0, 0.0, -1.0 if z == z0 else 1.0), colour)


## Metres from a point to the nearest of some lines on the map. A line is [[x, z], ...] or a road of
## RegionMap.roads(), {"points": [...]}; points may also be Vector2.
static func to_lines(at: Vector2, lines: Array) -> float:
	var nearest: float = INF
	for line: Variant in lines:
		var points: Variant = line["points"] if line is Dictionary else line
		for n: int in range(1, points.size()):
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(at, _flat(points[n - 1]), _flat(points[n]))
			nearest = minf(nearest, at.distance_to(closest))
	return nearest


static func _flat(point: Variant) -> Vector2:
	if point is Vector2:
		return point
	if point is Vector3:
		return Vector2(point.x, point.z)
	return Vector2(point[0], point[1])
