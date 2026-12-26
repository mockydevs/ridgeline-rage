class_name BoatModel
extends Node3D
## What a wooden lake boat looks like, board by board: lapped planks with worn paint, ribs, benches,
## boards on the bottom, rope and cans, and an outboard engine or a mast with a sail. Built to the
## measures of Boat, on whose hull it lies.

## Below the water, band, upper planks, rail.
const PAINTS: Array[Array] = [
	[Color(0.24, 0.07, 0.05), Color(0.86, 0.66, 0.10), Color(0.05, 0.24, 0.47), Color(0.84, 0.82, 0.74)],
	[Color(0.07, 0.15, 0.13), Color(0.82, 0.80, 0.72), Color(0.58, 0.10, 0.07), Color(0.86, 0.68, 0.14)],
	[Color(0.09, 0.10, 0.19), Color(0.74, 0.17, 0.08), Color(0.09, 0.38, 0.23), Color(0.82, 0.80, 0.72)],
	[Color(0.15, 0.11, 0.09), Color(0.10, 0.36, 0.52), Color(0.80, 0.60, 0.15), Color(0.50, 0.10, 0.07)],
]
## The boat of the police.
const POLICE: int = 4
const POLICE_PAINT: Array[Color] = [Color(0.03, 0.035, 0.05), Color(0.80, 0.81, 0.80), Color(0.02, 0.07, 0.27), Color(0.80, 0.81, 0.80)]
## Other paints of the shader, after those four.
const OTHERS: Array[Color] = [Color(0.78, 0.79, 0.78), Color(0.045, 0.05, 0.055), Color(0.60, 0.07, 0.05), Color(0.82, 0.62, 0.08),
	Color(0.72, 0.60, 0.40), Color(0.86, 0.82, 0.72)]
const WHITE: int = 4
const BLACK: int = 5
const RED: int = 6
const YELLOW: int = 7
const ROPE: int = 8
const CANVAS: int = 9
enum Stuff { WOOD, PAINTED, HARD, CLOTH, CORD }

const BOARDS: float = 0.13 ## m of the bottom boards over the keel
const BENCH: float = 0.53
const STATIONS: int = 22
const STRAKES: Array[float] = [0.0, 0.17, 0.32, 0.45, 0.58, 0.72, 0.86, 1.0] ## the planks' edges, keel to rail
const BENCHES: Array[float] = [-0.24, -0.06, 0.12, 0.30] ## along the boat, bow -0.5
const HELM := Vector3(0.24, 0.0, 0.41) ## across in half beams, along in lengths
const GRIP := Vector3(0.0, 0.288, -0.51) ## of the tiller, against the engine

var engine: Node3D ## turns with the steering; null under sail
var length: float = 7.5
var beam: float = 1.7
var depth: float = 0.75

static var _meshes: Dictionary = {}
static var _materials: Dictionary = {}

var _tool: SurfaceTool
var _count: int = 0 ## boards so far; each has another strip of the photograph


func build(paint: int, sail: bool = false) -> void:
	paint = paint % PAINTS.size() if paint != POLICE else POLICE
	if not _materials.has(paint):
		var wood := ShaderMaterial.new()
		wood.shader = preload("res://world/boats/boat_wood.gdshader")
		for photo: String in ["paint", "plank"]:
			var file: String = "res://assets/boats/%s" % ("paint" if photo == "paint" else "planks")
			wood.set_shader_parameter(photo + "_photo", load(file + ".jpg"))
			wood.set_shader_parameter(photo + "_normal", load(file + "_normal.jpg"))
		var paints: PackedColorArray = PackedColorArray(PAINTS[paint] if paint != POLICE else POLICE_PAINT)
		paints.append_array(PackedColorArray(OTHERS))
		wood.set_shader_parameter("paints", paints)
		_materials[paint] = wood
	_part(self, "Hull", _build_hull, paint)
	if paint == POLICE:
		_name_it("POLICE")
	if sail:
		_part(self, "Sail", _build_sail, paint)
	else:
		engine = Node3D.new()
		engine.name = "Engine"
		engine.position = Vector3(0.0, depth, length * 0.5)
		add_child(engine)
		_part(engine, "Motor", _build_engine, paint)


