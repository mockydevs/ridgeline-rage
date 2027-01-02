class_name MapPlanting
extends RefCounted
## What grows where on a map: trees, bush, boulders, grass and ground cover, decided from the map's
## bush cover, surfaces and slope and from its planting rules (data that comes with the map).
##
## Every plant comes from one cell of a grid laid over the whole map and seeded by the cell, so a
## tile is the same whenever and wherever it is made, and tiles meet without a seam. Nothing here
## changes after setup(), so tiles may be made on worker threads.

## Big tiles hold what is seen from far off (trees, bush, boulders), small ones the low growth.
const BIG_TILE: int = 96
const SMALL_TILE: int = 48
## And these hold only the trees, for where nothing else can be made out any more.
const WOOD_TILE: int = 192
## Side of a tile by its key.z.
const TILES: Array[int] = [SMALL_TILE, BIG_TILE, WOOD_TILE]
## Meshes are grouped in cells this wide.
const CELL: int = 24
## Instance classes: each has its own distances. BUSH covers the thicket, leleshwa included.
enum { BUSH, TREE, SHRUB, ROCK_SMALL, ROCK_BIG, GRASS, GROUND }
## Metres from the camera at which the near mesh, the middle mesh and the far level end.
const RANGES: Array[Array] = [
	[13.0, 30.0, 450.0], [40.0, 105.0, 450.0], [20.0, 45.0, 285.0], [28.0, 60.0, 160.0],
	[35.0, 130.0, 450.0], [16.0, 30.0, 95.0], [18.0, 30.0, 45.0],
]
## Floats per instance in a MultiMesh buffer: a 3 x 4 transform and four of custom data.
const STRIDE: int = 16

const TREE_STEP: float = 9.0
const LAND: int = 8 ## m; the squares in which mapped farmland is told
const MANGROVE_STEP: float = 3.6
const LAVA: int = 147 ## what the bake writes for the edge of a flow of lava, which is bare but no road: 0.6 m
const BUSH_STEP: float = 2.35
const ROCK_STEP: float = 10.0
const GRASS_STEP: float = 0.9
const VERGE_STEP: float = 0.62
const GROUND_STEP: float = 1.55
## Tea: how its rows lie, m between two rows and from bush to bush, and how they bend.
const TEA_TURN: float = 0.45
const TEA_ROW: float = 1.75
const TEA_ALONG: float = 2.6
const TEA_BEND: float = 9.0
const TEA_WAVE: float = 0.024
## Farms: m across a block of fields that all lie one way.
const FARM_BLOCK: float = 144.0
const LINE_CELL: float = 8.0
const LINE_REACH: float = 8.0
const LOW_CELL: float = 2.0
## Yards: houses and road points are looked up in squares this wide, m.
const HOME_CELL: float = 24.0
## m from a road's edge to a trunk in a yard: people walk between.
const YARD_ROAD: float = 3.0
## Trees along a street: m from one to the next, m from the edge of the road, and how many houses stand within how
## many m: one farm by the highway has no avenue.
const ROW_STEP: float = 13.0
const ROW_OUT: float = 3.6
const ROW_HOUSE: float = 70.0
const ROW_HOUSES: int = 4
## m a yard's plants stand at most from the middle of their house.
const YARD_REACH: float = 40.0
## Nothing solid comes nearer than this to the edge of anything wheels or trains use.
const SOLID_CLEAR: float = 1.25
## Seconds of warning turned into metres of clear view at trail speeds.
const SIGHT: float = 28.0
## Where the view must stay open, no plant stands taller than this.
const SHEER: float = 58.0 ## degrees: no grass holds on there
const LOW_HEIGHT: float = 1.0
## Cover edge distances are stored up to this far.
const EDGE_FAR: float = 3.9

var _heights: PackedFloat32Array
var _cover: PackedByteArray
var _control: PackedInt32Array
var _size: int = 0 ## posts from west to east
var _deep: int = 0 ## and from north to south
var _half: int = 0
var _half_deep: int = 0
var _rules: Dictionary = {}
var _seed: int = 0
var _rock_slots: Dictionary = {}
var _kinds: Array[StringName] = []
var _index: Dictionary = {} # kind -> index
var _radius: PackedFloat32Array = []
var _tall: PackedFloat32Array = []
var _solid: PackedFloat32Array = [] # reach of the collision shape at size 1, 0 when there is none
var _card: PackedInt32Array = [] # far card slot, -1 when the far level is a mesh
var _segments: Dictionary = {} # cell -> Array of [Vector2, Vector2, half]
var _low: Dictionary = {} # cell -> true
## Scree and ice: nothing grows higher than this, and already less below it.
var none_above: float = INF
## Trodden ground where nothing grows: x, z and radius. Set through PlantStreamer.clear_ground.
var clearings := PackedVector3Array()
## Ground where animals lie: x, z and radius. Grass is short and thin in the middle and as everywhere at
## the rim; nothing that hides them grows there. Set through PlantStreamer.wear_ground.
var worn := PackedVector3Array()
var _tea: Dictionary = {} ## the fields of tea, if any grows here: see _in_tea
var _farms: Dictionary = {} ## the small fields of the farms, if there are any: see _farm_at
var _marsh: Dictionary = {} ## what grows in the swamps, if any: see _marsh_reeds
var _marshland := PackedByteArray() ## 1 for each square of LAND metres of them
var _tealand := PackedByteArray() ## 1 for each square of LAND metres where tea may grow, if the rules tell
var _farmland := PackedByteArray() ## 1 for each square of LAND metres that the map has as farmland, if the rules tell
var _yards: Dictionary = {} ## what grows beside the houses, if anything: see _yard_plants
var _homes: Dictionary = {} # cell -> Array of houses, each a line of map.json
var _tarmac: Dictionary = {} # cell -> PackedVector3Array of the points of all roads: x, z and half the width
var _rows: Dictionary = {} # cell -> PackedVector3Array of the places for trees along the streets, see beside()
var _tidal: Dictionary = {} ## kind -> true: what grows with its feet in the tide
var _dry_above: float = -INF ## m: nothing of the land grows lower than this, in the lake
var _ponds: Dictionary = {} # cell -> Array of [level, ring]: nothing of the land grows in them either
var _species: FastNoiseLite = FastNoiseLite.new()
var _patches: FastNoiseLite = FastNoiseLite.new()


## data: heights (row-major, size x size posts 1 m apart, centred on the origin), cover (four bytes
## a post: bush, darkening, distance to unpaved and to paved edges), control (Terrain3D words),
## surfaces (id of each texture slot), lines (each {points: PackedVector3Array, half:
## PackedFloat32Array, sight: bool}), jumps (each [line index, metres along it]), rules, and for yards
## ponds (see RegionMap.ponds), houses (as in map.json) and roads (PackedVector3Array: x, z and half the width, every few metres) and rows (see beside()).
func setup(data: Dictionary) -> void:
	none_above = (data["rules"] as Dictionary).get("none_above", INF)
	_heights = data["heights"]
	_cover = data["cover"]
	_control = data["control"]
	_size = int(data.get("across", roundi(sqrt(float(_heights.size())))))
	_deep = _heights.size() / _size
	_half = _size >> 1
	_half_deep = _deep >> 1
	_rules = data["rules"]
	_seed = int(_rules.get("seed", 1))
	_tea = _rules.get("tea", {})
	_farms = _rules.get("farms", {})
	_yards = _rules.get("yards", {})
	_marsh = _rules.get("marsh", {})
	_farmland = _squares_of(_farms)
	_tealand = _squares_of(_tea)
	_marshland = _squares_of(_marsh)
	if not _yards.is_empty():
		for house: Array in data.get("houses", []):
			var home := Vector2i(floori(house[0] / HOME_CELL), floori(house[1] / HOME_CELL))
			if not _homes.has(home):
				_homes[home] = []
			(_homes[home] as Array).append(house)
		for point: Vector3 in data.get("roads", PackedVector3Array()):
			var square := Vector2i(floori(point.x / HOME_CELL), floori(point.y / HOME_CELL))
			if not _tarmac.has(square):
				_tarmac[square] = PackedVector3Array()
			_tarmac[square].append(point) # with "as" it would go into a copy
		for spot: Vector3 in data.get("rows", PackedVector3Array()):
			var where := Vector2i(floori(spot.x / HOME_CELL), floori(spot.y / HOME_CELL))
			if not _rows.has(where):
				_rows[where] = PackedVector3Array()
			_rows[where].append(spot)
	_dry_above = float((_rules.get("shore", {}) as Dictionary).get("water", -INF)) + 0.1
	for pond: Dictionary in data.get("ponds", []):
		if not pond["lake"]:
			_add_pond(pond["level"], pond["ring"])
	var ids: Array = data["surfaces"]
	for slot: int in ids.size():
		if String(ids[slot]) in _rules["rock"]["surfaces"]:
			_rock_slots[slot] = true
	_species.seed = _seed + 101
	_species.frequency = 0.035
	_patches.seed = _seed
	_patches.frequency = 0.07
	for kind: StringName in PlantLibrary.kinds():
		var info: Dictionary = PlantLibrary.scene_info(kind)
		var collision: Dictionary = info["collision"]
		var reach: float = 0.0
		if collision["type"] == &"cylinder":
			reach = (collision["shape"] as CylinderShape3D).radius
		elif collision["shape"] != null:
			reach = float(info["radius"])
		_index[kind] = _kinds.size()
		_kinds.append(kind)
		_radius.append(float(info["radius"]))
		_tall.append(float(info["height"]))
		_solid.append(reach)
		var board: Dictionary = info["billboard"]
		_card.append(-1 if board.is_empty() else int(board["slot"]))
	for kind: String in (_rules.get("mangroves", {}) as Dictionary).get("kinds", {}):
		_tidal[_index[StringName(kind)]] = true
	for line: Dictionary in data["lines"]:
		_add_line(line["points"], line["half"])
	for line: Dictionary in data["lines"]:
		if line.get("sight", false):
			_add_sight(line["points"], line["half"])
	for jump: Array in data.get("jumps", []):
		_add_landing(data["lines"][jump[0]], jump[1])


