class_name MeshKit
extends RefCounted
## Collects closed shapes into one surface per material. Everything is authored in bike space and
## moved into the owning node's space at commit, so part builders never think about pivots.

const SIDE_SCALE: Array[float] = [1.2, 0.75, 0.24]
const AO_CELL: float = 0.035
## Occlusion grid, generously larger than any bike: cell counts and the cell at its low corner.
const AO_SIZE := Vector3i(48, 64, 96)
const AO_LOW := Vector3i(-24, -6, -48)

var detail: int = 0 ## 0 full, 1 medium, 2 distant
var tag: float = 0.0 ## written to vertex colour green: scuffing on tyre blocks
var heat_origin := Vector3.INF ## when set, green instead fades with distance from here (exhaust tint)
var look: BikeLook ## colours for the material roles; only needed when roles are used

var _sculpted: Array[Dictionary] = []

var _verts: Dictionary[Material, PackedVector3Array] = {}
var _normals: Dictionary[Material, PackedVector3Array] = {}
var _uvs: Dictionary[Material, PackedVector2Array] = {}
var _indices: Dictionary[Material, PackedInt32Array] = {}
var _tags: Dictionary[Material, PackedFloat32Array] = {}


func _init(level: int = 0) -> void:
	detail = level


## Segment count for round shapes at the current detail.
func sides(full: int, least: int = 3) -> int:
	return maxi(least, roundi(full * SIDE_SCALE[detail]))


## Adds a closed, consistently wound shape. Shared vertices shade smooth, duplicated ones give a
## hard edge. Orientation is fixed from the enclosed volume, so callers need not care about it.
func raw(mat: Material, verts: PackedVector3Array, tris: PackedInt32Array,
		tags: PackedFloat32Array = PackedFloat32Array()) -> void:
	var count: int = verts.size()
	if count < 3:
		return
	var centre := Vector3.ZERO
	for v: Vector3 in verts:
		centre += v
	centre /= count
	var normals := PackedVector3Array()
	normals.resize(count)
	var volume: float = 0.0
	var kept := PackedInt32Array()
	var faces := PackedVector3Array()
	for t: int in range(0, tris.size(), 3):
		var a: Vector3 = verts[tris[t]]
		var b: Vector3 = verts[tris[t + 1]]
		var c: Vector3 = verts[tris[t + 2]]
		# Area weighted, so wide flat faces stay flat and only the narrow bevels round off.
		var n: Vector3 = (b - a).cross(c - a)
		if n.length_squared() < 1e-14:
			continue
		volume += (a - centre).dot((b - centre).cross(c - centre))
		faces.append(n.normalized())
		for k: int in 3:
			normals[tris[t + k]] += n
			kept.append(tris[t + k])
	var flip: float = -1.0 if volume < 0.0 else 1.0
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for v: Vector3 in verts:
		lo = lo.min(v)
		hi = hi.max(v)
	var span: Vector3 = (hi - lo).max(Vector3(0.001, 0.001, 0.001))
	if not _verts.has(mat):
		_verts[mat] = PackedVector3Array()
		_normals[mat] = PackedVector3Array()
		_uvs[mat] = PackedVector2Array()
		_indices[mat] = PackedInt32Array()
		_tags[mat] = PackedFloat32Array()
	var base: int = _verts[mat].size()
	# Built in local arrays and appended once: per element dictionary lookups dominate otherwise.
	var uvs := PackedVector2Array()
	uvs.resize(count)
	var shade := PackedFloat32Array()
	shade.resize(count)
	var fade: bool = heat_origin != Vector3.INF
	for i: int in count:
		var v: Vector3 = verts[i]
		# Side view position inside this shape's box: body graphics are drawn in this space.
		uvs[i] = Vector2((v.z - lo.z) / span.z, (v.y - lo.y) / span.y)
		shade[i] = tags[i] if not tags.is_empty() else clampf(1.0 - v.distance_to(heat_origin) / 0.6, 0.0, 1.0) if fade else tag
	# Where averaging crossed too sharp an edge, give that corner its own hard edged vertex.
	for i: int in count:
		normals[i] = normals[i].normalized() * flip
	for t: int in faces.size():
		var face: Vector3 = faces[t] * flip
		for k: int in 3:
			var i: int = kept[t * 3 + k]
			if normals[i].dot(face) < 0.3:
				kept[t * 3 + k] = verts.size()
				verts.append(verts[i])
				normals.append(face)
				uvs.append(uvs[i])
				shade.append(shade[i])
	_verts[mat].append_array(verts)
	_normals[mat].append_array(normals)
	_uvs[mat].append_array(uvs)
	_tags[mat].append_array(shade)
	# Godot treats clockwise triangles as front faces.
	var second: int = 2 if flip > 0.0 else 1
	var order := PackedInt32Array()
	order.resize(kept.size())
	for t: int in range(0, kept.size(), 3):
		order[t] = base + kept[t]
		order[t + 1] = base + kept[t + second]
		order[t + 2] = base + kept[t + 3 - second]
	_indices[mat].append_array(order)


