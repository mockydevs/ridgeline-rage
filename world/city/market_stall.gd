class_name MarketStall

## A table under a cloth roof with something to sell on it. The customers' side is -Z; whoever
## sells stands at SELLER. The frame is one mesh, the goods another that is not drawn from afar.

enum { TOMATOES, FRUIT, GREENS, FISH, CLOTHES }
const KINDS: int = 5
const SIZE := Vector2(2.6, 2.0) ## m of ground it takes, along the table and across
const SELLER := Vector3(0.0, 0.0, 0.76)
const BUYER := Vector3(0.75, 0.0, -1.10)
const COUNTER := Vector3(-0.12, 0.0, -0.85) ## where one stands to be served
const TOP: float = 0.82 ## m, of the table
const CLOTHS: Array[Array] = [[Color(0.75, 0.16, 0.13), Color(0.90, 0.87, 0.80)], [Color(0.13, 0.33, 0.62), Color(0.90, 0.88, 0.82)],
	[Color(0.10, 0.45, 0.30), Color(0.88, 0.80, 0.40)], [Color(0.90, 0.58, 0.14), Color(0.85, 0.82, 0.75)]]
const WOOD := Color(0.36, 0.25, 0.16)
const SEEN: float = 220.0
const GOODS_SEEN: float = 55.0

static var _frames: Dictionary = {}
static var _goods: Dictionary = {}
static var _paint: StandardMaterial3D


## What the n-th stall of a town sells.
static func sells(n: int) -> int:
	return (n * 7 + n / 5) % KINDS


static func make(kind: int, cloth: int) -> StaticBody3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.75
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not _frames.has(cloth):
		_frames[cloth] = _frame(CLOTHS[cloth])
	if not _goods.has(kind):
		_goods[kind] = _heap(kind)
	var stall := StaticBody3D.new()
	for part: Array in [[_frames[cloth], SEEN], [_goods[kind], GOODS_SEEN]]:
		var shown := MeshInstance3D.new()
		shown.mesh = part[0]
		shown.material_override = _paint
		shown.visibility_range_end = part[1]
		stall.add_child(shown)
	var box := BoxShape3D.new()
	box.size = Vector3(2.3, 1.1, 1.0)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 0.5
	stall.add_child(shape)
	return stall


static func _frame(cloth: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-1.15, 1.15]:
		_box(tool, Vector3(x, 0.73, -0.6), Vector3(0.06, 3.26, 0.06), WOOD)
		_box(tool, Vector3(x, 0.80, 0.6), Vector3(0.06, 3.4, 0.06), WOOD)
	for n: int in 5:
		_box(tool, Vector3(0.0, TOP - 0.02, -0.44 + n * 0.22), Vector3(2.24, 0.035, 0.205), WOOD.lightened(0.10 + 0.05 * (n % 3)))
	_box(tool, Vector3(0.0, TOP - 0.09, -0.52), Vector3(2.24, 0.10, 0.03), WOOD.darkened(0.1))
	_box(tool, Vector3(0.0, 0.22, 0.0), Vector3(2.24, 0.03, 0.9), WOOD)
	# The cloth hangs a little between its poles, in broad stripes, and falls over in front, but not so
	# far that it hides the face of somebody tall.
	var stripes: int = 8
	for n: int in stripes:
		tool.set_color(cloth[n % 2])
		for row: int in 5:
			var corners: Array[Vector3] = []
			for at: Vector2i in [Vector2i(n, row), Vector2i(n + 1, row), Vector2i(n + 1, row + 1), Vector2i(n, row + 1)]:
				corners.append(_roof(float(at.x) / stripes, at.y))
			_quad(tool, corners)
	return tool.commit()


static func _roof(along: float, row: int) -> Vector3:
	var x: float = lerpf(-1.35, 1.35, along)
	if row == 0:
		return Vector3(x, 2.17 + 0.025 * sin(along * 40.0), -0.92)
	var back: float = float(row - 1) / 4.0
	return Vector3(x, lerpf(2.36, 2.50, back) - 0.09 * sin(along * PI) * sin(back * PI), lerpf(-0.90, 0.85, back))


