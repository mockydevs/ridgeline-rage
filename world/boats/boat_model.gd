class_name BoatModel
extends Node3D
## What a wooden lake boat looks like: planks painted in bands, benches, boards on the bottom and an
## outboard engine, or a mast with a sail. Built to the measures of Boat, on whose hull it lies.

const BANDS: Array[Array] = [ # bottom, band, upper planks, rail
	[Color(0.16, 0.05, 0.04), Color(0.85, 0.68, 0.12), Color(0.06, 0.26, 0.46), Color(0.82, 0.80, 0.72)],
	[Color(0.05, 0.12, 0.10), Color(0.80, 0.78, 0.70), Color(0.60, 0.11, 0.07), Color(0.88, 0.70, 0.14)],
	[Color(0.07, 0.08, 0.16), Color(0.72, 0.16, 0.08), Color(0.10, 0.40, 0.24), Color(0.80, 0.78, 0.70)],
	[Color(0.12, 0.09, 0.07), Color(0.10, 0.36, 0.52), Color(0.78, 0.60, 0.16), Color(0.50, 0.10, 0.07)],
]
const WOOD := Color(0.36, 0.25, 0.16)
const BOARDS: float = 0.13 ## m of the bottom boards over the keel
const BENCH: float = 0.53
const STATIONS: int = 18
const BENCHES: Array[float] = [-0.24, -0.06, 0.12, 0.30] ## along the boat, bow -0.5
const HELM := Vector3(0.24, 0.0, 0.41) ## across in half beams, along in lengths

var engine: Node3D ## turns with the steering; null under sail
var length: float = 7.5
var beam: float = 1.7
var depth: float = 0.75


func build(paint: int, sail: bool = false) -> void:
	var colours: Array = BANDS[paint % BANDS.size()]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Rings from keel to rail, outside and in; each strip of planks has its own paint.
	var levels: Array[float] = [0.0, 0.3, 0.52, 0.68, 1.0]
	for i: int in STATIONS:
		var from: float = float(i) / STATIONS - 0.5
		var to: float = float(i + 1) / STATIONS - 0.5
		for side: float in [-1.0, 1.0]:
			for k: int in levels.size() - 1:
				var colour: Color = colours[[0, 0, 1, 2][k]]
				_quad(tool, colour, _skin(from, levels[k], side, 0.0), _skin(to, levels[k], side, 0.0),
						_skin(to, levels[k + 1], side, 0.0), _skin(from, levels[k + 1], side, 0.0))
				_quad(tool, WOOD * (0.8 + 0.12 * k), _skin(from, levels[k], side, 0.035), _skin(to, levels[k], side, 0.035),
						_skin(to, levels[k + 1], side, 0.035), _skin(from, levels[k + 1], side, 0.035))
			var up := Vector3(0.0, 0.03, 0.0)
			_quad(tool, colours[3], _skin(from, 1.0, side, -0.035) + up, _skin(to, 1.0, side, -0.035) + up,
					_skin(to, 1.0, side, 0.06) + up, _skin(from, 1.0, side, 0.06) + up)
			_quad(tool, colours[3], _skin(from, 1.0, side, -0.035) + up, _skin(to, 1.0, side, -0.035) + up,
					_skin(to, 0.93, side, -0.035), _skin(from, 0.93, side, -0.035))
			# Ribs.
			if i % 2 == 1 and i > 3:
				for k: int in range(1, levels.size() - 1):
					var wide := Vector3(0.0, 0.0, 0.025)
					_quad(tool, WOOD * 0.7, _skin(to, levels[k], side, 0.07) - wide, _skin(to, levels[k], side, 0.07) + wide,
							_skin(to, levels[k + 1], side, 0.07) + wide, _skin(to, levels[k + 1], side, 0.07) - wide)
	# The stern board, and the boards one stands on.
	for k: int in levels.size() - 1:
		_quad(tool, colours[[0, 0, 1, 2][k]], _skin(0.5, levels[k], -1.0, 0.0), _skin(0.5, levels[k], 1.0, 0.0),
				_skin(0.5, levels[k + 1], 1.0, 0.0), _skin(0.5, levels[k + 1], -1.0, 0.0))
	for i: int in 5:
		var x: float = (i - 2) * 0.17
		_box(tool, WOOD * (0.9 + 0.08 * (i % 3)), Vector3(x, BOARDS - 0.015, 0.05 * length), Vector3(0.16, 0.03, length * 0.62))
	for along: float in BENCHES + [HELM.z]:
		_box(tool, WOOD * 1.25, Vector3(0.0, BENCH - 0.02, along * length), Vector3(beam * Boat._width(along) * 0.95, 0.04, 0.27))
	# A coil of rope and a jerrycan in the bow.
	_box(tool, Color(0.62, 0.52, 0.34), Vector3(0.1, 0.5, -0.36 * length), Vector3(0.36, 0.1, 0.3))
	_box(tool, Color(0.75, 0.62, 0.10), Vector3(-0.25, BOARDS + 0.17, 0.46 * length), Vector3(0.18, 0.34, 0.26))
	tool.generate_normals()
	var paint_ := StandardMaterial3D.new()
	paint_.vertex_color_use_as_albedo = true
	paint_.vertex_color_is_srgb = true
	paint_.roughness = 0.7
	paint_.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = tool.commit()
	hull.material_override = paint_
	add_child(hull)
	if sail:
		_build_sail(paint_)
	else:
		_build_engine(paint_)


