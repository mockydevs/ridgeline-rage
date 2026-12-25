class_name GroundTiles
extends Node3D
## The solid ground of a big map, made of height maps from one grid of posts 1 m apart. The ground under
## the lines a bike is meant to follow, and about whoever is there, exists at once; the rest comes a small
## piece a frame, the nearest first, because the physics engine takes milliseconds for each.
## Stands at the map's origin; every place here is in the map's own space.

const TILE: int = 256 ## metres per side of a tile
## Tiles start this far apart, so that they overlap by a metre: a ray straight down the shared edge
## of two height maps can slip between them.
const TILE_STEP: int = 255
## A tile that can wait is made of four pieces, which overlap too: they start this far apart.
const PIECE_STEP: int = 127
const PIECE: int = TILE - PIECE_STEP ## metres per side
const ABOUT: float = 60.0 ## m around a point within which the ground must be there

var _source: Image ## the posts, out to the end of the last tiles; let go when all is built
var _half: Vector2 = Vector2.ZERO
var _tiles: Vector2i = Vector2i.ZERO
var _waiting: Dictionary = {} # Vector2i of the first post -> true
var _order: Array[Vector2i] = [] ## the same, nearest last; may hold some that have been built since
var _frame: int = -1


## heights: the posts, FORMAT_RF, with post (i, j) at (i, j) - half metres. lines: built under at once.
func setup(heights: Image, half: Vector2, lines: Array[Curve3D], also: PackedVector3Array = []) -> void:
	_half = half
	var size: Vector2i = heights.get_size()
	_tiles = Vector2i(ceili(float(size.x) / TILE_STEP), ceili(float(size.y) / TILE_STEP))
	# The last tiles reach past the grid: its edge posts are repeated out to them.
	var reach: Vector2i = (_tiles - Vector2i.ONE) * TILE_STEP + Vector2i(TILE + 1, TILE + 1)
	_source = Image.create_empty(reach.x, reach.y, false, Image.FORMAT_RF)
	_source.blit_rect(heights, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	for row: int in range(size.y, reach.y):
		_source.blit_rect(heights, Rect2i(0, size.y - 1, size.x, 1), Vector2i(0, row))
	var last: Image = _source.get_region(Rect2i(size.x - 1, 0, 1, reach.y))
	for column: int in range(size.x, reach.x):
		_source.blit_rect(last, Rect2i(0, 0, 1, reach.y), Vector2i(column, 0))
	var wanted: Dictionary = {}
	for line: Curve3D in lines:
		for point: Vector3 in line.get_baked_points():
			for tile: Vector2i in _about(point):
				wanted[tile] = true
	for point: Vector3 in also:
		wanted[_tile_of(Vector2(point.x, point.z))] = true
	var middle: Vector2 = Vector2.ZERO
	if not lines.is_empty():
		var start: Vector3 = lines[0].sample_baked(0.0)
		middle = Vector2(start.x, start.z)
	for z: int in _tiles.y:
		for x: int in _tiles.x:
			var tile := Vector2i(x, z)
			if wanted.has(tile):
				_add(tile * TILE_STEP, TILE)
				continue
			for piece: Vector2i in _pieces(tile):
				_waiting[piece] = true
				_order.append(piece)
	_sort(middle)


func is_finished() -> bool:
	return _waiting.is_empty()


## Builds whatever is still to come, for those who cannot wait for it.
func finish() -> void:
	for piece: Vector2i in _waiting:
		_add(piece, PIECE)
	_done()


## Makes sure of the ground about these points now, and adds a little of the rest. Call it every physics step.
func step(points: PackedVector3Array) -> void:
	if _waiting.is_empty():
		return
	for point: Vector3 in points:
		for tile: Vector2i in _about(point):
			for piece: Vector2i in _pieces(tile):
				if _waiting.erase(piece):
					_add(piece, PIECE)
	# A slow frame makes several physics steps: it is not to be made slower still.
	var frame: int = Engine.get_process_frames()
	if frame != _frame:
		if _frame < 0 and not points.is_empty():
			_sort(Vector2(points[0].x, points[0].z))
		_frame = frame
		while not _order.is_empty():
			var piece: Vector2i = _order.pop_back()
			if _waiting.erase(piece):
				_add(piece, PIECE)
				break
	if _waiting.is_empty():
		_done()


func _done() -> void:
	_waiting.clear()
	_order.clear()
	_source = null


func _sort(at: Vector2) -> void:
	var post: Vector2 = at + _half - Vector2.ONE * PIECE * 0.5
	_order.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return post.distance_squared_to(a) > post.distance_squared_to(b))


func _tile_of(at: Vector2) -> Vector2i:
	return Vector2i(((at + _half) / TILE_STEP).floor()).clamp(Vector2i.ZERO, _tiles - Vector2i.ONE)


func _about(point: Vector3) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for corner: Vector2 in [Vector2(-ABOUT, -ABOUT), Vector2(ABOUT, -ABOUT), Vector2(-ABOUT, ABOUT), Vector2(ABOUT, ABOUT)]:
		var tile: Vector2i = _tile_of(Vector2(point.x, point.z) + corner)
		if not found.has(tile):
			found.append(tile)
	return found


static func _pieces(tile: Vector2i) -> Array[Vector2i]:
	var first: Vector2i = tile * TILE_STEP
	return [first, first + Vector2i(PIECE_STEP, 0), first + Vector2i(0, PIECE_STEP), first + Vector2i(PIECE_STEP, PIECE_STEP)]


## A square of ground with its first post here.
func _add(first: Vector2i, metres: int) -> void:
	# A HeightMapShape3D splits its cells along the other diagonal from the drawn terrain.
	# Turned a quarter turn, with its posts turned back to match, the two agree.
	var region: Image = _source.get_region(Rect2i(first, Vector2i(metres + 1, metres + 1)))
	region.rotate_90(CLOCKWISE)
	var shape := HeightMapShape3D.new()
	shape.map_width = metres + 1
	shape.map_depth = metres + 1
	shape.map_data = region.get_data().to_float32_array()
	var collider := CollisionShape3D.new()
	collider.name = "Collider"
	collider.shape = shape
	# A body each: one body for all would be rebuilt with every piece it gained.
	var body := StaticBody3D.new()
	body.name = "Ground_%d_%d" % [first.x, first.y]
	body.collision_layer = 1
	body.collision_mask = 0
	# Exactly a quarter turn: rounding would open a hair's gap between them.
	body.transform = Transform3D(Basis(Vector3(0, 0, -1), Vector3.UP, Vector3(1, 0, 0)),
			Vector3(first.x + metres * 0.5 - _half.x, 0.0, first.y + metres * 0.5 - _half.y))
	body.add_child(collider)
	add_child(body)
