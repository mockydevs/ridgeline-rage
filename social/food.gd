class_name Food

## Things one can eat, small enough for a hand. Whole ones are turned round X and lose bites on
## their +Z side; the others are a cup, a paper or a plate with a heap that shrinks.

const BITES: int = 4 ## until it is gone
## size: half its length along X, and its half height and half depth, in metres.
const WHOLE: Dictionary = {
	&"tomato": {"size": Vector3(0.036, 0.034, 0.036), "skin": Color(0.74, 0.10, 0.05), "flesh": Color(0.86, 0.32, 0.22)},
	&"orange": {"size": Vector3(0.040, 0.039, 0.040), "skin": Color(0.92, 0.47, 0.07), "flesh": Color(0.97, 0.70, 0.28)},
	&"mango": {"size": Vector3(0.058, 0.041, 0.040), "skin": Color(0.80, 0.55, 0.13), "flesh": Color(0.98, 0.72, 0.16)},
	&"maize": {"size": Vector3(0.095, 0.024, 0.024), "skin": Color(0.82, 0.60, 0.20), "flesh": Color(0.88, 0.80, 0.60)},
	&"note": {"size": Vector3(0.044, 0.088, 0.0015), "skin": Color(0.62, 0.36, 0.22), "flesh": Color.WHITE},
	&"tilapia": {"size": Vector3(0.125, 0.046, 0.017), "skin": Color(0.44, 0.26, 0.11), "flesh": Color(0.93, 0.88, 0.78)},
}
## Handed over the same way, but put away and not eaten.
const KEPT: Array[StringName] = [&"note", &"clothes"]
const SERVED: Array[StringName] = [&"kachumbari", &"ugali", &"omena", &"tilapia", &"clothes"] ## eaten from a dish with the fingers

static var _paint: StandardMaterial3D


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.5
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _paint


static func is_long(what: StringName) -> bool:
	return what == &"maize"


static func is_served(what: StringName) -> bool:
	return what in SERVED


## Which of the two sounds a bite makes.
static func sounds(what: StringName) -> String:
	return "crisp" if what in [&"maize", &"omena", &"kachumbari"] else "soft"


## How what is on a dish lies in it: a fish on its side.
static func lies(what: StringName) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -PI / 2.0).scaled(Vector3.ONE * 0.88), Vector3(0.0, 0.026, 0.0)) if what == &"tilapia" else Transform3D.IDENTITY


## Where along X the n-th bite goes in.
static func bite_at(what: StringName, n: int) -> float:
	return ((-0.62 + 0.34 * n) if is_long(what) or what == &"tilapia" else [-0.45, 0.4, 0.0][n % 3]) * (WHOLE[what]["size"] as Vector3).x


## A whole thing after some bites.
## rough: with fewer corners, for a table full of them.
static func whole(what: StringName, bitten: int, rough: bool = false) -> ArrayMesh:
	if what == &"note":
		return _note()
	var kind: Dictionary = WHOLE[what]
	var size: Vector3 = kind["size"]
	var holes: Array[Vector4] = []
	for n: int in bitten:
		var along: float = bite_at(what, n)
		var wide: float = maxf(size.z, size.y * 0.8) * (0.85 if (is_long(what) or what == &"tilapia") else 0.75)
		holes.append(Vector4(along, [0.1, -0.2, 0.35, 0.0][n % 4] * size.y, size.z * (0.95 if (is_long(what) or what == &"tilapia") else 0.9 - 0.25 * (n / 2)), wide))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: int = 32 if rough else (72 if what == &"tilapia" else 28)
	var parts: int = 16 if rough else (36 if what == &"tilapia" else 24)
	for ring: int in rings:
		for part: int in parts:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				_put(tool, what, kind, float(ring + step.x) / rings * 2.0 - 1.0, TAU * (part + step.y) / parts, holes)
	tool.generate_normals()
	return tool.commit()