func _add_pond(level: float, shore: PackedVector2Array) -> void:
	for ring: PackedVector2Array in Geometry2D.offset_polygon(shore, 3.0): # as far as its water is drawn
		add_water(level, ring)


## Water inside this ring, so high: nothing of the land grows in it.
func add_water(level: float, ring: PackedVector2Array) -> void:
	if not ring.is_empty():
		var box := Rect2(ring[0], Vector2.ZERO)
		for at: Vector2 in ring:
			box = box.expand(at)
		for x: int in range(floori(box.position.x / HOME_CELL), floori(box.end.x / HOME_CELL) + 1):
			for z: int in range(floori(box.position.y / HOME_CELL), floori(box.end.y / HOME_CELL) + 1):
				(_ponds.get_or_add(Vector2i(x, z), []) as Array).append([level, ring])


## Whether the ground there, y high, lies under the water of a pond or just at its edge.
func in_pond(x: float, y: float, z: float) -> bool:
	for pond: Array in _ponds.get(Vector2i(floori(x / HOME_CELL), floori(z / HOME_CELL)), []):
		if y < float(pond[0]) + 0.05 and Geometry2D.is_point_in_polygon(Vector2(x, z), pond[1]):
			return true
	return false


## How pale the dry grass is here, 0 to 1 (see PlantLibrary.bleach).
func bleached() -> float:
	return (_rules.get("grass", {}) as Dictionary).get("bleached", 0.0)


## How grey-green the leaves are here, 0 to 1 (see PlantLibrary.bleach).
func olive() -> float:
	return _rules.get("olive", 0.0)


func kind_name(index: int) -> StringName:
	return _kinds[index]


## The transforms in a buffer.
static func transforms(buffer: PackedFloat32Array) -> Array[Transform3D]:
	var list: Array[Transform3D] = []
	for i: int in range(0, buffer.size(), STRIDE):
		list.append(Transform3D(
				Vector3(buffer[i], buffer[i + 4], buffer[i + 8]),
				Vector3(buffer[i + 1], buffer[i + 5], buffer[i + 9]),
				Vector3(buffer[i + 2], buffer[i + 6], buffer[i + 10]),
				Vector3(buffer[i + 3], buffer[i + 7], buffer[i + 11])))
	return list


# Ground.

## Whether a place, x and z, is on the ground there is.
func covers(at: Vector2) -> bool:
	return absf(at.x) < _half and absf(at.y) < _half_deep


## The same triangles as the map's collision.
func height_at(x: float, z: float) -> float:
	var gx: float = clampf(x + _half, 0.0, _size - 1)
	var gz: float = clampf(z + _half_deep, 0.0, _deep - 1)
	var ix: int = mini(int(gx), _size - 2)
	var iz: int = mini(int(gz), _deep - 2)
	var fx: float = gx - ix
	var fz: float = gz - iz
	var i: int = iz * _size + ix
	var near: float = _heights[i]
	var far: float = _heights[i + _size + 1]
	if fx >= fz:
		var east: float = _heights[i + 1]
		return near + (east - near) * fx + (far - east) * fz
	var south: float = _heights[i + _size]
	return near + (far - south) * fx + (south - near) * fz


func _post(x: float, z: float) -> int:
	return clampi(roundi(z + _half_deep), 0, _deep - 1) * _size + clampi(roundi(x + _half), 0, _size - 1)


func _slope(x: float, z: float) -> float:
	# Straight from the posts: this runs for every plant.
	var i: int = clampi(roundi(z + _half_deep), 1, _deep - 2) * _size + clampi(roundi(x + _half), 1, _size - 2)
	var dx: float = (_heights[i + 1] - _heights[i - 1]) * 0.5
	var dz: float = (_heights[i + _size] - _heights[i - _size]) * 0.5
	return rad_to_deg(atan(sqrt(dx * dx + dz * dz)))


func _bush(x: float, z: float) -> float:
	return _cover[_post(x, z) * 4] / 255.0


## Metres outside the nearest road or trail edge on the cover map, no more than about 4.
func _map_edge(x: float, z: float) -> float:
	var i: int = _post(x, z) * 4
	if _cover[i + 2] == LAVA and _cover[i + 3] > LAVA and _rules["rock"].has("lava") and _rockiness(x, z, 0.0) > 0.4:
		return EDGE_FAR
	return mini(_cover[i + 2], _cover[i + 3]) / 32.0 - 4.0


## Metres outside the edge of the nearest trail, shortcut or railway; large when none is near.
func line_clearance(x: float, z: float) -> float:
	var best: float = 99.0
	var at: Vector2 = Vector2(x, z)
	for segment: Array in _segments.get(Vector2i(floori(x / LINE_CELL), floori(z / LINE_CELL)), []):
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(at, segment[0], segment[1])
		best = minf(best, at.distance_to(closest) - float(segment[2]))
	return best


## Metres outside the edge of anything wheels or trains use.
func clearance(x: float, z: float) -> float:
	var edge: float = _map_edge(x, z)
	if edge >= EDGE_FAR:
		return minf(line_clearance(x, z), 99.0)
	return minf(edge, line_clearance(x, z))


## True when something solid reaching this far may stand here.
func _solid_room(x: float, z: float, reach: float) -> bool:
	if line_clearance(x, z) - reach < SOLID_CLEAR:
		return false
	if _map_edge(x, z) - 0.5 < SOLID_CLEAR:
		return false
	for i: int in 8:
		var angle: float = TAU * i / 8.0
		if _map_edge(x + cos(angle) * reach, z + sin(angle) * reach) - 0.5 < SOLID_CLEAR:
			return false
	return true


## True where the view along a trail must stay open.
func is_low(x: float, z: float) -> bool:
	return _low.has(Vector2i(floori(x / LOW_CELL), floori(z / LOW_CELL)))


func _add_line(points: PackedVector3Array, half: PackedFloat32Array) -> void:
	for i: int in points.size() - 1:
		var a: Vector2 = Vector2(points[i].x, points[i].z)
		var b: Vector2 = Vector2(points[i + 1].x, points[i + 1].z)
		var reach: float = half[i] + LINE_REACH
		var low: Vector2 = a.min(b) - Vector2(reach, reach)
		var high: Vector2 = a.max(b) + Vector2(reach, reach)
		for x: int in range(floori(low.x / LINE_CELL), floori(high.x / LINE_CELL) + 1):
			for y: int in range(floori(low.y / LINE_CELL), floori(high.y / LINE_CELL) + 1):
				var key: Vector2i = Vector2i(x, y)
				if not _segments.has(key):
					_segments[key] = []
				(_segments[key] as Array).append([a, b, half[i]])


func _mark_low(at: Vector2) -> void:
	_low[Vector2i(floori(at.x / LOW_CELL), floori(at.y / LOW_CELL))] = true


