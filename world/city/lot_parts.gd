class_name LotParts
extends RefCounted
## The shapes of one piece of a town's open plots (see TownLots), worked out on a thread of its own. That
## thread must not ask the servers for anything: whoever leaves the town waits for it, and they would
## wait for each other for ever.

const HIGH: float = 8.2 ## m, of a pole
const FACES: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
const EARTH := Color(0.27, 0.16, 0.10)
const CONCRETE := Color(0.52, 0.50, 0.47)
const STONE := Color(0.56, 0.50, 0.42)
const TIMBER := Color(0.42, 0.30, 0.19)
const STEEL := Color(0.30, 0.18, 0.13)
const CLOTHS: Array[Color] = [Color(0.72, 0.10, 0.12), Color(0.90, 0.88, 0.82), Color(0.10, 0.22, 0.52), Color(0.93, 0.70, 0.12), Color(0.12, 0.42, 0.24), Color(0.62, 0.30, 0.55)]

var solid: Array ## of a mesh's surface, empty where there is nothing; so are the next three
var soft: Array
var iron: Array
var wires: Array
var faces: PackedVector3Array ## to bump into
var crops: Array = [[] as Array[Transform3D], [] as Array[Transform3D]] ## of maize, of greens
var _map: CityMap
var _solid := SurfaceTool.new()
var _soft := SurfaceTool.new()
var _iron := SurfaceTool.new()
var _wires := SurfaceTool.new()
var _used: Dictionary = {} # SurfaceTool -> true
var _random := RandomNumberGenerator.new()


func _init(map: CityMap) -> void:
	_map = map


func make(plots: Array, poles: Array) -> void:
	for tool: SurfaceTool in [_solid, _soft, _iron, _wires]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plot: Dictionary in plots:
		_random.seed = int(plot["seed"])
		match plot["kind"]:
			TownLots.Kind.GARDEN:
				_garden(plot)
			TownLots.Kind.UNFINISHED:
				_unfinished(plot)
			TownLots.Kind.KIOSKS:
				_kiosks(plot)
			TownLots.Kind.HEAPS:
				_heaps(plot)
			TownLots.Kind.WASHING:
				_washing(plot)
			TownLots.Kind.SEATS:
				_seats(plot)
			TownLots.Kind.BED:
				_bed(plot)
	for pole: Dictionary in poles:
		_pole(pole)
	if _used.has(_iron):
		_iron.generate_tangents()
	solid = _made(_solid)
	soft = _made(_soft)
	iron = _made(_iron)
	wires = _made(_wires)
	for part: Array in [solid, iron]:
		if not part.is_empty():
			faces.append_array(part[Mesh.ARRAY_VERTEX])


func _made(tool: SurfaceTool) -> Array:
	return tool.commit_to_arrays() if _used.has(tool) else []


func _pole(pole: Dictionary) -> void:
	var foot: Vector3 = pole["foot"]
	var arm: Vector3 = pole["arm"]
	var turned := Basis(Vector3.UP, atan2(-arm.z, arm.x))
	var wood := Color(0.25, 0.18, 0.13)
	_box(foot + Vector3.UP * (HIGH * 0.5 - 0.2), Vector3(0.19, HIGH + 0.4, 0.19), turned, wood)
	_box(foot + Vector3.UP * (HIGH - 0.35), Vector3(1.7, 0.10, 0.09), turned, wood, false, false)
	for n: int in 3:
		_box(foot + arm * (n - 1) * 0.75 + Vector3.UP * (HIGH - 0.23), Vector3(0.07, 0.15, 0.07), turned, Color(0.35, 0.22, 0.17), false, false)
		if pole.has("last"):
			_wire(pole["last"] + pole["last_arm"] * (n - 1) * 0.75 + Vector3.UP * (HIGH - 0.15), foot + arm * (n - 1) * 0.75 + Vector3.UP * (HIGH - 0.15), 0.55, 0.022)


## A place in a plot: metres along the street, away from it, and up from the ground there.
func _spot(plot: Dictionary, x: float, z: float, up: float = 0.0) -> Vector3:
	var flat: Vector2 = plot["at"] + (plot["way"] as Vector2) * x + (plot["out"] as Vector2) * z
	return Vector3(flat.x, _map.ground_at(flat) + up, flat.y)