## In letters on both sides of the hull, forward.
func _name_it(text: String) -> void:
	for side: float in [-1.0, 1.0]:
		var middle: Vector3 = _skin(-0.12, 0.62, side, 0.0)
		var up: Vector3 = (_skin(-0.12, 0.80, side, 0.0) - _skin(-0.12, 0.45, side, 0.0)).normalized()
		var along: Vector3 = (_skin(-0.02, 0.62, side, 0.0) - _skin(-0.22, 0.62, side, 0.0)).normalized() * -side
		var out: Vector3 = along.cross(up).normalized()
		var label := Label3D.new()
		label.text = text
		label.font_size = 96
		label.outline_size = 0
		label.pixel_size = 0.0036
		label.modulate = Color.WHITE
		label.shaded = true
		label.double_sided = false
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.visibility_range_end = 90.0
		label.transform = Transform3D(Basis(along, out.cross(along).normalized(), out), middle + out * 0.035)
		add_child(label)


## Every boat shares the shapes; only the paint is its own.
func _part(to: Node3D, called: String, make: Callable, paint: int) -> void:
	if not _meshes.has(called):
		_tool = SurfaceTool.new()
		_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		make.call()
		_tool.generate_normals()
		_tool.generate_tangents()
		_meshes[called] = _tool.commit()
		_tool = null
	var part := MeshInstance3D.new()
	part.name = called
	part.mesh = _meshes[called]
	part.material_override = _materials[paint]
	to.add_child(part)


# Pieces.

## A board with soft edges along `middles`. across and thick: half its width and half its thickness at
## each point. front and back: [paint, stuff] of the side `thick` points to and of the other.
func _board(middles: Array[Vector3], across: Array[Vector3], thick: Array[Vector3], front: Array, back: Array, lit: float = 1.0, wear: float = 0.35) -> void:
	_count += 1
	var plank: float = float(_count * 5 % 13)
	var rings: Array = []
	var run: float = 0.0
	for i: int in middles.size():
		if i > 0:
			run += middles[i].distance_to(middles[i - 1])
		var a: Vector3 = across[i]
		var t: Vector3 = thick[i]
		var edge: float = minf(0.006, minf(a.length(), t.length()) * 0.45)
		var ai: Vector3 = a - a.normalized() * edge
		var ti: Vector3 = t - t.normalized() * edge
		var m: Vector3 = middles[i]
		rings.append([[m - ai + t, m + ai + t, m + a + ti, m + a - ti, m + ai - t, m - ai - t, m - a - ti, m - a + ti], run, a.length(), t.length()])
	for i: int in rings.size() - 1:
		for k: int in 8:
			var look: Array = front if k in [0, 1, 7] else back
			var corners: Array = []
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var ring: Array = rings[i + pick.x]
				var n: int = (k + pick.y) % 8
				var over: float = 1.0 if n in [1, 2, 3, 4] else 0.0
				if k in [2, 6]:
					# The thin edge shows its own bit of wood, not one line of it drawn out.
					over = 0.3 + pick.y * clampf(float(ring[3]) / float(ring[2]), 0.04, 0.6)
				corners.append([ring[0][n], Vector2(ring[1], over * float(ring[2]) * 2.0), Vector2(plank, over)])
			_face(corners, k + 1, look, lit if k in [0, 1, 7] else lit * 0.92, wear + (0.12 if k % 2 == 1 else 0.0))
	for last: bool in [false, true]:
		var ring: Array = rings[-1 if last else 0]
		for k: int in range(1, 7):
			var trio: Array = [ring[0][0], ring[0][k], ring[0][k + 1]]
			if last:
				trio.reverse()
			_tool.set_smooth_group(-1)
			for corner: Vector3 in trio:
				_vertex(corner, Vector2(corner.x, corner.y), Vector2(plank, 0.5), front, lit, wear)


