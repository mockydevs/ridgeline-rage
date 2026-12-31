class_name GroundTiles
extends Node3D
## The solid ground of a big map, made of height maps from one grid of posts 1 m apart. The ground under
## the lines a bike is meant to follow, and about whoever is there, exists at once; the rest of what is near
## comes a small piece a frame, the nearest first, because the physics engine takes milliseconds for each.
## What is further off waits until somebody comes: a whole town's ground is thousands of pieces, and with every
## one that is added each step of the physics takes longer.
## Stands at the map's origin; every place here is in the map's own space.

const TILE: int = 256 ## metres per side of a tile
## Tiles start this far apart, so that they overlap by a metre: a ray straight down the shared edge
## of two height maps can slip between them.
const TILE_STEP: int = 255
## A tile that can wait is made of four pieces, which overlap too: they start this far apart.
const PIECE_STEP: int = 127
const PIECE: int = TILE - PIECE_STEP ## metres per side
const ABOUT: float = 60.0 ## m around a point within which the ground must be there
const NEARBY: float = 600.0 ## m around it within which it comes by itself
const MOVED: float = 150.0 ## m after which there is another look at what is near

var _posts: PackedFloat32Array = [] ## let go when all is built
var _size: Vector2i = Vector2i.ZERO ## how many there are of them each way
var _half: Vector2 = Vector2.ZERO
var _tiles: Vector2i = Vector2i.ZERO
var _waiting: Dictionary = {} # Vector2i of the first post -> true
var _order: Array[Vector2i] = [] ## the same, nearest last; may hold some that have been built since
var _frame: int = -1
var _looked: PackedVector3Array = [] ## from where it was last seen what is near


## posts: the heights, row after row of `across`, with post (i, j) at (i, j) - half metres; the map's own, not a copy.
## lines: built under at once.
func setup(posts: PackedFloat32Array, across: int, half: Vector2, lines: Array[Curve3D], also: PackedVector3Array = []) -> void:
	_half = half
	_posts = posts
	@warning_ignore("integer_division")
	_size = Vector2i(across, posts.size() / across)
	_tiles = Vector2i(ceili(float(_size.x) / TILE_STEP), ceili(float(_size.y) / TILE_STEP))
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


## Makes sure of the ground about these points now, and adds a little of what is near them. Call it every physics step.
## Without any points there is nobody to be near to, and all of it comes.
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
		_frame = frame
		if _has_moved(points):
			_look_about(points)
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
	_posts = []


func _has_moved(points: PackedVector3Array) -> bool:
	for point: Vector3 in points:
		var known: bool = false
		for before: Vector3 in _looked:
			known = known or before.distance_squared_to(point) < MOVED * MOVED
		if not known:
			return true
	return false


## Puts what is near these points in order.
func _look_about(points: PackedVector3Array) -> void:
	_looked = points.duplicate()
	var near: Dictionary = {}
	for point: Vector3 in points:
		var at := Vector2(point.x, point.z)
		var first: Vector2i = _tile_of(at - Vector2.ONE * NEARBY)
		var last: Vector2i = _tile_of(at + Vector2.ONE * NEARBY)
		for z: int in range(first.y, last.y + 1):
			for x: int in range(first.x, last.x + 1):
				for piece: Vector2i in _pieces(Vector2i(x, z)):
					if _waiting.has(piece):
						near[piece] = true
	_order.assign(near.keys())
	_sort(Vector2(points[0].x, points[0].z))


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


## A square of posts from here on. Past the edge of the map its last ones are repeated: the last tiles reach over it.
func _region(first: Vector2i, across: int) -> Image:
	var cut: PackedFloat32Array = []
	var inside: int = clampi(_size.x - first.x, 0, across)
	for row: int in range(first.y, first.y + across):
		var start: int = mini(row, _size.y - 1) * _size.x
		cut.append_array(_posts.slice(start + first.x, start + first.x + inside))
		for past: int in across - inside:
			cut.append(_posts[start + _size.x - 1])
	return Image.create_from_data(across, across, false, Image.FORMAT_RF, cut.to_byte_array())


## A square of ground with its first post here.
func _add(first: Vector2i, metres: int) -> void:
	# A HeightMapShape3D splits its cells along the other diagonal from the drawn terrain.
	# Turned a quarter turn, with its posts turned back to match, the two agree.
	var region: Image = _region(first, metres + 1)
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
