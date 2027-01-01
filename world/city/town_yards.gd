class_name TownYards
extends Node3D

## What stands round the houses of a town: trees, bananas, hedges, fences with a gate, and the
## verandas and painted boards of the shops. Everything follows from the map and the houses' own
## numbers, so a town is the same every time.

const CELL: float = 16.0
const YARD_KINDS: Array[String] = ["house", "public", "office"]
const SHADE: Array[StringName] = [&"tree_round_a", &"tree_round_b", &"grevillea", &"jacaranda", &"eucalyptus_b", &"bougainvillea", &"mast_tree", &"nandi_flame", &"terminalia"]
const OPEN: Array[StringName] = [&"acacia_b", &"tree_round_b", &"bush_croton", &"tree_lone", &"bush_searsia", &"acacia_c", &"euphorbia_a", &"grevillea"]
const OPEN_STEP: float = 26.0 ## m between the places where a tree may stand on open ground
const LANDING_CLEAR: float = 38.0 ## m round the landing where nothing is put
const HIGH: float = 1.9 ## m, of a fence
const MARKET: int = 7 ## stalls at a landing
const STALL_LUCK: float = 0.32 ## that a stall wants to stand at one place of a shop front
const INLAND: Array[StringName] = [&"jacaranda", &"grevillea", &"eucalyptus_b", &"acacia_b", &"acacia_c", &"euphorbia_a"] ## palms stand for these by the sea
const TRACK: float = 1.8 ## m a train needs on either side of the middle of its track
const GATE: float = 1.6 ## m, half of it
const BOARDS: String = "res://assets/signs/shop_signs.png"

var plants: PlantField
var stalls: Array[Transform3D] = []
var stall_stones: Array[Transform3D] = [] ## under the downhill legs
var posts: Array[Dictionary] = [] ## places for people, see TownLife
var door_steps: Dictionary = {} ## house index -> number of built steps
var _fronts: Array[Array] = [] # of shops: a, b, out, reach, floor, house
var _trunks: Dictionary = {} # Vector2i -> PackedVector2Array
var _map: CityMap
var _houses: Array = []
var _rings: Array[PackedVector2Array] = []
var _boxes: Array[Rect2] = []
var _half: float = 0.0
var _tracks: Dictionary = {} # see ParkMesh.sort_lines()
var _landing := Vector2(INF, INF)
var _cells: Dictionary = {} # Vector2i -> PackedInt32Array of houses
var _yards: Dictionary = {} # Vector2i -> Array of PackedVector2Array
var _trees: Dictionary = {} # kind -> Array[Transform3D]
var _random := RandomNumberGenerator.new()
var _keep: RefCounted # keep_clear.gd
var _fences: Array[PackedVector2Array] = []


func setup(map: CityMap) -> void:
	_map = map
	_keep = map.keep_clear()
	_houses = map.buildings()
	_half = map.extent().x * 0.5
	_tracks = ParkMesh.sort_lines(map.rails(), TRACK + 3.0)
	if Landings.ALL.has(map.id):
		_landing = Vector2(Landings.ALL[map.id]["stand"].x, Landings.ALL[map.id]["stand"].z)
	for index: int in _houses.size():
		var ring: PackedVector2Array = []
		for corner: Array in _houses[index]["shape"]:
			ring.append(Vector2(corner[0], corner[1]))
		_rings.append(ring)
		var box := Rect2(ring[0], Vector2.ZERO)
		for corner: Vector2 in ring:
			box = box.expand(corner)
		_boxes.append(box)
		for cell: Vector2i in _cells_of(ring, 3.0):
			if not _cells.has(cell):
				_cells[cell] = PackedInt32Array()
			_cells[cell].append(index)
	var sheets := SurfaceTool.new()
	var stone := SurfaceTool.new()
	var boards := SurfaceTool.new()
	for tool: SurfaceTool in [sheets, stone, boards]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var named: Dictionary = TownServices.houses(map)
	var modelled: Dictionary = map.landmark_buildings()
	for index: int in _houses.size():
		_random.seed = int(_houses[index]["seed"]) * 7919 + index
		var kind: String = _houses[index]["kind"]
		if named.has(index) and kind not in YARD_KINDS:
			continue # a hospital or a bank is no market shop
		if map.is_tower(index) or map.is_old(index) or modelled.has(index):
			continue
		if kind == "shops" or kind == "kiosk":
			_shop(sheets, stone, boards, index)
		elif kind in YARD_KINDS:
			_yard(sheets, stone, index)
	_keep.set_fronts(_fronts, door_steps)
	for front: Array in _fronts:
		_trade(front)
	_show_stones()
	var lots := TownLots.new()
	lots.setup(_map, self)
	add_child(lots)
	_open_ground()
	_keep.settle(_trees, _fences, stalls)
	plants = PlantField.new()
	plants.name = "Plants"
	add_child(plants)
	for kind: StringName in _trees:
		var list: Array[Transform3D] = []
		list.assign(_trees[kind])
		plants.set_instances(kind, list)
	var iron := CityMap.sheet_material()
	sheets.generate_tangents()
	_show(sheets, iron, "Sheets", true)
	var block := ShaderMaterial.new()
	block.shader = preload("res://world/city/yard_wall.gdshader")
	_show(stone, block, "Stone", true)
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = preload(BOARDS)
	paint.roughness = 0.6
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_show(boards, paint, "Boards", false)
	_show_stalls(0)


