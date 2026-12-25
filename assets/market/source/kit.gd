extends RefCounted
## Collects the triangles of one surface: parametric sheets, balls, boxes, round sticks and whole
## meshes, all with places in an atlas.

const Atlas := preload("res://assets/market/atlas.gd")

var points := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var colours := PackedColorArray()
var indices := PackedInt32Array()


func triangles() -> int:
	return indices.size() / 3


## `shape` gives a place for u and v from 0 to 1; u and v also run through `picture`.
## `out` tells which side is the outer one; zero for a closed thing round its own middle.
## `picture_at` may give another place in the picture than (u, v).
func sheet(columns: int, rows: int, shape: Callable, picture: Rect2, at := Transform3D.IDENTITY, colour := Color.WHITE,
		out := Vector3.ZERO, picture_at := Callable()) -> void:
	var here := PackedVector3Array()
	var tex := PackedVector2Array()
	for row: int in rows + 1:
		for column: int in columns + 1:
			var u: float = float(column) / columns
			var v: float = float(row) / rows
			here.append(at * (shape.call(u, v) as Vector3))
			var p: Vector2 = picture_at.call(u, v) if picture_at.is_valid() else Vector2(u, v)
			tex.append(picture.position + p.clamp(Vector2.ZERO, Vector2.ONE) * picture.size)
	var corners := PackedInt32Array()
	for row: int in rows:
		for column: int in columns:
			var a: int = row * (columns + 1) + column
			var b: int = a + columns + 1
			corners.append_array([a, a + 1, b + 1, a, b + 1, b])
	_add(here, tex, corners, colour, (at.basis * out) if out != Vector3.ZERO else Vector3.ZERO)


## Takes the triangles, smooths them where they share a place and turns them all to one side.
func _add(here: PackedVector3Array, tex: PackedVector2Array, corners: PackedInt32Array, colour: Color, out: Vector3) -> void:
	var same: Dictionary = {}
	var of := PackedInt32Array()
	for n: int in here.size():
		var key := Vector3i((here[n] * 20000.0).round())
		if not same.has(key):
			same[key] = same.size()
		of.append(same[key])
	var sum := PackedVector3Array()
	sum.resize(same.size())
	var middle := Vector3.ZERO
	for p: Vector3 in here:
		middle += p / here.size()
	var kept := PackedInt32Array()
	var vote: float = 0.0
	for t: int in range(0, corners.size(), 3):
		var a: Vector3 = here[corners[t]]
		var b: Vector3 = here[corners[t + 1]]
		var c: Vector3 = here[corners[t + 2]]
		var face: Vector3 = (b - a).cross(c - a)
		if face.length_squared() < 1e-13:
			continue
		for k: int in 3:
			kept.append(corners[t + k])
			sum[of[corners[t + k]]] += face
		vote += face.dot(out if out != Vector3.ZERO else (a + b + c) / 3.0 - middle)
	var way: float = 1.0 if vote >= 0.0 else -1.0
	var first: int = points.size()
	for n: int in here.size():
		points.append(here[n])
		uvs.append(tex[n])
		colours.append(colour)
		var normal: Vector3 = sum[of[n]] * way
		normals.append(normal.normalized() if normal.length_squared() > 1e-20 else Vector3.UP)
	for t: int in range(0, kept.size(), 3):
		var a: int = kept[t]
		var b: int = kept[t + 1]
		var c: int = kept[t + 2]
		# Godot's front faces go round clockwise, seen from where the normal points.
		var face: Vector3 = (here[b] - here[a]).cross(here[c] - here[a])
		if face.dot(normals[first + a] + normals[first + b] + normals[first + c]) > 0.0:
			indices.append_array([first + a, first + c, first + b])
		else:
			indices.append_array([first + a, first + b, first + c])


## An egg, a ball, a fruit: poles along its own Y. `form` may move each point of the unit ball.
func ball(at: Transform3D, half: Vector3, picture: Rect2, parts: int, rings: int, colour := Color.WHITE, form := Callable()) -> void:
	sheet(parts, rings, func(u: float, v: float) -> Vector3:
		var p: Vector3 = Vector3.UP.rotated(Vector3.RIGHT, PI * v).rotated(Vector3.UP, TAU * u)
		if v <= 0.0 or v >= 1.0:
			p = Vector3(0.0, 1.0 if v <= 0.0 else -1.0, 0.0)
		if form.is_valid():
			p = form.call(p)
		return p * half, picture, at, colour)


