class_name TrainMeshes
extends RefCounted
## What runs on the standard gauge line, made here in code: a diesel engine, a coach, and a flat wagon with
## containers. The rails are at y = 0 and the front is at -z. The colours are the game's own, no company's.

const ENGINE_LONG: float = 21.0
const COACH_LONG: float = 25.5
const WAGON_LONG: float = 14.4
const WIDE: float = 3.05
const LAMPS: Array[Vector3] = [Vector3(-0.35, 3.98, -10.42), Vector3(0.35, 3.98, -10.42), Vector3(-1.05, 1.75, -10.62), Vector3(1.05, 1.75, -10.62)]

const MAROON := Color(0.36, 0.045, 0.05)
const CREAM := Color(0.80, 0.74, 0.58)
const ORANGE := Color(0.78, 0.27, 0.05)
const ROOF := Color(0.42, 0.43, 0.43)
const STEEL := Color(0.19, 0.19, 0.20)
const WHEEL := Color(0.30, 0.26, 0.23)
const GLASS := Color(0.03, 0.04, 0.05)
const BOXES: Array[Color] = [Color(0.42, 0.08, 0.06), Color(0.08, 0.20, 0.36), Color(0.10, 0.28, 0.20), Color(0.62, 0.60, 0.55),
		Color(0.66, 0.30, 0.07), Color(0.24, 0.27, 0.30)]

static var _made: Dictionary = {}
static var _paint: StandardMaterial3D
static var _glass: StandardMaterial3D


static func engine() -> ArrayMesh:
	return _once(&"engine", _engine)


static func coach() -> ArrayMesh:
	return _once(&"coach", _coach)


## One of the kinds of load: colours and how high they are stacked change with it.
static func wagon(load_: int) -> ArrayMesh:
	var n: int = posmod(load_, 6)
	return _once(StringName("wagon%d" % n), _wagon.bind(n))


## Lit windows when it is dark outside.
static func light(on: bool) -> void:
	_materials()
	_glass.emission_enabled = on


static func _once(key: StringName, maker: Callable) -> ArrayMesh:
	if not _made.has(key):
		_made[key] = maker.call()
	return _made[key]


static func _materials() -> void:
	if _paint != null:
		return
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.vertex_color_is_srgb = true
	_paint.roughness = 0.5
	_paint.metallic_specular = 0.4
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = GLASS
	_glass.roughness = 0.08
	_glass.metallic_specular = 0.8
	_glass.emission = Color(1.0, 0.78, 0.45)
	_glass.emission_energy_multiplier = 0.9


static func _tool() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func _finish(body: SurfaceTool, glass: SurfaceTool = null) -> ArrayMesh:
	_materials()
	body.set_material(_paint)
	var mesh: ArrayMesh = body.commit()
	if glass != null:
		glass.set_material(_glass)
		glass.commit(mesh)
	return mesh


## Two or three axles in a frame, its middle at z.
static func _bogie(tool: SurfaceTool, z: float, axles: int, apart: float) -> void:
	var long: float = (axles - 1) * apart
	for side: float in [-1.0, 1.0]:
		ParkMesh.box(tool, Vector3(side * 1.02, 0.62, z), Vector3(0.16, 0.34, long + 1.3), STEEL)
		for n: int in axles:
			var at: float = z - long * 0.5 + n * apart
			_wheel(tool, Vector3(side * 0.76, 0.46, at), 0.46)
			ParkMesh.box(tool, Vector3(side * 1.12, 0.48, at), Vector3(0.14, 0.26, 0.3), STEEL.lightened(0.08))
		for n: int in axles - 1:
			ParkMesh.box(tool, Vector3(side * 1.12, 0.62, z - long * 0.5 + (n + 0.5) * apart), Vector3(0.16, 0.5, 0.34), STEEL.lightened(0.05))


static func _wheel(tool: SurfaceTool, at: Vector3, radius: float) -> void:
	const SIDES: int = 14
	for n: int in SIDES:
		var a := Vector3(0.0, cos(TAU * n / SIDES), sin(TAU * n / SIDES)) * radius
		var b := Vector3(0.0, cos(TAU * (n + 1) / SIDES), sin(TAU * (n + 1) / SIDES)) * radius
		var out := Vector3.RIGHT * 0.065
		ParkMesh.quad(tool, at + a - out, at + b - out, at + b + out, at + a + out, a + b, Color(0.42, 0.40, 0.38))
		for side: float in [-1.0, 1.0]:
			ParkMesh.triangle(tool, at + out * side, at + a + out * side, at + b + out * side, out * side, WHEEL)


static func _coupling(tool: SurfaceTool, long: float) -> void:
	for end: float in [-1.0, 1.0]:
		ParkMesh.box(tool, Vector3(0.0, 0.88, end * (long * 0.5 + 0.15)), Vector3(0.3, 0.3, 0.7), STEEL)


