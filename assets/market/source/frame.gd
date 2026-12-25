extends RefCounted
## The stall itself and what stands round it: a surface of wood, metal and sacking, and one of cloth
## or iron sheets above. `variant` 0 and 1 have striped canvas, 2 a patched tarpaulin, 3 rusty iron.
## `detail` 0 near, 1 far. Nothing here is in the way: the collision box is the table's alone.

const Atlas := preload("res://assets/market/atlas.gd")
const Kit := preload("res://assets/market/source/kit.gd")
const TOP: float = 0.82

var solid: Kit
var roof: Kit
var d: int
var variant: int
var random := RandomNumberGenerator.new()


func build(of: int, detail: int) -> Array:
	variant = of
	d = detail
	solid = Kit.new()
	roof = Kit.new()
	random.seed = 500 + of
	_poles()
	_table()
	if of == 3:
		_iron()
	else:
		_cloth()
	_things()
	return [solid, roof]


## A round, slightly crooked stick of eucalyptus from a to b.
func _timber(a: Vector3, b: Vector3, thick: float, thin: float, crook: float, parts: int, ends: bool = true) -> void:
	var count: int = parts if d == 0 else 2
	var line := PackedVector3Array()
	var radii := PackedFloat32Array()
	var along: Vector3 = (b - a).normalized()
	var side: Vector3 = along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.FORWARD).normalized()
	var up: Vector3 = along.cross(side)
	var luck := Vector2(random.randf() * TAU, random.randf() * TAU)
	for n: int in count + 1:
		var k: float = float(n) / count
		var bend: float = crook * sin(PI * k)
		line.append(a.lerp(b, k) + side * bend * sin(k * 5.0 + luck.x) + up * bend * sin(k * 7.0 + luck.y))
		# Knots swell it here and there.
		radii.append(lerpf(thick, thin, k) * (1.0 + (0.22 if random.randf() < 0.16 else random.randf_range(-0.05, 0.06))))
	var picture: Rect2 = Atlas.frame(&"bark")
	var from: float = random.randf() * 0.5
	var long: float = clampf((b - a).length() / 3.4, 0.1, 0.5)
	solid.stick(line, radii, Rect2(picture.position + Vector2(0.0, from * picture.size.y), picture.size * Vector2(1.0, long)), 9 if d == 0 else 4,
		Color(1.0, 0.97, 0.94).darkened(random.randf() * 0.12), Transform3D.IDENTITY, ends and d == 0, Atlas.frame(&"end"))


## Sisal wound round a joint: turns about `axis`.
func _lashing(at: Vector3, axis: Vector3, radius: float) -> void:
	if d > 0:
		return
	var side: Vector3 = axis.normalized().cross(Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.FORWARD).normalized()
	var up: Vector3 = axis.normalized().cross(side)
	var turns: int = 3
	var steps: int = 10
	var line := PackedVector3Array()
	var radii := PackedFloat32Array()
	for n: int in turns * steps + 1:
		var a: float = TAU * n / steps
		var k: float = float(n) / (turns * steps)
		line.append(at + (side * cos(a) + up * sin(a)) * radius + axis.normalized() * (k - 0.5) * 0.06)
		radii.append(0.0075)
	solid.stick(line, radii, Atlas.frame(&"rope"), 3)
	# The loose end.
	solid.stick(PackedVector3Array([line[-1], line[-1] + Vector3(0.012, -0.06, 0.006), line[-1] + Vector3(0.008, -0.11, -0.004)]), PackedFloat32Array([0.005, 0.004, 0.002]), Atlas.frame(&"rope"), 3)


