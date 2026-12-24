class_name MarketStall

## A table under a cloth roof with something to sell on it. The customers' side is -Z; whoever
## sells stands at SELLER. The frame is one mesh, the goods another that is not drawn from afar.

enum { TOMATOES, FRUIT, GREENS, FISH, CLOTHES }
const KINDS: int = 5
const SIZE := Vector2(2.6, 2.0) ## m of ground it takes, along the table and across
const SELLER := Vector3(0.0, 0.0, 0.95)
const BUYER := Vector3(0.45, 0.0, -1.15)
const TOP: float = 0.82 ## m, of the table
const CLOTHS: Array[Array] = [[Color(0.75, 0.16, 0.13), Color(0.90, 0.87, 0.80)], [Color(0.13, 0.33, 0.62), Color(0.90, 0.88, 0.82)],
	[Color(0.10, 0.45, 0.30), Color(0.88, 0.80, 0.40)], [Color(0.90, 0.58, 0.14), Color(0.85, 0.82, 0.75)]]
const WOOD := Color(0.36, 0.25, 0.16)
const SEEN: float = 220.0
const GOODS_SEEN: float = 55.0

static var _frames: Dictionary = {}
static var _goods: Dictionary = {}
static var _paint: StandardMaterial3D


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
	box.size = Vector3(2.3, 1.1, 1.1)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = 0.5
	stall.add_child(shape)
	return stall


static func _frame(cloth: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-1.15, 1.15]:
		_box(tool, Vector3(x, 0.60, -0.6), Vector3(0.06, 3.0, 0.06), WOOD)
		_box(tool, Vector3(x, 0.70, 0.6), Vector3(0.06, 3.2, 0.06), WOOD)
	for n: int in 5:
		_box(tool, Vector3(0.0, TOP - 0.02, -0.44 + n * 0.22), Vector3(2.24, 0.035, 0.205), WOOD.lightened(0.10 + 0.05 * (n % 3)))
	_box(tool, Vector3(0.0, TOP - 0.09, -0.52), Vector3(2.24, 0.10, 0.03), WOOD.darkened(0.1))
	_box(tool, Vector3(0.0, 0.22, 0.0), Vector3(2.24, 0.03, 0.9), WOOD)
	# The cloth hangs a little between its poles, in broad stripes, and falls over in front.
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
		return Vector3(x, 1.86 + 0.025 * sin(along * 40.0), -0.92)
	var back: float = float(row - 1) / 4.0
	return Vector3(x, lerpf(2.10, 2.30, back) - 0.09 * sin(along * PI) * sin(back * PI), lerpf(-0.90, 0.85, back))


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
				_ball(tool, Vector3(-0.7 + 0.62 * n, TOP + 0.13, 0.30), Vector3(0.20, 0.14, 0.14), Color(0.18, 0.36, 0.14))
		GREENS:
			for n: int in 14:
				var at := Vector3(-0.90 + 0.29 * (n % 7), TOP + 0.05, -0.28 + 0.42 * (n / 7))
				for leaf: int in 7:
					var way := Basis(Vector3.UP, chance.randf() * TAU) * Vector3(0.0, 0.0, 0.10)
					_ball(tool, at + way * 0.6 + Vector3.UP * chance.randf() * 0.06, Vector3(0.05, 0.022, 0.13), Color(0.13, 0.36, 0.10).lightened(chance.randf() * 0.18), way)
		FISH:
			_box(tool, Vector3(0.0, TOP + 0.02, 0.0), Vector3(2.1, 0.03, 0.86), Color(0.60, 0.66, 0.70))
			for n: int in 22:
				var at := Vector3(-0.92 + 0.175 * (n % 11), TOP + 0.075, -0.20 + 0.42 * (n / 11))
				var way := Vector3(chance.randf_range(-0.12, 0.12), 0.0, 1.0)
				var scale: Color = Color(0.46, 0.50, 0.50).lerp(Color(0.62, 0.54, 0.44), chance.randf())
				_ball(tool, at, Vector3(0.055, 0.04, 0.17), scale, way)
				_ball(tool, at + way.normalized() * 0.19, Vector3(0.012, 0.045, 0.045), scale.darkened(0.35), way)
		CLOTHES:
			for n: int in 9:
				var shade := Color.from_hsv(chance.randf(), chance.randf_range(0.2, 0.6), chance.randf_range(0.25, 0.7))
				for layer: int in 5:
					_box(tool, Vector3(-0.92 + 0.46 * (n % 5), TOP + 0.02 + 0.035 * layer, -0.22 + 0.44 * (n / 5)), Vector3(0.36, 0.03, 0.30), shade.darkened(0.12 * (layer % 3)).lerp(Color(0.8, 0.78, 0.72), 0.5 * float(layer == 3)))
			# Shirts hang at the sides, so that one sees who sells.
			for n: int in 6:
				var cloth := Color.from_hsv(chance.randf(), chance.randf_range(0.2, 0.6), chance.randf_range(0.35, 0.8))
				var at := Vector3(-1.15 if n < 3 else 1.15, 0.0, -0.36 + 0.36 * (n % 3))
				_box(tool, at + Vector3(0.0, 1.62, 0.0), Vector3(0.03, 0.52, 0.27), cloth)
				_box(tool, at + Vector3(0.0, 1.78, 0.0), Vector3(0.035, 0.16, 0.35), cloth)
	return tool.commit()


## A pyramid of round things.
static func _pile(tool: SurfaceTool, at: Vector3, radius: float, wide: int, colour: Color, chance: RandomNumberGenerator) -> void:
	for layer: int in wide:
		var side: int = wide - layer
		for n: int in side * side:
			var place := Vector3((n % side) - (side - 1) * 0.5, 0.0, (n / side) - (side - 1) * 0.5) * radius * 1.95
			_ball(tool, at + place + Vector3.UP * radius * (1.0 + 1.42 * layer), Vector3.ONE * radius * chance.randf_range(0.92, 1.05),
				colour.darkened(chance.randf() * 0.18))


static func _ball(tool: SurfaceTool, at: Vector3, size: Vector3, colour: Color, way := Vector3.BACK) -> void:
	var turned := Basis.looking_at(way.normalized(), Vector3.UP)
	tool.set_color(colour)
	for ring: int in 4:
		for part: int in 7:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var out: Vector3 = Vector3.UP.rotated(Vector3.RIGHT, PI * (ring + step.y) / 4.0).rotated(Vector3.UP, TAU * (part + step.x) / 7.0)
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