## A place on the hull: along -0.5 (bow) to 0.5, level 0 (keel) to 1 (rail), `inwards` m inside it.
func _skin(along: float, level: float, side: float, inwards: float) -> Vector3:
	var half: float = Boat._width(along) * beam * 0.5
	var low: float = 0.45 * pow(maxf(-along - 0.2, 0.0) / 0.3, 2.0)
	var high: float = depth + maxf(-along - 0.2, 0.0) * 0.9
	# Flat below, round at the turn, flaring above.
	var out: float = half * (level / 0.3 * 0.72 if level < 0.3 else 0.72 + 0.28 * pow((level - 0.3) / 0.7, 0.7))
	var y: float = lerpf(low, high, level * 0.35 if level < 0.3 else 0.105 + (level - 0.3) / 0.7 * 0.895)
	return Vector3(side * maxf(out - inwards, 0.0), y + (inwards if level < 0.3 else 0.0), along * length)


static func _quad(tool: SurfaceTool, colour: Color, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tool.set_smooth_group(-1)
	for corner: Vector3 in [a, b, c, a, c, d]:
		tool.set_color(colour)
		tool.add_vertex(corner)


static func _box(tool: SurfaceTool, colour: Color, at: Vector3, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	for axis: int in 3:
		for way: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = h[axis] * way
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			if way > 0.0:
				_quad(tool, colour, at + out - u - v, at + out - u + v, at + out + u + v, at + out + u - v)
			else:
				_quad(tool, colour, at + out - u - v, at + out + u - v, at + out + u + v, at + out - u + v)


func _build_engine(paint: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(0.09, 0.10, 0.11)
	_box(tool, Color(0.70, 0.71, 0.70), Vector3(0.0, 0.36, 0.17), Vector3(0.30, 0.34, 0.40))
	_box(tool, Color(0.62, 0.11, 0.08), Vector3(0.0, 0.30, 0.17), Vector3(0.31, 0.06, 0.41))
	_box(tool, dark, Vector3(0.0, 0.14, 0.17), Vector3(0.24, 0.12, 0.32))
	_box(tool, dark, Vector3(0.0, -0.36, 0.20), Vector3(0.09, 0.95, 0.16))
	_box(tool, dark, Vector3(0.0, -0.62, 0.24), Vector3(0.20, 0.02, 0.32))
	_box(tool, dark, Vector3(0.0, -0.86, 0.20), Vector3(0.10, 0.11, 0.36))
	_box(tool, dark, Vector3(0.0, 0.05, 0.02), Vector3(0.22, 0.26, 0.12))
	_box(tool, dark, Vector3(0.0, 0.28, -0.30), Vector3(0.045, 0.045, 0.62))
	_box(tool, Color(0.03, 0.03, 0.03), Vector3(0.0, 0.28, -0.62), Vector3(0.06, 0.06, 0.16))
	for turn: int in 3:
		var a: float = turn * TAU / 3.0
		_box(tool, Color(0.5, 0.5, 0.5), Vector3(cos(a) * 0.09, -0.86 + sin(a) * 0.09, 0.40), Vector3(0.10, 0.10, 0.02))
	tool.generate_normals()
	engine = MeshInstance3D.new()
	engine.name = "Engine"
	(engine as MeshInstance3D).mesh = tool.commit()
	(engine as MeshInstance3D).material_override = paint
	engine.position = Vector3(0.0, depth, length * 0.5)
	add_child(engine)


func _build_sail(paint: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var foot := Vector3(0.0, 0.0, -0.14 * length)
	_box(tool, WOOD, foot + Vector3(0.0, 2.3, 0.0), Vector3(0.09, 4.4, 0.09))
	# A three-cornered sail on a long yard, full of wind.
	var low := foot + Vector3(0.12, 1.1, -1.5)
	var top := foot + Vector3(0.12, 6.1, 1.2)
	var sheet := foot + Vector3(0.9, 1.0, 3.0)
	var rows: int = 8
	var cloth := Color(0.80, 0.76, 0.66)
	for i: int in rows:
		for k: int in rows - i:
			var at := func(u: float, v: float) -> Vector3:
				var w: float = 1.0 - u - v
				return low * w + top * u + sheet * v + Vector3(1.0, 0.0, 0.0) * (u * v + v * w + w * u) * 1.5
			var s: float = 1.0 / rows
			var tone: Color = cloth * (0.94 + 0.06 * (i % 2))
			_three(tool, tone, at.call(i * s, k * s), at.call((i + 1) * s, k * s), at.call(i * s, (k + 1) * s))
			if k < rows - i - 1:
				_three(tool, tone, at.call((i + 1) * s, k * s), at.call((i + 1) * s, (k + 1) * s), at.call(i * s, (k + 1) * s))
	var along: Vector3 = top - low
	for i: int in 10:
		_box(tool, WOOD * 0.9, low + along * (i + 0.5) / 10.0, Vector3(0.07, along.y / 9.0, along.z / 9.0))
	tool.generate_normals()
	var mast := MeshInstance3D.new()
	mast.name = "Sail"
	mast.mesh = tool.commit()
	mast.material_override = paint
	add_child(mast)


static func _three(tool: SurfaceTool, colour: Color, a: Vector3, b: Vector3, c: Vector3) -> void:
	tool.set_smooth_group(0)
	for corner: Vector3 in [a, b, c]:
		tool.set_color(colour)
		tool.add_vertex(corner)


## Where passengers sit, feet on the boards: two to a bench. The last place is the helm.
func seats() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for along: float in BENCHES:
		for side: float in [-1.0, 1.0]:
			result.append(Vector3(side * 0.24 * beam * Boat._width(along), BOARDS, along * length))
	result.append(Vector3(HELM.x * beam * 0.5, BOARDS, HELM.z * length))
	return result