func _poles() -> void:
	for x: float in [-1.15, 1.15]:
		_timber(Vector3(x, -0.9, -0.6), Vector3(x + random.randf_range(-0.012, 0.012), 2.34, -0.6), 0.045, 0.033, 0.013, 14)
		_timber(Vector3(x, -0.9, 0.6), Vector3(x + random.randf_range(-0.012, 0.012), 2.48, 0.6), 0.045, 0.033, 0.013, 14)
	# Rails on top, and two rafters that carry the cloth out in front.
	_timber(Vector3(-1.34, 2.315, -0.66), Vector3(1.34, 2.315, -0.66), 0.024, 0.020, 0.008, 8)
	_timber(Vector3(-1.34, 2.445, 0.66), Vector3(1.34, 2.445, 0.66), 0.024, 0.021, 0.008, 8)
	for x: float in [-1.19, 1.19]:
		_timber(Vector3(x, 2.305, -0.92), Vector3(x, 2.47, 0.86), 0.022, 0.019, 0.008, 6)
		for z: float in [-0.625, 0.625]:
			_lashing(Vector3(x - 0.033 * signf(x), 2.30 if z < 0.0 else 2.43, z - 0.02 * signf(z)), Vector3.UP, 0.048)
	# Braces: a cross at the back, one stick at each side.
	_timber(Vector3(-1.14, 0.16, 0.645), Vector3(1.13, 0.72, 0.645), 0.019, 0.016, 0.009, 7)
	_timber(Vector3(-1.13, 0.72, 0.660), Vector3(1.14, 0.16, 0.660), 0.019, 0.016, 0.009, 7)
	for x: float in [-1.19, 1.19]:
		_timber(Vector3(x, 0.18, -0.62), Vector3(x, 0.70, 0.62), 0.018, 0.015, 0.007, 5)
		_lashing(Vector3(x - 0.04 * signf(x), 0.75, -0.6), Vector3.UP, 0.05)


## A sawn board that was never straight, from x0 to x1.
func _plank(x0: float, x1: float, y: float, z: float, wide: float, thick: float, which: int, warp: float) -> void:
	var picture: Rect2 = Atlas.plank(which)
	var luck: float = random.randf() * TAU
	var cuts: int = 10 if d == 0 else 2
	var shade: Color = Color.WHITE.darkened(random.randf() * 0.18)
	var edge := func(u: float, way: float) -> float:
		return z + way * wide * 0.5 + warp * sin(u * 9.0 + luck + way * 2.0) + warp * 0.6 * sin(u * 23.0 + way * luck)
	for up: float in [0.0, -thick]:
		solid.sheet(cuts, 1, func(u: float, v: float) -> Vector3:
			return Vector3(lerpf(x0, x1, u), y + up, edge.call(u, v * 2.0 - 1.0)), picture, Transform3D.IDENTITY, shade if up == 0.0 else shade.darkened(0.3), Vector3.UP if up == 0.0 else Vector3.DOWN)
	for way: float in [-1.0, 1.0]:
		solid.sheet(cuts, 1, func(u: float, v: float) -> Vector3:
			return Vector3(lerpf(x0, x1, u), y - thick * v, edge.call(u, way)), picture, Transform3D.IDENTITY, shade.darkened(0.25), Vector3(0.0, 0.0, way),
			func(u: float, v: float) -> Vector2: return Vector2(u, v * 0.3))
	for end: float in [0.0, 1.0]:
		solid.sheet(1, 1, func(u: float, v: float) -> Vector3:
			return Vector3(lerpf(x0, x1, end), y - thick * v, edge.call(end, u * 2.0 - 1.0)), Atlas.frame(&"end"), Transform3D.IDENTITY, shade.darkened(0.2), Vector3(end * 2.0 - 1.0, 0.0, 0.0))


func _table() -> void:
	for n: int in 5:
		_plank(-1.13 - random.randf() * 0.035, 1.13 + random.randf() * 0.035, TOP - random.randf() * 0.0015, -0.442 + n * 0.221 + random.randf_range(-0.004, 0.004),
			random.randf_range(0.197, 0.211), 0.032, n * 3 + variant, 0.004)
	# The boards rest on two bearers and have a skirt board in front.
	for x: float in [-1.07, 1.07]:
		solid.box(Transform3D(Basis.IDENTITY, Vector3(x, TOP - 0.062, 0.0)), Vector3(0.06, 0.058, 1.20), Atlas.plank(5), Color(0.8, 0.8, 0.8))
	solid.box(Transform3D(Basis(Vector3.BACK, 0.003), Vector3(0.0, TOP - 0.082, -0.535)), Vector3(2.25, 0.085, 0.022), Atlas.plank(2 + variant), Color(0.86, 0.84, 0.82))
	for n: int in 4:
		_plank(-1.12, 1.12 - 0.05 * (n % 2), 0.235, -0.33 + 0.22 * n, 0.185, 0.026, n * 2 + 1, 0.007)