static func _turned(plot: Dictionary, more: float = 0.0) -> Basis:
	var way: Vector2 = plot["way"]
	return Basis(Vector3.UP, atan2(-way.y, way.x) + more)


## A box, its colour a little lighter or darker than the last one's. Whoever walks goes through what is
## not solid.
func _box(at: Vector3, size: Vector3, turned: Basis, colour: Color, iron: bool = false, solid: bool = true) -> void:
	var tool: SurfaceTool = _iron if iron else _solid if solid else _soft
	_used[tool] = true
	var shade: float = _random.randf_range(0.90, 1.08)
	tool.set_color(Color(colour.r * shade, colour.g * shade, colour.b * shade))
	for face: Vector3 in FACES:
		var u: Vector3 = Vector3.UP if absf(face.y) < 0.5 else Vector3.BACK
		var v: Vector3 = face.cross(u)
		var middle: Vector3 = face * size * 0.5
		var long: float = absf((v * size).x + (v * size).z)
		tool.set_normal(turned * face)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			tool.set_uv(Vector2(corner.y * 0.5 * long / 0.6, 0.5 - corner.x * 0.5))
			tool.add_vertex(at + turned * (middle + u * size * 0.5 * corner.x + v * size * 0.5 * corner.y))


## Rows of maize or of greens on ridges of dark earth, sticks and wire round them.
func _garden(plot: Dictionary) -> void:
	var wide: float = plot["wide"]
	var deep: float = plot["deep"]
	var maize: bool = _random.randf() < 0.6
	var rows: int = int(wide / 0.95)
	var turned: Basis = _turned(plot)
	for row: int in rows:
		var x: float = (row - (rows - 1) * 0.5) * 0.95
		for part: int in 3:
			_box(_spot(plot, x, (part - 1.0) * deep * 0.31, 0.01), Vector3(0.50, 0.16, deep * 0.32), turned, EARTH, false, false)
		for n: int in int(deep * 0.9 / 0.62):
			if _random.randf() < 0.07:
				continue
			var at: Vector3 = _spot(plot, x + _random.randf_range(-0.07, 0.07), (n + 0.5) * 0.62 - deep * 0.45, 0.06)
			var size: float = _random.randf_range(0.78, 1.12)
			(crops[0 if maize else 1] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size), at))
	for side: float in [-0.5, 0.5]:
		for n: int in 6:
			_box(_spot(plot, side * wide, (n / 5.0 - 0.5) * deep, 0.55), Vector3(0.06, 1.3, 0.06), turned, TIMBER)
			_box(_spot(plot, (n / 5.0 - 0.5) * wide, side * deep, 0.55), Vector3(0.06, 1.3, 0.06), turned, TIMBER)