static func _put(tool: SurfaceTool, what: StringName, kind: Dictionary, u: float, turn: float, holes: Array[Vector4]) -> void:
	var size: Vector3 = kind["size"]
	var colour: Color = kind["skin"]
	var round_: float = sqrt(maxf(1.0 - u * u, 0.0))
	var tall: float = round_
	var deep: float = round_
	match what:
		&"maize":
			tall = pow(maxf(1.0 - pow(absf(u), 6.0), 0.0), 0.5) * (1.0 - 0.18 * maxf(u, 0.0))
			tall *= 1.0 + 0.05 * sin(u * 46.0) * sin(turn * 12.0)
			deep = tall
			colour = colour.darkened(0.55 * smoothstep(0.55, 0.9, sin(u * 9.0 + turn * 2.0) * 0.5 + 0.5)) # roasted
		&"tilapia":
			var body: float = sqrt(maxf(1.0 - pow((u + 0.22) / 0.78, 2.0), 0.0))
			var tail: float = smoothstep(0.50, 0.95, u) * 1.05
			tall = maxf(body, maxf(tail, 0.16)) * float(absf(u) < 0.999)
			deep = maxf(body, 0.10) * float(absf(u) < 0.999)
			var high: float = cos(turn) * tall
			colour = colour.lightened(0.14 * (0.5 + 0.5 * sin(u * 70.0) * sin(turn * 7.0)))
			# Thin fins along the back and under the belly, with rays.
			if absf(cos(turn)) > 0.97 and u > -0.55 and u < 0.42:
				tall += (0.34 if cos(turn) > 0.0 else 0.16) * sqrt(maxf(1.0 - pow((u + 0.06) / 0.48, 2.0), 0.0))
				colour = colour.darkened(0.45 + 0.15 * sin(u * 120.0))
			elif u > 0.55:
				colour = colour.darkened(0.40 + 0.15 * sin(high * 40.0))
			elif absf(u + 0.62) < 0.022 and absf(high) < 0.55:
				colour = colour.darkened(0.6) # the gill
			elif Vector2((u + 0.80) * size.x, (high - 0.18) * size.y).length() < 0.0065:
				colour = Color(0.90, 0.88, 0.80) # the eye, white from the frying
			else:
				for cut: float in [-0.35, -0.10, 0.15]:
					if absf(u + high * 0.10 - cut) < 0.022 and absf(high) < 0.6:
						colour = Color(0.86, 0.76, 0.58)
		&"mango":
			colour = colour.lerp(Color(0.72, 0.22, 0.10), smoothstep(-0.3, 0.9, u) * 0.6)
	var at := Vector3(u * size.x, cos(turn) * tall * size.y, sin(turn) * deep * size.z)
	for hole: Vector4 in holes:
		var off: float = Vector2(at.x - hole.x, at.y - hole.y).length()
		if off < hole.w and at.z > hole.z - sqrt(hole.w * hole.w - off * off) and at.z > -size.z * 0.55:
			at.z = maxf(hole.z - sqrt(hole.w * hole.w - off * off), -size.z * 0.55)
			colour = (kind["flesh"] as Color).darkened(0.12 * fposmod(off * 400.0, 1.0))
	tool.set_color(colour)
	tool.add_vertex(at)


## Money of no real country: a plain sheet with a lighter border, bent a little.
static func _note() -> ArrayMesh:
	var size: Vector3 = WHOLE[&"note"]["size"]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for column: int in 8:
		for row: int in 14:
			var border: bool = column in [0, 7] or row in [0, 13]
			tool.set_color((WHOLE[&"note"]["skin"] as Color).lightened(0.65 if border else (0.35 if Vector2(column - 3.5, (row - 4.0) * 1.1).length() < 2.2 else 0.0)))
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var u := Vector2((column + step.x) / 4.0 - 1.0, (row + step.y) / 7.0 - 1.0)
				tool.add_vertex(Vector3(u.x * size.x, u.y * size.y, 0.012 * u.y * u.y))
	tool.generate_normals()
	return tool.commit()


## A cup, a paper cone or a plate. Its foot is at the origin, Y is up.
static func dish(what: StringName) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match what:
		&"clothes":
			# A shirt on trousers, folded.
			for n: int in 5:
				var half := Vector3(0.125 - 0.004 * (n % 2), 0.008, 0.095 - 0.005 * ((n + 1) % 2))
				_slab(tool, Vector3(0.0, 0.009 + 0.017 * n, 0.0), half, Color(0.16, 0.20, 0.30) if n < 2 else Color(0.09, 0.09, 0.10))
		&"kachumbari":
			_turned(tool, [Vector2(0.0, 0.0), Vector2(0.030, 0.0), Vector2(0.040, 0.085)], Color(0.90, 0.91, 0.92))
		&"omena":
			_turned(tool, [Vector2(0.004, -0.03), Vector2(0.045, 0.075), Vector2(0.050, 0.085)], Color(0.80, 0.77, 0.68))
		_:
			_turned(tool, [Vector2(0.0, 0.004), Vector2(0.07, 0.004), Vector2(0.105, 0.020), Vector2(0.108, 0.018)], Color(0.30, 0.47, 0.62))
	tool.generate_normals()
	return tool.commit()