static func _engine() -> ArrayMesh:
	var body: SurfaceTool = _tool()
	var glass: SurfaceTool = _tool()
	var half: float = ENGINE_LONG * 0.5
	for z: float in [-6.4, 6.4]:
		_bogie(body, z, 3, 1.8)
	_coupling(body, ENGINE_LONG)
	# The frame with its walkway, the tank between the wheels, the ploughs.
	ParkMesh.box(body, Vector3(0.0, 1.32, 0.0), Vector3(WIDE, 0.34, ENGINE_LONG), STEEL)
	ParkMesh.box(body, Vector3(0.0, 1.32, 0.0), Vector3(WIDE + 0.02, 0.10, ENGINE_LONG + 0.02), CREAM)
	ParkMesh.box(body, Vector3(0.0, 0.78, 0.0), Vector3(2.5, 0.78, 5.0), STEEL.lightened(0.04))
	for end: float in [-1.0, 1.0]:
		ParkMesh.box(body, Vector3(0.0, 0.55, end * (half - 0.1)), Vector3(2.7, 0.7, 0.14), ORANGE)
	# The long hood over the engine, its doors, grilles, fans and exhaust.
	var hood := PackedVector2Array([Vector2(-0.95, 1.49), Vector2(0.95, 1.49), Vector2(0.95, 3.6), Vector2(0.7, 3.95), Vector2(-0.7, 3.95), Vector2(-0.95, 3.6)])
	ParkMesh.extrude(body, hood, -4.6, half - 0.9, MAROON)
	for side: float in [-1.0, 1.0]:
		ParkMesh.box(body, Vector3(side * 0.952, 2.05, 2.5), Vector3(0.02, 0.42, 14.0), CREAM)
		ParkMesh.box(body, Vector3(side * 0.956, 1.78, 2.5), Vector3(0.02, 0.10, 14.0), ORANGE)
		for n: int in 9:
			ParkMesh.box(body, Vector3(side * 0.958, 2.75, -3.6 + n * 1.05), Vector3(0.02, 1.15, 0.05), MAROON.darkened(0.45))
		for n: int in 3:
			ParkMesh.box(body, Vector3(side * 0.96, 3.0, 6.4 + n * 1.15), Vector3(0.03, 1.0, 0.95), STEEL)
		for n: int in 13:
			ParkMesh.box(body, Vector3(side * 1.47, 1.98, -9.6 + n * 1.6), Vector3(0.04, 1.0, 0.04), CREAM)
		ParkMesh.box(body, Vector3(side * 1.47, 2.48, 0.0), Vector3(0.04, 0.04, 19.4), CREAM)
	for z: float in [6.2, 8.0]:
		ParkMesh.post(body, Vector3(0.0, 3.95, z), 0.12, 0.62, 0.58, 12, STEEL)
	ParkMesh.box(body, Vector3(0.0, 4.1, 0.6), Vector3(0.45, 0.35, 0.9), STEEL)
	# The cab across the whole width, a low nose before it.
	var cab := PackedVector2Array([Vector2(-1.5, 1.49), Vector2(1.5, 1.49), Vector2(1.5, 3.75), Vector2(1.05, 4.25), Vector2(-1.05, 4.25), Vector2(-1.5, 3.75)])
	ParkMesh.extrude(body, cab, -7.6, -4.6, MAROON)
	ParkMesh.box(body, Vector3(0.0, 2.05, -6.1), Vector3(3.02, 0.42, 3.02), CREAM)
	ParkMesh.box(body, Vector3(0.0, 1.78, -6.1), Vector3(3.03, 0.10, 3.03), ORANGE)
	var nose := PackedVector2Array([Vector2(-1.15, 1.49), Vector2(1.15, 1.49), Vector2(1.15, 2.55), Vector2(0.9, 2.8), Vector2(-0.9, 2.8), Vector2(-1.15, 2.55)])
	ParkMesh.extrude(body, nose, -9.6, -7.6, MAROON)
	ParkMesh.box(body, Vector3(0.0, 2.05, -8.62), Vector3(2.32, 0.42, 2.0), CREAM)
	for side: float in [-1.0, 1.0]:
		ParkMesh.box(glass, Vector3(side * 0.68, 3.32, -7.61), Vector3(1.1, 0.72, 0.03), GLASS)
		ParkMesh.box(glass, Vector3(side * 1.505, 3.22, -6.1), Vector3(0.03, 0.75, 1.9), GLASS)
		ParkMesh.box(body, Vector3(side * 0.35, 4.36, -7.4), Vector3(0.3, 0.24, 0.3), STEEL)
		ParkMesh.box(body, Vector3(side * 1.05, 1.75, -10.52), Vector3(0.3, 0.24, 0.14), STEEL)
	return _finish(body, glass)