## The ground floor stands, the bars for the next one stick out of the slab.
func _unfinished(plot: Dictionary) -> void:
	var wide: float = minf(float(plot["wide"]) - 3.0, 12.0)
	var deep: float = 8.0
	var turned: Basis = _turned(plot)
	var base: float = -INF
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			base = maxf(base, _spot(plot, x * wide, z * deep).y)
	var level := func(x: float, z: float, up: float) -> Vector3:
		var at: Vector3 = _spot(plot, x, z)
		return Vector3(at.x, base + up, at.z)
	_box(level.call(0.0, 0.0, -0.35), Vector3(wide + 0.3, 1.1, deep + 0.3), turned, STONE)
	var floors: int = 1 + int(_random.randf() < 0.45)
	var columns: int = 4
	for storey: int in floors:
		var foot: float = 0.2 + storey * 3.0
		for c: int in columns:
			for r: int in 3:
				_box(level.call((c / 3.0 - 0.5) * (wide - 0.3), (r * 0.5 - 0.5) * (deep - 0.3), foot + 1.4), Vector3(0.28, 2.8, 0.28), turned, CONCRETE)
		_box(level.call(0.0, 0.0, foot + 2.9), Vector3(wide + 0.5, 0.2, deep + 0.5), turned, CONCRETE)
		for c: int in columns - 1:
			# Some of the walls are up already, to different heights.
			for back: float in [-0.5, 0.5]:
				var courses: int = _random.randi_range(0, 9) if storey == floors - 1 else 9
				for course: int in courses:
					_box(level.call(((c + 0.5) / 3.0 - 0.5) * (wide - 0.3), back * (deep - 0.3), foot + (course + 0.5) * 0.31), Vector3((wide - 0.3) / 3.0 - 0.28, 0.295, 0.2 - 0.02 * (course % 2)), turned, STONE)
	for c: int in columns:
		for r: int in 3:
			for bar: int in 4:
				var off := Vector2(bar % 2 - 0.5, bar / 2 - 0.5) * 0.16
				_box(level.call((c / 3.0 - 0.5) * (wide - 0.3) + off.x, (r * 0.5 - 0.5) * (deep - 0.3) + off.y, floors * 3.0 + 0.2 + 0.42), Vector3(0.022, _random.randf_range(0.8, 1.05), 0.022), turned, STEEL, false, false)
	# Props under the slab, and poles for the scaffold.
	for n: int in 5:
		_box(level.call((n / 4.0 - 0.5) * wide, -deep * 0.5 - 0.8, floors * 1.5 + 0.2), Vector3(0.07, floors * 3.0 + 1.0, 0.07), turned, TIMBER)
	for storey: int in floors:
		_box(level.call(0.0, -deep * 0.5 - 0.8, storey * 3.0 + 2.1), Vector3(wide + 0.6, 0.06, 0.07), turned, TIMBER)
	_stack(plot, wide * 0.5 - 1.2, -float(plot["deep"]) * 0.5 + 1.0)


## Building stones, set one on the other.
func _stack(plot: Dictionary, x: float, z: float) -> void:
	var turned: Basis = _turned(plot, _random.randf_range(-0.2, 0.2))
	var foot: Vector3 = _spot(plot, x, z)
	for layer: int in 4:
		for n: int in 5 - layer:
			_box(foot + turned * Vector3((n - (4 - layer) * 0.5) * 0.43, 0.10 + layer * 0.2, 0.0), Vector3(0.40, 0.19, 0.95), turned, STONE)


## A heap with a round top: rings that get smaller.
func _heap(at: Vector3, wide: float, high: float, colour: Color) -> void:
	var tool: SurfaceTool = _solid
	_used[tool] = true
	tool.set_color(colour)
	var turn: float = _random.randf() * TAU
	var ring := func(level: int, n: int) -> Vector3:
		var t: float = level / 4.0
		var angle: float = TAU * n / 12.0 + turn
		# Steep, as it was tipped, with a foot that runs out and here and there a shovel's bite.
		var rough: float = 0.16 * sin(angle * 3.0 + level) + 0.09 * sin(angle * 5.0 + level * 2.3 + turn)
		var reach: float = wide * 0.5 * pow(1.0 - t, 1.25) * (1.0 + rough)
		return at + Vector3(cos(angle) * reach + t * 0.22, high * t * (1.0 + rough * 0.4 * (1.0 - t)) - 0.08, sin(angle) * reach)
	for level: int in 4:
		for n: int in 12:
			var a: Vector3 = ring.call(level, n)
			var b: Vector3 = ring.call(level, n + 1)
			var c: Vector3 = ring.call(level + 1, n + 1)
			var d: Vector3 = ring.call(level + 1, n)
			for corner: Vector3 in [a, b, c, a, c, d]:
				tool.set_normal(((corner - at) * Vector3(1.0, 0.4, 1.0) + Vector3.UP * wide * 0.28).normalized())
				tool.set_uv(Vector2.ZERO)
				tool.add_vertex(corner)


func _heaps(plot: Dictionary) -> void:
	var sands: Array[Color] = [Color(0.66, 0.54, 0.37), Color(0.44, 0.43, 0.42), Color(0.48, 0.27, 0.16)]
	for n: int in 3:
		_heap(_spot(plot, (n - 1) * 4.2 + _random.randf_range(-0.6, 0.6), _random.randf_range(-2.5, 2.5)), _random.randf_range(2.6, 3.8), _random.randf_range(0.8, 1.35), sands[n])
	_stack(plot, -3.0, 4.6)
	_stack(plot, 0.2, 4.8)
	for n: int in 6:
		_box(_spot(plot, 3.6 + (n % 3) * 0.24, 4.4, 0.08 + (n / 3) * 0.1), Vector3(0.2, 0.05, 3.6), _turned(plot, _random.randf_range(-0.06, 0.06)), TIMBER)