## The height of the cloth over (x, z). It sags between the rails and lies in folds.
func _drape(x: float, z: float) -> float:
	var back: float = clampf((z + 0.66) / 1.32, 0.0, 1.0)
	var along: float = clampf((x + 1.34) / 2.68, 0.0, 1.0)
	var y: float = 2.352 + (z + 0.66) * 0.093
	var loose: float = sin(PI * back) * sin(PI * along)
	y -= (0.085 if variant != 2 else 0.11) * loose
	var folds: float = 0.017 * sin(x * 8.7 + 1.6 * back + variant * 2.0) + 0.009 * sin(x * 21.0 - 3.0 * z)
	if variant == 2:
		folds += 0.012 * sin((x + z * 2.0) * 13.0) * sin((x - z) * 7.0)
	return y + folds * (0.25 + 0.75 * sin(PI * back))


func _cloth() -> void:
	var picture: Rect2 = Atlas.frame([&"cloth0", &"cloth1", &"tarp"][variant])
	var columns: int = 32 if d == 0 else 10
	var rows: int = 10 if d == 0 else 4
	for under: float in [0.0, 0.007]:
		roof.sheet(columns, rows, func(u: float, v: float) -> Vector3:
			var x: float = lerpf(-1.36, 1.36, u)
			var z: float = lerpf(0.89, -0.925, v)
			return Vector3(x, _drape(x, z) - under, z), picture, Transform3D.IDENTITY, Color.WHITE if under == 0.0 else Color(0.82, 0.80, 0.78), Vector3.UP,
			func(u: float, v: float) -> Vector2: return Vector2(u, v * 0.88))
	# The front falls over, cut in scallops and frayed; never lower than 2.148 m.
	var scallops: int = 96 if d == 0 else 30
	roof.sheet(scallops, 4 if d == 0 else 1, func(u: float, v: float) -> Vector3:
		var x: float = lerpf(-1.36, 1.36, u)
		var top: float = _drape(x, -0.925)
		var low: float = 2.19
		if variant != 2:
			low = 2.153 + 0.052 * (1.0 - absf(sin(x * PI / 0.17))) + 0.004 * absf(sin(x * 190.0))
		else:
			low = 2.185 + 0.018 * sin(x * 4.0) + 0.006 * sin(x * 37.0)
		var out: float = 0.020 * sin(x * 24.0 + variant) + 0.008 * sin(x * 61.0)
		return Vector3(x, lerpf(top, low, v), -0.925 - 0.015 * sin(PI * minf(v * 1.4, 1.0)) + out * v), picture, Transform3D.IDENTITY, Color.WHITE, Vector3.FORWARD,
		func(u: float, v: float) -> Vector2: return Vector2(u, 0.88 + 0.12 * v))
	# A rolled hem along the front, and a short flap down each side.
	var hem := PackedVector3Array()
	var radii := PackedFloat32Array()
	for n: int in (33 if d == 0 else 9):
		var x: float = lerpf(-1.36, 1.36, n / (32.0 if d == 0 else 8.0))
		hem.append(Vector3(x, _drape(x, -0.925) + 0.002, -0.925))
		radii.append(0.008)
	roof.stick(hem, radii, Rect2(picture.position, picture.size * Vector2(1.0, 0.03)), 5 if d == 0 else 3)
	for side: float in [-1.36, 1.36]:
		roof.sheet(20 if d == 0 else 5, 1, func(u: float, v: float) -> Vector3:
			var z: float = lerpf(-0.925, 0.89, u)
			return Vector3(side + 0.012 * sin(z * 31.0) * v, _drape(side, z) - v * (0.075 + 0.014 * sin(z * 17.0 + side)), z), picture, Transform3D.IDENTITY, Color.WHITE, Vector3(signf(side), 0.0, 0.0),
			func(u: float, v: float) -> Vector2: return Vector2(0.97 + 0.025 * v, u))
	# Tied to the rails at the corners.
	if d == 0:
		for x: float in [-1.34, -0.45, 0.45, 1.34]:
			solid.stick(PackedVector3Array([Vector3(x, _drape(x, -0.66) + 0.004, -0.665), Vector3(x + 0.012, 2.29, -0.685), Vector3(x + 0.004, 2.24, -0.675)]),
				PackedFloat32Array([0.005, 0.005, 0.0025]), Atlas.frame(&"rope"), 3)