## Skins a list of equally sized closed rings.
func loft(mat: Material, rings: Array[PackedVector3Array], caps: bool = true) -> void:
	var n: int = rings[0].size()
	var verts := PackedVector3Array()
	var tris := PackedInt32Array()
	for ring: PackedVector3Array in rings:
		verts.append_array(ring)
	for r: int in rings.size() - 1:
		for i: int in n:
			var a: int = r * n + i
			var b: int = r * n + (i + 1) % n
			tris.append_array(PackedInt32Array([a, b, b + n, a, b + n, a + n]))
	if caps:
		for end: int in 2:
			var ring: PackedVector3Array = rings[0] if end == 0 else rings[rings.size() - 1]
			var base: int = verts.size()
			var mid := Vector3.ZERO
			for v: Vector3 in ring:
				mid += v
			verts.append_array(ring)
			verts.append(mid / n)
			for i: int in n:
				var j: int = (i + 1) % n
				if end == 0:
					tris.append_array(PackedInt32Array([base + j, base + i, base + n]))
				else:
					tris.append_array(PackedInt32Array([base + i, base + j, base + n]))
	raw(mat, verts, tris)


## Round tube along a path. radii has one value, or one per path point.
func tube(mat: Material, path: PackedVector3Array, radii: PackedFloat32Array, full_sides: int = 10) -> void:
	var n: int = sides(full_sides)
	var rings: Array[PackedVector3Array] = []
	var side := Vector3.ZERO
	for p: int in path.size():
		var dir: Vector3 = (path[mini(p + 1, path.size() - 1)] - path[maxi(p - 1, 0)]).normalized()
		if p == 0:
			side = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT)
		# Carry the previous side vector forward so the tube does not twist.
		side = (side - dir * side.dot(dir)).normalized()
		var other: Vector3 = dir.cross(side)
		var radius: float = radii[mini(p, radii.size() - 1)]
		var ring := PackedVector3Array()
		for i: int in n:
			var a: float = TAU * i / n
			ring.append(path[p] + (side * cos(a) + other * sin(a)) * radius)
		rings.append(ring)
	loft(mat, rings)


func rod(mat: Material, a: Vector3, b: Vector3, radius: float, full_sides: int = 8) -> void:
	tube(mat, PackedVector3Array([a, b]), PackedFloat32Array([radius]), full_sides)


## Catmull-Rom through the control points, for pipes and frame bends.
func curve(points: PackedVector3Array, steps: int = 5) -> PackedVector3Array:
	var per: int = maxi(1, roundi(steps * SIDE_SCALE[detail]))
	var out := PackedVector3Array()
	var last: int = points.size() - 1
	for i: int in last:
		for s: int in per:
			out.append(points[i].cubic_interpolate(points[i + 1], points[maxi(i - 1, 0)],
				points[mini(i + 2, last)], float(s) / per))
	out.append(points[last])
	return out


## Rounded body lofted front to back. Each station is [z, bottom y, top y, bottom half width,
## top half width, roundness]; roundness 2 is an ellipse, higher is boxier.
func body(mat: Material, stations: Array[PackedFloat32Array], full_segments: int = 20,
		x_offset: float = 0.0) -> void:
	var n: int = sides(full_segments, 6)
	var rings: Array[PackedVector3Array] = []
	for s: PackedFloat32Array in stations:
		var ring := PackedVector3Array()
		var e: float = 2.0 / s[5]
		for i: int in n:
			var a: float = TAU * (i + 0.5) / n
			var cx: float = signf(cos(a)) * pow(absf(cos(a)), e)
			var cy: float = signf(sin(a)) * pow(absf(sin(a)), e)
			var up: float = (cy + 1.0) * 0.5
			ring.append(Vector3(x_offset + cx * lerpf(s[3], s[4], up), lerpf(s[1], s[2], up), s[0]))
		rings.append(ring)
	loft(mat, rings)