## Two to four little shops of iron sheets, a hatch propped open over a counter.
func _kiosks(plot: Dictionary) -> void:
	var many: int = clampi(int(float(plot["wide"]) / 4.4), 2, 4)
	for n: int in many:
		var x: float = (n - (many - 1) * 0.5) * 4.1
		var z: float = -float(plot["deep"]) * 0.5 + 2.2
		var wide: float = _random.randf_range(2.3, 3.0)
		var deep: float = 2.2
		var high: float = _random.randf_range(2.1, 2.4)
		var turned: Basis = _turned(plot)
		var out3 := Vector3(plot["out"].x, 0.0, plot["out"].y)
		var foot: Vector3 = _spot(plot, x, z)
		var colour: Color = CityMap.SHEETS[_random.randi() % CityMap.SHEETS.size()]
		var right: Vector3 = turned * Vector3.RIGHT
		_box(foot + out3 * deep * 0.5 + Vector3.UP * high * 0.5, Vector3(wide, high, 0.05), turned, colour, true)
		for side: float in [-0.5, 0.5]:
			_box(foot + right * side * wide + Vector3.UP * high * 0.5, Vector3(0.05, high, deep), turned, colour, true)
		_box(foot - out3 * deep * 0.5 + Vector3.UP * 0.5, Vector3(wide, 1.0, 0.05), turned, colour, true)
		_box(foot - out3 * deep * 0.5 + Vector3.UP * (high - 0.13), Vector3(wide, 0.26, 0.05), turned, colour, true)
		_box(foot - out3 * (deep * 0.5 + 0.12) + Vector3.UP * 1.02, Vector3(wide, 0.05, 0.5), turned, TIMBER)
		# Shelves with goods behind the counter.
		for shelf: int in 2:
			_box(foot + out3 * (deep * 0.5 - 0.2) + Vector3.UP * (1.15 + shelf * 0.45), Vector3(wide - 0.1, 0.03, 0.3), turned, TIMBER)
			for g: int in 7:
				_box(foot + out3 * (deep * 0.5 - 0.22) + right * (g - 3) * wide * 0.125 + Vector3.UP * (1.29 + shelf * 0.45), Vector3(0.17, _random.randf_range(0.14, 0.27), 0.14), turned, CLOTHS[_random.randi() % CLOTHS.size()])
		# The hatch, and the roof, which leans to the back.
		var tilt: float = 0.35
		_box(foot - out3 * (deep * 0.5 + 0.48) + Vector3.UP * (high - 0.05), Vector3(wide, 0.04, 1.0), turned * Basis(Vector3.RIGHT, tilt * (1.0 if (turned * Vector3.BACK).dot(out3) > 0.0 else -1.0) * -1.0), colour.darkened(0.12), true)
		_box(foot + Vector3.UP * (high + 0.06), Vector3(wide + 0.3, 0.05, deep + 0.3), turned, Color(0.45, 0.42, 0.40), true)