func _face(corners: Array, group: int, look: Array, lit: float, wear: float) -> void:
	_tool.set_smooth_group(group)
	for n: int in [0, 2, 1, 0, 3, 2]:
		_vertex(corners[n][0], corners[n][1], corners[n][2], look, lit, wear)


func _vertex(at: Vector3, uv: Vector2, uv2: Vector2, look: Array, lit: float, wear: float) -> void:
	_tool.set_color(Color(float(look[0]) / 10.0, clampf(lit, 0.0, 1.0), clampf(wear, 0.0, 1.0), float(look[1]) / 4.0))
	_tool.set_uv(uv)
	_tool.set_uv2(uv2)
	_tool.add_vertex(at)


## A straight board or a block.
func _plank(from: Vector3, to: Vector3, across: Vector3, thick: Vector3, look: Array, lit: float = 1.0, wear: float = 0.35) -> void:
	_board([from, to], [across, across], [thick, thick], look, look, lit, wear)


## A round bar, rope or hose along points; one radius for each.
func _bar(points: PackedVector3Array, radii: PackedFloat32Array, look: Array, sides: int = 8, lit: float = 1.0) -> void:
	var rings: Array = []
	var run: float = 0.0
	var u := Vector3.ZERO
	for i: int in points.size():
		var way: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		if i == 0:
			u = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		else:
			run += points[i].distance_to(points[i - 1])
			u = (u - way * u.dot(way)).normalized()
		var v: Vector3 = way.cross(u)
		var ring: Array = []
		for k: int in sides:
			var a: float = k * TAU / sides
			ring.append(points[i] + (u * cos(a) + v * sin(a)) * radii[i])
		rings.append([ring, run, radii[i]])
	for i: int in rings.size() - 1:
		for k: int in sides:
			var corners: Array = []
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var ring: Array = rings[i + pick.x]
				corners.append([ring[0][(k + pick.y) % sides], Vector2(ring[1], float(k + pick.y) / sides * TAU * maxf(ring[2], 0.004)), Vector2(3.0, float(k + pick.y) / sides)])
			_face(corners, 20, look, lit, 0.3)


## A moulded shape: rounded boxes one over another. Each ring: height, half width, half length, shift.
func _moulded(at: Vector3, rings: Array, look: Array, stripe: Vector2 = Vector2.ZERO) -> void:
	var sides: int = 24
	for i: int in rings.size() - 1:
		for k: int in sides:
			var corners: Array = []
			for pick: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var ring: Array = rings[i + pick.x]
				var a: float = float((k + pick.y) % sides) * TAU / sides
				var c: float = cos(a)
				var s: float = sin(a)
				corners.append([at + Vector3(signf(c) * pow(absf(c), 0.55) * float(ring[1]), ring[0], signf(s) * pow(absf(s), 0.55) * float(ring[2]) + float(ring[3])),
						Vector2(k * 0.03, ring[0]), Vector2(0.0, 0.5)])
			var middle: float = (float(rings[i][0]) + float(rings[i + 1][0])) * 0.5
			_face(corners, 21, [RED, Stuff.HARD] if middle > stripe.x and middle < stripe.y else look, 1.0, 0.2)


# The hull.

## A place on the hull: along -0.5 (bow) to 0.5, level 0 (keel) to 1 (rail).
func _skin(along: float, level: float, side: float, inwards: float) -> Vector3:
	var half: float = Boat._width(along) * beam * 0.5
	var low: float = 0.45 * pow(maxf(-along - 0.2, 0.0) / 0.3, 2.0)
	var high: float = depth + maxf(-along - 0.2, 0.0) * 0.9
	# Flat below, round at the turn, flaring above.
	var turn: float = smoothstep(0.12, 0.5, level)
	var out: float = half * lerpf(level / 0.3 * 0.70, 0.74 + 0.26 * pow(maxf(level - 0.3, 0.0) / 0.7, 0.8), turn)
	var y: float = lerpf(low, high, lerpf(level * 0.30, 0.10 + (level - 0.3) / 0.7 * 0.90, turn))
	return Vector3(side * maxf(out - inwards, 0.0), y + (inwards if level < 0.3 else 0.0), along * length)