## From every few metres of the trail, the sight line to the trail SIGHT metres on: inside bends
## and hairpins it leaves the trail, and nothing tall may stand under it.
func _add_sight(points: PackedVector3Array, half: PackedFloat32Array) -> void:
	var run: PackedFloat32Array = _lengths(points)
	var ahead: int = 0
	var last: float = -10.0
	for i: int in points.size():
		if run[i] - last < 3.0:
			continue
		last = run[i]
		while ahead < points.size() - 1 and run[ahead] - run[i] < SIGHT:
			ahead += 1
		var a: Vector2 = Vector2(points[i].x, points[i].z)
		var b: Vector2 = Vector2(points[ahead].x, points[ahead].z)
		var length: float = a.distance_to(b)
		var side: Vector2 = (b - a).orthogonal().normalized()
		var d: float = 2.0
		while d < length:
			var at: Vector2 = a.lerp(b, d / length)
			if line_clearance(at.x, at.y) > 0.0:
				_mark_low(at)
				_mark_low(at + side * 1.4)
				_mark_low(at - side * 1.4)
			d += 1.2


## A jump's landing and its sides.
func _add_landing(line: Dictionary, lip: float) -> void:
	var points: PackedVector3Array = line["points"]
	var half: PackedFloat32Array = line["half"]
	var run: PackedFloat32Array = _lengths(points)
	for i: int in points.size() - 1:
		if run[i] < lip or run[i] > lip + 35.0:
			continue
		var a: Vector2 = Vector2(points[i].x, points[i].z)
		var side: Vector2 = (Vector2(points[i + 1].x, points[i + 1].z) - a).orthogonal().normalized()
		var across: float = -half[i] - 6.0
		while across <= half[i] + 6.0:
			_mark_low(a + side * across)
			across += 1.2


static func _lengths(points: PackedVector3Array) -> PackedFloat32Array:
	var run: PackedFloat32Array = [0.0]
	for i: int in range(1, points.size()):
		run.append(run[i - 1] + points[i].distance_to(points[i - 1]))
	return run


# Tiles.

## The tile of a PlantStreamer: x, z, and 1 for a big one or 0 for a small one.
func tile(key: Vector3i) -> Dictionary:
	var at := Vector2i(key.x, key.y)
	match key.z:
		1:
			return big_tile(at)
		2:
			return wood_tile(at)
	return small_tile(at)


## Trees, bush, shrubs and boulders of one big tile. Returns {cells: cell -> {key -> buffer},
## cards: class -> buffer, far: key -> buffer (kinds whose far level is a mesh),
## solids: [kind, Transform3D], bounds: AABB}.
func big_tile(tile: Vector2i) -> Dictionary:
	var out: _Tile = _Tile.new(self, Rect2(Vector2(tile * BIG_TILE), Vector2(BIG_TILE, BIG_TILE)))
	_trees(out)
	_mangroves(out)
	_thicket(out)
	_boulders(out)
	if not _tea.is_empty():
		_tea_rows(out)
	if not _farms.is_empty():
		_farm_rows(out)
	if not _marsh.is_empty():
		_marsh_reeds(out)
	if not _homes.is_empty():
		_yard_plants(out)
	return out.result()


## The far cards of the trees of one wood tile, the same trees as in the big tiles there, in the same form.
func wood_tile(tile: Vector2i) -> Dictionary:
	var out: _Tile = _Tile.new(self, Rect2(Vector2(tile * WOOD_TILE), Vector2(WOOD_TILE, WOOD_TILE)))
	out.only_trees = true
	_trees(out)
	_mangroves(out)
	if not _homes.is_empty():
		_yard_plants(out)
	return out.result()


## Grass and ground cover of one small tile, in the same form.
func small_tile(tile: Vector2i) -> Dictionary:
	var out: _Tile = _Tile.new(self, Rect2(Vector2(tile * SMALL_TILE), Vector2(SMALL_TILE, SMALL_TILE)))
	_grass(out)
	_verge(out)
	_ground_cover(out)
	return out.result()


static func key_of(kind_index: int, group: int) -> int:
	return kind_index * 16 + group


class _Tile:
	var planting: MapPlanting
	var area: Rect2
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var cells: Dictionary = {} # cell -> {key -> Array of float}
	var heights: Dictionary = {} # cell -> Vector2(lowest, highest)
	var cards: Dictionary = {} # class -> Array of float
	var far: Dictionary = {} # key -> Array of float
	var solids: Array = []
	var low: float = INF
	var high: float = -INF
	var only_trees: bool = false ## and of these only the cards
	var _bare := PackedVector3Array() # the planting's clearings that reach into this tile

	func _init(p_planting: MapPlanting, p_area: Rect2) -> void:
		planting = p_planting
		# Nothing is planted past the ground.
		var limit := Vector2(planting._half - 8.0, planting._half_deep - 8.0)
		area = p_area.intersection(Rect2(-limit, limit * 2.0))
		for spot: Vector3 in planting.clearings:
			if p_area.grow(spot.z + 4.0).has_point(Vector2(spot.x, spot.y)): # some stand a little outside
				_bare.append(spot)

	## Seeds the generator for one cell of one layer.
	func seed_cell(column: int, row: int, layer: int) -> void:
		rng.seed = hash(Vector3i(column, row, layer * 7919 + planting._seed))

	func add(kind: int, group: int, x: float, y: float, z: float, size: Vector2, yaw: float,
			align: float, tint: Color) -> void:
		if y < planting._dry_above and not planting._tidal.has(kind) or only_trees and (group != TREE or planting._card[kind] < 0):
			return
		if y > planting.none_above - 130.0 and y > planting.none_above - 130.0 * (0.5 + 0.5 * sin(x * 0.031) * sin(z * 0.027)):
			return
		if not planting._ponds.is_empty() and planting.in_pond(x, y, z):
			return
		for spot: Vector3 in _bare:
			if Vector2(x - spot.x, z - spot.y).length_squared() < spot.z * spot.z:
				return
		for spot: Vector3 in planting.worn:
			var out: float = Vector2(x - spot.x, z - spot.y).length() / spot.z
			if out >= 1.0:
				continue
			var left: float = smoothstep(0.15, 1.0, out)
			# From the spot, as the colour is: the same tuft goes on both sides of a tile edge.
			var roll: float = float(absi(hash(Vector2i(roundi(x * 50.0), roundi(z * 50.0)))) % 1000) / 1000.0
			if planting._solid[kind] > 0.0 or planting._tall[kind] * size.y * 0.3 > 0.6 or roll > 0.25 + 0.75 * left:
				return
			size *= Vector2(lerpf(0.7, 1.0, left), lerpf(0.22, 1.0, left))
		var basis: Basis = Basis(Vector3.UP, yaw)
		if align > 0.0:
			var up: Vector3 = Vector3(planting.height_at(x - 0.5, z) - planting.height_at(x + 0.5, z), 1.0,
					planting.height_at(x, z - 0.5) - planting.height_at(x, z + 0.5)).normalized()
			basis = Basis(Quaternion(Vector3.UP, Vector3.UP.lerp(up, align).normalized())) * basis
		basis = basis.scaled_local(Vector3(size.x, size.y, size.x))
		low = minf(low, y)
		high = maxf(high, y + planting._tall[kind] * size.y)
		# From the spot, not the generator: a cluster cut by a tile edge must come out the same.
		var own: Color = PlantField.default_colour(Vector3(x, 0.0, z))
		var instance: Array = [basis.x.x, basis.y.x, basis.z.x, x, basis.x.y, basis.y.y, basis.z.y, y,
				basis.x.z, basis.y.z, basis.z.z, z, own.r * tint.r - 1.0, own.g * tint.g - 1.0,
				own.b * tint.b - 1.0, 0.0]
		if only_trees:
			instance[15] = planting._card[kind] + 1.0
			(cards.get_or_add(group, []) as Array).append_array(instance)
			return
		var cell: Vector2i = Vector2i(floori(x / MapPlanting.CELL), floori(z / MapPlanting.CELL))
		if not cells.has(cell):
			cells[cell] = {}
		var key: int = MapPlanting.key_of(kind, group)
		var lists: Dictionary = cells[cell]
		var spread: Vector2 = heights.get(cell, Vector2(y, y))
		heights[cell] = Vector2(minf(spread.x, y), maxf(spread.y, y + planting._tall[kind] * size.y))
		if not lists.has(key):
			lists[key] = []
		(lists[key] as Array).append_array(instance)
		var slot: int = planting._card[kind]
		if slot >= 0:
			if not cards.has(group):
				cards[group] = []
			instance[15] = slot + 1.0
			(cards[group] as Array).append_array(instance)
		else:
			if not far.has(key):
				far[key] = []
			(far[key] as Array).append_array(instance)
		if planting._solid[kind] > 0.0:
			solids.append([planting._kinds[kind], Transform3D(basis, Vector3(x, y, z))])

	func result() -> Dictionary:
		var packed_cells: Dictionary = {}
		for cell: Vector2i in cells:
			var lists: Dictionary = {}
			for key: int in cells[cell]:
				lists[key] = PackedFloat32Array(cells[cell][key])
			packed_cells[cell] = lists
		var packed_cards: Dictionary = {}
		for group: int in cards:
			packed_cards[group] = PackedFloat32Array(cards[group])
		var packed_far: Dictionary = {}
		for key: int in far:
			packed_far[key] = PackedFloat32Array(far[key])
		if low > high:
			low = 0.0
			high = 0.0
		return {"cells": packed_cells, "heights": heights, "cards": packed_cards, "far": packed_far, "solids": solids,
				"bounds": AABB(Vector3(area.position.x - 8.0, low - 3.0, area.position.y - 8.0),
						Vector3(area.size.x + 16.0, high - low + 6.0, area.size.y + 16.0))}