## A block with its own flat faces. The picture's u runs along its longest side.
func box(at: Transform3D, size: Vector3, picture: Rect2, colour := Color.WHITE) -> void:
	for axis: int in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			var a: int = (axis + 1) % 3
			var b: int = (axis + 2) % 3
			if size[b] > size[a]:
				var swap: int = a
				a = b
				b = swap
			sheet(1, 1, func(u: float, v: float) -> Vector3:
				var p := Vector3.ZERO
				p[axis] = way * size[axis] * 0.5
				p[a] = (u - 0.5) * size[a]
				p[b] = (v - 0.5) * size[b]
				return p, picture, at, colour, out)


## A round stick through `line`, thick as `radii` at those places; u round it, v along it.
func stick(line: PackedVector3Array, radii: PackedFloat32Array, picture: Rect2, sides: int, colour := Color.WHITE,
		at := Transform3D.IDENTITY, ends := false, end_picture := Rect2()) -> void:
	var n: int = line.size()
	var frames: Array[Basis] = []
	var side := Vector3.ZERO
	for k: int in n:
		var along: Vector3 = (line[mini(k + 1, n - 1)] - line[maxi(k - 1, 0)]).normalized()
		if k == 0:
			side = along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.FORWARD).normalized()
		side = (side - along * side.dot(along)).normalized()
		frames.append(Basis(side, along, side.cross(along)))
	sheet(sides, n - 1, func(u: float, v: float) -> Vector3:
		var k: int = roundi(v * (n - 1))
		var turn: float = TAU * u if u < 1.0 else 0.0
		return line[k] + (frames[k].x * cos(turn) + frames[k].z * sin(turn)) * radii[k], picture, at, colour)
	if ends:
		for k: int in [0, n - 1]:
			var along: Vector3 = frames[k].y * (-1.0 if k == 0 else 1.0)
			sheet(sides, 1, func(u: float, v: float) -> Vector3:
				var turn: float = TAU * u if u < 1.0 else 0.0
				return line[k] + (frames[k].x * cos(turn) + frames[k].z * sin(turn)) * radii[k] * v, end_picture, at, colour, along,
				func(u: float, v: float) -> Vector2:
					return Vector2(0.5, 0.5) + Vector2(cos(TAU * u), sin(TAU * u)) * v * 0.5)


## A thing turned round Y from a line of (radius, height) points.
func turned(at: Transform3D, line: PackedVector2Array, picture: Rect2, sides: int, colour := Color.WHITE, form := Callable()) -> void:
	var n: int = line.size()
	sheet(sides, n - 1, func(u: float, v: float) -> Vector3:
		var k: int = roundi(v * (n - 1))
		var turn: float = TAU * u if u < 1.0 else 0.0
		var p := Vector3(cos(turn) * line[k].x, line[k].y, sin(turn) * line[k].x)
		return form.call(p) if form.is_valid() else p, picture, at, colour, Vector3.ZERO)


## A whole mesh; with `picture`, its own places (0 to 1) are moved into that part of the atlas.
func mesh(of: Mesh, at: Transform3D, picture := Rect2(), colour := Color.WHITE) -> void:
	var arrays: Array = of.surface_get_arrays(0)
	var turn: Basis = at.basis.inverse().transposed()
	var first: int = points.size()
	var from_uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var from_colour: Variant = arrays[Mesh.ARRAY_COLOR]
	for n: int in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		points.append(at * (arrays[Mesh.ARRAY_VERTEX][n] as Vector3))
		normals.append((turn * (arrays[Mesh.ARRAY_NORMAL][n] as Vector3)).normalized())
		var p: Vector2 = from_uv[n]
		if picture.size != Vector2.ZERO:
			p = picture.position + p.clamp(Vector2.ZERO, Vector2.ONE) * picture.size
		uvs.append(p)
		colours.append(colour if from_colour == null else colour * (from_colour[n] as Color))
	var own: Variant = arrays[Mesh.ARRAY_INDEX]
	if own == null:
		for n: int in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			indices.append(first + n)
	else:
		for n: int in (own as PackedInt32Array):
			indices.append(first + n)


## Adds what is collected to `into` as a new surface, with tangents for the normal map.
func commit(into: ArrayMesh) -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var plain := ArrayMesh.new()
	plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var tool := SurfaceTool.new()
	tool.create_from(plain, 0)
	tool.generate_tangents()
	tool.commit(into, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
