class_name Cookware
## Pots and pans of thin beaten metal: turned round an upright axis, dented, and black where the fire was.

const ALU := Color(0.60, 0.60, 0.60)
const SOOT := Color(0.035, 0.032, 0.030)

static var _metal: StandardMaterial3D
static var _glazed: StandardMaterial3D


static func metal() -> StandardMaterial3D:
	if _metal == null:
		_metal = KitShapes.look(0.40, 0.72)
		_metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _metal


## A cooking pot without handles of wood, as sold in every market: a rolled rim, two lugs.
static func pot(wide: float, high: float, seed_: int) -> ArrayMesh:
	var line: PackedVector2Array = [Vector2(0.0, 0.0), Vector2(wide * 0.86, 0.0), Vector2(wide * 0.96, high * 0.05), Vector2(wide, high * 0.16),
		Vector2(wide, high * 0.35), Vector2(wide, high * 0.55), Vector2(wide, high * 0.75), Vector2(wide, high * 0.94), Vector2(wide + 0.009, high * 0.965),
		Vector2(wide + 0.010, high), Vector2(wide - 0.002, high), Vector2(wide - 0.004, high * 0.6), Vector2(wide - 0.006, high * 0.08), Vector2(0.0, high * 0.05)]
	var tool: SurfaceTool = _begin()
	_turned(tool, line, seed_, 0.0045, high * 0.75)
	for side: float in [-1.0, 1.0]:
		var loop := PackedVector3Array()
		for n: int in 9:
			var turn: float = PI * n / 8.0
			loop.append(Vector3(side * (wide - 0.003 + 0.030 * sin(turn)), high * 0.80, 0.036 * cos(turn)))
		_wire(tool, loop, 0.0042)
	tool.generate_normals()
	return tool.commit()


static func lid(wide: float, seed_: int) -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	_turned(tool, [Vector2(wide, -0.004), Vector2(wide + 0.004, 0.002), Vector2(wide * 0.94, 0.007), Vector2(wide * 0.80, 0.009), Vector2(wide * 0.5, 0.018), Vector2(0.024, 0.021),
		Vector2(0.010, 0.024), Vector2(0.010, 0.034), Vector2(0.019, 0.039), Vector2(0.018, 0.047), Vector2(0.0, 0.049)], seed_, 0.0025, 0.0)
	tool.generate_normals()
	return tool.commit()


## A wide pan with sloping sides, black all over from years on charcoal.
static func pan(wide: float) -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	_turned(tool, [Vector2(0.0, 0.004), Vector2(wide * 0.62, 0.004), Vector2(wide * 0.82, 0.022), Vector2(wide * 0.97, 0.080), Vector2(wide, 0.084), Vector2(wide + 0.003, 0.088),
		Vector2(wide - 0.003, 0.090), Vector2(wide * 0.95, 0.080), Vector2(wide * 0.80, 0.028), Vector2(wide * 0.60, 0.012), Vector2(0.0, 0.012)], 6, 0.003, 9.0)
	for side: float in [-1.0, 1.0]:
		var loop := PackedVector3Array()
		for n: int in 11:
			var turn: float = PI * n / 10.0
			loop.append(Vector3(side * (wide * 0.965 + 0.050 * sin(turn)), 0.074 + 0.020 * sin(turn), 0.052 * cos(turn)))
		_wire(tool, loop, 0.006, SOOT * 1.6)
	tool.generate_normals()
	return tool.commit()


## Smooth plastic and glass.
static func glazed() -> StandardMaterial3D:
	if _glazed == null:
		_glazed = KitShapes.look(0.24)
		_glazed.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glazed


## Salt: a ribbed glass with a shoulder, a thread and a red cap with holes.
static func shaker() -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	var salt := Color(0.87, 0.87, 0.85)
	var glass := Color(0.62, 0.68, 0.68)
	_ringed(tool, [[0.0, 0.0, glass], [0.018, 0.0, glass], [0.0205, 0.003, glass], [0.0205, 0.008, salt], [0.0190, 0.030, salt], [0.0186, 0.044, salt], [0.0186, 0.0445, glass], [0.0180, 0.052, glass], [0.0150, 0.057, glass]], 0.035)
	_ringed(tool, [[0.0142, 0.057, glass], [0.0152, 0.0585, glass], [0.0142, 0.060, glass], [0.0142, 0.061, glass]], 0.0)
	var red := Color(0.62, 0.06, 0.05)
	_ringed(tool, [[0.0150, 0.0605, red.darkened(0.3)], [0.0172, 0.061, red], [0.0172, 0.0735, red], [0.0160, 0.0765, red], [0.0110, 0.0790, red], [0.0, 0.0798, red]], 0.02)
	for n: int in 6:
		var turn: float = TAU * n / 5.0
		_dot(tool, Vector3(cos(turn), 0.0, sin(turn)) * 0.0062 * float(n < 5) + Vector3.UP * 0.0800, 0.0009, Color(0.06, 0.02, 0.02))
	tool.generate_normals()
	return tool.commit()