static func _heap(kind: int) -> ArrayMesh:
	var chance := RandomNumberGenerator.new()
	chance.seed = 31 + kind
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		TOMATOES:
			for n: int in 8:
				_pile(tool, Vector3(-0.90 + 0.26 * n, TOP, -0.25), 0.042, 3, Color(0.78, 0.13, 0.07), chance)
			for n: int in 5:
				_pile(tool, Vector3(-0.85 + 0.42 * n, TOP, 0.18), 0.048, 3, Color(0.62, 0.30, 0.36) if n % 2 == 0 else Color(0.76, 0.62, 0.40), chance)
		FRUIT:
			for n: int in 4:
				_pile(tool, Vector3(-0.82 + 0.54 * n, TOP, -0.18), 0.058, 4, [Color(0.93, 0.52, 0.09), Color(0.80, 0.62, 0.16), Color(0.45, 0.60, 0.15), Color(0.90, 0.46, 0.20)][n], chance)
			for n: int in 3:
				_ball(tool, Vector3(-0.7 + 0.62 * n, TOP + 0.13, 0.30), Vector3(0.20, 0.14, 0.14), Color(0.18, 0.36, 0.14), Vector3.BACK, 12, 20)
		GREENS:
			for n: int in 14:
				var at := Vector3(-0.90 + 0.29 * (n % 7), TOP + 0.05, -0.28 + 0.42 * (n / 7))
				for leaf: int in 7:
					var way := Basis(Vector3.UP, chance.randf() * TAU) * Vector3(0.0, 0.0, 0.10)
					_ball(tool, at + way * 0.6 + Vector3.UP * chance.randf() * 0.06, Vector3(0.05, 0.022, 0.13), Color(0.13, 0.36, 0.10).lightened(chance.randf() * 0.18), way)
		FISH:
			_box(tool, Vector3(0.0, TOP + 0.02, 0.0), Vector3(2.1, 0.03, 0.86), Color(0.60, 0.66, 0.70))
			var fish: ArrayMesh = Food.whole(&"tilapia", 0, true)
			for n: int in 22:
				var at := Vector3(-0.92 + 0.184 * (n % 11), TOP + 0.058, -0.21 + 0.42 * (n / 11))
				tool.append_from(fish, 0, Transform3D(Basis(Vector3.UP, PI / 2.0 + chance.randf_range(-0.12, 0.12)) * Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3.ONE * chance.randf_range(1.15, 1.35)), at))
		CLOTHES:
			for n: int in 9:
				var shade := Color.from_hsv(chance.randf(), chance.randf_range(0.2, 0.6), chance.randf_range(0.25, 0.7))
				for layer: int in 5:
					_box(tool, Vector3(-0.92 + 0.46 * (n % 5), TOP + 0.02 + 0.035 * layer, -0.22 + 0.44 * (n / 5)), Vector3(0.36, 0.03, 0.30), shade.darkened(0.12 * (layer % 3)).lerp(Color(0.8, 0.78, 0.72), 0.5 * float(layer == 3)))
			# Shirts hang at the back of the sides and beside whoever sells, so that one sees them.
			for n: int in 6:
				var cloth := Color.from_hsv(chance.randf(), chance.randf_range(0.2, 0.6), chance.randf_range(0.35, 0.8))
				var edge: float = -1.0 if n < 3 else 1.0
				var back: bool = n % 3 == 2
				var at := Vector3(edge * 0.78, 0.0, 0.64) if back else Vector3(edge * 1.15, 0.0, 0.06 + 0.37 * (n % 3))
				_shirt(tool, Transform3D(Basis(Vector3.UP, 0.0 if back else PI / 2.0), at + Vector3.UP * 1.36), cloth, chance.randf() * TAU)
			for edge: float in [-1.0, 1.0]:
				_box(tool, Vector3(edge * 1.15, 1.905, 0.0), Vector3(0.018, 0.018, 1.2), WOOD.darkened(0.2))
			_box(tool, Vector3(0.0, 1.905, 0.64), Vector3(2.3, 0.018, 0.018), WOOD.darkened(0.2))
	return tool.commit()