func _washing(plot: Dictionary) -> void:
	var turned: Basis = _turned(plot)
	for line: int in 2:
		var z: float = -1.5 + line * 3.4
		var half: float = float(plot["wide"]) * 0.36
		for side: float in [-1.0, 1.0]:
			_box(_spot(plot, side * half, z, 0.95), Vector3(0.08, 2.1, 0.08), turned, TIMBER)
		var a: Vector3 = _spot(plot, -half, z, 1.9)
		var b: Vector3 = _spot(plot, half, z, 1.9)
		_wire(a, b, 0.10, 0.012)
		var x: float = 0.06
		while x < 0.92:
			var wide: float = _random.randf_range(0.45, 1.1)
			var high: float = _random.randf_range(0.5, 1.05)
			var part: float = x + wide * 0.5 / (half * 2.0)
			var at: Vector3 = a.lerp(b, part) + Vector3.DOWN * (high * 0.5 + 0.40 * part * (1.0 - part))
			var colour: Color = CLOTHS[_random.randi() % CLOTHS.size()]
			var right: Vector3 = turned * Vector3.RIGHT
			var sort: int = _random.randi() % 3
			if sort == 0: # a shirt
				_box(at + Vector3.UP * high * 0.12, Vector3(wide * 0.62, high * 0.76, 0.03), turned, colour, false, false)
				for side: float in [-1.0, 1.0]:
					_box(at + right * side * wide * 0.36 + Vector3.UP * high * 0.30, Vector3(wide * 0.24, high * 0.28, 0.03), turned * Basis(Vector3.BACK, side * 0.6), colour, false, false)
			elif sort == 1: # trousers
				_box(at + Vector3.UP * high * 0.41, Vector3(wide * 0.5, high * 0.18, 0.04), turned, colour, false, false)
				for side: float in [-1.0, 1.0]:
					_box(at + right * side * wide * 0.14 + Vector3.DOWN * high * 0.09, Vector3(wide * 0.21, high * 0.82, 0.035), turned * Basis(Vector3.BACK, side * 0.05), colour, false, false)
			else: # a cloth
				_box(at, Vector3(wide, high, 0.02), turned, colour, false, false)
			x += (wide + _random.randf_range(0.08, 0.4)) / (half * 2.0)


## Where what grows in a city's plot stands: metres along the street and away from it. Trees at 0 away, else bushes.
static func trees_of(kind: TownLots.Kind, wide: float) -> PackedVector2Array:
	if kind == TownLots.Kind.SEATS:
		return PackedVector2Array([Vector2(-wide * 0.27, 0.0), Vector2(wide * 0.27, 0.0)])
	if kind == TownLots.Kind.BED:
		return PackedVector2Array([Vector2(0.0, 0.0), Vector2(-wide * 0.3, 0.2), Vector2(wide * 0.3, -0.2), Vector2(-wide * 0.16, -0.25), Vector2(wide * 0.17, 0.25)])
	return PackedVector2Array()


## A box of earth with a wall round it, level on top. Its walls reach down to the lowest ground there.
func _planter(plot: Dictionary, x: float, wide: float, deep: float, high: float, wall: Color) -> void:
	var turned: Basis = _turned(plot)
	var middle: Vector3 = _spot(plot, x, 0.0)
	var low: float = middle.y
	var top: float = middle.y
	for side: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
		var ground: float = _spot(plot, x + side.x * wide, side.y * deep).y
		low = minf(low, ground)
		top = maxf(top, ground)
	top += high
	var tall: float = top - low + 0.1
	middle.y = top - tall * 0.5
	var right: Vector3 = turned * Vector3.RIGHT
	var back: Vector3 = turned * Vector3.BACK
	for side: float in [-0.5, 0.5]:
		_box(middle + back * side * (deep - 0.2), Vector3(wide, tall, 0.2), turned, wall)
		_box(middle + right * side * (wide - 0.2), Vector3(0.2, tall, deep - 0.4), turned, wall)
	_box(middle + Vector3.DOWN * 0.06, Vector3(wide - 0.4, tall, deep - 0.4), turned, EARTH)


## Two trees in planters, benches round them that look to each other, and a bin.
func _seats(plot: Dictionary) -> void:
	var wide: float = plot["wide"]
	var wall: Color = [CONCRETE, STONE, Color(0.50, 0.27, 0.20)][_random.randi() % 3]
	for tree: Vector2 in trees_of(TownLots.Kind.SEATS, wide):
		_planter(plot, tree.x, 1.7, 1.7, 0.42, wall)
		for side: float in [-1.0, 1.0]:
			if _random.randf() < 0.85:
				_bench(plot, tree.x, side * 2.7, side)
	var bin: Vector3 = _spot(plot, _random.randf_range(-0.5, 0.5), 2.6)
	var turned: Basis = _turned(plot)
	_box(bin + Vector3.UP * 0.45, Vector3(0.42, 0.8, 0.42), turned, Color(0.10, 0.28, 0.17))
	_box(bin + Vector3.UP * 0.88, Vector3(0.48, 0.07, 0.48), turned, Color(0.08, 0.10, 0.09))