func _show(tool: SurfaceTool, material: Material, called: String, solid: bool) -> void:
	var mesh: ArrayMesh = tool.commit()
	if mesh.get_surface_count() == 0:
		return
	var shown := MeshInstance3D.new()
	shown.name = called
	shown.mesh = mesh
	shown.material_override = material
	add_child(shown)
	if solid:
		shown.create_trimesh_collision()


static func _cells_of(ring: PackedVector2Array, margin: float) -> Array[Vector2i]:
	var box := Rect2(ring[0], Vector2.ZERO)
	for corner: Vector2 in ring:
		box = box.expand(corner)
	box = box.grow(margin)
	var cells: Array[Vector2i] = []
	for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for z: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
			cells.append(Vector2i(x, z))
	return cells


## The building that stands here, but not `own`; or -1.
func house_at(at: Vector2, own: int = -1) -> int:
	for index: int in _cells.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), PackedInt32Array()):
		if index != own and _boxes[index].has_point(at) and Geometry2D.is_point_in_polygon(at, _rings[index]):
			return index
	return -1


## Whether nothing is in the way here: no house but `own` nearer than `margin` (3 m at most), no
## street, no railway track, no water, not the landing.
func is_free(at: Vector2, margin: float, own: int = -1, landing: bool = false) -> bool:
	if absf(at.x) > _half - 4.0 or absf(at.y) > _half - 4.0 or _map.street_clearance(Vector3(at.x, 0.0, at.y)) < margin:
		return false
	if _map.in_fort(at, margin + 1.5) or _map.outer_house_at(at, margin):
		return false
	if ParkMesh.is_near(at, _tracks, TRACK + minf(margin, 3.0)):
		return false
	if _map.ground_at(at) < (0.35 if landing else 0.6):
		return false
	if not landing and at.distance_squared_to(_landing) < LANDING_CLEAR * LANDING_CLEAR:
		return false
	for index: int in _cells.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), PackedInt32Array()):
		if index == own:
			continue
		if not _boxes[index].grow(margin).has_point(at):
			continue
		var ring: PackedVector2Array = _rings[index]
		if Geometry2D.is_point_in_polygon(at, ring):
			return false
		for i: int in ring.size():
			if Geometry2D.get_closest_point_to_segment(at, ring[i], ring[(i + 1) % ring.size()]).distance_to(at) < margin:
				return false
	return true


func _plant(kind: StringName, at: Vector2, size: float) -> void:
	if _map.has_palms() and kind in INLAND:
		kind = &"palm"
	var turned := Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3.ONE * size)
	if _keep.plant_in_the_way(kind, at, size):
		return
	var cell := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
	if not _trunks.has(cell):
		_trunks[cell] = PackedVector2Array()
	_trunks[cell].append(at)
	if not _trees.has(kind):
		_trees[kind] = []
	(_trees[kind] as Array).append(Transform3D(turned, Vector3(at.x, _map.ground_at(at) - 0.05, at.y)))