## A shirt on a hanger: 0.52 m long, hanging in folds that grow towards the hem. Faces -Z and Z.
static func _shirt(tool: SurfaceTool, stands: Transform3D, colour: Color, luck: float) -> void:
	for side: float in [-1.0, 1.0]:
		var body: Callable = func(u: float, v: float) -> Vector3:
			var shoulder: float = maxf(v - 0.86, 0.0) / 0.14
			var half: float = lerpf(0.150, 0.138, v) - 0.045 * shoulder * shoulder
			var neck: float = 0.055 * maxf(1.0 - absf(u) / 0.38, 0.0) * shoulder * (1.5 if side > 0.0 else 0.6)
			var fold: float = 0.014 * (1.0 - v * 0.75) * sin(u * 8.5 + luck + v * 1.3)
			return Vector3(u * half, v * 0.52 - neck, side * 0.028 * sqrt(maxf(1.0 - u * u, 0.0)) + fold)
		_sheet(tool, stands, body, 14, 10, colour)
		for arm: float in [-1.0, 1.0]:
			var sleeve: Callable = func(u: float, v: float) -> Vector3:
				var out: float = (u + 1.0) * 0.5
				var top := Vector2(lerpf(0.100, 0.205, out), lerpf(0.505, 0.395, out))
				var low := Vector2(lerpf(0.128, 0.150, out), lerpf(0.360, 0.330, out))
				var at: Vector2 = low.lerp(top, v)
				return Vector3(arm * at.x, at.y, side * 0.022 * sin(PI * clampf(v, 0.02, 0.98)) + 0.004 * sin(out * 7.0 + luck))
			_sheet(tool, stands, sleeve, 5, 5, colour.darkened(0.06))


## A piece of cloth: `shape` gives a place for u from -1 to 1 and v from 0 to 1.
static func _sheet(tool: SurfaceTool, stands: Transform3D, shape: Callable, columns: int, rows: int, colour: Color) -> void:
	tool.set_color(colour)
	for column: int in columns:
		for row: int in rows:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var u: float = (column + step.x) * 2.0 / columns - 1.0
				var v: float = float(row + step.y) / rows
				var here: Vector3 = shape.call(u, v)
				var along: Vector3 = (shape.call(minf(u + 0.04, 1.0), v) as Vector3) - (shape.call(maxf(u - 0.04, -1.0), v) as Vector3)
				var up: Vector3 = (shape.call(u, minf(v + 0.04, 1.0)) as Vector3) - (shape.call(u, maxf(v - 0.04, 0.0)) as Vector3)
				var out: Vector3 = along.cross(up)
				if out.z * here.z < 0.0:
					out = -out
				tool.set_normal((stands.basis * out).normalized())
				tool.add_vertex(stands * here)


## A pyramid of round things.
static func _pile(tool: SurfaceTool, at: Vector3, radius: float, wide: int, colour: Color, chance: RandomNumberGenerator) -> void:
	for layer: int in wide:
		var side: int = wide - layer
		for n: int in side * side:
			var place := Vector3((n % side) - (side - 1) * 0.5, 0.0, (n / side) - (side - 1) * 0.5) * radius * 1.95
			_ball(tool, at + place + Vector3.UP * radius * (1.0 + 1.42 * layer), Vector3.ONE * radius * chance.randf_range(0.92, 1.05),
				colour.darkened(chance.randf() * 0.18), Vector3.BACK, 7, 11)


static func _ball(tool: SurfaceTool, at: Vector3, size: Vector3, colour: Color, way := Vector3.BACK, rings: int = 4, parts: int = 7) -> void:
	var turned := Basis.looking_at(way.normalized(), Vector3.UP)
	tool.set_color(colour)
	for ring: int in rings:
		for part: int in parts:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var out: Vector3 = Vector3.UP.rotated(Vector3.RIGHT, PI * (ring + step.y) / rings).rotated(Vector3.UP, TAU * (part + step.x) / parts)
				tool.set_normal((turned * (out / size)).normalized())
				tool.add_vertex(at + turned * (out * size))


static func _box(tool: SurfaceTool, at: Vector3, size: Vector3, colour: Color) -> void:
	tool.set_color(colour)
	for axis: int in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var v: Vector3 = out.cross(u)
			var half: Vector3 = size * 0.5
			_quad(tool, [at + (out - u - v) * half, at + (out - u + v) * half, at + (out + u + v) * half, at + (out + u - v) * half])


static func _quad(tool: SurfaceTool, corners: Array[Vector3]) -> void:
	var out: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
	tool.set_normal(out)
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.add_vertex(corners[i])