## Solid of revolution. profile is a closed loop of (distance along axis, radius).
func revolve(mat: Material, centre: Vector3, axis: Vector3, profile: PackedVector2Array,
		full_segments: int = 24) -> void:
	var n: int = sides(full_segments, 6)
	var w: Vector3 = axis.normalized()
	var u: Vector3 = w.cross(Vector3.UP if absf(w.y) < 0.9 else Vector3.FORWARD).normalized()
	var v: Vector3 = w.cross(u)
	var m: int = profile.size()
	var verts := PackedVector3Array()
	var tris := PackedInt32Array()
	for i: int in n:
		var a: float = TAU * i / n
		var radial: Vector3 = u * cos(a) + v * sin(a)
		for p: Vector2 in profile:
			verts.append(centre + w * p.x + radial * p.y)
	for i: int in n:
		for k: int in m:
			var a: int = i * m + k
			var b: int = i * m + (k + 1) % m
			var c: int = ((i + 1) % n) * m + (k + 1) % m
			var d: int = ((i + 1) % n) * m + k
			tris.append_array(PackedInt32Array([a, b, c, a, c, d]))
	raw(mat, verts, tris)


## Short cylinder with bevelled rims.
func disc(mat: Material, centre: Vector3, axis: Vector3, radius: float, width: float,
		segments: int = 20) -> void:
	var h: float = width * 0.5
	var b: float = minf(h, radius) * 0.25
	if detail == 2:
		revolve(mat, centre, axis, PackedVector2Array([Vector2(-h, 0), Vector2(-h, radius), Vector2(h, radius), Vector2(h, 0)]), segments)
		return
	revolve(mat, centre, axis, PackedVector2Array([Vector2(-h, 0), Vector2(-h, radius - b),
		Vector2(-h + b, radius), Vector2(h - b, radius), Vector2(h, radius - b), Vector2(h, 0)]), segments)


## Bevelled box.
func box(mat: Material, centre: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY,
		bevel: float = 0.012) -> void:
	var h: Vector3 = size * 0.5
	var b: float = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.6)
	var rings: Array[PackedVector3Array] = []
	# Bevels narrower than a couple of millimetres never show, and cost most of a small box.
	if detail == 2 or bevel < 0.0025:
		for z: float in [-h.z, h.z]:
			rings.append(PackedVector3Array([centre + basis * Vector3(h.x, h.y, z), centre + basis * Vector3(-h.x, h.y, z),
				centre + basis * Vector3(-h.x, -h.y, z), centre + basis * Vector3(h.x, -h.y, z)]))
		loft(mat, rings)
		return
	for step: Vector2 in [Vector2(-h.z, b), Vector2(-h.z + b, 0), Vector2(h.z - b, 0), Vector2(h.z, b)]:
		var x: float = h.x - step.y
		var y: float = h.y - step.y
		var ring := PackedVector3Array()
		for p: Vector2 in [Vector2(x, y - b), Vector2(x - b, y), Vector2(-x + b, y), Vector2(-x, y - b),
				Vector2(-x, -y + b), Vector2(-x + b, -y), Vector2(x - b, -y), Vector2(x, -y + b)]:
			ring.append(centre + basis * Vector3(p.x, p.y, step.x))
		rings.append(ring)
	loft(mat, rings)


