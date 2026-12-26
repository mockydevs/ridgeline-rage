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
## The part of the goods' picture on each, the same as on the tables of the stalls.
const SKINS: Dictionary = {&"tomato": &"tomato", &"orange": &"orange", &"mango": &"mango", &"maize": &"roast", &"tilapia": &"fried"}


static var _cooked: StandardMaterial3D


## One material for all food: what has no places in the picture looks at its white corner.
static func paint() -> StandardMaterial3D:
	return MarketAtlas.goods_material()


static func is_long(what: StringName) -> bool:
	return what == &"maize"


static func is_served(what: StringName) -> bool:
	return what in SERVED


## Which of the two sounds a bite makes.
static func sounds(what: StringName) -> String:
	return "crisp" if what in [&"maize", &"omena", &"kachumbari"] else "soft"


## How what is on a dish lies in it.
static func lies(_what: StringName) -> Transform3D:
	return Transform3D.IDENTITY


## Where along X the n-th bite goes in.
static func bite_at(what: StringName, n: int) -> float:
	return ((-0.62 + 0.34 * n) if is_long(what) or what == &"tilapia" else [-0.45, 0.4, 0.0][n % 3]) * (WHOLE[what]["size"] as Vector3).x


## A whole thing after some bites.
## rough: with fewer corners.
static func whole(what: StringName, bitten: int, rough: bool = false) -> ArrayMesh:
	if what == &"note":
		return _note()
	var rings: int = 16 if rough else (36 if what == &"tilapia" else 28)
	var parts: int = 12 if rough else (28 if what == &"tilapia" else 24)
	return model(what, bitten, rings, parts, SKINS[what])


## The same with any number of corners and any skin of the goods' picture. The stalls use it too.
static func model(what: StringName, bitten: int, rings: int, parts: int, skin: StringName) -> ArrayMesh:
	var kind: Dictionary = WHOLE[what]
	var size: Vector3 = kind["size"]
	var holes: Array[Vector4] = []
	for n: int in bitten:
		var along: float = bite_at(what, n)
		var wide: float = maxf(size.z, size.y * 0.8) * (0.85 if (is_long(what) or what == &"tilapia") else 0.75)
		holes.append(Vector4(along, [0.1, -0.2, 0.35, 0.0][n % 4] * size.y, size.z * (0.95 if (is_long(what) or what == &"tilapia") else 0.9 - 0.25 * (n / 2)), wide))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var picture: Rect2 = MarketAtlas.goods(skin)
	for ring: int in rings:
		for part: int in parts:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				_put(tool, what, kind, picture, float(ring + step.x) / rings * 2.0 - 1.0, float(part + step.y) / parts, holes)
	if what == &"tilapia" and rings >= 8:
		_fins(tool, size, picture, maxi(rings / 4, 2))
	elif what == &"tomato":
		_calyx(tool, size)
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


static func _put(tool: SurfaceTool, what: StringName, kind: Dictionary, picture: Rect2, u: float, round_the: float, holes: Array[Vector4]) -> void:
	var size: Vector3 = kind["size"]
	var turn: float = TAU * round_the
	var round_: float = sqrt(maxf(1.0 - u * u, 0.0))
	var tall: float = round_
	var deep: float = round_
	var x: float = u
	var middle: float = 0.0
	var place := Vector2(round_the, (u + 1.0) * 0.5)
	match what:
		&"maize":
			tall = pow(maxf(1.0 - pow(absf(u), 6.0), 0.0), 0.5) * (1.0 - 0.18 * maxf(u, 0.0))
			tall *= 1.0 + 0.05 * sin(u * 46.0) * sin(turn * 12.0)
			deep = tall
			place = Vector2((u + 1.0) * 0.5, round_the)
		&"tilapia":
			# The body ends at the narrow part before the tail.
			x = lerpf(-1.0, 0.68, (u + 1.0) * 0.5)
			tall = MarketAtlas.fish_half(x) if u < 0.999 else 0.0
			deep = tall * (1.0 - 0.62 * smoothstep(-0.1, 0.68, x))
		&"mango":
			# Fuller on one side of the stalk, with a bent point.
			tall *= 1.0 + 0.07 * u
			middle = 0.10 * size.y * sin(u * 2.6)
		&"orange", &"tomato":
			x = u * (1.0 - 0.05 * pow(absf(u), 8.0))
	var at := Vector3(x * size.x, cos(turn) * tall * size.y + middle, sin(turn) * deep * size.z)
	if what == &"tilapia":
		place = _side(at, size)
	var colour := Color.WHITE
	var inside: bool = false
	for hole: Vector4 in holes:
		var off: float = Vector2(at.x - hole.x, at.y - hole.y).length()
		if off < hole.w and at.z > hole.z - sqrt(hole.w * hole.w - off * off) and at.z > -size.z * 0.55:
			at.z = maxf(hole.z - sqrt(hole.w * hole.w - off * off), -size.z * 0.55)
			colour = (kind["flesh"] as Color).darkened(0.12 * fposmod(off * 400.0, 1.0))
			inside = true
	tool.set_color(colour)
	tool.set_uv(MarketAtlas.goods(&"white").get_center() if inside else picture.position + place * picture.size)
	tool.add_vertex(at)


