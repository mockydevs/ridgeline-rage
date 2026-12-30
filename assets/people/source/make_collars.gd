extends SceneTree
## Collars for the loose shirts of make_shirts.gd, with a button band: assets/people/shirts/<figure>_buttoned.res, open
## to the hem, and <figure>_polo.res, with a short band. Run it after make_shirts.gd:
##   godot --headless --path . --script assets/people/source/make_collars.gd -- [figure ...]

const DIR: String = "res://assets/people/shirts/"
const ROUND: int = 56 ## places round the neck
const OPEN: float = 0.007 ## m from the middle to each end of the collar in front
const STAND: float = 0.026 ## m the collar stands up round the neck
const FALL: Vector2 = Vector2(0.041, 0.060) ## m it falls from there, behind and at the points
const LIES: float = 0.006 ## m over the shirt
const BAND: float = 0.015 ## m, half the width of the button band
const SHORT: float = 0.15 ## m, how long that of a polo shirt is
const BUTTON: float = 0.0055 ## m, half a button
const APART: float = 0.088 ## m between two of them
const PLAIN: Vector2 = Vector2(0.24, 0.62) ## in the picture: plain cloth
const GREY: Vector2 = Vector2(0.26, 0.15) ## and nothing but grey, for the buttons; make_prints.py paints them there

var _points: PackedVector3Array
var _normals: PackedVector3Array
var _indices: PackedInt32Array
var _bones: PackedInt32Array
var _weights: PackedFloat32Array
var _tool: SurfaceTool
var _count: int
var _front: PackedVector2Array ## of the button band: height, z
var _placed: Array[PackedVector3Array] = [[], []] ## places and normals of all corners


func _init() -> void:
	var figures: PackedStringArray = OS.get_cmdline_user_args()
	if figures.is_empty():
		for called: String in Person.COLLARS:
			if not figures.has(Person.figure(called)):
				figures.append(Person.figure(called))
	for figure: String in figures:
		for polo: bool in [false, true]:
			_make(figure, polo)
	quit()


func _make(figure: String, polo: bool) -> void:
	var arrays: Array = (load(DIR + figure + "_shirt.res") as Mesh).surface_get_arrays(0)
	_points = arrays[Mesh.ARRAY_VERTEX]
	_normals = arrays[Mesh.ARRAY_NORMAL]
	_indices = arrays[Mesh.ARRAY_INDEX]
	_bones = arrays[Mesh.ARRAY_BONES]
	_weights = arrays[Mesh.ARRAY_WEIGHTS]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	_tool = SurfaceTool.new()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_count = 0
	_placed = [PackedVector3Array(), PackedVector3Array()]
	for n: int in _points.size():
		_add(_points[n], _normals[n], uvs[n], _bones.slice(n * 4, n * 4 + 4), _weights.slice(n * 4, n * 4 + 4))
	for n: int in _indices:
		_tool.add_index(n)
	var rim: PackedVector3Array = _neck()
	_collar(rim)
	_band(rim, polo)
	_tool.generate_tangents()
	var made := ImporterMesh.new()
	made.add_surface(Mesh.PRIMITIVE_TRIANGLES, _tool.commit_to_arrays())
	made.generate_lods(60.0, 25.0, [])
	var called: String = figure + ("_polo" if polo else "_buttoned")
	var failed: int = ResourceSaver.save(made.get_mesh(), DIR + called + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%s: %d corners, saved %d" % [called, _count, failed])


## The edge of the shirt round the neck, from one end of the collar in front round the back to the other.
func _neck() -> PackedVector3Array:
	var ids: Dictionary = {}
	var of := PackedInt32Array()
	var at: Array[Vector3] = []
	for p: Vector3 in _points:
		var key: Vector3 = p.snappedf(0.0001)
		if not ids.has(key):
			ids[key] = at.size()
			at.append(p)
		of.append(ids[key])
	var uses: Dictionary = {}
	for n: int in range(0, _indices.size(), 3):
		for k: int in 3:
			var a: int = of[_indices[n + k]]
			var b: int = of[_indices[n + (k + 1) % 3]]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			uses[edge] = uses.get(edge, 0) + 1
	var top: float = -INF
	for p: Vector3 in at:
		top = maxf(top, p.y)
	var ring: Dictionary = {} # angle from the front -> place
	for edge: Vector2i in uses:
		if uses[edge] == 1:
			for n: int in [edge.x, edge.y]:
				if absf(at[n].x) < 0.1 and at[n].y > top - 0.09:
					ring[at[n]] = true
	var middle := Vector3.ZERO
	for p: Vector3 in ring:
		middle += p / ring.size()
	var sorted: Array = ring.keys()
	var angle := func(p: Vector3) -> float: return fposmod(atan2(p.x - middle.x, -(p.z - middle.z)), TAU)
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return angle.call(a) < angle.call(b))
	var made := PackedVector3Array()
	var gap: float = OPEN / 0.075
	for n: int in ROUND + 1:
		var want: float = lerpf(gap, TAU - gap, float(n) / ROUND)
		var after: int = 0
		while after < sorted.size() and angle.call(sorted[after]) < want:
			after += 1
		var a: Vector3 = sorted[(after - 1 + sorted.size()) % sorted.size()]
		var b: Vector3 = sorted[after % sorted.size()]
		var from: float = angle.call(a)
		var far: float = fposmod(angle.call(b) - from, TAU)
		made.append(a.lerp(b, fposmod(want - from, TAU) / maxf(far, 0.0001)))
	for times: int in 3: # the edge is cut out of triangles
		var was: PackedVector3Array = made.duplicate()
		for n: int in range(1, ROUND):
			made[n] = (was[n - 1] + was[n] * 2.0 + was[n + 1]) / 4.0
	return made