## Side panel: a side view outline of (z, y) points with thickness and a domed outer face.
## x is the inner face; side is +1 for the right of the bike and -1 for the left.
func slab(mat: Material, outline: PackedVector2Array, x: float, side: float, thickness: float,
		dome: float = 0.0) -> PackedVector3Array:
	var order: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	if order.is_empty():
		push_error("panel outline cannot be triangulated")
		return PackedVector3Array()
	var n: int = outline.size()
	var area: float = 0.0
	for i: int in n:
		area += outline[i].cross(outline[(i + 1) % n])
	var back := PackedVector3Array()
	var front := PackedVector3Array()
	var crown := PackedVector3Array()
	for i: int in n:
		var p: Vector2 = outline[i]
		back.append(Vector3(side * x, p.y, p.x))
		front.append(Vector3(side * (x + thickness), p.y, p.x))
		var before: Vector2 = (p - outline[(i + n - 1) % n]).normalized()
		var after: Vector2 = (outline[(i + 1) % n] - p).normalized()
		var turn: float = 1.0 if area > 0.0 else -1.0
		var inward: Vector2 = (before.orthogonal() + after.orthogonal()).normalized() * -turn
		var reach: float = minf(0.014, 0.35 * minf(p.distance_to(outline[(i + 1) % n]), p.distance_to(outline[(i + n - 1) % n])))
		var q: Vector2 = p + inward * (reach / maxf(0.5, sqrt((1.0 + before.dot(after)) * 0.5)))
		crown.append(Vector3(side * (x + thickness + dome), q.y, q.x))
	var verts := PackedVector3Array()
	var tris := PackedInt32Array()
	for band: Array in [[back, front], [front, crown]]:
		var base: int = verts.size()
		verts.append_array(band[0])
		verts.append_array(band[1])
		for i: int in n:
			var a: int = base + i
			var b: int = base + (i + 1) % n
			tris.append_array(PackedInt32Array([a, b, b + n, a, b + n, a + n]))
	var crown_base: int = verts.size() - n
	var back_base: int = verts.size()
	verts.append_array(back)
	for t: int in range(0, order.size(), 3):
		var i: int = order[t]
		var j: int = order[t + 1]
		var k: int = order[t + 2]
		if (outline[j] - outline[i]).cross(outline[k] - outline[i]) * area < 0.0:
			var swap: int = j
			j = k
			k = swap
		tris.append_array(PackedInt32Array([crown_base + i, crown_base + j, crown_base + k,
			back_base + i, back_base + k, back_base + j]))
	raw(mat, verts, tris)
	return crown


## Thin curved sheet swept along a centre line in the bike's mid plane (fenders, plates, screens).
## Edges hang below the centre by drop.
func shell(mat: Material, path: PackedVector3Array, widths: PackedFloat32Array, drop: float,
		thickness: float = 0.008, full_across: int = 8, round_ends: bool = true) -> void:
	if round_ends and detail < 2:
		var points := path.duplicate()
		var full := PackedFloat32Array()
		for p: int in path.size():
			full.append(widths[mini(p, widths.size() - 1)])
		for end: int in 2:
			var tip: int = 0 if end == 0 else points.size() - 1
			var out: Vector3 = (points[tip] - points[tip + (1 if end == 0 else -1)]).normalized()
			var half: float = full[tip] * 0.5
			var base: Vector3 = points[tip]
			for step: float in [0.45, 0.75, 0.94]:
				var at_tip: int = 0 if end == 0 else points.size()
				points.insert(at_tip, base + out * half * step * 0.8)
				full.insert(at_tip, half * 2.0 * sqrt(1.0 - step * step))
		path = points
		widths = full
	var across: int = sides(full_across, 2)
	var rings: Array[PackedVector3Array] = []
	for p: int in path.size():
		var dir: Vector3 = (path[mini(p + 1, path.size() - 1)] - path[maxi(p - 1, 0)]).normalized()
		var up: Vector3 = dir.cross(Vector3.RIGHT).normalized()
		if up.y < -0.001 or (absf(up.y) <= 0.001 and up.z > 0.0):
			up = -up
		var half: float = widths[mini(p, widths.size() - 1)] * 0.5
		var ring := PackedVector3Array()
		for i: int in across + 1:
			var t: float = 2.0 * i / across - 1.0
			ring.append(path[p] + Vector3(t * half, 0, 0) - up * (drop * t * t))
		var right: Vector3 = ring[ring.size() - 1]
		ring.append(right)
		ring.append(right - up * thickness)
		for i: int in across + 1:
			var t: float = 1.0 - 2.0 * i / across
			ring.append(path[p] + Vector3(t * half, 0, 0) - up * (drop * t * t + thickness))
		var left: Vector3 = ring[ring.size() - 1]
		ring.append(left)
		ring.append(ring[0])
		rings.append(ring)
	loft(mat, rings)


func triangle_count() -> int:
	var total: int = 0
	for mat: Material in _indices:
		total += _indices[mat].size() / 3
	for surface: Dictionary in _sculpted:
		total += (surface["index"] as PackedInt32Array).size() / 3
	return total