func _open_ground() -> void:
	_random.seed = 4711
	var half: float = _map.extent().x * 0.5
	var count: int = int(half * 2.0 / OPEN_STEP)
	for i: int in count * count:
		var at := Vector2(i % count + _random.randf(), i / count + _random.randf()) * OPEN_STEP - Vector2(half, half)
		var roll: float = _random.randf()
		var size: float = _random.randf_range(0.75, 1.15)
		var kind: StringName = OPEN[_random.randi() % OPEN.size()]
		if roll < 0.42 and _map.is_green(at) and is_free(at, 2.6) and not _in_yard(at) and not _map.is_levelled(at):
			_plant(kind, at, size)


func _in_yard(at: Vector2) -> bool:
	for yard: PackedVector2Array in _yards.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), []):
		if Geometry2D.is_point_in_polygon(at, yard):
			return true
	return false


## A yard with something round it where there is room, and trees by the house either way.
func _yard(sheets: SurfaceTool, stone: SurfaceTool, index: int) -> void:
	var ring: PackedVector2Array = _rings[index]
	var middle := Vector2.ZERO
	for corner: Vector2 in ring:
		middle += corner / ring.size()
	var fenced: bool = _random.randf() < 0.62 and _fence(sheets, stone, index)
	for n: int in _random.randi_range(1, 3):
		var i: int = _random.randi() % ring.size()
		var foot: Vector2 = ring[i].lerp(ring[(i + 1) % ring.size()], _random.randf())
		var away: float = _random.randf_range(2.2, 3.0) if fenced else _random.randf_range(3.0, 6.5)
		var at: Vector2 = foot + (foot - middle).normalized() * away
		var banana: bool = _random.randf() < 0.3
		var kind: StringName = &"banana" if banana else SHADE[_random.randi() % SHADE.size()]
		var size: float = _random.randf_range(0.8, 1.1) if banana else _random.randf_range(0.55, 0.85)
		if is_free(at, 1.6, index) and not Geometry2D.is_point_in_polygon(at, ring) and (fenced or not _in_yard(at)):
			_plant(kind, at, size)


func _fence(sheets: SurfaceTool, stone: SurfaceTool, index: int) -> bool:
	var ring: PackedVector2Array = _rings[index]
	if ring.size() != 4:
		return false
	var room: float = _random.randf_range(3.6, 6.0)
	var grown: Array[PackedVector2Array] = Geometry2D.offset_polygon(ring, room, Geometry2D.JOIN_MITER)
	if grown.size() != 1 or grown[0].size() != 4:
		return false
	var yard: PackedVector2Array = grown[0]
	for i: int in 4:
		var long: float = yard[i].distance_to(yard[(i + 1) % 4])
		for n: int in ceili(long / 2.0):
			var spot: Vector2 = yard[i].lerp(yard[(i + 1) % 4], n / ceilf(long / 2.0))
			if not is_free(spot, 0.7, index) or _keep.at_door(spot, 1.0):
				return false
	var cells: Array[Vector2i] = _cells_of(yard, 0.0)
	for cell: Vector2i in cells:
		for other: PackedVector2Array in _yards.get(cell, []):
			if not Geometry2D.intersect_polygons(yard, other).is_empty():
				return false
	for cell: Vector2i in cells:
		if not _yards.has(cell):
			_yards[cell] = []
		(_yards[cell] as Array).append(yard)
	var gate: int = _map.front_of(index)
	var out: Vector2 = CityMap.outward(ring, gate)
	var best: float = -INF
	for i: int in 4:
		var facing: float = CityMap.outward(yard, i).dot(out)
		if facing > best:
			best = facing
			gate = i
	var style: float = _random.randf()
	var colour: Color = CityMap.SHEETS[_random.randi() % CityMap.SHEETS.size()].darkened(0.1)
	var plaster: Color = CityMap.PAINTS[_random.randi() % CityMap.PAINTS.size()].darkened(0.12)
	for i: int in 4:
		var a: Vector2 = yard[i]
		var b: Vector2 = yard[(i + 1) % 4]
		var long: float = a.distance_to(b)
		var parts: Array[Vector2] = [Vector2(0.0, long)]
		if i == gate and long > GATE * 4.0:
			parts = [Vector2(0.0, long * 0.5 - GATE), Vector2(long * 0.5 + GATE, long)]
		var along: Vector2 = (b - a) / long
		for part: Vector2 in parts:
			_fences.append(PackedVector2Array([a + along * part.x, a + along * part.y]))
			if style < 0.36:
				_hedge(a + along * part.x, a + along * part.y)
			elif style < 0.70:
				_wall(sheets, a + along * part.x, a + along * part.y, HIGH, 0.03, colour)
			else:
				_wall(stone, a + along * part.x, a + along * part.y, HIGH + 0.1, 0.16, plaster)
		if parts.size() == 2:
			for at: float in [parts[0].y, parts[1].x]:
				_post(stone, a + along * at, HIGH + 0.35, 0.17, plaster.darkened(0.15))
			_gate(sheets, a + along * parts[0].y, a + along * parts[1].x, -CityMap.outward(yard, i), colour.darkened(0.12))
	return true


