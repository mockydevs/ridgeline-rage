class_name TownLots
extends Node3D
## What fills the open plots along a town's streets: vegetable gardens, houses that wait for their next
## floor, kiosks of iron sheets, heaps of building sand and stones, washing on a line; and along the
## streets trees and the poles of the power company. On the paved ground of a big city benches under trees, raised
## beds and kiosks instead. The same every time, as the yards are.

const CHUNK: float = 128.0 ## m, of what is drawn and left out together
const SEEN: float = 420.0 ## m
const CROPS_SEEN: float = 130.0
const AHEAD: float = 60.0 ## m further than that a piece is made
const BUNCH: int = 4500 ## corners of triangles to bump into that are set up in one frame
const APART: float = 23.0 ## m from plot to plot along a street
const DEEP: float = 13.0 ## m a plot reaches back
const LEVEL: float = 0.3 ## m a raised bed may fall from end to end
const LANDING: float = 95.0 ## m round the boats that stay open, for the market
const POLES: float = 38.0 ## m from pole to pole
const TREES: float = 17.0 ## m between trees along a street
const STREET_TREES: Array[StringName] = [&"jacaranda", &"tree_round_b", &"grevillea", &"jacaranda", &"tree_round_a", &"bougainvillea"]
enum Kind { GARDEN, UNFINISHED, KIOSKS, HEAPS, WASHING }
const COUNTRY: int = 5 ## the kinds of a small town; those after them are of a big city, which has kiosks too
enum Kind { GARDEN, UNFINISHED, KIOSKS, HEAPS, WASHING, SEATS, BED }

var plots: Array[Dictionary] = [] ## kind, at, way (of the street), out (from it), wide, deep, seed
var poles: Array[Vector3] = [] ## their feet
var _yards: TownYards
var _map: CityMap
var _pieces: Dictionary = {} # Vector2i -> [Array of plots, Array of poles]
var _shown: Dictionary = {} # Vector2i -> Node3D
var _parts: LotParts # being made
var _making: Vector2i
var _task: int = -1
var _steps: Array[Callable] = [] # what is left to do of the last piece, one a frame
var _materials: Array[Material] = [] # all but iron, iron, wires, leaves
var _crops: Array[ArrayMesh] = []
var _random := RandomNumberGenerator.new()
var _tables: Dictionary = {} # Vector2i (4 m) -> true where a stall stands near


## Before the trees of the open ground are planted, which then keep off the plots.
func setup(map: CityMap, yards: TownYards) -> void:
	_map = map
	_yards = yards
	for stall: Transform3D in yards.stalls:
		for x: int in [-1, 0, 1]:
			for z: int in [-1, 0, 1]:
				_tables[Vector2i(floori(stall.origin.x / 4.0) + x, floori(stall.origin.z / 4.0) + z)] = true
	name = "Lots"
	var streets: Array = map.streets()
	for index: int in streets.size():
		if not StreetLights.KINDS.has(String(streets[index]["kind"])) or bool(streets[index]["bridge"]):
			continue
		_random.seed = index * 6151 + 3
		if map.is_big():
			_line_squares(streets[index])
		else:
			_line_plots(streets[index])
	for index: int in streets.size():
		if not StreetLights.KINDS.has(String(streets[index]["kind"])) or bool(streets[index]["bridge"]):
			continue
		_random.seed = index * 4099 + 5
		if not map.is_big(): # its wires lie under the pavements
			_line_poles(streets[index])
		_line_trees(streets[index])
	_materials = [_plain(), CityMap.sheet_material(), _black(), _leaf()]
	_crops = [LotParts.crop(true), LotParts.crop(false)]


## Removes any plot whose footprint comes within `radius` metres of `center` (for story landmarks).
func clear_near(center: Vector2, radius: float) -> int:
	var kept: Array[Dictionary] = []
	var removed: int = 0
	for plot: Dictionary in plots:
		if _plot_distance(plot, center) < radius:
			removed += 1
		else:
			kept.append(plot)
	if removed == 0:
		return 0
	plots = kept
	for key: Vector2i in _pieces:
		var bucket: Array = _pieces[key]
		bucket[0] = (bucket[0] as Array).filter(func(plot: Dictionary) -> bool: return _plot_distance(plot, center) >= radius)
	for key: Vector2i in _shown.keys():
		if _away(key, Vector3(center.x, 0.0, center.y)) < radius:
			(_shown[key] as Node3D).queue_free()
			_shown.erase(key)
	return removed


