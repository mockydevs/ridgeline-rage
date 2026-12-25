class_name TownWays
extends RefCounted
## The dry ground round a place, in squares, to find ways round water, houses and stalls. It is looked at
## a little each frame, so nothing halts for it.

const CELL: float = 1.5 ## m
const HALF: int = 40 ## squares to each side
const EACH: int = 220 ## squares looked at in a frame
const STEP_UP: float = 0.9 ## m between two squares that nobody climbs

var dry: Callable ## (Vector3) -> bool; none, everywhere
var height: Callable ## (Vector3) -> m; none, flat
var centre := Vector3.INF

var _grid := AStarGrid2D.new()
var _next: int = -1
var _high: PackedFloat32Array
var _box := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(CELL * 0.8, 0.9, CELL * 0.8)
	_box.shape = shape
	_box.collision_mask = 1


## Begins to look round a place.
func begin(at: Vector3) -> void:
	centre = at
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(-HALF, -HALF, HALF * 2 + 1, HALF * 2 + 1)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	_high.resize(_grid.region.get_area())
	_next = 0


## Looks round anew once the middle is that far away, and goes on looking.
func keep(at: Vector3, far: float, space: PhysicsDirectSpaceState3D) -> void:
	if centre == Vector3.INF or is_ready() and centre.distance_to(at) > far:
		begin(at)
	step(space)


func is_ready() -> bool:
	return centre != Vector3.INF and _next < 0


## Looks at some more squares.
func step(space: PhysicsDirectSpaceState3D) -> void:
	if _next < 0:
		return
	var across: int = HALF * 2 + 1
	for n: int in range(_next, mini(_next + EACH, _high.size())):
		var cell := Vector2i(n % across - HALF, n / across - HALF)
		var at: Vector3 = _place(cell)
		at.y = float(height.call(at)) if height.is_valid() else centre.y
		_high[n] = at.y
		var solid: bool = dry.is_valid() and not bool(dry.call(at))
		if not solid:
			_box.transform.origin = at + Vector3.UP * 0.95
			solid = not space.intersect_shape(_box, 1).is_empty()
		# A drop to the square before or the one beside it: a quay, or the edge of a pier.
		for back: int in [1 if cell.x > -HALF else 0, across if cell.y > -HALF else 0]:
			solid = solid or back > 0 and absf(_high[n - back] - at.y) > STEP_UP
		if solid:
			_grid.set_point_solid(cell)
	_next += EACH
	if _next >= _high.size():
		_next = -1


## Whether one can stand there.
func is_open(at: Vector3) -> bool:
	var cell: Vector2i = _cell(at)
	return _grid.is_in_boundsv(cell) and not _grid.is_point_solid(cell)


## The corners of the way there; as near as one gets if there is none. Empty if one stands outside.
func way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var found: PackedVector3Array = []
	if not is_ready():
		return found
	var a: Vector2i = _open_near(_cell(from))
	var b: Vector2i = _open_near(_cell(to))
	if a == Vector2i.MAX or b == Vector2i.MAX:
		return found
	var cells: Array[Vector2i] = _grid.get_id_path(a, b, true)
	var last: int = 0
	for n: int in range(1, cells.size()):
		# Only where it cannot go straight on from the last corner does it need another.
		if n == cells.size() - 1 or not _straight(cells[last], cells[n + 1]):
			found.append(_place(cells[n]))
			last = n
	return found


## m of a way from there.
static func length(from: Vector3, corners: PackedVector3Array) -> float:
	var sum: float = 0.0
	for corner: Vector3 in corners:
		sum += Vector2(corner.x - from.x, corner.z - from.z).length()
		from = corner
	return sum


func _straight(a: Vector2i, b: Vector2i) -> bool:
	var steps: int = ceili(Vector2(b - a).length() * 2.0)
	for n: int in steps + 1:
		var at: Vector2 = Vector2(a).lerp(Vector2(b), float(n) / maxf(steps, 1.0))
		for corner: Vector2 in [Vector2(0.2, 0.2), Vector2(-0.2, 0.2), Vector2(0.2, -0.2), Vector2(-0.2, -0.2)]:
			if _grid.is_point_solid(Vector2i((at + corner).round())):
				return false
	return true


func _open_near(cell: Vector2i) -> Vector2i:
	var best := Vector2i.MAX
	var least: float = INF
	for y: int in range(-4, 5):
		for x: int in range(-4, 5):
			var other: Vector2i = cell + Vector2i(x, y)
			var far: float = Vector2(x, y).length_squared()
			if far < least and _grid.is_in_boundsv(other) and not _grid.is_point_solid(other):
				least = far
				best = other
	return best


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(roundi((at.x - centre.x) / CELL), roundi((at.z - centre.z) / CELL))


func _place(cell: Vector2i) -> Vector3:
	return centre + Vector3(cell.x, 0.0, cell.y) * CELL