## Two leaves of iron sheets between the posts a and b. One always stands open to the yard, so that
## whoever wants can walk in; the other is sometimes shut.
func _gate(sheets: SurfaceTool, a: Vector2, b: Vector2, inwards: Vector2, colour: Color) -> void:
	var along: Vector2 = (b - a).normalized()
	var wide: float = a.distance_to(b) * 0.5 - 0.2
	var shut: int = _random.randi() % 5 # 0 and 1: that leaf
	for leaf: int in 2:
		var way: Vector2 = along if leaf == 0 else -along
		var hinge: Vector2 = (a if leaf == 0 else b) + way * 0.19
		var open: float = 0.04 if shut == leaf else _random.randf_range(1.2, 1.75)
		var tip: Vector2 = hinge + (way * cos(open) + inwards * sin(open)) * wide
		var foot: float = maxf(_map.ground_at(hinge), _map.ground_at(tip)) + 0.07
		var side: Vector2 = (tip - hinge).normalized().orthogonal()
		# The sheet, then its frame of square pipe with a rail across the middle.
		for bar: Array in [[0.0, 1.0, 0.0, HIGH - 0.1, 0.012, 0.0], [0.0, 1.0, 0.0, 0.06, 0.028, 0.35], [0.0, 1.0, HIGH - 0.16, HIGH - 0.1, 0.028, 0.35],
				[0.0, 1.0, 0.86, 0.92, 0.028, 0.35], [0.0, 0.04, 0.0, HIGH - 0.1, 0.028, 0.35], [0.96, 1.0, 0.0, HIGH - 0.1, 0.028, 0.35]]:
			sheets.set_color(colour.darkened(bar[5]))
			var p: Vector2 = hinge.lerp(tip, bar[0])
			var q: Vector2 = hinge.lerp(tip, bar[1])
			var off: Vector2 = side * float(bar[4])
			var ribs := Vector2(0.0, p.distance_to(q) / 0.6) if bar[5] == 0.0 else Vector2(0.0, 0.01)
			_face(sheets, p + off, q + off, foot + bar[2], foot + bar[3], ribs)
			_face(sheets, q - off, p - off, foot + bar[2], foot + bar[3], ribs)
			_face(sheets, p - off, p + off, foot + bar[2], foot + bar[3], Vector2(0.0, 0.01))
			_face(sheets, q + off, q - off, foot + bar[2], foot + bar[3], Vector2(0.0, 0.01))


func _hedge(a: Vector2, b: Vector2) -> void:
	var step: float = 1.1
	for n: int in ceili(a.distance_to(b) / step):
		_plant(&"hedge", a + (b - a).normalized() * (n + 0.5) * step, _random.randf_range(0.9, 1.1))