func _iron() -> void:
	var picture: Rect2 = Atlas.frame(&"iron")
	for n: int in 3:
		var x0: float = -1.37 + n * 0.90
		var tilt: float = [0.0, 0.014, 0.004][n]
		var slip: float = [0.0, 0.035, -0.015][n]
		var columns: int = 96 if d == 0 else 8
		roof.sheet(columns, 3 if d == 0 else 1, func(u: float, v: float) -> Vector3:
			var x: float = x0 + 0.94 * u
			var z: float = lerpf(-0.95 + slip, 0.92 + slip, v)
			var wave: float = 0.012 * sin(u * 0.94 / 0.076 * TAU) if d == 0 else 0.0
			return Vector3(x, 2.362 + (z + 0.66) * 0.098 + wave + tilt + 0.004 * n, z), picture, Transform3D.IDENTITY, Color(1.0, 0.98, 0.96).darkened(0.08 * n), Vector3.UP)
	# Stones and an old tyre strip hold it down against the wind.
	for spot: Vector3 in [Vector3(-0.92, 0.0, -0.42), Vector3(0.20, 0.0, 0.35), Vector3(1.02, 0.0, -0.20)]:
		var here := Vector3(spot.x, 2.362 + (spot.z + 0.66) * 0.098 + 0.055, spot.z)
		solid.ball(Transform3D(Basis(Vector3.UP, spot.x * 4.0), here), Vector3(0.09, 0.055, 0.07), Atlas.frame(&"metal"), 9 if d == 0 else 4, 5 if d == 0 else 2,
			Color(0.55, 0.50, 0.46), func(p: Vector3) -> Vector3: return p * (1.0 + 0.18 * sin(p.x * 5.0 + p.z * 3.0) * sin(p.y * 4.0)))


## A slatted crate, of wood or moulded plastic.
func _crate(at: Transform3D, size: Vector3, plastic: Color = Color.TRANSPARENT) -> void:
	var picture: Rect2 = Atlas.plank(6) if plastic == Color.TRANSPARENT else Atlas.frame(&"plastic")
	var colour: Color = Color.WHITE if plastic == Color.TRANSPARENT else plastic
	if d > 0:
		solid.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, size.y * 0.5, 0.0)), size, picture, colour.darkened(0.2))
		return
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			solid.box(at * Transform3D(Basis.IDENTITY, Vector3(x * (size.x * 0.5 - 0.016), size.y * 0.5, z * (size.z * 0.5 - 0.016))), Vector3(0.03, size.y, 0.03), picture, colour.darkened(0.15))
	for n: int in 3:
		var y: float = size.y * (0.13 + 0.37 * n)
		for way: float in [-1.0, 1.0]:
			solid.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, y, way * size.z * 0.5)), Vector3(size.x, size.y * 0.24, 0.012), picture, colour.darkened(random.randf() * 0.15))
			solid.box(at * Transform3D(Basis.IDENTITY, Vector3(way * size.x * 0.5, y, 0.0)), Vector3(0.012, size.y * 0.24, size.z - 0.012), picture, colour.darkened(random.randf() * 0.15))
	solid.box(at * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.012, 0.0)), Vector3(size.x - 0.02, 0.012, size.z - 0.02), picture, colour.darkened(0.3))


