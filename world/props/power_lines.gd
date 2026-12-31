class_name PowerLines
extends Node3D
## The power company's lines along the paved streets of a country town: wooden poles with an arm and three wires that
## hang through from each to the next, a transformer on some, and wires from them to the houses. Only where people live
## near by, and across short gaps between. A CountryTown plans them, for it knows what stands where.

const OUT: Dictionary = {&"trunk": 2.8, &"secondary": 1.9, &"tertiary": 1.9} ## m from the edge of the road: behind those who walk, before the trees
const SPAN: float = 42.0 ## m from pole to pole
const LONGEST: float = 72.0 ## m that wires go without one
const HIGH: float = 8.6 ## m
const THICK: float = 0.13 ## m
const ARM: float = 0.8 ## m to either side
const WIDE: float = 0.012 ## m, half a wire
const SAG: float = 0.018 ## of the span
const LIVED: float = 75.0 ## m round a pole in which there are houses
const HOUSES: int = 4 ## so many
const GAP: int = 4 ## poles in a row that may stand without them
const OTHERS: float = 17.0 ## m from the poles of another line
const REACH: float = 27.0 ## m to a house that hangs on a pole
const TRANSFORMER: int = 7 ## one to so many poles
const CELL: float = 160.0 ## m, one mesh of poles and one of wires
const SEEN_TO: float = 420.0 ## m
const WIRES_TO: float = 250.0
const WOOD := Color(0.27, 0.20, 0.145)
const IRON := Color(0.40, 0.42, 0.42)
const WIRE: Shader = preload("res://world/props/power_wire.gdshader")

var poles: PackedVector3Array = [] ## their feet
var _parts: Array = [] # [middle, arrays of the poles, arrays of the wires]


## Plans the lines of a town whose houses, stalls and stages are known. May be done on another core.
static func plan(town: CountryTown, roads: Array) -> PowerLines:
	var made := PowerLines.new()
	var stands: Dictionary = {} # Vector2i -> Array of Vector2, by squares of OTHERS
	var lines: Array = []
	for n: int in roads.size():
		var road: Dictionary = roads[n]
		if not OUT.has(StringName(road["kind"])) or WideRoad.is_wide(road):
			continue
		for line: Array in _along(town, road, n, stands):
			lines.append(line)
	made._make(town, lines)
	return made


## The poles beside one road, as runs of [foot, across the road], and noted in `stands` for the lines that follow.
static func _along(town: CountryTown, road: Dictionary, number: int, stands: Dictionary) -> Array:
	var points: PackedVector2Array = RoadMarkings._even(RoadNet.centre_line(road["points"]), 2.0)
	var kind := StringName(road["kind"])
	var out: float = float(RoadsidePlaces.ROAD_HALF[kind]) + float(OUT[kind])
	# On the left where only one way goes: the other one is on the right.
	var side: float = -1.0 if road.get("one", false) or posmod(hash(Vector2i((points[0] * 10.0).round())) + number, 2) == 0 else 1.0
	var every: int = roundi(SPAN / 2.0)
	var mine: Array = [] # of [foot, across], or null where none can stand
	for n: int in range(every / 4, points.size() - 1, every):
		var found: Variant = null
		for shift: int in [0, 2, -2, 4, -4, 7, -7]:
			var i: int = clampi(n + shift, 1, points.size() - 2)
			var way: Vector2 = (points[i + 1] - points[i - 1]).normalized()
			var across: Vector2 = Vector2(-way.y, way.x) * side
			var at: Vector2 = points[i] + across * out
			if town.is_free(at, 0.5) and not _near_others(at, stands):
				found = [at, across, town.houses_near(at, LIVED).size() >= HOUSES]
				break
		mine.append(found)
	# Lived beside, or between two that are.
	var runs: Array = []
	var run: Array = []
	var waiting: Array = []
	for one: Variant in mine:
		var broken: bool = one == null
		if not broken and one[2]:
			if not run.is_empty():
				run.append_array(waiting)
			run.append(one)
			waiting = []
		elif not broken:
			waiting.append(one)
		if run.size() > 0 and waiting.size() > GAP:
			runs.append(run)
			run = []
			waiting = []
	if not run.is_empty():
		runs.append(run)
	runs = runs.filter(func(some: Array) -> bool: return some.size() > 2)
	for some: Array in runs:
		for pole: Array in some:
			(stands.get_or_add(Vector2i(((pole[0] as Vector2) / OTHERS).floor()), []) as Array).append(pole[0])
	return runs


static func _near_others(at: Vector2, stands: Dictionary) -> bool:
	var home := Vector2i((at / OTHERS).floor())
	for x: int in range(-1, 2):
		for z: int in range(-1, 2):
			for other: Vector2 in stands.get(home + Vector2i(x, z), []):
				if other.distance_squared_to(at) < OTHERS * OTHERS:
					return true
	return false