## A thin wall in pieces that step with the ground. The ribs of iron sheets stand upright.
func _wall(tool: SurfaceTool, a: Vector2, b: Vector2, high: float, thick: float, colour: Color) -> void:
	var long: float = a.distance_to(b)
	if long < 0.3:
		return
	var along: Vector2 = (b - a) / long
	var side: Vector2 = along.orthogonal() * thick
	var count: int = ceili(long / 2.4)
	tool.set_color(colour)
	for n: int in count:
		var p: Vector2 = a.lerp(b, float(n) / count)
		var q: Vector2 = a.lerp(b, float(n + 1) / count)
		var foot: float = minf(_map.ground_at(p), _map.ground_at(q)) - 0.15
		var top: float = maxf(_map.ground_at(p), _map.ground_at(q)) + high
		var from: float = p.distance_to(a) / 0.6
		var to: float = q.distance_to(a) / 0.6
		_face(tool, p + side, q + side, foot, top, Vector2(from, to))
		_face(tool, q - side, p - side, foot, top, Vector2(to, from))
		_face(tool, p - side, p + side, foot, top, Vector2(0.0, 0.1))
		_face(tool, q + side, q - side, foot, top, Vector2(0.0, 0.1))
		if thick > 0.1:
			_flat(tool, [p + side, q + side, q - side, p - side], top)


func _post(tool: SurfaceTool, at: Vector2, high: float, thick: float, colour: Color, up: float = -INF) -> void:
	var foot: float = _map.ground_at(at) - 0.2
	var top: float = _map.ground_at(at) + high if up == -INF else up
	var r := PackedVector2Array([at + Vector2(-thick, -thick), at + Vector2(thick, -thick), at + Vector2(thick, thick), at + Vector2(-thick, thick)])
	tool.set_color(colour)
	for i: int in 4:
		_face(tool, r[(i + 1) % 4], r[i], foot, top, Vector2(0.0, 0.3))
	_flat(tool, [r[0], r[1], r[2], r[3]], top)