static func _coach() -> ArrayMesh:
	var body: SurfaceTool = _tool()
	var glass: SurfaceTool = _tool()
	var half: float = COACH_LONG * 0.5 - 0.25
	for z: float in [-9.0, 9.0]:
		_bogie(body, z, 2, 2.5)
	_coupling(body, COACH_LONG)
	ParkMesh.box(body, Vector3(0.0, 0.85, 0.0), Vector3(2.6, 0.55, 10.5), STEEL)
	var x: float = WIDE * 0.5
	ParkMesh.extrude(body, PackedVector2Array([Vector2(-x + 0.08, 1.05), Vector2(x - 0.08, 1.05), Vector2(x, 1.25), Vector2(x, 1.72), Vector2(-x, 1.72), Vector2(-x, 1.25)]), -half, half, MAROON)
	ParkMesh.extrude(body, PackedVector2Array([Vector2(-x, 1.72), Vector2(x, 1.72), Vector2(x, 1.90), Vector2(-x, 1.90)]), -half, half, ORANGE)
	ParkMesh.extrude(body, PackedVector2Array([Vector2(-x, 1.90), Vector2(x, 1.90), Vector2(x, 3.35), Vector2(-x, 3.35)]), -half, half, CREAM)
	ParkMesh.extrude(body, PackedVector2Array([Vector2(-x, 3.35), Vector2(x, 3.35), Vector2(x - 0.14, 3.72), Vector2(x - 0.55, 4.05), Vector2(0.55, 4.25), Vector2(-0.55, 4.25), Vector2(-x + 0.55, 4.05), Vector2(-x + 0.14, 3.72)]), -half, half, ROOF)
	for side: float in [-1.0, 1.0]:
		for n: int in 11:
			ParkMesh.box(glass, Vector3(side * (x + 0.004), 2.62, -8.75 + n * 1.75), Vector3(0.03, 0.88, 1.25), GLASS)
		for z: float in [-11.4, 11.4]:
			ParkMesh.box(body, Vector3(side * (x + 0.004), 2.25, z), Vector3(0.03, 2.1, 0.95), CREAM.darkened(0.18))
			ParkMesh.box(glass, Vector3(side * (x + 0.012), 2.75, z), Vector3(0.03, 0.8, 0.5), GLASS)
			ParkMesh.box(body, Vector3(side * (x - 0.1), 0.85, z), Vector3(0.24, 0.5, 0.9), STEEL)
	for end: float in [-1.0, 1.0]:
		ParkMesh.box(body, Vector3(0.0, 2.35, end * (half + 0.14)), Vector3(1.3, 2.4, 0.3), STEEL)
	for n: int in 3:
		ParkMesh.box(body, Vector3(0.0, 4.3, -6.5 + n * 6.5), Vector3(1.5, 0.22, 2.2), ROOF.darkened(0.15))
	return _finish(body, glass)


static func _wagon(load_: int) -> ArrayMesh:
	var body: SurfaceTool = _tool()
	for z: float in [-4.9, 4.9]:
		_bogie(body, z, 2, 1.8)
	_coupling(body, WAGON_LONG)
	ParkMesh.box(body, Vector3(0.0, 1.0, 0.0), Vector3(0.7, 0.4, WAGON_LONG - 0.4), STEEL.lightened(0.1))
	for side: float in [-1.0, 1.0]:
		ParkMesh.box(body, Vector3(side * 1.25, 1.12, 0.0), Vector3(0.2, 0.22, WAGON_LONG - 0.4), STEEL.lightened(0.1))
	# One long box or two short ones, a second layer on most, and now and then none at all.
	if load_ != 5:
		for level: int in (1 if load_ == 2 else 2):
			var base: float = 1.24 + level * 2.6
			if (load_ + level) % 2 == 0:
				_container(body, base, 0.0, 12.19, BOXES[(load_ * 2 + level) % BOXES.size()])
			else:
				_container(body, base, -3.1, 6.06, BOXES[(load_ + level * 3) % BOXES.size()])
				_container(body, base, 3.1, 6.06, BOXES[(load_ * 3 + level + 1) % BOXES.size()])
	return _finish(body)


static func _container(tool: SurfaceTool, base: float, z: float, long: float, colour: Color) -> void:
	ParkMesh.box(tool, Vector3(0.0, base + 1.29, z), Vector3(2.36, 2.52, long - 0.08), colour)
	for y: float in [0.08, 2.51]:
		for side: float in [-1.0, 1.0]:
			ParkMesh.box(tool, Vector3(side * 1.16, base + y, z), Vector3(0.12, 0.14, long), colour.darkened(0.25))
	for end: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			ParkMesh.box(tool, Vector3(side * 1.15, base + 1.29, z + end * (long * 0.5 - 0.08)), Vector3(0.14, 2.56, 0.16), colour.darkened(0.25))
	# The folds of its sheet walls.
	var folds: int = roundi(long / 0.56)
	for n: int in folds:
		for side: float in [-1.0, 1.0]:
			ParkMesh.box(tool, Vector3(side * 1.19, base + 1.29, z + (n + 0.5 - folds * 0.5) * 0.53), Vector3(0.05, 2.3, 0.26), colour.lightened(0.04))