func _collar(rim: PackedVector3Array) -> void:
	var middle := Vector3.ZERO
	for p: Vector3 in rim:
		middle += p / rim.size()
	# From inside the neck line up, over the fold and down on the shirt; the last row comes back under the edge.
	var rows: Array[PackedVector3Array] = []
	var holds: Array[Array] = []
	for n: int in rim.size():
		var out := (rim[n] - middle) * Vector3(1.0, 0.0, 1.0)
		out = out.normalized()
		var share: float = absf(float(n) / ROUND * 2.0 - 1.0) # 0 behind, 1 at the ends
		var point: float = smoothstep(0.72, 1.0, share)
		var stand: float = STAND * (1.0 - 0.35 * point)
		var long: float = lerpf(FALL.x, FALL.y, point)
		# At the ends it falls to the side and down, elsewhere straight away from the neck.
		var side: float = signf(out.x) if absf(out.x) > 0.001 else (1.0 if n == 0 else -1.0)
		var way: Vector3 = (out + Vector3.DOWN * 0.55).lerp(Vector3(side * 0.62, -0.9, -0.35), point).normalized()
		var row := PackedVector3Array()
		row.append(rim[n] - out * 0.001 - Vector3.UP * 0.004)
		row.append(rim[n] - out * 0.004 + Vector3.UP * stand * 0.6)
		row.append(rim[n] - out * 0.003 + Vector3.UP * stand)
		row.append(rim[n] + out * 0.002 + Vector3.UP * (stand + 0.003))
		row.append(rim[n] + out * 0.007 + Vector3.UP * stand * 0.85)
		for k: int in [1, 2, 3, 4]:
			var there: Array = _on_shirt(rim[n] + way * long * k / 4.0)
			var lies: float = lerpf(0.011, LIES, k / 4.0)
			row.append((there[0] as Vector3) + (there[1] as Vector3) * lies)
		row.append(row[8] - (_on_shirt(row[8])[1] as Vector3) * (LIES - 0.001))
		rows.append(row)
		holds.append(_on_shirt(rim[n]))
	# The points lie even: the shirt under them is not.
	for times: int in 2:
		var was: Array[PackedVector3Array] = []
		for row: PackedVector3Array in rows:
			was.append(row.duplicate())
		for n: int in range(1, rows.size() - 1):
			for k: int in range(5, 10):
				rows[n][k] = (was[n - 1][k] + was[n][k] * 2.0 + was[n + 1][k]) / 4.0
	var first: int = _count
	var many: int = rows[0].size()
	var along: float = 0.0
	for n: int in rows.size():
		if n > 0:
			along += rows[n][3].distance_to(rows[n - 1][3])
		var down: float = 0.0
		for k: int in many:
			if k > 0:
				down += rows[n][k].distance_to(rows[n][k - 1])
			var left: Vector3 = rows[maxi(n - 1, 0)][k] - rows[mini(n + 1, rows.size() - 1)][k]
			var up: Vector3 = rows[n][maxi(k - 1, 0)] - rows[n][mini(k + 1, many - 1)]
			# What stands goes with the neck line, what lies with the shirt under it.
			var hold: Array = holds[n] if k < 5 else _on_shirt(rows[n][k])
			_add(rows[n][k], left.cross(up).normalized(), PLAIN + Vector2(along - 0.2, down) * 0.8, hold[2], hold[3])
	for n: int in rows.size() - 1:
		for k: int in many - 1:
			var a: int = first + n * many + k
			_quad(a, a + 1, a + many, a + many + 1)