## An upright rectangle, seen from the right hand of p to q turned a quarter towards +orthogonal.
static func _face(tool: SurfaceTool, p: Vector2, q: Vector2, foot: float, top: float, u: Vector2) -> void:
	var out: Vector2 = (q - p).normalized().orthogonal()
	tool.set_normal(Vector3(out.x, 0.0, out.y))
	var corners: Array[Vector3] = [Vector3(p.x, foot, p.y), Vector3(q.x, foot, q.y), Vector3(q.x, top, q.y), Vector3(p.x, top, p.y)]
	var marks: Array[Vector2] = [Vector2(u.x, 1.0), Vector2(u.y, 1.0), Vector2(u.y, 0.0), Vector2(u.x, 0.0)]
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	# Godot's front faces run clockwise.
	if (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(Vector3(out.x, 0.0, out.y)) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i: int in order:
		tool.set_uv(marks[i])
		tool.add_vertex(corners[i])


static func _flat(tool: SurfaceTool, ring: Array, top: float) -> void:
	tool.set_normal(Vector3.UP)
	var order: Array[int] = [0, 1, 2, 0, 2, 3]
	if ((ring[1] - ring[0]) as Vector2).cross(ring[2] - ring[0]) < 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i: int in order:
		tool.set_uv(Vector2(0.0, 0.0))
		tool.add_vertex(Vector3(ring[i].x, top, ring[i].y))


## Only the matching front receives a shop kit. Keep the stalls on the same grid.
func trading_fronts() -> Array[Array]:
	return _fronts


## A painted board over the shutters, and for some shops a veranda of iron sheets on posts.
func _shop(sheets: SurfaceTool, stone: SurfaceTool, boards: SurfaceTool, index: int) -> void:
	var ring: PackedVector2Array = _rings[index]
	var i: int = _map.shop_side(index)
	if i < 0:
		return
	var a: Vector2 = ring[i]
	var b: Vector2 = ring[(i + 1) % ring.size()]
	var long: float = a.distance_to(b)
	var bays: int = CityMap.bays(long)
	if bays == 0:
		return
	var along: Vector2 = (b - a) / long
	var out: Vector2 = CityMap.outward(ring, i)
	var inside: float = _map.floor_of(index)
	var reach: float = 1.7
	var roofed: bool = _random.randf() < 0.55
	# No veranda where the house opposite would leave no way past it.
	roofed = roofed and not _map.crowded(a, b, out, reach + 1.6, index)
	for n: int in ceili(long / 2.0) + 1:
		if roofed and not is_free(a.lerp(b, n / ceilf(long / 2.0)) + out * (reach + 0.1), 0.15, index):
			roofed = false
	var built_steps: int = 0
	if roofed:
		var mid: Vector2 = (a + b) * 0.5
		var veranda_drop: float = inside - _surface_y(mid + out * (reach + 0.6))
		if veranda_drop < -0.35 or veranda_drop > 1.2 or (veranda_drop > 0.35 and not _map._steps_fit(mid, out, reach, inside, index)):
			roofed = false
	if roofed:
		sheets.set_color(CityMap.SHEETS[_random.randi() % CityMap.SHEETS.size()])
		CityMap.slope(sheets, [_at(b + out * reach, inside + 2.62), _at(a + out * reach, inside + 2.62), _at(a, inside + 3.02), _at(b, inside + 3.02)])
		for n: int in bays + 1:
			var at: Vector2 = a + along * lerpf(0.08, long - 0.08, float(n) / bays) + out * (reach - 0.12)
			_post(stone, at, 0.0, 0.045, Color(0.30, 0.22, 0.16, 0.0), inside + 2.63)
		_block(stone, a, b, out, 0.0, reach, inside)
		built_steps = _steps(stone, a, b, out, reach, inside, index)
	else:
		var wall_drop: float = inside - _surface_y((a + b) * 0.5 + out * 0.6)
		if wall_drop > 0.35:
			built_steps = _steps(stone, a, b, out, 0.0, inside, index)
	door_steps[index] = built_steps
	_fronts.append([a, b, out, reach if roofed else 0.0, inside, index])
	var wide: float = (long - 0.8) / bays
	var stands: Vector2 = out * ((reach + 0.03) if roofed else 0.07)
	for bay: int in bays:
		if _random.randf() < 0.45:
			continue
		var middle: Vector2 = a + along * (0.4 + (bay + 0.5) * wide) + stands
		var half: Vector2 = along * minf(wide * 0.46, 1.12)
		var number: int = _random.randi() % 16
		# Consume the same random choices so other verandas stay put.
		if _map.id == &"kisumu" and preload("res://world/city/building_kit.gd").serves(_houses[index],a,b):
			continue
		var corner := Vector2(number % 4, number / 4) * 0.25
		var low: float = inside + (2.24 if roofed else 2.55)
		board(boards, middle - half, middle + half, low, low + half.length() * 0.42, corner, out)


## Stalls before a shop, and who stands or walks there.
func _trade(front: Array) -> void:
	var a: Vector2 = front[0]
	var b: Vector2 = front[1]
	var out: Vector2 = front[2]
	var reach: float = front[3]
	var own: int = front[5]
	_random.seed = own * 104729 + 11
	var long: float = a.distance_to(b)
	if long > 6.5:
		var ends: Array[float] = []
		for part: float in [0.17, 0.83]:
			if _random.randf() < STALL_LUCK:
				ends.append(part)
		if long > 10.0 and _random.randf() < STALL_LUCK:
			ends.append(0.5)
		for part: float in ends:
			var had: int = stalls.size()
			for place: Vector2 in _keep.stall_places(long, reach, part):
				if stalls.size() == had:
					_set_stall(a + (b - a) / long * place.x + out * place.y, out, own, false)
	if reach > 0.0 and _random.randf() < 0.45:
		var at: Vector2 = a.lerp(b, _random.randf_range(0.3, 0.7)) + out * reach * 0.45
		posts.append({"at": _at(at, front[4]), "face": Vector3(out.x, 0.0, out.y).rotated(Vector3.UP, _random.randf_range(-0.6, 0.6))})
	if _random.randf() < 0.30:
		var from: Vector2 = a + out * (reach + 4.4) - (b - a).normalized() * 2.0
		var to: Vector2 = b + out * (reach + 4.4) + (b - a).normalized() * 2.0
		for n: int in ceili(from.distance_to(to) / 1.0) + 1:
			if not _is_open(from.lerp(to, minf(n / from.distance_to(to), 1.0)), 0.5, false):
				return
		posts.append({"at": _on_ground(from), "face": _at(to - from, 0.0), "to": _on_ground(to)})


## The market where the boats land: a few stalls on the nearest ground that is dry and level enough.
## way: the pier's, out to the water. keep: places (x, z, radius) that stay open.
func open_market(way: Vector3, keep: PackedVector3Array) -> void:
	var ahead := Vector2(way.x, way.z).normalized()
	var side: Vector2 = ahead.orthogonal()
	var first: int = stalls.size()
	_random.seed = 77
	var spots: Array[Vector2] = []
	for x: int in range(-24, 25):
		for z: int in range(-24, 25):
			var off := Vector2(x, z) * 3.5
			# The way straight on from the pier stays open.
			if off.length() > 9.0 and off.length() < 84.0 and (absf(off.dot(side)) > 4.5 or off.dot(ahead) > 0.0):
				spots.append(_landing + off)
	spots.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.distance_squared_to(_landing) < q.distance_squared_to(_landing))
	for at: Vector2 in spots:
		var clear: bool = stalls.size() - first < MARKET and _map.ground_at(at) < 7.0
		for spot: Vector3 in keep:
			clear = clear and at.distance_to(Vector2(spot.x, spot.y)) > spot.z
		for n: int in range(first, stalls.size()):
			clear = clear and at.distance_to(Vector2(stalls[n].origin.x, stalls[n].origin.z)) > 4.6
		if clear:
			_set_stall(at, (_landing - at).normalized(), -1, true)
	_show_stalls(first)
	var old: Node = get_node_or_null(^"StallStones")
	if old != null:
		remove_child(old)
		old.free()
	_show_stones()