## A bench of slats on two feet of concrete; `side` is where its back is, away from the trees.
func _bench(plot: Dictionary, x: float, z: float, side: float) -> void:
	var turned: Basis = _turned(plot)
	var out := Vector3(plot["out"].x, 0.0, plot["out"].y)
	var right: Vector3 = turned * Vector3.RIGHT
	var foot: Vector3 = _spot(plot, x, z)
	for end: float in [-0.65, 0.65]:
		foot.y = maxf(foot.y, _spot(plot, x + end, z).y)
	for end: float in [-0.65, 0.65]:
		_box(foot + right * end + Vector3.UP * 0.12, Vector3(0.12, 0.6, 0.42), turned, CONCRETE)
		_box(foot + right * end + out * side * 0.22 + Vector3.UP * 0.62, Vector3(0.06, 0.5, 0.06), turned, CONCRETE)
	for slat: int in 3:
		_box(foot + out * (slat - 1) * 0.15 + Vector3.UP * 0.445, Vector3(1.75, 0.04, 0.12), turned, TIMBER)
	for slat: int in 2:
		_box(foot + out * side * 0.18 + Vector3.UP * (0.64 + slat * 0.17), Vector3(1.75, 0.12, 0.035), turned, TIMBER)


## A long raised bed with bushes round one tree, its wall low enough to sit on.
func _bed(plot: Dictionary) -> void:
	_planter(plot, 0.0, float(plot["wide"]) * 0.82, 2.4, 0.45, [CONCRETE, STONE, Color(0.50, 0.27, 0.20)][_random.randi() % 3])


## A wire that hangs through by `slack`, as two bands that cross.
func _wire(a: Vector3, b: Vector3, slack: float, thick: float) -> void:
	var tool: SurfaceTool = _wires
	_used[tool] = true
	var side: Vector3 = (b - a).cross(Vector3.UP).normalized()
	var before: Vector3 = a
	for n: int in range(1, 7):
		var t: float = n / 6.0
		var here: Vector3 = a.lerp(b, t) + Vector3.DOWN * slack * 4.0 * t * (1.0 - t)
		for off: Vector3 in [Vector3.UP * thick * 0.5, side * thick * 0.5]:
			for corner: Vector3 in [before - off, before + off, here + off, before - off, here + off, here - off]:
				tool.add_vertex(corner)
		before = here


## A stalk of maize with leaves that bend over, or a low plant of greens.
static func crop(maize: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color(0.10, 0.23, 0.05) if maize else Color(0.07, 0.22, 0.09)
	var light := Color(0.32, 0.45, 0.12) if maize else Color(0.17, 0.37, 0.16)
	if maize:
		for turn: int in 2:
			var side: Vector3 = Vector3(cos(turn * PI * 0.5), 0.0, sin(turn * PI * 0.5)) * 0.014
			for corner: Array in [[-1, 0.0], [1, 0.0], [1, 1.75], [-1, 0.0], [1, 1.75], [-1, 1.75]]:
				tool.set_color(light)
				tool.set_normal(Vector3.UP)
				tool.add_vertex(side * float(corner[0]) + Vector3.UP * float(corner[1]))
	for n: int in 8:
		var angle: float = n * (PI + 0.35) if maize else n * 2.4
		var ahead := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-ahead.z, 0.0, ahead.x)
		var foot: float = 0.25 + n * 0.19 if maize else 0.05 + n * 0.02
		var long: float = 0.62 if maize else 0.34
		var wide: float = 0.045 if maize else 0.12
		var before: Array[Vector3] = []
		for part: int in 5:
			var t: float = part / 4.0
			var middle: Vector3 = Vector3.UP * (foot + long * (1.05 * t - 1.15 * t * t)) + ahead * long * t * 0.85
			var half: float = wide * sin(PI * clampf(t * 0.86 + 0.10, 0.0, 1.0))
			var now: Array[Vector3] = [middle - side * half, middle + side * half]
			if part > 0:
				var up: Vector3 = (now[0] - before[0]).cross(side).normalized()
				tool.set_normal(up if up.y > 0.0 else -up)
				for corner: Array in [[before[0], t], [before[1], t], [now[1], t], [before[0], t], [now[1], t], [now[0], t]]:
					tool.set_color(dark.lerp(light, float(corner[1])))
					tool.add_vertex(corner[0])
			before = now
	return tool.commit()