## What lies on it, as a mesh whose foot is at the origin; `eaten`: bites of it.
static func heap(what: StringName, eaten: int) -> ArrayMesh:
	if what == &"tilapia":
		return whole(what, eaten)
	if what == &"clothes":
		eaten = BITES # nothing lies on them
	var left: float = 1.0 - float(eaten) / BITES
	var chance := RandomNumberGenerator.new()
	chance.seed = 9
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count: int = roundi(46.0 * left)
	for n: int in count:
		var ring: float = sqrt(chance.randf())
		var turn: float = chance.randf() * TAU
		match what:
			&"kachumbari":
				_lump(tool, Vector3(cos(turn) * ring * 0.030, 0.068 + 0.016 * (1.0 - ring), sin(turn) * ring * 0.030), Vector3(0.007, 0.005, 0.006),
					[Color(0.78, 0.14, 0.08), Color(0.78, 0.14, 0.08), Color(0.72, 0.45, 0.62), Color(0.22, 0.48, 0.14)][n % 4], turn)
			&"omena":
				_lump(tool, Vector3(cos(turn) * ring * 0.032, 0.078 + 0.018 * (1.0 - ring), sin(turn) * ring * 0.032), Vector3(0.022, 0.0035, 0.004),
					Color(0.62, 0.48, 0.28).darkened(chance.randf() * 0.35), turn)
			_:
				_lump(tool, Vector3(-0.035 + cos(turn) * ring * 0.040, 0.012 + 0.014 * (1.0 - ring), sin(turn) * ring * 0.045), Vector3(0.017, 0.004, 0.008),
					Color(0.10, 0.27, 0.08).lightened(chance.randf() * 0.15), turn)
	if what == &"ugali" and left > 0.05:
		_lump(tool, Vector3(0.040, 0.012, 0.0), Vector3(0.042, 0.036, 0.050) * lerpf(0.55, 1.0, left), Color(0.95, 0.93, 0.86), 0.0)
	if count == 0:
		_lump(tool, Vector3(0.0, 0.01, 0.0), Vector3.ONE * 0.002, Color(0.5, 0.4, 0.3), 0.0)
	tool.generate_normals()
	return tool.commit()


## What the fingers carry to the mouth.
static func morsel(what: StringName) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colour: Color = {&"kachumbari": Color(0.78, 0.18, 0.10), &"omena": Color(0.60, 0.45, 0.26)}.get(what, Color(0.94, 0.92, 0.85))
	_lump(tool, Vector3.ZERO, Vector3(0.020, 0.004, 0.005) if what == &"omena" else Vector3(0.012, 0.010, 0.012), colour, 0.0)
	tool.generate_normals()
	return tool.commit()


static func _slab(tool: SurfaceTool, at: Vector3, half: Vector3, colour: Color) -> void:
	tool.set_color(colour)
	for axis: int in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v: Vector3 = out.cross(u)
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)]:
				tool.add_vertex(at + (out + u * corner.x + v * corner.y) * half)


static func _lump(tool: SurfaceTool, at: Vector3, size: Vector3, colour: Color, turn: float) -> void:
	tool.set_color(colour)
	for ring: int in 5:
		for part: int in 8:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var out: Vector3 = Vector3.UP.rotated(Vector3.RIGHT, PI * (ring + step.y) / 5.0).rotated(Vector3.UP, TAU * (part + step.x) / 8.0)
				tool.add_vertex(at + (out * size).rotated(Vector3.UP, turn))


static func _turned(tool: SurfaceTool, line: Array[Vector2], colour: Color) -> void:
	tool.set_color(colour)
	for n: int in line.size() - 1:
		for part: int in 24:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var at: Vector2 = line[n + step.x]
				tool.add_vertex(Vector3(at.x, at.y, 0.0).rotated(Vector3.UP, TAU * (part + step.y) / 24.0))