func _build_hull() -> void:
	var bare: Array = [0, Stuff.WOOD]
	for side: float in [-1.0, 1.0]:
		for k: int in STRAKES.size() - 1:
			var look: Array = [[0, 0, 0, 0, 1, 2, 2][k], Stuff.PAINTED]
			var middles: Array[Vector3] = []
			var across: Array[Vector3] = []
			var thick: Array[Vector3] = []
			for i: int in STATIONS + 1:
				var along: float = float(i) / STATIONS - 0.5
				var low: Vector3 = _skin(along, STRAKES[k], side, 0.0)
				var top: Vector3 = _skin(along, STRAKES[k + 1], side, 0.0)
				var a: Vector3 = (top - low) * 0.5
				var out: Vector3 = Vector3(side, 0.0, 0.0).slide(a.normalized())
				out = (out if out.length() > 0.2 else Vector3.DOWN.slide(a.normalized())).normalized()
				if out.y > 0.0 and k < 2:
					out = -out
				# Its foot stands out over the plank below.
				a = (a - out * 0.006) * 1.05
				middles.append((low + top) * 0.5 + out * 0.004)
				across.append(a)
				thick.append(out * 0.011)
			_board(middles, across, thick, look, bare, 0.86 + 0.02 * k, 0.55 if k == 6 else 0.36)
		# The rail, and a rubbing strip under it.
		for strip: Array in [[1.0, 0.045, 0.02, 0.012, 3], [0.90, 0.016, 0.020, -0.014, 3]]:
			var middles: Array[Vector3] = []
			var across: Array[Vector3] = []
			var thick: Array[Vector3] = []
			for i: int in STATIONS + 1:
				var at: Vector3 = _skin(float(i) / STATIONS - 0.5, strip[0], side, strip[3] if strip[0] == 1.0 else 0.0)
				if strip[0] < 1.0:
					at.x += side * 0.022
				else:
					at.y += 0.015
				middles.append(at)
				across.append(Vector3(side * float(strip[1]), 0.0, 0.0))
				thick.append(Vector3(0.0, strip[2], 0.0))
			_board(middles, across, thick, [strip[4], Stuff.PAINTED], [strip[4], Stuff.PAINTED], 1.0, 0.75)
		# Ribs, and the ledge the benches lie on.
		for i: int in 11:
			var along: float = -0.36 + i * 0.083
			var middles: Array[Vector3] = []
			var across: Array[Vector3] = []
			var thick: Array[Vector3] = []
			for level: float in [0.02, 0.12, 0.24, 0.36, 0.5, 0.65, 0.8, 0.97]:
				middles.append(_skin(along, level, side, 0.034))
				across.append(Vector3(0.0, 0.0, 0.022))
				var way: Vector3 = _skin(along, level + 0.02, side, 0.034) - _skin(along, level - 0.02, side, 0.034)
				thick.append(way.cross(Vector3.BACK * side).normalized() * 0.020)
			_board(middles, across, thick, bare, bare, 0.72, 0.3)
		var ledge: Array[Vector3] = []
		var wide: Array[Vector3] = []
		var flat: Array[Vector3] = []
		for i: int in 15:
			var along: float = -0.36 + i * 0.06
			var at: Vector3 = _skin(along, 0.62, side, 0.055)
			at.y = BENCH - 0.055
			ledge.append(at)
			wide.append(Vector3(0.0, 0.03, 0.0))
			flat.append(Vector3(side * -0.012, 0.0, 0.0))
		_board(ledge, wide, flat, bare, bare, 0.75, 0.3)
	# Keel, stem and the stern board.
	var spine: Array[Vector3] = []
	var spine_wide: Array[Vector3] = []
	var spine_deep: Array[Vector3] = []
	for i: int in 24:
		var along: float = 0.5 - i / 23.0
		spine.append(_skin(along, 0.0, 1.0, 0.0) + Vector3(0.0, -0.02, 0.0))
		spine_wide.append(Vector3(0.032, 0.0, 0.0))
		spine_deep.append(Vector3(0.0, 0.035, 0.0))
	_board(spine, spine_wide, spine_deep, [0, Stuff.PAINTED], [0, Stuff.PAINTED], 0.8, 0.4)
	var foot: Vector3 = _skin(-0.5, 0.0, 1.0, 0.0)
	var head: Vector3 = Vector3(0.0, _skin(-0.5, 1.0, 1.0, 0.0).y + 0.14, -0.5 * length - 0.05)
	# It grows out of the keel and stands up at the bow.
	_board([_skin(-0.455, 0.0, 1.0, 0.0) + Vector3(0.0, -0.01, 0.0), _skin(-0.48, 0.0, 1.0, 0.0) + Vector3(0.0, 0.0, -0.03), foot + Vector3(0.0, 0.06, -0.03), foot.lerp(head, 0.5) + Vector3(0.0, 0.0, -0.01), head],
			[Vector3(0.0, 0.05, 0.02), Vector3(0.0, 0.05, 0.035), Vector3(0.0, 0.025, 0.055), Vector3(0.0, 0.0, 0.055), Vector3(0.0, 0.0, 0.045)],
			[Vector3(0.034, 0.0, 0.0), Vector3(0.045, 0.0, 0.0), Vector3(0.07, 0.0, 0.0), Vector3(0.078, 0.0, 0.0), Vector3(0.036, 0.0, 0.0)], [3, Stuff.PAINTED], [3, Stuff.PAINTED], 1.0, 0.6)
	for k: int in STRAKES.size() - 1:
		var low: Vector3 = _skin(0.5, STRAKES[k], 1.0, 0.0)
		var top: Vector3 = _skin(0.5, STRAKES[k + 1], 1.0, 0.0)
		if top.y - low.y < 0.02:
			continue
		var up := Vector3(0.0, (top.y - low.y) * 0.5, 0.0)
		var y: float = (top.y + low.y) * 0.5
		var x: float = (top.x + low.x) * 0.5 + 0.004
		_plank(Vector3(-x, y, 0.5 * length - 0.012), Vector3(x, y, 0.5 * length - 0.012), up, Vector3(0.0, 0.0, 0.016),
				[[0, 0, 0, 0, 1, 2, 2][k], Stuff.PAINTED], 0.95, 0.45)
	_plank(Vector3(-0.22, depth - 0.10, 0.5 * length - 0.05), Vector3(0.22, depth - 0.10, 0.5 * length - 0.05), Vector3(0.0, 0.16, 0.0), Vector3(0.0, 0.0, 0.022), bare, 0.9)
	_plank(Vector3(-beam * 0.42, depth + 0.02, 0.5 * length - 0.02), Vector3(beam * 0.42, depth + 0.02, 0.5 * length - 0.02), Vector3(0.0, 0.0, 0.035), Vector3(0.0, 0.02, 0.0), [3, Stuff.PAINTED], 1.0, 0.7)
	# Boards to stand on, with gaps, on cross pieces; benches of two boards; a small deck in the bow.
	for i: int in 7:
		var x: float = (i - 3) * 0.128
		var from: float = -0.30 + 0.03 * absf(i - 3)
		_plank(Vector3(x, BOARDS - 0.012, from * length), Vector3(x + 0.004 * (i % 3 - 1), BOARDS - 0.012, 0.455 * length),
				Vector3(0.057, 0.0, 0.0), Vector3(0.0, 0.011, 0.0), bare, 0.72, 0.4)
	for along: float in BENCHES + [HELM.z]:
		var half: float = _skin(along, 0.62, 1.0, 0.03).x
		for part: float in [-0.072, 0.072]:
			_plank(Vector3(-half, BENCH - 0.018, along * length + part), Vector3(half, BENCH - 0.018, along * length + part),
					Vector3(0.0, 0.0, 0.067), Vector3(0.0, 0.017, 0.0), bare, 0.98, 0.5)
		_plank(Vector3(0.0, BOARDS, along * length), Vector3(0.0, BENCH - 0.035, along * length), Vector3(0.045, 0.0, 0.0), Vector3(0.0, 0.0, 0.02), bare, 0.6)
	for i: int in 5:
		var along: float = -0.475 + i * 0.022
		var half: float = _skin(along, 0.93, 1.0, 0.03).x
		var y: float = _skin(along, 0.95, 1.0, 0.0).y
		_plank(Vector3(-half, y, along * length), Vector3(half, y, along * length), Vector3(0.0, 0.0, 0.078), Vector3(0.0, 0.011, 0.0), bare, 1.0, 0.5)
	_build_gear()