static func _plot_distance(plot: Dictionary, point: Vector2) -> float:
	var rel: Vector2 = point - (plot["at"] as Vector2)
	var way: Vector2 = (plot["way"] as Vector2).normalized()
	var across: Vector2 = way.orthogonal()
	var hw: float = float(plot["wide"]) * 0.5
	var hd: float = float(plot["deep"]) * 0.5
	var dx: float = maxf(absf(rel.dot(way)) - hw, 0.0)
	var dz: float = maxf(absf(rel.dot(across)) - hd, 0.0)
	return Vector2(dx, dz).length()


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and is_visible_in_tree():
		follow(camera.global_position)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Makes the nearest piece that is missing, one at a time, and takes away those far behind.
func follow(eye: Vector3) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_stand(_making, _parts)
		_parts = null
		return
	if not _steps.is_empty():
		(_steps.pop_front() as Callable).call()
		return
	var local: Vector3 = to_local(eye)
	var next := Vector2i.MAX
	var best: float = SEEN + AHEAD
	for key: Vector2i in _pieces:
		var away: float = _away(key, local)
		if _shown.has(key):
			if away > SEEN + AHEAD * 2.5:
				(_shown[key] as Node3D).queue_free()
				_shown.erase(key)
		elif away < best:
			best = away
			next = key
	if next != Vector2i.MAX:
		_making = next
		_parts = LotParts.new(_map)
		_task = WorkerThreadPool.add_task(_parts.make.bind(_pieces[next][0], _pieces[next][1]), false, "Plots of a town")


## From a place to the nearest edge of a piece.
static func _away(key: Vector2i, local: Vector3) -> float:
	var low: Vector2 = Vector2(key) * CHUNK
	var flat := Vector2(local.x, local.z)
	return flat.distance_to(flat.clamp(low, low + Vector2(CHUNK, CHUNK)))


func _piece(at: Vector2) -> Array:
	var key := Vector2i(floori(at.x / CHUNK), floori(at.y / CHUNK))
	if not _pieces.has(key):
		_pieces[key] = [[], []]
	return _pieces[key]


## Points along a street, each `apart` from the last: [place, the way the street goes there].
static func along(street: Dictionary, apart: float, first: float) -> Array:
	var points: Array = []
	var line: Array = street["line"]
	var due: float = first
	for n: int in range(1, line.size()):
		var a := Vector2(line[n - 1][0], line[n - 1][1])
		var b := Vector2(line[n][0], line[n][1])
		var long: float = a.distance_to(b)
		while due <= long:
			points.append([a + (b - a) / maxf(long, 0.001) * due, (b - a) / maxf(long, 0.001)])
			due += apart
		due -= long
	return points


static func _edge(street: Dictionary) -> float:
	return float(street["width"]) * 0.5 + float(street["walk"])


func _line_plots(street: Dictionary) -> void:
	for point: Array in along(street, APART, APART * 0.5):
		for side: float in [1.0, -1.0]:
			var way: Vector2 = point[1]
			var out: Vector2 = way.orthogonal() * side
			# A second row behind the first one.
			for row: int in 2:
				var wide: float = _random.randf_range(11.0, 17.0)
				var at: Vector2 = point[0] + out * (_edge(street) + 1.6 + DEEP * 0.5 + row * (DEEP + 3.0))
				var luck: float = _random.randf()
				var kind: Kind = Kind.GARDEN
				if row == 0:
					kind = Kind.GARDEN if luck < 0.36 else Kind.UNFINISHED if luck < 0.56 else Kind.KIOSKS if luck < 0.76 else Kind.HEAPS if luck < 0.90 else Kind.WASHING
				elif luck < 0.35:
					kind = Kind.WASHING
				if _random.randf() < 0.86 and _is_empty(at, way, wide, DEEP):
					_fill({"kind": kind, "at": at, "way": way, "out": out, "wide": wide, "deep": DEEP})