## Marks the cells this kit's surfaces pass through, for occlusion baking.
func occupy(cells: PackedByteArray) -> void:
	# Vertices alone are dense enough on these shapes. Written out inline: a call per vertex is slow.
	var inverse: float = 1.0 / AO_CELL
	var last: int = cells.size() - 1
	for mat: Material in _verts:
		for p: Vector3 in _verts[mat]:
			cells[clampi(floori(p.x * inverse) - AO_LOW.x + AO_SIZE.x * (floori(p.y * inverse) - AO_LOW.y
				+ AO_SIZE.y * (floori(p.z * inverse) - AO_LOW.z)), 0, last)] = 1
	for surface: Dictionary in _sculpted:
		for p: Vector3 in surface["verts"]:
			cells[clampi(floori(p.x * inverse) - AO_LOW.x + AO_SIZE.x * (floori(p.y * inverse) - AO_LOW.y
				+ AO_SIZE.y * (floori(p.z * inverse) - AO_LOW.z)), 0, last)] = 1


static func _cell(p: Vector3) -> int:
	var c: Vector3i = (Vector3i((p / AO_CELL).floor()) - AO_LOW).clamp(Vector3i.ZERO, AO_SIZE - Vector3i.ONE)
	return c.x + AO_SIZE.x * (c.y + AO_SIZE.y * c.z)


## How open the space in front of a surface is: 1 clear, lower in crevices. facing, side and other
## are index steps along the three axes of the grid.
static func _openness(cells: PackedByteArray, cell: int, facing: int, side: int, other: int) -> float:
	var near: int = cell + facing * 2
	var last: int = cells.size()
	var hits: float = 0.0
	for offset: int in [0, side * 2, -side * 2, other * 2, -other * 2]:
		var at: int = near + offset
		if at >= 0 and at < last:
			hits += cells[at]
	var far: int = cell + facing * 4
	if far >= 0 and far < last:
		hits += cells[far] * 0.6
	return 1.0 - 0.6 * hits / 5.6


## One surface per material, expressed in the space of a node placed at rest. CUSTOM0 keeps the
## bike space position and COLOR holds baked occlusion and the per shape tag.
## record, when given, collects each surface for replay().
func commit(rest: Transform3D, cells: PackedByteArray = PackedByteArray(), mesh: ArrayMesh = ArrayMesh.new(),
		record: Array = []) -> ArrayMesh:
	var into: Transform3D = rest.affine_inverse()
	var cache: Dictionary[int, float] = {}
	var steps: PackedInt32Array = [1, AO_SIZE.x, AO_SIZE.x * AO_SIZE.y]
	var roles: Array = [] ## per surface: [material role, baked map], both "" for fixed materials
	for mat: Material in _verts:
		var v: PackedVector3Array = _verts[mat]
		var n: PackedVector3Array = _normals[mat]
		var count: int = v.size()
		var colors := PackedColorArray()
		colors.resize(count)
		var tags: PackedFloat32Array = _tags[mat]
		var bake: bool = detail < 2 and not cells.is_empty()
		for i: int in count:
			var p: Vector3 = v[i]
			var ao: float = 1.0
			if bake:
				var normal: Vector3 = n[i]
				var axis: int = normal.abs().max_axis_index()
				var towards: int = 1 if normal[axis] > 0.0 else -1
				var cell: int = _cell(p)
				var key: int = cell * 8 + axis * 2 + (towards + 1) / 2
				var found: float = cache.get(key, -1.0)
				if found < 0.0:
					found = _openness(cells, cell, steps[axis] * towards, steps[(axis + 1) % 3], steps[(axis + 2) % 3])
					cache[key] = found
				ao = found * clampf(0.75 + p.y * 0.6, 0.75, 1.0)
			colors[i] = Color(ao, tags[i], 0.0)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = into * v
		arrays[Mesh.ARRAY_NORMAL] = Transform3D(into.basis) * n
		arrays[Mesh.ARRAY_TEX_UV] = _uvs[mat]
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_CUSTOM0] = v.to_byte_array().to_float32_array()
		arrays[Mesh.ARRAY_INDEX] = _indices[mat]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var name: StringName = mat.get_meta(&"role", &"")
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat if name == &"" else BikeMaterials.resolve(name, look))
		record.append([arrays, mat, name, ""])
		roles.append([name, ""])
	for surface: Dictionary in _sculpted:
		roles.append(_commit_sculpted(mesh, into, surface, record))
	if not mesh.has_meta(&"roles"):
		mesh.set_meta(&"roles", roles)
	return mesh