## Rope, cans and a bailer.
func _build_gear() -> void:
	var cord: Array = [ROPE, Stuff.CORD]
	var coil: PackedVector3Array = []
	for i: int in 120:
		var a: float = i * TAU / 20.0
		var r: float = 0.17 - 0.0002 * i + 0.012 * sin(i * 1.3)
		coil.append(Vector3(cos(a) * r, BOARDS + 0.02 + i / 20 * 0.019 + 0.004 * sin(i * 0.9), -0.315 * length + sin(a) * r * 0.85))
	var line_radii: PackedFloat32Array = []
	line_radii.resize(coil.size())
	line_radii.fill(0.011)
	_bar(coil, line_radii, cord, 6, 0.85)
	# Tied round the stem, hanging loose down to the coil.
	var painter: PackedVector3Array = []
	var from := Vector3(0.0, _skin(-0.47, 1.0, 1.0, 0.0).y + 0.05, -0.485 * length)
	var to := Vector3(0.12, BOARDS + 0.14, -0.33 * length)
	for i: int in 13:
		var t: float = i / 12.0
		painter.append(from.lerp(to, t) + Vector3(0.05 * sin(t * 5.0), -0.10 * sin(t * PI) + (0.0 if t > 0.2 else 0.02), 0.0))
	line_radii.resize(13)
	_bar(painter, line_radii, cord, 6)
	# A fuel can with its hose to the engine.
	var can := Vector3(-0.42, BOARDS, 0.43 * length)
	_moulded(can, [[0.0, 0.10, 0.15, 0.0], [0.02, 0.115, 0.165, 0.0], [0.22, 0.115, 0.165, 0.0], [0.27, 0.10, 0.14, 0.0], [0.285, 0.05, 0.08, 0.0], [0.286, 0.0, 0.0, 0.0]], [RED, Stuff.HARD])
	_bar([can + Vector3(0.0, 0.28, -0.05), can + Vector3(0.0, 0.33, -0.05)], [0.028, 0.028], [BLACK, Stuff.HARD], 10)
	_bar([can + Vector3(0.0, 0.28, 0.07), can + Vector3(0.05, 0.36, 0.10), can + Vector3(0.2, 0.40, 0.25), can + Vector3(0.33, 0.62, 0.42), can + Vector3(0.40, 0.70, 0.52)],
			[0.008, 0.008, 0.008, 0.008, 0.008], [BLACK, Stuff.HARD], 6)
	var pail := Vector3(0.38, BOARDS, 0.21 * length)
	_moulded(pail, [[0.0, 0.0, 0.0, 0.0], [0.001, 0.075, 0.075, 0.0], [0.17, 0.10, 0.10, 0.0], [0.175, 0.106, 0.106, 0.0], [0.172, 0.095, 0.095, 0.0], [0.02, 0.07, 0.07, 0.0], [0.02, 0.0, 0.0, 0.0]], [YELLOW, Stuff.HARD])