func _on_ground(at: Vector2) -> Vector3:
	return _map.to_local(Vector3(at.x, _map.height_at(_map.to_global(Vector3(at.x, 0.0, at.y))), at.y)) if _map.is_inside_tree() else _at(at, _map.ground_at(at))


func _is_open(at: Vector2, margin: float, landing: bool, own: int = -1) -> bool:
	if not is_free(at, margin, own, landing) or _in_yard(at):
		return false
	var cell := Vector2i(floori(at.x / CELL), floori(at.y / CELL))
	for x: int in [-1, 0, 1]:
		for z: int in [-1, 0, 1]:
			for trunk: Vector2 in _trunks.get(cell + Vector2i(x, z), PackedVector2Array()):
				if trunk.distance_to(at) < margin + 0.5:
					return false
	return true


## A stall that looks to `face`, if there is room for it and for those who buy.
func _set_stall(at: Vector2, face: Vector2, own: int, landing: bool) -> void:
	# Most places that will not do are found out here, before the dearer looking.
	if not _is_open(at, 0.15, landing, own):
		return
	if not landing:
		face = _keep.unlike(at, face, stalls)
	var along: Vector2 = face.orthogonal() * MarketStall.SIZE.x * 0.5
	var deep: Vector2 = face * MarketStall.SIZE.y * 0.5
	var ring := PackedVector2Array([at - along - deep, at + along - deep, at + along + deep, at - along + deep])
	var low: float = INF
	var high: float = -INF
	for corner: Vector2 in [ring[0], ring[1], ring[2], ring[3], at]:
		if not _is_open(corner, 0.35 if landing else 0.15, landing, own):
			return
		low = minf(low, _map.ground_at(corner))
		high = maxf(high, _map.ground_at(corner))
	if high - low > 0.75:
		return
	var stones: Array[Transform3D] = []
	# The market at the landing is where the story begins: there it is stall by stall on stones, over
	# whatever fall the ground has, and none is given up for it.
	var seat: float = _keep.stall_seat(ring, at, face, stones, 0.75) if landing else _keep.stall_seat(ring, at, face, stones)
	if is_nan(seat):
		if not landing:
			return
		seat = _map.ground_at(at)
	for cell: Vector2i in _cells_of(ring, 0.0):
		if not _yards.has(cell):
			_yards[cell] = []
		(_yards[cell] as Array).append(ring)
	var stands := Transform3D(Basis.looking_at(Vector3(face.x, 0.0, face.y)), _at(at, seat))
	stalls.append(stands)
	stall_stones.append_array(stones)
	posts.append({"at": _feet(stands * MarketStall.SELLER), "face": Vector3(face.x, 0.0, face.y), "talks": true, "stall": stalls.size() - 1, "table": stands})
	if _random.randf() < 0.6:
		var spot: Vector3 = _feet(stands * MarketStall.BUYER)
		posts.append({"at": spot, "face": -Vector3(face.x, 0.0, face.y), "talks": true, "buys": stalls.size() - 1, "table": stands})


func _feet(at: Vector3) -> Vector3:
	return _on_ground(Vector2(at.x, at.z))