## A sisal sack standing full, its mouth rolled down.
func _sack(at: Transform3D, radius: float, tall: float) -> void:
	var line := PackedVector2Array([Vector2(0.0, 0.0), Vector2(radius * 0.86, 0.004), Vector2(radius * 1.04, tall * 0.12), Vector2(radius * 1.10, tall * 0.34),
		Vector2(radius * 0.98, tall * 0.62), Vector2(radius * 0.86, tall * 0.86), Vector2(radius * 0.92, tall * 0.93), Vector2(radius * 0.98, tall),
		Vector2(radius * 0.84, tall * 1.04), Vector2(radius * 0.72, tall * 0.95), Vector2(radius * 0.4, tall * 0.97), Vector2(0.0, tall * 1.0)])
	solid.turned(at, line, Atlas.frame(&"burlap"), 20 if d == 0 else 8, Color.WHITE, func(p: Vector3) -> Vector3:
		var turn: float = atan2(p.z, p.x)
		var lumpy: float = 1.0 + 0.07 * sin(turn * 3.0 + p.y * 17.0) + 0.04 * sin(turn * 7.0 - p.y * 31.0)
		return Vector3(p.x * lumpy, p.y * (1.0 + 0.03 * sin(turn * 5.0)), p.z * lumpy))


func _basin(at: Transform3D, radius: float, tall: float, colour: Color) -> void:
	solid.turned(at, PackedVector2Array([Vector2(0.0, 0.008), Vector2(radius * 0.72, 0.0), Vector2(radius * 0.95, tall * 0.85), Vector2(radius * 1.06, tall),
		Vector2(radius * 0.95, tall * 0.95), Vector2(radius * 0.69, 0.016), Vector2(0.0, 0.018)]), Atlas.frame(&"plastic"), 22 if d == 0 else 8, colour)


func _things() -> void:
	var crate_colours: Array[Color] = [Color(0.72, 0.12, 0.10), Color(0.08, 0.26, 0.60), Color(0.10, 0.42, 0.22), Color(0.90, 0.62, 0.08)]
	# Under the table.
	_crate(Transform3D(Basis(Vector3.UP, 0.12), Vector3(-0.72, 0.248, 0.0)), Vector3(0.44, 0.24, 0.32))
	_crate(Transform3D(Basis(Vector3.UP, -0.2), Vector3(0.45, 0.0, -0.12)), Vector3(0.40, 0.20, 0.30), crate_colours[variant])
	_crate(Transform3D(Basis(Vector3.UP, 0.05), Vector3(0.62, 0.248, 0.06)), Vector3(0.36, 0.22, 0.28), crate_colours[(variant + 1) % 4])
	_sack(Transform3D(Basis(Vector3.UP, 0.7 * variant), Vector3(-0.30, 0.248, 0.02)), 0.13, 0.30)
	# Beside and behind it.
	_crate(Transform3D(Basis(Vector3.UP, 0.3), Vector3(-1.02, 0.0, 0.20)), Vector3(0.36, 0.20, 0.28), crate_colours[(variant + 2) % 4])
	_sack(Transform3D(Basis(Vector3.UP, variant), Vector3(1.10, 0.0, 0.80)), 0.17, 0.56)
	_basin(Transform3D(Basis.IDENTITY, Vector3(-1.04, 0.0, 0.80)), 0.19, 0.13, crate_colours[(variant + 1) % 4])
	# A low stool for whoever sells.
	var stool := Vector3(-0.60, 0.0, 0.88)
	for n: int in 3:
		var a: float = TAU * n / 3.0 + 0.4
		_timber(stool + Vector3(cos(a) * 0.14, 0.0, sin(a) * 0.14), stool + Vector3(cos(a) * 0.08, 0.40, sin(a) * 0.08), 0.022, 0.018, 0.004, 3, false)
	solid.turned(Transform3D(Basis.IDENTITY, stool), PackedVector2Array([Vector2(0.0, 0.375), Vector2(0.155, 0.38), Vector2(0.17, 0.40), Vector2(0.155, 0.425), Vector2(0.0, 0.43)]),
		Atlas.plank(3), 18 if d == 0 else 7)
	_scale(Vector3(1.0, 2.415, 0.66))
	# Prices on torn cardboard: one hung on a front pole, one leaning against the skirt board.
	_board(Transform3D(Basis(Vector3.BACK, 0.05 - 0.03 * variant), Vector3(-1.13, 1.30, -0.652)), variant, Vector2(0.22, 0.165))
	_board(Transform3D(Basis(Vector3.BACK, -0.04) * Basis(Vector3.RIGHT, 0.06), Vector3(0.20 - 0.14 * variant, TOP - 0.135, -0.558)), (variant + 1) % 4, Vector2(0.20, 0.14))
	if d == 0:
		solid.stick(PackedVector3Array([Vector3(-1.19, 1.42, -0.63), Vector3(-1.14, 1.375, -0.656), Vector3(-1.09, 1.42, -0.63)]), PackedFloat32Array([0.0035, 0.0035, 0.0035]), Atlas.frame(&"rope"), 3)