func _band(rim: PackedVector3Array, polo: bool) -> void:
	var top: float = minf(rim[0].y, rim[ROUND].y) + 0.004
	var low: float = INF
	for p: Vector3 in _points:
		if absf(p.x) < 0.02 and p.z < 0.0:
			low = minf(low, p.y)
	var bottom: float = top - SHORT if polo else low + 0.001
	var many: int = ceili((top - bottom) / 0.018)
	var first: int = _count
	# It is stiffer than the shirt: it goes straight over a dent.
	var under: Array[Array] = []
	for n: int in many + 1:
		under.append([-BAND, -BAND * 0.86, BAND * 0.86, BAND].map(func(x: float) -> Array: return _in_front(x, lerpf(top, bottom, float(n) / many))))
	_front = PackedVector2Array()
	for n: int in many + 1:
		for k: int in 4:
			var before: Vector3 = under[maxi(n - 1, 0)][k][0]
			var after: Vector3 = under[mini(n + 1, many)][k][0]
			under[n][k][2 + 2] = minf((under[n][k][0] as Vector3).z, (before.z + after.z) / 2.0)
	for n: int in many + 1:
		var high: float = lerpf(top, bottom, float(n) / many)
		_front.append(Vector2(high, minf(under[n][1][4], under[n][2][4])))
		for k: int in 4:
			var x: float = [-BAND, -BAND * 0.86, BAND * 0.86, BAND][k]
			var there: Array = under[n][k]
			there[0] = Vector3(x, high, there[4])
			var lies: float = 0.0032 if k in [1, 2] else -0.001
			var normal: Vector3 = ((there[1] as Vector3) + Vector3.RIGHT * [-0.8, 0.0, 0.0, 0.8][k]).normalized()
			_add((there[0] as Vector3) + (there[1] as Vector3) * lies, normal, PLAIN + Vector2(x, float(n) * 0.018 - 0.2) * 0.8, there[2], there[3])
	for n: int in many:
		for k: int in 3:
			var a: int = first + n * 4 + k
			_quad(a, a + 4, a + 1, a + 5)
	var high: float = top - 0.022
	while high > bottom + 0.02:
		_button(high)
		high -= 0.05 if polo else APART


func _button(high: float) -> void:
	var there: Array = _in_front(0.0, high)
	for n: int in _front.size() - 1: # on the band, not in a dent under it
		if high <= _front[n].x and high >= _front[n + 1].x:
			there[0].z = minf(there[0].z, lerpf(_front[n].y, _front[n + 1].y, (_front[n].x - high) / (_front[n].x - _front[n + 1].x)))
	var normal: Vector3 = there[1]
	var right: Vector3 = Vector3.UP.cross(normal).normalized()
	var up: Vector3 = normal.cross(right)
	var middle: Vector3 = (there[0] as Vector3) + normal * 0.0052
	var first: int = _count
	_add(middle - normal * 0.0004, normal, GREY, there[2], there[3])
	for ring: int in 2:
		for n: int in 10:
			var way: Vector3 = right * cos(TAU * n / 10.0) + up * sin(TAU * n / 10.0)
			_add(middle + way * BUTTON - normal * 0.003 * ring, (normal + way * (0.5 + ring)).normalized(), GREY + Vector2(way.dot(right), way.dot(up)) * 0.004, there[2], there[3])
	for n: int in 10:
		var next: int = (n + 1) % 10
		_triangle(first, first + 1 + n, first + 1 + next)
		_quad(first + 1 + n, first + 11 + n, first + 1 + next, first + 11 + next)