func _build_engine() -> void:
	var white: Array = [WHITE, Stuff.HARD]
	var black: Array = [BLACK, Stuff.HARD]
	# The hood, its stripe and the vents behind; the leg; the plate over the screw.
	_moulded(Vector3(0.0, 0.18, 0.16), [[0.0, 0.10, 0.16, 0.0], [0.03, 0.135, 0.205, 0.0], [0.09, 0.145, 0.215, 0.0], [0.095, 0.150, 0.222, 0.0],
			[0.14, 0.152, 0.225, 0.0], [0.17, 0.152, 0.225, 0.0], [0.26, 0.146, 0.215, 0.004], [0.32, 0.128, 0.185, 0.012], [0.355, 0.095, 0.14, 0.02], [0.37, 0.05, 0.08, 0.025], [0.372, 0.0, 0.0, 0.025]],
			white, Vector2(0.138, 0.172))
	_moulded(Vector3(0.0, 0.0, 0.16), [[0.02, 0.05, 0.08, 0.0], [0.04, 0.09, 0.14, 0.0], [0.18, 0.11, 0.17, 0.0], [0.19, 0.0, 0.0, 0.0]], black)
	_moulded(Vector3(0.0, 0.0, 0.18), [[-0.60, 0.028, 0.095, 0.0], [-0.30, 0.036, 0.075, 0.0], [0.0, 0.055, 0.08, 0.0], [0.04, 0.06, 0.09, 0.0]], black)
	_moulded(Vector3(0.0, 0.0, 0.18), [[-0.615, 0.0, 0.0, 0.05], [-0.61, 0.09, 0.17, 0.05], [-0.595, 0.09, 0.17, 0.05], [-0.59, 0.0, 0.0, 0.05]], black)
	_moulded(Vector3(0.0, 0.0, 0.18), [[-1.0, 0.008, 0.05, 0.02], [-0.86, 0.016, 0.085, 0.0], [-0.60, 0.028, 0.095, 0.0]], black)
	_bar([Vector3(0.0, -0.80, 0.0), Vector3(0.0, -0.80, 0.03), Vector3(0.0, -0.80, 0.10), Vector3(0.0, -0.80, 0.26), Vector3(0.0, -0.80, 0.36), Vector3(0.0, -0.80, 0.40)],
			[0.004, 0.032, 0.048, 0.046, 0.034, 0.012], black, 14)
	for blade: int in 3:
		var turn := Basis(Vector3.BACK, blade * TAU / 3.0)
		var middles: Array[Vector3] = []
		var across: Array[Vector3] = []
		var thick: Array[Vector3] = []
		for i: int in 5:
			var out: float = 0.03 + i * 0.025
			var twist := Basis(Vector3.UP, 1.0 - 0.16 * i)
			middles.append(turn * Vector3(0.0, out, 0.34) + Vector3(0.0, -0.80, 0.0))
			across.append(turn * twist * Vector3([0.028, 0.048, 0.058, 0.052, 0.022][i], 0.0, 0.0))
			thick.append(turn * twist * Vector3(0.0, 0.0, 0.004))
		_board(middles, across, thick, white, white, 0.8, 0.8)
	# The clamp over the stern, and the tiller with its grip.
	_plank(Vector3(-0.10, 0.03, -0.02), Vector3(0.10, 0.03, -0.02), Vector3(0.0, 0.0, 0.07), Vector3(0.0, 0.016, 0.0), black)
	for side: float in [-1.0, 1.0]:
		_plank(Vector3(side * 0.085, 0.045, -0.085), Vector3(side * 0.085, -0.16, -0.085), Vector3(0.02, 0.0, 0.0), Vector3(0.0, 0.0, 0.012), black)
		_bar([Vector3(side * 0.085, -0.11, -0.16), Vector3(side * 0.085, -0.11, -0.05)], [0.009, 0.009], white, 8)
		_plank(Vector3(side * 0.085 - 0.035, -0.11, -0.16), Vector3(side * 0.085 + 0.035, -0.11, -0.16), Vector3(0.0, 0.008, 0.0), Vector3(0.0, 0.0, 0.004), white)
	_bar([Vector3(0.0, 0.24, 0.0), Vector3(0.0, 0.26, -0.12), Vector3(0.0, 0.28, -0.44)], [0.028, 0.021, 0.017], black, 10)
	_bar([Vector3(0.0, 0.28, -0.44), Vector3(0.0, 0.281, -0.445), Vector3(0.0, 0.288, -0.56), Vector3(0.0, 0.289, -0.575)], [0.018, 0.022, 0.022, 0.012], black, 12)
	_bar([Vector3(-0.05, 0.36, -0.065), Vector3(0.05, 0.36, -0.065)], [0.012, 0.012], black, 8)