## The open ground of a big city, up to three plots deep: kiosks only along the street.
func _line_squares(street: Dictionary) -> void:
	for point: Array in along(street, APART * 0.8, APART * 0.4):
		for side: float in [1.0, -1.0]:
			var way: Vector2 = point[1]
			var out: Vector2 = way.orthogonal() * side
			for row: int in 3:
				var wide: float = _random.randf_range(10.0, 15.0)
				var luck: float = _random.randf()
				var kind: Kind = Kind.SEATS if luck < 0.55 else Kind.BED
				if row == 0 and luck > 0.72:
					kind = Kind.KIOSKS
				var deep: float = DEEP * 0.75
				var at: Vector2 = point[0] + out * (_edge(street) + 2.2 + deep * 0.5 + row * (deep + 4.0))
				if _random.randf() > (0.8 if row == 0 else 0.45) or _map.is_green(at) or not _is_empty(at, way, wide, deep):
					continue
				# On a slope a long bed would be a wall, with its plants down behind it.
				if kind == Kind.BED and absf(_map.ground_at(at + way * wide * 0.41) - _map.ground_at(at - way * wide * 0.41)) > LEVEL:
					kind = Kind.SEATS
				_fill({"kind": kind, "at": at, "way": way, "out": out, "wide": wide, "deep": deep})
				for tree: Vector2 in LotParts.trees_of(kind, wide):
					_yards._plant([&"jacaranda", &"tree_round_b", &"grevillea"][_random.randi() % 3] if tree.y == 0.0 else &"bougainvillea",
							at + way * tree.x + out * tree.y, _random.randf_range(0.55, 0.8) if tree.y == 0.0 else _random.randf_range(0.4, 0.55))


func _is_empty(at: Vector2, way: Vector2, wide: float, deep: float) -> bool:
	if at.distance_to(_yards._landing) < LANDING:
		return false
	if not _yards.is_free(at, 3.0):
		return false
	var low: float = INF
	var high: float = -INF
	for x: int in 5:
		for z: int in 5:
			var spot: Vector2 = at + way * wide * (x * 0.25 - 0.5) + way.orthogonal() * deep * (z * 0.25 - 0.5)
			if not _yards.is_free(spot, 1.2) or _yards._in_yard(spot) or _map.is_levelled(spot):
				return false
			low = minf(low, _map.ground_at(spot))
			high = maxf(high, _map.ground_at(spot))
	return high - low < 1.6


func _fill(plot: Dictionary) -> void:
	plots.append(plot)
	var at: Vector2 = plot["at"]
	var x: Vector2 = plot["way"] * float(plot["wide"]) * 0.5
	var z: Vector2 = (plot["way"] as Vector2).orthogonal() * float(plot["deep"]) * 0.5
	var ring := PackedVector2Array([at - x - z, at + x - z, at + x + z, at - x + z])
	# Neither grass nor trees grow there.
	for cell: Vector2i in TownYards._cells_of(ring, 0.0):
		if not _yards._yards.has(cell):
			_yards._yards[cell] = []
		(_yards._yards[cell] as Array).append(ring)
	plot["seed"] = _random.randi()
	(_piece(at)[0] as Array).append(plot)


## Wooden poles on one side of a street, with an arm and three wires from each to the next.
func _line_poles(street: Dictionary) -> void:
	if String(street["kind"]) == "trunk":
		return
	var side: float = 1.0 if _random.randf() < 0.5 else -1.0
	var last := Vector3.INF
	var before := Vector3.ZERO
	for point: Array in along(street, POLES, POLES * 0.25):
		var out: Vector2 = (point[1] as Vector2).orthogonal() * side
		var at: Vector2 = point[0] + out * (_edge(street) + 0.55)
		# A pole before a door, on the tower or on a traffic island moves: along the street, and off an
		# island to the pavement on the other side.
		var fits: bool = false
		for turn: float in [1.0, -1.0]:
			if turn < 0.0 and (fits or not _map.keep_clear().on_island(at)):
				break
			for shift: float in [0.0, 3.0, -3.0, 6.0, -6.0]:
				var across: Vector2 = (point[1] as Vector2).orthogonal() * side * turn
				var spot: Vector2 = point[0] + across * (_edge(street) + 0.55) + (point[1] as Vector2) * shift
				if not fits and _pole_fits(spot):
					fits = true
					at = spot
					out = across
		if not fits:
			last = Vector3.INF
			continue
		var foot := Vector3(at.x, _map.ground_at(at), at.y)
		var arm := Vector3(out.x, 0.0, out.y)
		var pole: Dictionary = {"foot": foot, "arm": arm}
		if last != Vector3.INF and last.distance_to(foot) < POLES * 1.5:
			pole["last"] = last
			pole["last_arm"] = before
		(_piece(at)[1] as Array).append(pole)
		poles.append(foot)
		last = foot
		before = arm