## The place on the front of the shirt at that x and height: [place, normal, bones, weights].
func _in_front(x: float, high: float) -> Array:
	var from := Vector3(x, high, -1.0)
	var best: float = INF
	var which: int = -1
	for n: int in range(0, _indices.size(), 3):
		var a: Vector3 = _points[_indices[n]]
		if absf(a.x - x) > 0.05 or absf(a.y - high) > 0.05:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3.BACK, a, _points[_indices[n + 1]], _points[_indices[n + 2]])
		if hit != null and (hit as Vector3).z < best:
			best = (hit as Vector3).z
			which = n
	if which < 0:
		return _on_shirt(Vector3(x, high, -0.12))
	return _there(which, Vector3(x, high, best))


## The nearest place on the shirt.
func _on_shirt(p: Vector3) -> Array:
	var best: float = INF
	var which: int = 0
	var place := Vector3.ZERO
	for n: int in range(0, _indices.size(), 3):
		var a: Vector3 = _points[_indices[n]]
		if a.distance_squared_to(p) > 0.01:
			continue
		var q: Vector3 = _nearest(p, a, _points[_indices[n + 1]], _points[_indices[n + 2]])
		var far: float = q.distance_squared_to(p)
		if far < best:
			best = far
			which = n
			place = q
	return _there(which, place)


func _nearest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var normal: Vector3 = (b - a).cross(c - a)
	if normal.length_squared() > 1e-14:
		var q: Vector3 = p - normal * ((p - a).dot(normal) / normal.length_squared())
		var share: Vector3 = Geometry3D.get_triangle_barycentric_coords(q, a, b, c)
		if share.x >= 0.0 and share.y >= 0.0 and share.z >= 0.0:
			return q
	var best: Vector3 = a
	for edge: Array in [[a, b], [b, c], [c, a]]:
		var q: Vector3 = Geometry3D.get_closest_point_to_segment(p, edge[0], edge[1])
		if q.distance_squared_to(p) < best.distance_squared_to(p):
			best = q
	return best


func _there(triangle: int, place: Vector3) -> Array:
	var corners: PackedInt32Array = _indices.slice(triangle, triangle + 3)
	var share: Vector3 = Geometry3D.get_triangle_barycentric_coords(place, _points[corners[0]], _points[corners[1]], _points[corners[2]])
	share = share.clamp(Vector3.ZERO, Vector3.ONE)
	share /= maxf(share.x + share.y + share.z, 0.0001)
	var normal := Vector3.ZERO
	var held: Dictionary = {}
	for k: int in 3:
		normal += _normals[corners[k]] * share[k]
		for m: int in 4:
			var bone: int = _bones[corners[k] * 4 + m]
			held[bone] = held.get(bone, 0.0) + _weights[corners[k] * 4 + m] * share[k]
	var most: Array = held.keys()
	most.sort_custom(func(a: int, b: int) -> bool: return held[a] > held[b])
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var sum: float = 0.0
	for m: int in 4:
		bones.append(most[m] if m < most.size() else 0)
		weights.append(held[most[m]] if m < most.size() else 0.0)
		sum += weights[m]
	for m: int in 4:
		weights[m] /= maxf(sum, 0.0001)
	return [place, normal.normalized(), bones, weights, 0.0]


func _add(place: Vector3, normal: Vector3, uv: Vector2, bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	_tool.set_normal(normal)
	_tool.set_uv(uv)
	_tool.set_bones(bones)
	_tool.set_weights(weights)
	_tool.add_vertex(place)
	_placed[0].append(place)
	_placed[1].append(normal)
	_count += 1


## Clockwise as seen from where its corners' normals point.
func _triangle(a: int, b: int, c: int) -> void:
	var at: PackedVector3Array = _placed[0]
	var face: Vector3 = (at[c] - at[a]).cross(at[b] - at[a])
	var right: bool = face.dot(_placed[1][a] + _placed[1][b] + _placed[1][c]) >= 0.0
	for n: int in ([a, b, c] if right else [a, c, b]):
		_tool.add_index(n)


func _quad(a: int, b: int, c: int, d: int) -> void:
	_triangle(a, b, c)
	_triangle(c, b, d)