## A fish's picture is its side.
static func _side(at: Vector3, size: Vector3) -> Vector2:
	return Vector2(clampf(at.x / size.x * 0.5 + 0.5, 0.0, 1.0), clampf(0.5 - at.y / (size.y * 2.8), 0.0, 1.0))


## Back fin, belly fin, tail and the two at the sides: flat, with ragged edges.
static func _fins(tool: SurfaceTool, size: Vector3, picture: Rect2, fine: int, sides: Array[float] = [-1.0, 1.0]) -> void:
	var sheet: Callable = func(columns: int, rows: int, shape: Callable) -> void:
		for column: int in columns:
			for row: int in rows:
				for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var at: Vector3 = (shape.call(float(column + step.x) / columns, float(row + step.y) / rows, column + step.x) as Vector3) * size
					tool.set_color(Color.WHITE)
					tool.set_uv(picture.position + _side(at, size) * picture.size)
					tool.add_vertex(at)
	sheet.call(fine * 2, 1, func(s: float, v: float, n: int) -> Vector3:
		var x: float = lerpf(-0.45, 0.52, s)
		var up: float = 0.40 * pow(sin(PI * clampf(s, 0.04, 0.96)), 0.45) * (1.0 - 0.22 * (n % 2))
		return Vector3(x + v * 0.08, MarketAtlas.fish_half(x) - 0.06 + v * up, 0.0))
	sheet.call(fine, 1, func(s: float, v: float, n: int) -> Vector3:
		var x: float = lerpf(0.10, 0.56, s)
		return Vector3(x + v * 0.10, -MarketAtlas.fish_half(x) + 0.05 - v * 0.30 * sin(PI * clampf(s, 0.08, 0.92)) * (1.0 - 0.15 * (n % 2)), 0.0))
	sheet.call(2, 4, func(s: float, v: float, _n: int) -> Vector3:
		var w: float = v * 2.0 - 1.0
		return Vector3(lerpf(0.62, 1.0 - 0.12 * (1.0 - absf(w)), s), w * lerpf(0.20, 0.98, s), 0.0))
	for way: float in sides:
		sheet.call(2, 1, func(s: float, v: float, _n: int) -> Vector3:
			return Vector3(lerpf(-0.42, -0.08, s), lerpf(-0.18, -0.55, s) - v * 0.28 * sin(PI * clampf(s, 0.1, 0.9)), way * (1.02 + 0.45 * s)))