func _build_sail() -> void:
	var bare: Array = [0, Stuff.WOOD]
	var cord: Array = [ROPE, Stuff.CORD]
	var canvas: Array = [CANVAS, Stuff.CLOTH]
	var foot := Vector3(0.0, 0.05, -0.14 * length)
	_bar([foot, foot + Vector3(0.0, 1.5, 0.0), foot + Vector3(0.02, 3.2, 0.0), foot + Vector3(0.03, 4.5, 0.0)], [0.055, 0.052, 0.042, 0.028], bare, 10)
	# A three-cornered sail on a long yard, full of wind.
	var low: Vector3 = foot + Vector3(0.10, 1.05, -1.5)
	var top: Vector3 = foot + Vector3(0.10, 6.0, 1.2)
	var sheet: Vector3 = foot + Vector3(0.9, 0.95, 3.0)
	var rows: int = 16
	var place := func(u: float, v: float) -> Vector3:
		var w: float = 1.0 - u - v
		return low * w + top * u + sheet * v + Vector3.RIGHT * ((u * v + v * w + w * u) * 1.5 + 0.02 * sin(u * 40.0) * (1.0 - v))
	for i: int in rows:
		for k: int in rows - i:
			var s: float = 1.0 / rows
			var trios: Array = [[Vector2(i, k), Vector2(i + 1, k), Vector2(i, k + 1)]]
			if k < rows - i - 1:
				trios.append([Vector2(i + 1, k), Vector2(i + 1, k + 1), Vector2(i, k + 1)])
			_tool.set_smooth_group(22)
			for trio: Array in trios:
				for corner: Vector2 in trio:
					_vertex(place.call(corner.x * s, corner.y * s), Vector2(corner.x * 0.33, corner.y * 0.21), Vector2(0.0, 0.5), canvas, 1.0 if k % 4 else 0.93, 0.3)
	var yard: PackedVector3Array = []
	var yard_radii: PackedFloat32Array = []
	for i: int in 9:
		var t: float = -0.04 + i * 0.135
		yard.append(low.lerp(top, t) + Vector3(-0.03, 0.0, 0.05 * sin(t * PI)))
		yard_radii.append(0.034 - 0.014 * absf(t - 0.45))
	_bar(yard, yard_radii, bare, 8)
	for line: Array in [[foot + Vector3(0.03, 4.4, 0.0), Vector3(0.70, depth, 0.05 * length)], [foot + Vector3(0.03, 4.4, 0.0), Vector3(-0.72, depth, 0.02 * length)],
			[foot + Vector3(0.03, 4.4, 0.0), low.lerp(top, 0.55)], [sheet, Vector3(0.55, depth, 0.42 * length)]]:
		_bar([line[0], (line[0] as Vector3).lerp(line[1], 0.5) + Vector3(0.0, -0.04, 0.0), line[1]], [0.007, 0.007, 0.007], cord, 5)


## Where passengers sit, feet on the boards: two to a bench. The last place is the helm.
func seats() -> Array[Vector3]:
	var result: Array[Vector3] = []
	for along: float in BENCHES:
		for side: float in [-1.0, 1.0]:
			result.append(Vector3(side * 0.24 * beam * Boat._width(along), BOARDS, along * length))
	result.append(Vector3(HELM.x * beam * 0.5, BOARDS, HELM.z * length))
	return result