func _make(town: CountryTown, lines: Array) -> void:
	var cells: Dictionary = {} # Vector2i -> [solid, wires, is there a pole, is there a wire]
	for line: Array in lines:
		var last: Array = []
		for pole: Array in line:
			var at: Vector2 = pole[0]
			var across: Vector2 = pole[1]
			var foot := Vector3(at.x, town.ground_at(at), at.y)
			var arm := Vector3(across.x, 0.0, across.y)
			var cell := Vector2i((at / CELL).floor())
			if not cells.has(cell):
				var tools: Array = [SurfaceTool.new(), SurfaceTool.new()]
				for tool: SurfaceTool in tools:
					tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				cells[cell] = tools + [false]
			var home := Vector3((cell.x + 0.5) * CELL, 0.0, (cell.y + 0.5) * CELL)
			var tools: Array = cells[cell]
			_pole(tools[0], foot - home, arm, posmod(hash(Vector2i((at * 10.0).round())), TRANSFORMER) == 0)
			poles.append(foot)
			if not last.is_empty() and (last[0] as Vector3).distance_to(foot) < LONGEST:
				var before: Vector3 = last[1]
				if before.dot(arm) < 0.0:
					before = -before
				for n: int in 3:
					var up: Vector3 = Vector3.UP * (HIGH - 0.13)
					wire(tools[1], last[0] + before * (n - 1) * ARM + up - home, foot + arm * (n - 1) * ARM + up - home, last[0].distance_to(foot) * SAG, WIDE, 8)
				tools[2] = true
			last = [foot, arm]
			for house: RegionHouses.House in town.houses_near(at, REACH):
				var rel: Vector2 = at - house.at
				var eaves: Vector2 = house.at + house.along * clampf(rel.dot(house.along), -house.long * 0.42, house.long * 0.42) \
						+ house.out * clampf(rel.dot(house.out), -house.deep * 0.5, house.deep * 0.5)
				var high: float = minf(house.roof() - 0.35, foot.y + HIGH - 1.0)
				wire(tools[1], foot + Vector3.UP * (HIGH - 0.9) - home, Vector3(eaves.x, high, eaves.y) - home, at.distance_to(eaves) * SAG, WIDE, 5)
				tools[2] = true
	for cell: Vector2i in cells:
		var tools: Array = cells[cell]
		_parts.append([Vector3((cell.x + 0.5) * CELL, 0.0, (cell.y + 0.5) * CELL), (tools[0] as SurfaceTool).commit_to_arrays(),
				(tools[1] as SurfaceTool).commit_to_arrays() if tools[2] else []])


static func _pole(tool: SurfaceTool, foot: Vector3, arm: Vector3, transformer: bool) -> void:
	var turned := Basis(arm, Vector3.UP, arm.cross(Vector3.UP))
	ParkMesh.post(tool, foot + Vector3.DOWN * 0.3, HIGH + 0.3, THICK, THICK * 0.72, 6, WOOD)
	ParkMesh.box(tool, foot + Vector3.UP * (HIGH - 0.35), Vector3(ARM * 2.0 + 0.2, 0.11, 0.09), WOOD.darkened(0.2), turned)
	for n: int in 3:
		ParkMesh.box(tool, foot + arm * (n - 1) * ARM + Vector3.UP * (HIGH - 0.21 + (0.08 if n == 1 else 0.0)), Vector3(0.08, 0.16, 0.08), Color(0.36, 0.20, 0.15), turned)
	if transformer:
		var at: Vector3 = foot + Vector3.UP * (HIGH - 2.6) + turned.z * 0.42
		ParkMesh.box(tool, at, Vector3(0.75, 0.95, 0.5), IRON, turned)
		ParkMesh.box(tool, at + Vector3.UP * 0.52, Vector3(0.85, 0.08, 0.6), IRON.darkened(0.25), turned)
		for n: int in 3:
			ParkMesh.box(tool, at + arm * (n - 1) * 0.24 + Vector3.UP * 0.68, Vector3(0.07, 0.24, 0.07), Color(0.36, 0.20, 0.15), turned)


## A wire that hangs through by `slack`: one band, which the shader turns to the camera.
static func wire(tool: SurfaceTool, a: Vector3, b: Vector3, slack: float, half_wide: float, pieces: int) -> void:
	var drop: float = slack * 4.0
	var points: PackedVector3Array = []
	for n: int in pieces + 1:
		var t: float = float(n) / pieces
		points.append(a.lerp(b, t) + Vector3.DOWN * drop * t * (1.0 - t))
	for n: int in pieces:
		for corner: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1)]:
			var i: int = n + corner.x
			tool.set_normal((points[mini(i + 1, pieces)] - points[maxi(i - 1, 0)]).normalized())
			tool.set_uv(Vector2(corner.y, half_wide))
			tool.add_vertex(points[i])


static func wire_material(seen_to: float) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = WIRE
	made.set_shader_parameter(&"seen_to", seen_to)
	return made


func _ready() -> void:
	var body := StaticBody3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = THICK
	shape.height = HIGH
	for foot: Vector3 in poles:
		var holder: int = body.create_shape_owner(body)
		body.shape_owner_set_transform(holder, Transform3D(Basis.IDENTITY, foot + Vector3.UP * HIGH * 0.5))
		body.shape_owner_add_shape(holder, shape)
	add_child(body)
	if DisplayServer.get_name() == "headless":
		return
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.vertex_color_is_srgb = true
	wood.roughness = 0.95
	var black: ShaderMaterial = wire_material(WIRES_TO)
	for part: Array in _parts:
		for which: int in 2:
			if (part[which + 1] as Array).is_empty():
				continue
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part[which + 1])
			var shown := MeshInstance3D.new()
			shown.mesh = mesh
			shown.position = part[0]
			shown.material_override = black if which == 1 else wood
			shown.visibility_range_end = (WIRES_TO if which == 1 else SEEN_TO) + CELL * 0.71
			if which == 1:
				shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(shown)
	_parts.clear()