## Hex headed fastener on a washer.
func bolt(mat: Material, at: Vector3, axis: Vector3, radius: float = 0.007) -> void:
	if detail > 0:
		return
	var out: Vector3 = axis.normalized()
	rod(mat, at - out * 0.002, at + out * 0.002, radius * 1.45, 7)
	rod(mat, at, at + out * radius, radius, 4)


## A ready made surface of a sculpted part, in bike space: material name, verts, normals,
## tangents, uv, uv2, index and the path of its baked map ("" at the lower detail levels).
func sculpted(surface: Dictionary) -> void:
	_sculpted.append(surface)


func _commit_sculpted(mesh: ArrayMesh, into: Transform3D, surface: Dictionary, record: Array) -> Array:
	var verts: PackedVector3Array = surface["verts"]
	var colors := PackedColorArray()
	colors.resize(verts.size())
	colors.fill(Color(1, 0, 0))
	var turn := Transform3D(into.basis)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = into * verts
	arrays[Mesh.ARRAY_NORMAL] = turn * (surface["normals"] as PackedVector3Array)
	if surface["tangents"] != null:
		var tangents: PackedFloat32Array = (surface["tangents"] as PackedFloat32Array).duplicate()
		if not into.basis.is_equal_approx(Basis.IDENTITY):
			for i: int in range(0, tangents.size(), 4):
				var t: Vector3 = into.basis * Vector3(tangents[i], tangents[i + 1], tangents[i + 2])
				tangents[i] = t.x
				tangents[i + 1] = t.y
				tangents[i + 2] = t.z
		arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = surface["uv"]
	arrays[Mesh.ARRAY_TEX_UV2] = surface["uv2"]
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = verts.to_byte_array().to_float32_array()
	arrays[Mesh.ARRAY_INDEX] = surface["index"]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var name: StringName = BikeMaterials.sculpted_role(surface["material"])
	var bake: String = surface["bake"]
	var mat: Material = BikeMaterials.resolve(name, look, bake) if name != &"" \
		else BikeMaterials.sculpted(surface["material"]) if bake.is_empty() \
		else BikeMaterials.baked(BikeMaterials.sculpted(surface["material"]), bake)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	record.append([arrays, mat, name, bake])
	return [name, bake]


## A flat shape extruded along basis.z; outline points are (x, y) along basis.x and basis.y.
func prism(mat: Material, outline: PackedVector2Array, origin: Vector3, basis: Basis, depth: float) -> void:
	var order: PackedInt32Array = Geometry2D.triangulate_polygon(outline)
	if order.is_empty():
		push_error("prism outline cannot be triangulated")
		return
	var n: int = outline.size()
	var area: float = 0.0
	for i: int in n:
		area += outline[i].cross(outline[(i + 1) % n])
	var verts := PackedVector3Array()
	for z: float in [0.0, depth]:
		for p: Vector2 in outline:
			verts.append(origin + basis * Vector3(p.x, p.y, z))
	var tris := PackedInt32Array()
	# Caps wound opposite ways; raw() settles which side is out from the enclosed volume.
	for t: int in range(0, order.size(), 3):
		var i: int = order[t]
		var j: int = order[t + 1]
		var k: int = order[t + 2]
		if (outline[j] - outline[i]).cross(outline[k] - outline[i]) * area < 0.0:
			var swap: int = j
			j = k
			k = swap
		tris.append_array(PackedInt32Array([i, k, j, n + i, n + j, n + k]))
	for i: int in n:
		var a: int = i
		var b: int = (i + 1) % n
		if area < 0.0:
			a = (i + 1) % n
			b = i
		tris.append_array(PackedInt32Array([a, b, b + n, a, b + n, a + n]))
	raw(mat, verts, tris)


## The mesh commit() made, built again from its record with this look's colours. Vertex data is
## shared, so this costs next to nothing beside building the shapes.
static func replay(record: Array, colours: BikeLook) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var roles: Array = []
	for surface: Array in record:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface[0], [], {},
			Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		var name: StringName = surface[2]
		mesh.surface_set_material(mesh.get_surface_count() - 1,
			surface[1] if name == &"" else BikeMaterials.resolve(name, colours, surface[3]))
		roles.append([name, surface[3]])
	mesh.set_meta(&"roles", roles)
	return mesh