# What the ground is like.

## 1 on the flat, low floor of the valley.
func _floorness(y: float, slope: float) -> float:
	var floor_rules: Dictionary = _rules["valley_floor"]
	var heights: Array = floor_rules["height"]
	var slopes: Array = floor_rules["slope_deg"]
	return (1.0 - smoothstep(heights[0], heights[1], y)) * (1.0 - smoothstep(slopes[0], slopes[1], slope))


## 1 on the damp ground by a lake, where the rules have a "shore": {water: its level, below, fade: m, trees, tree_tint, grass, grass_tint}.
func _dampness(y: float) -> float:
	var shore: Dictionary = _rules.get("shore", {})
	if shore.is_empty():
		return 0.0
	return 1.0 - smoothstep(float(shore["below"]), float(shore["below"]) + float(shore["fade"]), y)


## 1 on bare rock and scree.
func _rockiness(x: float, z: float, slope: float) -> float:
	var word: int = _control[_post(x, z)]
	var slot: int = (word >> 22) & 31 if (word >> 14) & 255 > 127 else (word >> 27) & 31
	if _rock_slots.has(slot):
		return 1.0
	var slopes: Array = _rules["rock"]["slope_deg"]
	return smoothstep(slopes[0], slopes[1], slope)


## The bush cover, carried up to the edges of trails and roads: the map keeps a few metres bare
## there, where bush in fact leans in.
func _thickness(x: float, z: float) -> float:
	var cover: float = _bush(x, z)
	if _map_edge(x, z) < EDGE_FAR:
		cover = maxf(cover, 0.9 * maxf(maxf(_bush(x + 6.0, z), _bush(x - 6.0, z)),
				maxf(_bush(x, z + 6.0), _bush(x, z - 6.0))))
	return cover


## Positive in a gully, negative on a spur.
func _hollow(x: float, z: float) -> float:
	var i: int = clampi(roundi(z + _half_deep), 8, _deep - 9) * _size + clampi(roundi(x + _half), 8, _size - 9)
	return (_heights[i + 8] + _heights[i - 8] + _heights[i + 8 * _size] + _heights[i - 8 * _size]) * 0.25 - _heights[i]


## Where x, z lies among the tea, whose rows run along the first number; they bend a little, as rows on a hill do.
func _tea_at(x: float, z: float) -> Vector2:
	var at: Vector2 = Vector2(x, z).rotated(TEA_TURN)
	return Vector2(at.x, at.y + TEA_BEND * sin(at.x * TEA_WAVE))


## Whether tea grows there. The rules' "tea": {kinds, tints, share: of the fields that are tea, field: m from one to
## the next, lane: m the pickers have between two, slope_deg: none grows on steeper ground, away: [[x, z, r]] where it
## keeps out of a town, land: strips as for the farms, outside of which none grows}. With "lanes" the pickers' ways count as well.
func _in_tea(x: float, z: float, lanes: bool = false) -> bool:
	if _tea.is_empty() or not _tealand.is_empty() and not _told(_tealand, x, z):
		return false
	var at: Vector2 = _tea_at(x, z)
	var field: float = _tea["field"]
	var cell: Vector2i = Vector2i((at / field).floor())
	if posmod(hash(Vector3i(cell.x, cell.y, _seed)), 1000) >= float(_tea["share"]) * 1000.0:
		return false
	var inside: Vector2 = at - Vector2(cell) * field
	var lane: float = float(_tea["lane"]) * 0.5
	if not lanes and minf(minf(inside.x, inside.y), minf(field - inside.x, field - inside.y)) < lane:
		return false
	for town: Array in _tea["away"]:
		if Vector2(x - town[0], z - town[1]).length_squared() < float(town[2]) * float(town[2]):
			return false
	return _slope(x, z) < float(_tea["slope_deg"])


## Whether a field is there, of tea or of a farm: no weeds, bush or boulders stand in it.
func _in_crop(x: float, z: float) -> bool:
	return _in_tea(x, z) or _farm_at(x, z) >= 0


## How the fields of a block lie: the turn of their rows.
func _block_turn(block: Vector2i) -> float:
	return posmod(hash(Vector3i(block.x, block.y, _seed + 31)), 1000) * 0.001 * PI


static func _field_key(block: Vector2i, field: Vector2i, salt: int) -> Vector4i:
	return Vector4i(block.x * 4099 + block.y, field.x, field.y, salt)


## What grows on a field, as a place in the rules' "crops", or -1 where it lies fallow.
func _crop_of(block: Vector2i, field: Vector2i) -> int:
	var roll: float = posmod(hash(_field_key(block, field, _seed)), 10000) * 0.0001
	var crops: Array = _farms["crops"]
	for i: int in crops.size():
		roll -= float(crops[i]["share"])
		if roll < 0.0:
			return i
	return -1


## The crop that grows there, or -1. The rules' "farms": {field: [m along the rows, m across them], lane: m left between
## two, slope_deg: none lies on steeper ground, land: [[west, north, east]] strips of LAND metres outside of which none lies, above: m, none lies lower, away: [[x, z, r]] as for the tea, crops: [{share: of all fields, kinds,
## tints, row: m from row to row, along: m from plant to plant, trees: true for an orchard, size: how large they are}], edges: [{share: of all fields, kind, step: m}] what
## stands in a line along one side}.
func _farm_at(x: float, z: float) -> int:
	if _farms.is_empty():
		return -1
	var block := Vector2i(floori(x / FARM_BLOCK), floori(z / FARM_BLOCK))
	var at: Vector2 = Vector2(x, z).rotated(_block_turn(block))
	var wide := Vector2(_farms["field"][0], _farms["field"][1])
	var field: Vector2i = Vector2i((at / wide).floor())
	var crop: int = _crop_of(block, field)
	if crop < 0:
		return -1
	var inside: Vector2 = at - Vector2(field) * wide
	if minf(minf(inside.x, inside.y), minf(wide.x - inside.x, wide.y - inside.y)) < float(_farms["lane"]) * 0.5:
		return -1
	return crop if _farm_ground(x, z) else -1


## Whether the map has a forest there, which is where the cover is closed, and the rules say what it is of.
func _in_forest(x: float, z: float) -> bool:
	return _rules.get("trees", {}).has("forest") and _bush(x, z) > 0.95


func _farm_ground(x: float, z: float) -> bool:
	if not _farmland.is_empty() and not _told(_farmland, x, z) or _told(_marshland, x, z):
		return false
	for town: Array in _farms.get("away", []):
		if Vector2(x - town[0], z - town[1]).length_squared() < float(town[2]) * float(town[2]):
			return false
	if _heights[_post(x, z)] < float(_farms.get("above", -INF)):
		return false
	if _in_forest(x, z) or _in_tea(x, z, true): # nobody ploughs the forest, nor between the tea
		return false
	return _slope(x, z) < float(_farms["slope_deg"])


## A byte for each square of LAND metres, 1 in those that the strips of the rules' "land" cover: [[west, north, east]].
func _squares_of(rules: Dictionary) -> PackedByteArray:
	var squares := PackedByteArray()
	if rules.has("land"):
		squares.resize((_size / LAND) * (_deep / LAND))
		for strip: Array in rules["land"]:
			var line: int = (int(strip[1]) + _half_deep) / LAND * (_size / LAND)
			for column: int in range((int(strip[0]) + _half) / LAND, (int(strip[2]) + _half + LAND / 2) / LAND):
				squares[line + column] = 1
	return squares


func _told(squares: PackedByteArray, x: float, z: float) -> bool:
	if squares.is_empty():
		return false
	var at := Vector2i(floori(x) + _half, floori(z) + _half_deep)
	return at.x >= 0 and at.y >= 0 and at.x < _size and at.y < _deep and squares[at.y / LAND * (_size / LAND) + at.x / LAND] == 1