## The green star at the stalk of a tomato.
static func _calyx(tool: SurfaceTool, size: Vector3) -> void:
	var picture: Rect2 = MarketAtlas.goods(&"calyx")
	for n: int in 5:
		var turn: float = TAU * n / 5.0 + 0.3
		var corners: Array[Vector3] = [Vector3(-1.04, 0.0, 0.0), Vector3(-0.90, cos(turn - 0.6) * 0.30, sin(turn - 0.6) * 0.30),
			Vector3(-0.86, cos(turn) * 0.72, sin(turn) * 0.72), Vector3(-0.90, cos(turn + 0.6) * 0.30, sin(turn + 0.6) * 0.30)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			tool.set_color(Color.WHITE)
			tool.set_uv(picture.position + Vector2(k * 0.3, k * 0.25) * picture.size)
			tool.add_vertex(corners[k] * size + Vector3(-0.001 * float(k != 0), 0.0, 0.0))
	for n: int in 4:
		var turn: float = TAU * n / 4.0
		var next: float = TAU * (n + 1) / 4.0
		for corner: Vector3 in [Vector3(-1.03, cos(turn) * 0.10, sin(turn) * 0.10), Vector3(-1.03, cos(next) * 0.10, sin(next) * 0.10), Vector3(-1.30, 0.08, 0.05)]:
			tool.set_color(Color.WHITE)
			tool.set_uv(picture.get_center())
			tool.add_vertex(corner * size)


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
		&"tilapia":
			# Brown paper, folded up at its edges.
			_turned(tool, [Vector2(0.0, 0.004), Vector2(0.062, 0.005), Vector2(0.092, 0.024), Vector2(0.100, 0.021)], Color(0.60, 0.46, 0.30))
		_:
			_turned(tool, [Vector2(0.0, 0.004), Vector2(0.07, 0.004), Vector2(0.105, 0.020), Vector2(0.108, 0.018)], Color(0.30, 0.47, 0.62))
	tool.generate_normals()
	return tool.commit()


## What lies on it, as a mesh whose foot is at the origin; `eaten`: bites of it.
static func heap(what: StringName, eaten: int) -> ArrayMesh:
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
			&"tilapia":
				# To take away it is broken into pieces: crust above, white flesh where it broke.
				if n % 5 == 0:
					var piece := Vector3(cos(turn) * ring * 0.050, 0.016 + 0.012 * (1.0 - ring), sin(turn) * ring * 0.040)
					_lump(tool, piece, Vector3(0.023, 0.008, 0.015), Color(0.90, 0.83, 0.70), turn)
					_lump(tool, piece + Vector3(0.0, 0.004, 0.0), Vector3(0.0235, 0.0075, 0.0155), Color(0.42, 0.20, 0.05).lightened(chance.randf() * 0.12), turn + 0.1)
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


const MOUTHFULS: int = 4 ## for which a plate at a table has its own look, and one when it is empty
## The middle of the two plates of a meal, which the origin lies between; whoever eats sits at +Z.
const FISH_PLATE := Vector3(0.118, 0.0, 0.0)
const UGALI_PLATE := Vector3(-0.170, 0.0, 0.01)
const MEALS: String = "res://assets/meal/meal" ## made by assets/market/source/meal.py

static var _meals: Dictionary = {} # name -> its mesh


## A fried tilapia on its side, its foot at the origin and its head to -X.
static func fried_fish() -> Mesh:
	return served(&"fish")


## Two plates of enamel on a table: the fish with tomato, onion and lime, and ugali with greens.
## gone: 0 to MOUTHFULS.
static func table_meal(what: StringName, gone: int) -> Mesh:
	return served("%s_%d" % [&"omena" if what == &"omena" else &"tilapia", gone])


static func served(called: StringName) -> Mesh:
	if _meals.is_empty():
		var all: Node = (MarketAtlas.fetch(MEALS + ".glb") as PackedScene).instantiate()
		for part: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
			_meals[part.name] = part.mesh
		all.free()
	return _meals[called]


## The one picture of all that is on the plates.
static func cooked() -> StandardMaterial3D:
	if _cooked == null:
		_cooked = StandardMaterial3D.new()
		_cooked.albedo_texture = MarketAtlas.fetch(MEALS + "_colour.webp")
		_cooked.normal_enabled = true
		_cooked.normal_texture = MarketAtlas.fetch(MEALS + "_normal.webp")
		_cooked.roughness_texture = MarketAtlas.fetch(MEALS + "_rough.webp")
		_cooked.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		_cooked.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cooked.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _cooked