func _board(at: Transform3D, price: int, size: Vector2) -> void:
	solid.sheet(1, 1, func(u: float, v: float) -> Vector3:
		return Vector3((u - 0.5) * size.x, (0.5 - v) * size.y, 0.0), Atlas.frame(StringName("board%d" % price)), at, Color.WHITE, Vector3.FORWARD,
		# Seen from -Z the left is at +X.
		func(u: float, v: float) -> Vector2: return Vector2(1.0 - u, v))
	# Its back is bare carton.
	solid.sheet(1, 1, func(u: float, v: float) -> Vector3:
		return Vector3((u - 0.5) * size.x, (0.5 - v) * size.y, 0.004), Atlas.frame(StringName("board%d" % price)), at, Color(0.9, 0.9, 0.9), Vector3.BACK,
		func(u: float, v: float) -> Vector2: return Vector2(0.04 + u * 0.9, 0.80 + v * 0.18))


## A spring balance with its dial and pan, of no maker.
func _scale(hook: Vector3) -> void:
	var tin: Rect2 = Atlas.frame(&"metal")
	var sides: int = 16 if d == 0 else 7
	var dial := hook + Vector3(0.0, -0.50, 0.0)
	solid.stick(PackedVector3Array([hook, dial + Vector3(0.0, 0.09, 0.0)]), PackedFloat32Array([0.006, 0.006]), Atlas.frame(&"rope"), 3)
	var face := Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), dial)
	solid.turned(face, PackedVector2Array([Vector2(0.0, -0.025), Vector2(0.078, -0.025), Vector2(0.085, 0.0), Vector2(0.078, 0.025), Vector2(0.070, 0.027)]), tin, sides)
	solid.sheet(sides, 1, func(u: float, v: float) -> Vector3:
		var a: float = TAU * u if u < 1.0 else 0.0
		return Vector3(cos(a) * v * 0.072, 0.027, sin(a) * v * 0.072), Atlas.frame(&"dial"), face, Color.WHITE, Vector3.UP,
		func(u: float, v: float) -> Vector2: return Vector2(0.5, 0.5) - Vector2(cos(TAU * u), -sin(TAU * u)) * v * 0.5)
	var pan := dial + Vector3(0.0, -0.34, 0.0)
	solid.stick(PackedVector3Array([dial + Vector3(0.0, -0.08, 0.0), dial + Vector3(0.0, -0.13, 0.0)]), PackedFloat32Array([0.008, 0.008]), tin, 5)
	for n: int in 3:
		var a: float = TAU * n / 3.0
		solid.stick(PackedVector3Array([dial + Vector3(0.0, -0.13, 0.0), pan + Vector3(cos(a) * 0.12, 0.03, sin(a) * 0.12)]), PackedFloat32Array([0.0025, 0.0025]), tin, 3)
	solid.turned(Transform3D(Basis.IDENTITY, pan), PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.09, 0.006), Vector2(0.135, 0.034), Vector2(0.128, 0.036), Vector2(0.0, 0.012)]), tin, sides)
