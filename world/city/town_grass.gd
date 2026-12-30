class_name TownGrass
extends Node3D

## Tufts of grass on the open ground of a town, only near whoever looks. They follow from the place
## alone, so they are the same whenever one comes back.

const CELL: float = 8.0
const REACH: int = 5 ## cells
const TUFTS: int = 34 ## in a cell where nothing is in the way
const KINDS: Array[StringName] = [&"grass_tuft", &"grass_verge_b", &"grass_verge_a", &"grass_red_oat", &"grass_verge_b"]
const A_FRAME: int = 2 ## cells filled in one frame

var _map: CityMap
var _yards: TownYards
var _shown: Dictionary = {} # Vector2i -> Array of MultiMeshInstance3D
var _wanted: Array[Vector2i] = []
var _middle := Vector2i(1 << 20, 0)
var _meshes: Dictionary = {} # kind -> Mesh
var _excluded: Array[Array] = [] # [Transform3D inverse, Rect2] kept grass-free by story landmarks


func setup(map: CityMap, yards: TownYards) -> void:
	_map = map
	_yards = yards
	for kind: StringName in KINDS:
		_meshes[kind] = (PlantLibrary.scene_info(kind)["meshes"] as Array)[0]


## Keeps grass tufts out of a local rectangle in `xf` space (e.g. a workshop slab plus margin).
func add_exclusion(xf: Transform3D, rect: Rect2) -> void:
	var inv: Transform3D = xf.affine_inverse()
	_excluded.append([inv, rect])
	for cell: Vector2i in _shown.keys():
		var c := Vector2((cell.x + 0.5) * CELL, (cell.y + 0.5) * CELL)
		var local_c: Vector3 = inv * Vector3(c.x, xf.origin.y, c.y)
		if rect.grow(CELL).has_point(Vector2(local_c.x, local_c.z)):
			for tufts: Node in _shown[cell]:
				tufts.queue_free()
			_shown.erase(cell)
			if not _wanted.has(cell):
				_wanted.append(cell)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and is_visible_in_tree():
		follow(camera.global_position)


## Fills the ground round this place, a little each time, and clears what lies behind.
func follow(eye: Vector3, at_once: bool = false) -> void:
	var local: Vector3 = to_local(eye)
	var middle := Vector2i(floori(local.x / CELL), floori(local.z / CELL))
	if middle != _middle:
		_middle = middle
		for cell: Vector2i in _shown.keys():
			if Vector2(cell - middle).length() > REACH + 1.5:
				for tufts: Node in _shown[cell]:
					tufts.queue_free()
				_shown.erase(cell)
		_wanted.clear()
		for x: int in range(-REACH, REACH + 1):
			for z: int in range(-REACH, REACH + 1):
				var cell: Vector2i = middle + Vector2i(x, z)
				if Vector2(x, z).length() <= REACH and not _shown.has(cell):
					_wanted.append(cell)
		# The nearest last, because the list is emptied from its end.
		_wanted.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return (p - middle).length_squared() > (q - middle).length_squared())
	for n: int in _wanted.size() if at_once else mini(A_FRAME, _wanted.size()):
		var cell: Vector2i = _wanted.pop_back()
		_shown[cell] = _fill(cell)


## Where the tufts of a cell stand: two kinds, each a list of transforms.
func tufts_of(cell: Vector2i) -> Array:
	var chance := RandomNumberGenerator.new()
	chance.seed = hash(cell)
	var lists: Array = [[] as Array[Transform3D], [] as Array[Transform3D]]
	# Grass grows in patches.
	var clumps: PackedVector2Array = []
	for n: int in 5:
		clumps.append((Vector2(cell) + Vector2(chance.randf(), chance.randf())) * CELL)
	var fronts: Array = _yards._fronts.filter(func(front: Array) -> bool: return ((front[0] + front[1]) * 0.5 as Vector2).distance_to((Vector2(cell) + Vector2(0.5, 0.5)) * CELL) < (front[0] as Vector2).distance_to(front[1]) * 0.5 + 16.0)
	for n: int in TUFTS:
		var at: Vector2 = clumps[n % 5] + Vector2.from_angle(chance.randf() * TAU) * chance.randf() * 2.6
		var size: float = chance.randf_range(0.45, 0.95)
		var turn: float = chance.randf() * TAU
		var luck: float = chance.randf()
		var clear: float = _map.street_clearance(Vector3(at.x, 0.0, at.y))
		# Worn thin where people walk.
		if luck < (clear - 1.2) / 4.0 and _map.is_green(at) and not _map._on_pier(Vector3(at.x, 0.0, at.y)) and _yards.is_free(at, 0.5, -1, true) and not _yards._in_yard(at) and not _before_shop(at, fronts) and not _is_excluded(at):
			var stands := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
			(lists[n % 2] as Array).append(Transform3D(stands, Vector3(at.x, _map.ground_at(at) - 0.02, at.y)))
	return lists


func _is_excluded(at: Vector2) -> bool:
	for entry: Array in _excluded:
		var inv: Transform3D = entry[0]
		var rect: Rect2 = entry[1]
		var p: Vector3 = inv * Vector3(at.x, 0.0, at.y)
		if rect.has_point(Vector2(p.x, p.z)):
			return true
	return false


## On the veranda or the steps of a shop, or where its customers stand.
static func _before_shop(at: Vector2, fronts: Array) -> bool:
	for front: Array in fronts:
		var side: Vector2 = front[1] - front[0]
		var off: Vector2 = at - front[0]
		var along: float = off.dot(side.normalized())
		var away: float = off.dot(front[2])
		if along > -0.5 and along < side.length() + 0.5 and away > -0.5 and away < float(front[3]) + 4.2:
			return true
	return false


func _fill(cell: Vector2i) -> Array:
	var result: Array = []
	var lists: Array = tufts_of(cell)
	for part: int in 2:
		var list: Array = lists[part]
		if list.is_empty():
			continue
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = _meshes[KINDS[posmod(cell.x * 3 + cell.y * 5 + part * 2, KINDS.size())]]
		many.instance_count = list.size()
		for n: int in list.size():
			many.set_instance_transform(n, list[n])
			many.set_instance_color(n, PlantField.default_colour(list[n].origin))
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = many
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.layers = PlantField.SMALL_LAYER
		add_child(shown)
		result.append(shown)
	return result