## Closed stands of reed in the swamps, with pools of low growth between them. The rules' "marsh": {kinds: with their shares,
## step: m from plant to plant, tints, size: [least, most]}; the map data says where.
func _marsh_reeds(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var step: float = _marsh["step"]
	var size: Array = _marsh["size"]
	var tints: Array = _marsh["tints"]
	for column: int in range(floori(out.area.position.x / step), ceili(out.area.end.x / step)):
		for row: int in range(floori(out.area.position.y / step), ceili(out.area.end.y / step)):
			var x: float = (column + 0.5) * step
			var z: float = (row + 0.5) * step
			if not _told(_marshland, x, z):
				continue
			out.seed_cell(column, row, 14)
			x += rng.randf_range(-0.45, 0.45) * step
			z += rng.randf_range(-0.45, 0.45) * step
			if not out.area.has_point(Vector2(x, z)) or _patches.get_noise_2d(x * 0.5, z * 0.5 + 300.0) > 0.28:
				continue
			if clearance(x, z) < 2.5 or is_low(x, z):
				continue
			var grown: float = rng.randf_range(size[0], size[1]) * (1.0 + 0.35 * _patches.get_noise_2d(x * 0.2, z * 0.2))
			var kind: int = _index[_weighted(_marsh["kinds"], rng.randf())]
			out.add(kind, SHRUB, x, height_at(x, z) - 0.05, z, Vector2(grown, grown), rng.randf() * TAU, 0.3, _colour(tints[rng.randi_range(0, tints.size() - 1)]))


static func _colour(list: Array) -> Color:
	return Color(list[0], list[1], list[2])


func _weighted(table: Dictionary, roll: float) -> StringName:
	var total: float = 0.0
	for name: String in table:
		total += float(table[name])
	var left: float = roll * total
	for name: String in table:
		left -= float(table[name])
		if left <= 0.0:
			return StringName(name)
	return StringName(table.keys()[-1])


static func _total(table: Dictionary) -> float:
	var total: float = 0.0
	for name: String in table:
		total += float(table[name])
	return total


# Layers.

func _trees(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var bush_country: Dictionary = _rules["trees"]["escarpment"]
	var floor_country: Dictionary = _rules["trees"]["floor"]
	var greens: Array = _rules["bush"]["greens"]
	var cell_area: float = TREE_STEP * TREE_STEP / 100.0
	var groves: float = _rules["trees"].get("groves", 0.0)
	# Optional: what stands where the map has a forest, which is where the cover is closed.
	var forest: Dictionary = _rules["trees"].get("forest", {})
	var bamboo: Dictionary = _rules["trees"].get("bamboo", {}) # optional: it takes whole parts of the forest for itself
	for column: int in range(floori(out.area.position.x / TREE_STEP), ceili(out.area.end.x / TREE_STEP)):
		for row: int in range(floori(out.area.position.y / TREE_STEP), ceili(out.area.end.y / TREE_STEP)):
			out.seed_cell(column, row, 1)
			var x: float = (column + rng.randf()) * TREE_STEP
			var z: float = (row + rng.randf()) * TREE_STEP
			if not out.area.has_point(Vector2(x, z)):
				continue
			var roll: float = rng.randf()
			var pick: float = rng.randf()
			var size: float = rng.randf_range(0.8, 1.15)
			var y: float = height_at(x, z)
			var slope: float = _slope(x, z)
			var on_floor: bool = _floorness(y, slope) > pick
			var table: Dictionary = floor_country if on_floor else bush_country
			var chance: float = _total(table) * cell_area
			var tint: Color = Color(1.1, 1.18, 0.85)
			var damp: bool = on_floor and _dampness(y) > rng.randf() if _rules.has("shore") else false
			if damp:
				table = _rules["shore"]["trees"]
				chance = _total(table) * cell_area
				tint = _colour(_rules["shore"]["tree_tint"])
				size *= 1.25
			if not on_floor:
				var hollow: float = _hollow(x, z)
				chance *= clampf(0.9 + hollow * 0.6, 0.15, 1.8) * smoothstep(0.1, 0.5, _thickness(x, z))
				tint = _colour(greens[rng.randi_range(0, greens.size() - 1)])
			var wood: bool = _in_forest(x, z)
			if wood:
				table = bamboo if not bamboo.is_empty() and _patches.get_noise_2d(x * 0.22 - 400.0, z * 0.22) > -0.05 else forest
				chance = _total(table) * cell_area
				size *= 1.2
				tint = _colour(greens[rng.randi_range(0, greens.size() - 1)])
			# In wet hills trees stand in groves, dark and closed, with fields between them.
			if groves > 0.0 and not wood:
				chance *= lerpf(1.0, lerpf(0.3, 3.0, smoothstep(-0.12, 0.22, _patches.get_noise_2d(x * 0.35 + 900.0, z * 0.35))), groves)
			if roll > chance or _rockiness(x, z, slope) > 0.7 or is_low(x, z) or _told(_marshland, x, z) or pick > 0.12 and _in_crop(x, z):
				continue
			var kind: int = _index[_weighted(table, rng.randf())]
			if not _solid_room(x, z, _solid[kind] * size) or clearance(x, z) < 2.2:
				continue
			out.add(kind, TREE, x, y - 0.03, z, Vector2(size, size), rng.randf() * TAU, 0.0, tint)


## A belt of mangroves along a creek, closed, with bays left open. The rules' "mangroves": {kinds: with their shares,
## heights: [lowest, highest] of the ground they stand on, in: [[x0, z0, x1, z1]] the shores that have them, share: of these}.
func _mangroves(out: _Tile) -> void:
	var rules: Dictionary = _rules.get("mangroves", {})
	if rules.is_empty():
		return
	var rng: RandomNumberGenerator = out.rng
	var heights: Array = rules["heights"]
	for box: Array in rules["in"]:
		var here: Rect2 = Rect2(box[0], box[1], box[2] - box[0], box[3] - box[1]).intersection(out.area)
		if not here.has_area():
			continue
		for column: int in range(floori(here.position.x / MANGROVE_STEP), ceili(here.end.x / MANGROVE_STEP)):
			for row: int in range(floori(here.position.y / MANGROVE_STEP), ceili(here.end.y / MANGROVE_STEP)):
				out.seed_cell(column, row, 12)
				var x: float = (column + rng.randf()) * MANGROVE_STEP
				var z: float = (row + rng.randf()) * MANGROVE_STEP
				var y: float = height_at(x, z)
				if y < heights[0] or y > heights[1] or not here.has_point(Vector2(x, z)):
					continue
				if _patches.get_noise_2d(x * 0.12, z * 0.12 + 700.0) > (float(rules["share"]) - 0.5) * 0.9 or rng.randf() < 0.18:
					continue
				var kind: int = _index[_weighted(rules["kinds"], rng.randf())]
				if clearance(x, z) < 4.0:
					continue
				var size: float = rng.randf_range(0.78, 1.15)
				var light: float = rng.randf_range(0.88, 1.08)
				out.add(kind, TREE, x, y - 0.03, z, Vector2(size, size * rng.randf_range(0.9, 1.1)), rng.randf() * TAU, 0.0,
						Color(0.92 * light, 1.1 * light, 0.72 * light))


## The fields of the farms: rows of each one's crop, and what is planted along its edge.
func _farm_rows(out: _Tile) -> void:
	var wide := Vector2(_farms["field"][0], _farms["field"][1])
	var from: Vector2i = Vector2i((out.area.position / FARM_BLOCK).floor())
	var to: Vector2i = Vector2i((out.area.end / FARM_BLOCK).ceil())
	for bx: int in range(from.x, to.x):
		for bz: int in range(from.y, to.y):
			var block := Vector2i(bx, bz)
			var here: Rect2 = Rect2(Vector2(block) * FARM_BLOCK, Vector2(FARM_BLOCK, FARM_BLOCK)).intersection(out.area)
			if not here.has_area():
				continue
			var turn: float = _block_turn(block)
			var box := Rect2(here.position.rotated(turn), Vector2.ZERO)
			for corner: Vector2 in [Vector2(here.end.x, here.position.y), Vector2(here.position.x, here.end.y), here.end]:
				box = box.expand(corner.rotated(turn))
			for fx: int in range(floori(box.position.x / wide.x), ceili(box.end.x / wide.x)):
				for fz: int in range(floori(box.position.y / wide.y), ceili(box.end.y / wide.y)):
					var field := Vector2i(fx, fz)
					var crop: int = _crop_of(block, field)
					if crop >= 0:
						_farm_field(out, here, turn, Rect2(Vector2(field) * wide, wide), crop, posmod(hash(_field_key(block, field, _seed + 17)), 9973))
					_farm_edge(out, here, turn, Rect2(Vector2(field) * wide, wide), posmod(hash(_field_key(block, field, _seed + 5)), 10000) * 0.0001)


func _farm_field(out: _Tile, here: Rect2, turn: float, field: Rect2, crop: int, roll: int) -> void:
	var what: Dictionary = _farms["crops"][crop]
	var kinds: Array = what["kinds"]
	var tints: Array = what["tints"]
	# A field is sown in one week, of one seed: one age and one green all over.
	var kind: int = _index[StringName(kinds[roll % kinds.size()])]
	var tint: Color = _colour(tints[(roll / 7) % tints.size()])
	var grown: float = 0.88 + 0.24 * ((roll % 101) / 100.0)
	var row: float = what["row"]
	var along: float = what["along"]
	var lane: float = float(_farms["lane"]) * 0.5
	var rows: int = floori((field.size.y - 2.0 * lane) / row)
	var count: int = floori((field.size.x - 2.0 * lane) / along)
	for r: int in rows:
		for n: int in count:
			var at: Vector2 = (field.position + Vector2(lane + (n + 0.5) * along, lane + (r + 0.5) * row)).rotated(-turn)
			if not here.has_point(at) or clearance(at.x, at.y) < 2.0 or not _farm_ground(at.x, at.y):
				continue
			if _rockiness(at.x, at.y, _slope(at.x, at.y)) > 0.7 or _tall[kind] > LOW_HEIGHT and is_low(at.x, at.y):
				continue
			out.seed_cell(roundi(at.x * 10.0), roundi(at.y * 10.0), 8)
			if out.rng.randf() < 0.03: # a gap where nothing came up
				continue
			var size: float = out.rng.randf_range(0.92, 1.08) * float(what.get("size", 1.0))
			if what.get("trees", false) and not _solid_room(at.x, at.y, _solid[kind] * size):
				continue
			out.add(kind, TREE if what.get("trees", false) else SHRUB, at.x, height_at(at.x, at.y) - 0.03, at.y, Vector2(size, size * grown),
					turn + (PI if out.rng.randf() < 0.5 else 0.0), 0.5, tint)


func _farm_edge(out: _Tile, here: Rect2, turn: float, field: Rect2, roll: float) -> void:
	for edge: Dictionary in _farms.get("edges", []):
		roll -= float(edge["share"])
		if roll >= 0.0:
			continue
		var kind: int = _index[StringName(edge["kind"])]
		var step: float = edge["step"]
		var close: bool = edge.get("close", false) # a hedge: each length turned along the line and touching the next
		for n: int in floori(field.size.x / step):
			var at: Vector2 = (field.position + Vector2((n + 0.5) * step, 0.0)).rotated(-turn)
			if not here.has_point(at):
				continue
			out.seed_cell(roundi(at.x * 10.0), roundi(at.y * 10.0), 9)
			var size: float = out.rng.randf_range(0.95, 1.05) if close else out.rng.randf_range(0.7, 1.2)
			if not close:
				at += Vector2(out.rng.randf_range(-0.5, 0.5), out.rng.randf_range(-0.4, 0.4))
				if not here.has_point(at) or out.rng.randf() < 0.15:
					continue
			if clearance(at.x, at.y) < 2.0 or not _farm_ground(at.x, at.y) or is_low(at.x, at.y):
				continue
			if _solid[kind] > 0.0 and not _solid_room(at.x, at.y, _solid[kind] * size):
				continue
			out.add(kind, SHRUB, at.x, height_at(at.x, at.y) - 0.05, at.y, Vector2(size, size),
					turn if close else out.rng.randf() * TAU, 0.3 if close else 0.0, _colour(edge.get("tint", [1, 1, 1])))
		return


## Tea in rows, each bush touching the next.
func _tea_rows(out: _Tile) -> void:
	var kinds: Array = _tea["kinds"]
	var tints: Array = _tea["tints"]
	var box := Rect2(out.area.position.rotated(TEA_TURN), Vector2.ZERO)
	for corner: Vector2 in [Vector2(out.area.end.x, out.area.position.y), Vector2(out.area.position.x, out.area.end.y), out.area.end]:
		box = box.expand(corner.rotated(TEA_TURN))
	box = box.grow_individual(TEA_ALONG, TEA_BEND + TEA_ROW, TEA_ALONG, TEA_BEND + TEA_ROW)
	for column: int in range(floori(box.position.x / TEA_ALONG), ceili(box.end.x / TEA_ALONG)):
		var along: float = column * TEA_ALONG
		var bend: float = TEA_BEND * sin(along * TEA_WAVE)
		var yaw: float = TEA_TURN + atan(TEA_BEND * TEA_WAVE * cos(along * TEA_WAVE))
		for row: int in range(floori(box.position.y / TEA_ROW), ceili(box.end.y / TEA_ROW)):
			var at: Vector2 = Vector2(along, row * TEA_ROW - bend).rotated(-TEA_TURN)
			if not out.area.has_point(at) or not _in_tea(at.x, at.y) or clearance(at.x, at.y) < 2.0:
				continue
			out.seed_cell(column, row, 7)
			var size: float = out.rng.randf_range(0.94, 1.06)
			var kind: int = _index[StringName(kinds[out.rng.randi_range(0, kinds.size() - 1)])]
			# One field is plucked today, the next one next week: each has its own green.
			var field: Vector2i = Vector2i((_tea_at(at.x, at.y) / float(_tea["field"])).floor())
			var tint: Color = _colour(tints[posmod(hash(Vector2i(field.y, field.x)), tints.size())])
			out.add(kind, SHRUB, at.x, height_at(at.x, at.y) - 0.03, at.y, Vector2(size, size),
					yaw + (PI if out.rng.randf() < 0.5 else 0.0), 0.8, tint)


## Trees and bushes that people have planted beside their houses. The rules' "yards": {trees: {kind: weight}, share: of
## the houses that have one, bushes: {kind: weight}, bush_share, tint}. The map calls a swept yard bare, so
## these look at the walls and the roads themselves.
func _yard_plants(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var tint: Color = _colour(_yards.get("tint", [1, 1, 1]))
	var near: Rect2 = out.area.grow(YARD_REACH)
	for column: int in range(floori(near.position.x / HOME_CELL), ceili(near.end.x / HOME_CELL)):
		for row: int in range(floori(near.position.y / HOME_CELL), ceili(near.end.y / HOME_CELL)):
			for house: Array in _homes.get(Vector2i(column, row), []):
				# From the house, not the tile: whatever tile it falls in, it is the same tree.
				out.seed_cell(roundi(house[0] * 10.0), roundi(house[1] * 10.0), 10)
				for far: float in [3.0, 18.0]:
					_yard_plant(out, rng, house, true, far, tint)
					_yard_plant(out, rng, house, false, 3.0, tint)
	if _yards.has("rows"):
		_street_trees(out, tint)


## Places for trees on both sides of a road, x and z, with a number from 0 to 1 that all of one road share.
static func beside(road: Array, half: float) -> PackedVector3Array:
	var spots := PackedVector3Array()
	var own: float = absi(hash(Vector2i(roundi(road[0][0]), roundi(road[0][1])))) % 1000 / 1000.0
	var run: float = ROW_STEP * 0.5
	for n: int in range(1, road.size()):
		var last := Vector2(road[n - 1][0], road[n - 1][1])
		var here := Vector2(road[n][0], road[n][1])
		run += last.distance_to(here)
		if run < ROW_STEP:
			continue
		run = 0.0
		var aside: Vector2 = (here - last).normalized().orthogonal() * (half + ROW_OUT)
		for at: Vector2 in [here + aside, here - aside]:
			spots.append(Vector3(at.x, at.y, own))
	return spots


## Trees in rows along the paved streets, one kind to a street. The yards' "rows": {kind: weight}, row_share: of the
## places that have their tree. Only where houses stand: outside a town the road runs through open country.
func _street_trees(out: _Tile, tint: Color) -> void:
	var area: Rect2 = out.area
	for column: int in range(floori(area.position.x / HOME_CELL), ceili(area.end.x / HOME_CELL)):
		for row: int in range(floori(area.position.y / HOME_CELL), ceili(area.end.y / HOME_CELL)):
			for spot: Vector3 in _rows.get(Vector2i(column, row), PackedVector3Array()):
				var at := Vector2(spot.x, spot.y)
				out.seed_cell(roundi(at.x * 10.0), roundi(at.y * 10.0), 11)
				if not area.has_point(at) or out.rng.randf() > float(_yards.get("row_share", 0.0)):
					continue
				var wall: float = _wall_distance(at)
				if wall < 1.2 or _houses_about(at, ROW_HOUSE) < ROW_HOUSES or _road_distance(at) < YARD_ROAD or line_clearance(at.x, at.y) < YARD_ROAD:
					continue
				if is_low(at.x, at.y) or _slope(at.x, at.y) > 25.0:
					continue
				var size: float = out.rng.randf_range(0.8, 1.05)
				out.add(_index[_weighted(_yards["rows"], spot.z)], TREE, at.x, height_at(at.x, at.y) - 0.05, at.y,
						Vector2(size, size), out.rng.randf() * TAU, 0.0, tint)


func _yard_plant(out: _Tile, rng: RandomNumberGenerator, house: Array, tree: bool, far: float, tint: Color) -> void:
	# Every number is drawn each time, so that one plant left out does not move the next.
	var roll: float = rng.randf()
	var pick: float = rng.randf()
	var side: int = rng.randi_range(0, 2)
	var off: float = rng.randf()
	var aside: float = rng.randf_range(-0.5, 0.5)
	var size: float = rng.randf_range(0.7, 1.05)
	var yaw: float = rng.randf() * TAU
	if roll > float(_yards.get("share" if tree else "bush_share", 0.0)) * 0.5: # two are tried
		return
	var kind: int = _index[_weighted(_yards["trees" if tree else "bushes"], pick)]
	var room: float = 2.0 if tree else _radius[kind] * size * 0.6 + 0.3 # m from the wall
	var front := Vector2(sin(house[2]), cos(house[2]))
	var along := Vector2(front.y, -front.x)
	var out_of: Vector2 = [-front, along, -along][side] # behind it or beside it, never before its door
	var deep: float = (house[4] if side == 0 else house[3]) * 0.5
	var wide: float = house[3] if side == 0 else house[4]
	var at: Vector2 = Vector2(house[0], house[1]) + out_of * (deep + room + off * far) + out_of.orthogonal() * wide * aside
	if at.distance_squared_to(Vector2(house[0], house[1])) > YARD_REACH * YARD_REACH or not out.area.has_point(at):
		return
	if _wall_distance(at) < room or _road_distance(at) < YARD_ROAD or line_clearance(at.x, at.y) < YARD_ROAD:
		return
	if is_low(at.x, at.y) or _slope(at.x, at.y) > 25.0 or _in_crop(at.x, at.y):
		return
	out.add(kind, TREE if tree else SHRUB, at.x, height_at(at.x, at.y) - 0.05, at.y, Vector2(size, size), yaw, 0.0, tint)


## Metres to the wall of the nearest house, for places no further than a square from one.
func _wall_distance(at: Vector2) -> float:
	var best: float = INF
	var cell := Vector2i((at / HOME_CELL).floor())
	for x: int in range(cell.x - 3, cell.x + 4):
		for z: int in range(cell.y - 3, cell.y + 4):
			for house: Array in _homes.get(Vector2i(x, z), []):
				var from: Vector2 = (at - Vector2(house[0], house[1])).rotated(house[2])
				best = minf(best, Vector2(maxf(absf(from.x) - house[3] * 0.5, 0.0), maxf(absf(from.y) - house[4] * 0.5, 0.0)).length())
	return best


func _houses_about(at: Vector2, reach: float) -> int:
	var count: int = 0
	var low := Vector2i(((at - Vector2(reach, reach)) / HOME_CELL).floor())
	var high := Vector2i(((at + Vector2(reach, reach)) / HOME_CELL).floor())
	for x: int in range(low.x, high.x + 1):
		for z: int in range(low.y, high.y + 1):
			for house: Array in _homes.get(Vector2i(x, z), []):
				count += 1 if at.distance_squared_to(Vector2(house[0], house[1])) < reach * reach else 0
	return count


## Metres to the edge of the nearest road.
func _road_distance(at: Vector2) -> float:
	var best: float = INF
	var cell := Vector2i((at / HOME_CELL).floor())
	for x: int in range(cell.x - 1, cell.x + 2):
		for z: int in range(cell.y - 1, cell.y + 2):
			for point: Vector3 in _tarmac.get(Vector2i(x, z), PackedVector3Array()):
				best = minf(best, at.distance_to(Vector2(point.x, point.y)) - point.z)
	return best


func _thicket(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var bush: Dictionary = _rules["bush"]
	var kinds: Array = bush["kinds"]
	var dull: Array = bush["dull"]
	var greens: Array = bush["greens"]
	var shrubs: Dictionary = _rules["floor_shrubs"]
	# Optional: {share, kinds: {kind: weight}, tint}, the thin undergrowth in the shade of a forest.
	var shade: Dictionary = bush.get("shade", {})
	var worn: Array = _rules.get("shrub_tints", []) # dry country wears its shrubs duller
	var shrub_chance: float = _total(shrubs) * BUSH_STEP * BUSH_STEP / 100.0
	for column: int in range(floori(out.area.position.x / BUSH_STEP), ceili(out.area.end.x / BUSH_STEP)):
		for row: int in range(floori(out.area.position.y / BUSH_STEP), ceili(out.area.end.y / BUSH_STEP)):
			out.seed_cell(column, row, 2)
			var x: float = (column + rng.randf()) * BUSH_STEP
			var z: float = (row + rng.randf()) * BUSH_STEP
			if not out.area.has_point(Vector2(x, z)):
				continue
			var thick: float = _thickness(x, z)
			if thick < 0.04:
				continue
			var clear: float = clearance(x, z)
			if clear < 0.35 or _in_crop(x, z):
				continue
			var y: float = height_at(x, z)
			var slope: float = _slope(x, z)
			var floorness: float = _floorness(y, slope)
			var size: float = rng.randf_range(0.7, 1.3)
			var width: float = rng.randf_range(0.85, 1.18)
			var height: float = rng.randf_range(0.75, 1.25)
			var group: int = BUSH
			var kind: int = 0
			var tint: Color = Color.WHITE
			var rocky: float = _rockiness(x, z, slope)
			var bare: float = 1.0 - 0.65 * rocky
			size *= 1.0 - 0.3 * rocky
			if not shade.is_empty() and _in_forest(x, z):
				if rng.randf() > float(shade["share"]) * bare:
					continue
				kind = _index[_weighted(shade["kinds"], rng.randf())]
				group = SHRUB
				tint = _colour(shade["tint"])
			elif rng.randf() < floorness:
				# The valley floor: scattered grey-green shrubs, clumped where the cover is higher.
				if rng.randf() > shrub_chance * bare * (0.3 + 2.0 * thick):
					continue
				kind = _index[_weighted(shrubs, rng.randf())]
				group = SHRUB
				size = rng.randf_range(0.65, 1.1)
				if not worn.is_empty():
					tint = _colour(worn[posmod(hash(Vector2i(column, row)), worn.size())])
			else:
				if rng.randf() > smoothstep(0.05, 0.45, thick) * bare:
					continue
				var hollow: float = _hollow(x, z)
				var choice: float = rng.randf()
				var zone: float = _species.get_noise_2d(x, z) * 2.2 + (choice - 0.5) * 1.1
				var name: String = kinds[clampi(floori((zone + 0.9) / 1.8 * kinds.size()), 0, kinds.size() - 1)]
				tint = _colour(greens[rng.randi_range(0, greens.size() - 1)])
				var altitude: float = clampf((y - 150.0) / 450.0, 0.0, 1.0)
				size *= 1.0 + clampf(hollow * 0.18, -0.2, 0.3)
				if _species.get_noise_2d(z * 1.7, x * 1.7) > altitude * 0.9 + 0.05:
					name = dull[0] if choice < 0.6 else dull[1]
					tint = Color(0.7, 0.8, 0.66)
					size *= 0.82
				elif hollow > 0.6:
					tint = Color(tint.r * 0.82, tint.g * 0.86, tint.b * 0.86)
				kind = _index[StringName(name)]
			# Smaller towards an edge, so that it steps down to the grass and leans in.
			size *= lerpf(0.5, 1.0, clampf(clear / 3.5, 0.0, 1.0))
			if is_low(x, z):
				size = minf(size, LOW_HEIGHT / (_tall[kind] * height))
			var reach: float = _radius[kind] * size * width
			# Never over the riding line: at most a little past its edge.
			if clear < reach * 0.6:
				size *= clear / (reach * 0.6)
				if size < 0.2:
					continue
			var sink: float = minf((0.1 + slope * 0.006) * size, 0.5)
			out.add(kind, group, x, y - sink, z, Vector2(size * width, size * height), rng.randf() * TAU,
					0.0, tint)


func _boulders(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var kinds: Array = _rules["boulders"]
	# Optional: on a cliff nothing loose stays up.
	var steepest: float = _rules["rock"].get("boulders_below_deg", 90.0)
	var loose: float = _rules["rock"].get("on_the_floor", 0.07)
	# Optional: how much of a flow of lava is broken up into loose dark blocks.
	var lava: float = _rules["rock"].get("lava", 0.0)
	var from: Vector2i = Vector2i((out.area.position / ROCK_STEP).floor()) - Vector2i.ONE
	var to: Vector2i = Vector2i((out.area.end / ROCK_STEP).ceil()) + Vector2i.ONE
	for column: int in range(from.x, to.x):
		for row: int in range(from.y, to.y):
			out.seed_cell(column, row, 3)
			var cx: float = (column + rng.randf()) * ROCK_STEP
			var cz: float = (row + rng.randf()) * ROCK_STEP
			var roll: float = rng.randf()
			if not out.area.grow(7.0).has_point(Vector2(cx, cz)):
				continue
			var slope: float = _slope(cx, cz)
			var rocky: float = _rockiness(cx, cz, slope)
			var chance: float = lerpf(0.035, 0.6, rocky)
			if _floorness(height_at(cx, cz), slope) > 0.5:
				chance = loose
			elif _hollow(cx, cz) < -0.5:
				chance += 0.15
			var flow: bool = lava > 0.0 and slope < 30.0 and _rockiness(cx, cz, 0.0) > 0.4
			if flow:
				chance = lava
			if roll > chance or _in_crop(cx, cz):
				continue
			for i: int in rng.randi_range(4, 9) if flow else rng.randi_range(2, 6):
				var x: float = cx + rng.randf_range(-4.5, 4.5)
				var z: float = cz + rng.randf_range(-4.5, 4.5)
				var size: float = rng.randf_range(0.8, 1.7)
				var name: String = kinds[rng.randi_range(0, kinds.size() - 1)]
				var tint: Color = Color(rng.randf_range(1.3, 1.6), rng.randf_range(1.05, 1.2),
						rng.randf_range(0.72, 0.88))
				if _rules["rock"].has("grey"): # a mountain of old grey lava
					tint = Color(0.66, 0.72, 0.78) * rng.randf_range(0.75, 1.1)
				if flow:
					size *= rng.randf_range(0.45, 1.0)
					tint = Color(0.36, 0.37, 0.39) * rng.randf_range(0.8, 1.2)
				var yaw: float = rng.randf() * TAU
				var kind: int = _index[StringName(name)]
				if not out.area.has_point(Vector2(x, z)) or not _solid_room(x, z, _radius[kind] * size):
					continue
				if is_low(x, z) and _tall[kind] * size > LOW_HEIGHT:
					continue
				if _slope(x, z) > steepest:
					continue
				var group: int = ROCK_BIG if _radius[kind] > 0.6 and name != "rock_slab" else ROCK_SMALL
				out.add(kind, group, x, height_at(x, z) - 0.08 * size, z, Vector2(size, size), yaw, 0.6, tint)


func _grass(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var grass: Dictionary = _rules["grass"]
	var green: Array = grass["green"]
	var dry: Array = grass["dry"]
	var green_tint: Color = _colour(grass["green_tint"])
	var dry_tint: Color = _colour(grass["dry_tint"])
	var dense: float = grass.get("dense", 0.62) # how closed the grass of the floor is
	var tall: float = grass.get("tall", 1.0)
	for column: int in range(floori(out.area.position.x / GRASS_STEP), ceili(out.area.end.x / GRASS_STEP)):
		for row: int in range(floori(out.area.position.y / GRASS_STEP), ceili(out.area.end.y / GRASS_STEP)):
			out.seed_cell(column, row, 4)
			var x: float = (column + rng.randf()) * GRASS_STEP
			var z: float = (row + rng.randf()) * GRASS_STEP
			if not out.area.has_point(Vector2(x, z)) or clearance(x, z) < 0.3 or _in_crop(x, z):
				continue
			var thick: float = _thickness(x, z)
			var y: float = height_at(x, z)
			var slope: float = _slope(x, z)
			var on_floor: bool = _floorness(y, slope) > rng.randf()
			var patch: float = _patches.get_noise_2d(x, z)
			# Under closed bush no grass shows.
			var chance: float = clampf(dense + patch * 1.1, 0.08, 0.96) if on_floor \
					else lerpf(0.85, 0.12, smoothstep(0.2, 0.75, thick))
			chance *= 1.0 - 0.85 * _rockiness(x, z, slope)
			if rng.randf() > chance or slope > SHEER:
				continue
			var names: Array = green
			var tint: Color = green_tint
			if on_floor:
				names = dry[clampi(floori((_species.get_noise_2d(x, z) + 0.6) / 1.2 * dry.size()), 0, dry.size() - 1)]
				tint = dry_tint
				if _rules.has("shore") and _dampness(y) > rng.randf():
					names = _rules["shore"]["grass"]
					tint = _colour(_rules["shore"]["grass_tint"])
			var name: String = names[rng.randi_range(0, names.size() - 1)]
			var size: float = rng.randf_range(0.6, 1.15) * clampf(1.0 + patch * 0.6, 0.7, 1.3) * (tall if on_floor else 1.0)
			# Wider than high: the tufts of a meadow lean into each other.
			out.add(_index[StringName(name)], GRASS, x, y - 0.02, z, Vector2(size * 1.35, size * 0.92), rng.randf() * TAU,
					0.3, tint)


## A band of tall grass along trails and roads.
func _verge(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var grass: Dictionary = _rules["grass"]
	var kinds: Array = grass["verge"]
	var tint: Color = _colour(grass["verge_tint"])
	var dry_tint: Color = _colour(grass["dry_tint"])
	for column: int in range(floori(out.area.position.x / VERGE_STEP), ceili(out.area.end.x / VERGE_STEP)):
		for row: int in range(floori(out.area.position.y / VERGE_STEP), ceili(out.area.end.y / VERGE_STEP)):
			var x: float = column * VERGE_STEP
			var z: float = row * VERGE_STEP
			if _map_edge(x, z) > 3.3:
				continue
			out.seed_cell(column, row, 5)
			x += rng.randf() * VERGE_STEP
			z += rng.randf() * VERGE_STEP
			if not out.area.has_point(Vector2(x, z)):
				continue
			var clear: float = clearance(x, z)
			if clear < 0.12 or clear > 2.8:
				continue
			# Slow noise along the road: tall stretches, short ones and a few gaps.
			var swell: float = _patches.get_noise_2d(x * 3.1, z * 3.1)
			if rng.randf() < clampf(-swell * 2.2 - 0.2, 0.0, 0.8) + 0.1 + 0.35 * smoothstep(1.6, 2.8, clear):
				continue
			var y: float = height_at(x, z)
			var slope: float = _slope(x, z)
			if rng.randf() < _rockiness(x, z, slope) * 0.8:
				continue
			var edge: bool = clear < 0.55
			var tall: bool = rng.randf() < (0.2 if edge else 0.6)
			var size: float = rng.randf_range(0.8, 1.2) * clampf(1.0 + swell * 1.1, 0.55, 1.4) * (0.6 if edge else 1.0)
			var kind: int = _index[StringName(kinds[0] if tall else kinds[1])]
			if is_low(x, z):
				size = minf(size, LOW_HEIGHT / _tall[kind])
			out.add(kind, GRASS, x, y - 0.02, z, Vector2(size, size), rng.randf() * TAU, 0.3,
					dry_tint if _floorness(y, slope) > 0.6 else tint)


func _ground_cover(out: _Tile) -> void:
	var rng: RandomNumberGenerator = out.rng
	var cover: int = _index[&"ground_cover"]
	var litter: int = _index[&"ground_litter"]
	for column: int in range(floori(out.area.position.x / GROUND_STEP), ceili(out.area.end.x / GROUND_STEP)):
		for row: int in range(floori(out.area.position.y / GROUND_STEP), ceili(out.area.end.y / GROUND_STEP)):
			out.seed_cell(column, row, 6)
			var x: float = (column + rng.randf()) * GROUND_STEP
			var z: float = (row + rng.randf()) * GROUND_STEP
			if not out.area.has_point(Vector2(x, z)):
				continue
			var roll: float = rng.randf()
			if roll > clampf(0.45 + _patches.get_noise_2d(x, z), 0.05, 0.8) or clearance(x, z) < 0.8 or _in_crop(x, z):
				continue
			var y: float = height_at(x, z)
			if _slope(x, z) > SHEER:
				continue
			if _floorness(y, _slope(x, z)) < 0.5 and _bush(x, z) > 0.75 and not (_rules["bush"].has("shade") and _in_forest(x, z)):
				continue
			var twiggy: bool = _patches.get_noise_2d(z * 2.0, x * 2.0) > 0.28
			var size: float = rng.randf_range(0.7, 1.2)
			out.add(litter if twiggy else cover, GROUND, x, y, z, Vector2(size, size), rng.randf() * TAU, 1.0,
					Color.WHITE)