func _show_stalls(first: int) -> void:
	for n: int in range(first, stalls.size()):
		var stall: StaticBody3D = MarketStall.make(MarketStall.sells(n), (n * 3 + n / 4) % MarketStall.CLOTHS.size())
		add_child(stall)
		stall.transform = stalls[n]


## One block of rough stone for every leg that would stand over the ground.
func _show_stones() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load("res://assets/plants/tex_rock.png")
	stone.normal_enabled = true
	stone.normal_texture = load("res://assets/plants/tex_rock_normal.png")
	stone.uv1_triplanar = true
	stone.uv1_world_triplanar = true
	stone.uv1_scale = Vector3.ONE * 1.3
	stone.roughness = 0.95
	var block := BoxMesh.new()
	block.material = stone
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = block
	many.instance_count = stall_stones.size()
	for n: int in stall_stones.size():
		many.set_instance_transform(n, stall_stones[n])
	var shown := MultiMeshInstance3D.new()
	shown.name = "StallStones"
	shown.multimesh = many
	add_child(shown)


## The floor of the veranda, or one step of it: a solid from the ground up to `top`.
func _block(tool: SurfaceTool, a: Vector2, b: Vector2, out: Vector2, near: float, far: float, top: float) -> void:
	var ring: Array[Vector2] = [a + out * near, b + out * near, b + out * far, a + out * far]
	var foot: float = minf(_map.ground_at(ring[2]), _map.ground_at(ring[3])) - 0.4
	tool.set_color(Color(0.56, 0.54, 0.50, 0.0)) # Cast cement, not exposed blocks.
	for i: int in range(1, 4):
		_face(tool, ring[(i + 1) % 4], ring[i], foot, top, Vector2(0.0, 1.0))
	_flat(tool, ring, top)


## Height of the surface (ground or raised pavement kerb) at a map-local 2D point.
func _surface_y(at: Vector2) -> float:
	return _map.ground_at(at) + (CityMap.KERB if _map.on_pavement(_map.to_global(Vector3(at.x, 0.0, at.y))) else 0.0)


## Steps down to the ground in front of the middle, as many as it takes and there is room for.
func _steps(tool: SurfaceTool, a: Vector2, b: Vector2, out: Vector2, reach: float, inside: float, own: int) -> int:
	var middle: Vector2 = (a + b) * 0.5
	var half: Vector2 = (b - a).normalized() * minf(a.distance_to(b) * 0.4, 1.3)
	var built: int = 0
	for n: int in range(1, 13):
		var far: float = reach + 0.3 * n
		var top: float = inside - 0.18 * n
		var ahead: Vector2 = middle + out * far
		var ground: float = _surface_y(ahead)
		if top <= ground + 0.02:
			break
		if absf(ahead.x) > _half - 4.0 or absf(ahead.y) > _half - 4.0 or _map.ground_at(ahead) < 0.35:
			break
		# Steps may sit on the back of a pavement, never in the road or inside another building.
		if _map.road_clearance(Vector3(ahead.x, 0.0, ahead.y)) < 0.45 or house_at(ahead, own) >= 0:
			break
		_block(tool, middle - half, middle + half, out, far - 0.3, far, top)
		built = n
	return built


static func _at(at: Vector2, high: float) -> Vector3:
	return Vector3(at.x, high, at.y)


## The words must read from outside, so left is where a reader standing there has it.
static func board(tool: SurfaceTool, p: Vector2, q: Vector2, foot: float, top: float, corner: Vector2, out: Vector2) -> void:
	var right := Vector3.UP.cross(Vector3(out.x, 0.0, out.y))
	if Vector3(q.x - p.x, 0.0, q.y - p.y).dot(right) < 0.0:
		var other: Vector2 = p
		p = q
		q = other
	tool.set_normal(Vector3(out.x, 0.0, out.y))
	var corners: Array[Vector3] = [_at(p, foot), _at(p, top), _at(q, top), _at(q, foot)]
	var marks: Array[Vector2] = [Vector2(0.0, 0.25), Vector2.ZERO, Vector2(0.25, 0.0), Vector2(0.25, 0.25)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.set_uv(corner + marks[i])
		tool.add_vertex(corners[i])