## Chilli sauce: a soft bottle with a shoulder, a plain label, a thread and a pointed cap.
static func sauce() -> ArrayMesh:
	var tool: SurfaceTool = _begin()
	var red := Color(0.56, 0.07, 0.025)
	var paper := Color(0.90, 0.83, 0.62)
	var green := Color(0.10, 0.34, 0.12)
	_ringed(tool, [[0.0, 0.0, red], [0.0225, 0.0, red], [0.0255, 0.004, red], [0.0255, 0.022, red], [0.0243, 0.025, red], [0.0243, 0.0265, red]], 0.0)
	_ringed(tool, [[0.0246, 0.0265, green], [0.0246, 0.032, green], [0.0246, 0.0322, paper], [0.0246, 0.071, paper], [0.0246, 0.0712, green], [0.0246, 0.0765, green]], 0.0)
	_ringed(tool, [[0.0243, 0.0765, red], [0.0255, 0.080, red], [0.0250, 0.090, red], [0.0215, 0.103, red], [0.0145, 0.113, red], [0.0125, 0.117, red]], 0.0)
	_ringed(tool, [[0.0125, 0.117, red], [0.0138, 0.1185, red], [0.0125, 0.120, red], [0.0125, 0.1205, red], [0.0138, 0.122, red], [0.0125, 0.1235, red]], 0.0)
	_ringed(tool, [[0.0135, 0.1235, green], [0.0155, 0.124, green], [0.0155, 0.137, green], [0.0135, 0.139, green], [0.0070, 0.141, green], [0.0048, 0.160, green], [0.0030, 0.162, green], [0.0, 0.1625, green]], 0.03)
	# A chilli drawn on the label, on both sides.
	for side: float in [0.0, PI]:
		for n: int in 11:
			var along: float = n / 10.0
			var turn: float = side + PI / 2.0 + (along - 0.5) * 0.95
			var out: float = 0.02475
			_dot(tool, Vector3(cos(turn) * out, 0.058 - 0.016 * along * along, sin(turn) * out), 0.0042 * sqrt(1.0 - along * 0.96), Color(0.70, 0.07, 0.03) if n > 0 else green, Vector3(cos(turn), 0.0, sin(turn)))
	tool.generate_normals()
	return tool.commit()


## line: [radius, height, colour]; ribs: how deep the ribs up its side are.
static func _ringed(tool: SurfaceTool, line: Array, ribs: float) -> void:
	const AROUND: int = 40
	for n: int in line.size() - 1:
		for part: int in AROUND:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var at: Array = line[n + step.x]
				var k: int = (part + step.y) % AROUND
				var out: float = float(at[0]) * (1.0 - ribs * float(k % 2))
				tool.set_color(at[2])
				tool.add_vertex(Vector3(cos(TAU * k / AROUND) * out, at[1], sin(TAU * k / AROUND) * out))


static func _dot(tool: SurfaceTool, at: Vector3, wide: float, colour: Color, faces: Vector3 = Vector3.UP) -> void:
	var u: Vector3 = faces.cross(Vector3.BACK if absf(faces.y) > 0.5 else Vector3.UP).normalized()
	var v: Vector3 = faces.cross(u)
	tool.set_color(colour)
	for n: int in 10:
		tool.add_vertex(at)
		for k: int in 2:
			var turn: float = -TAU * (n + k) / 10.0
			tool.add_vertex(at + (u * cos(turn) + v * sin(turn)) * wide)


static func _begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


## sooty: m up to which the fire has blackened it.
static func _turned(tool: SurfaceTool, line: PackedVector2Array, seed_: int, dents: float, sooty: float) -> void:
	const AROUND: int = 48
	var point: Callable = func(n: int, part: int) -> Array:
		var turn: float = TAU * (part % AROUND) / AROUND
		var at: Vector2 = line[n]
		var knocked: float = pow(maxf(sin(turn * 2.0 + seed_ * 1.7) * sin(turn * 5.0 + seed_ + at.y * 21.0), 0.0), 3.0) + 0.25 * sin(turn * 3.0 + seed_)
		var out: float = at.x - dents * knocked * smoothstep(0.0, 0.05, at.x)
		var black: float = clampf(1.15 - at.y / maxf(sooty, 0.001) + 0.28 * sin(turn * 3.0 + seed_) + 0.16 * sin(turn * 11.0 + 2.0 * seed_), 0.0, 1.0) if sooty > 0.0 else 0.0
		var colour: Color = ALU.darkened(0.12 + 0.10 * sin(turn * 7.0 + at.y * 60.0)).lerp(SOOT, black * 0.95)
		return [Vector3(cos(turn) * out, at.y, sin(turn) * out), colour]
	for n: int in line.size() - 1:
		for part: int in AROUND:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var made: Array = point.call(n + step.x, part + step.y)
				tool.set_color(made[1])
				tool.add_vertex(made[0])


static func _wire(tool: SurfaceTool, points: PackedVector3Array, thick: float, colour: Color = ALU) -> void:
	tool.set_color(colour)
	for n: int in points.size() - 1:
		for part: int in 7:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
				var k: int = n + step.y
				var along: Vector3 = (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized()
				tool.add_vertex(points[k] + along.cross(Vector3.UP).normalized().rotated(along, TAU * (part + step.x) / 7.0) * thick)