func _pole_fits(at: Vector2) -> bool:
	if not _yards.is_free(at, 0.35) or at.distance_to(_yards._landing) < LANDING * 0.5 or _map.is_levelled(at) or _map.keep_clear().in_the_way(at, 0.2) or _map.keep_clear().on_island(at):
		return false
	if not _tables.has(Vector2i(floori(at.x / 4.0), floori(at.y / 4.0))):
		return true
	return not _yards.stalls.any(func(stall: Transform3D) -> bool: return Vector2(stall.origin.x, stall.origin.z).distance_squared_to(at) < 3.6)


func _line_trees(street: Dictionary) -> void:
	for side: float in [1.0, -1.0]:
		for point: Array in along(street, TREES, TREES * (0.4 if side > 0.0 else 0.8)):
			var at: Vector2 = point[0] + (point[1] as Vector2).orthogonal() * side * (_edge(street) + _random.randf_range(1.5, 2.4))
			if _random.randf() > 0.62 or not _yards.is_free(at, 1.3) or _yards._in_yard(at) or _map.is_levelled(at) or _near_pole(at):
				continue
			var kind: StringName = STREET_TREES[_random.randi() % STREET_TREES.size()]
			_yards._plant(kind, at, _random.randf_range(0.55, 0.85))


func _near_pole(at: Vector2) -> bool:
	for n: int in range(maxi(poles.size() - 40, 0), poles.size()):
		if Vector2(poles[n].x, poles[n].z).distance_squared_to(at) < 6.0:
			return true
	return false


## Puts a finished piece in its place, a little each frame.
func _stand(key: Vector2i, parts: LotParts) -> void:
	var piece := Node3D.new()
	piece.name = "Piece_%d_%d" % [key.x, key.y]
	_shown[key] = piece
	add_child(piece)
	for part: Array in [[parts.solid, 0, SEEN, true], [parts.soft, 0, CROPS_SEEN * 1.5, false], [parts.iron, 1, SEEN, true], [parts.wires, 2, 190.0, false]]:
		if not (part[0] as Array).is_empty():
			_steps.append(_stand_mesh.bind(piece, part[0], _materials[part[1]], float(part[2]) + CHUNK * 0.7, part[3]))
	for first: int in range(0, parts.faces.size(), BUNCH):
		_steps.append(_stand_body.bind(piece, parts.faces.slice(first, first + BUNCH)))
	for kind: int in 2:
		_plant_crops(piece, parts.crops[kind], _crops[kind])


func _stand_mesh(piece: Node3D, arrays: Array, material: Material, seen: float, shadow: bool) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = material
	shown.visibility_range_end = seen
	if not shadow:
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(shown)


func _stand_body(piece: Node3D, faces: PackedVector3Array) -> void:
	var trimesh := ConcavePolygonShape3D.new()
	trimesh.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = trimesh
	var body := StaticBody3D.new()
	body.add_child(shape)
	piece.add_child(body)


## In four quarters, so that no more than the near ones are drawn.
func _plant_crops(piece: Node3D, all: Array[Transform3D], mesh: ArrayMesh) -> void:
	var quarters: Dictionary = {}
	for at: Transform3D in all:
		var key := Vector2i(floori(at.origin.x / CHUNK * 2.0), floori(at.origin.z / CHUNK * 2.0))
		if not quarters.has(key):
			quarters[key] = [] as Array[Transform3D]
		(quarters[key] as Array[Transform3D]).append(at)
	for key: Vector2i in quarters:
		_steps.append(_stand_crops.bind(piece, quarters[key], mesh))


func _stand_crops(piece: Node3D, list: Array[Transform3D], mesh: ArrayMesh) -> void:
	var middle: Vector3 = list[list.size() / 2].origin
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = list.size()
	for n: int in list.size():
		many.set_instance_transform(n, Transform3D(list[n].basis, list[n].origin - middle))
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.position = middle
	shown.material_override = _materials[3]
	shown.visibility_range_end = CROPS_SEEN
	shown.visibility_range_end_margin = 10.0
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(shown)


static func _plain() -> StandardMaterial3D:
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.vertex_color_is_srgb = true
	plain.roughness = 0.95
	plain.metallic_specular = 0.2
	plain.cull_mode = BaseMaterial3D.CULL_DISABLED
	return plain


static func _black() -> StandardMaterial3D:
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.03, 0.03, 0.035)
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	return black


static func _leaf() -> StandardMaterial3D:
	var leaf: StandardMaterial3D = _plain()
	leaf.roughness = 0.7
	leaf.backlight_enabled = true
	leaf.backlight = Color(0.10, 0.16, 0.04)
	return leaf
