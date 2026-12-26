extends RefCounted

## The room that things put round a town must leave: before the doors of the shops, and on the
## lines along which the clock tower is seen. Whatever is placed gives way, never the door.

const DOOR: float = 1.6 ## m kept clear before the wall or the veranda of a shop
const VERANDA: float = 1.7 ## m
const CELL: float = 16.0
const TOWER_HALF: float = 1.3 ## m
const TOWER := Vector2(-45.3, -23.3) ## Kisumu's clock, see building_kit.gd
## 60 m beyond the roundabout's four street mouths, straight out from the tower: south-east, north-east,
## north-west and west.
const SEEN_FROM: Array[Vector2] = [Vector2(-0.8, 35.2), Vector2(-4.5, -84.4), Vector2(-78.0, -89.0), Vector2(-118.8, -22.7)]
const SAME_TURN: float = 0.2 ## rad
const SAME_NEAR: float = 12.0 ## m between two of a kind that must not look alike
const UNEVEN: float = 0.11 ## m a plant may float or sink

var _map: CityMap
var _doors: Array[Array] = [] # a, along, out, long, deep
var _grid: Dictionary = {} # Vector2i -> Array of those
var _kinds: Dictionary = {} # kind -> [category, foot radius, crown radius]


func _init(map: CityMap) -> void:
	_map = map
	var named: Dictionary = TownServices.houses(map)
	var houses: Array = map.buildings()
	var random := RandomNumberGenerator.new()
	for index: int in houses.size():
		if not String(houses[index]["kind"]) in ["shops", "kiosk"] or named.has(index):
			continue
		var side: int = map.shop_side(index)
		if side < 0:
			continue
		var shape: Array = houses[index]["shape"]
		var ring: PackedVector2Array = []
		for corner: Array in shape:
			ring.append(Vector2(corner[0], corner[1]))
		var a: Vector2 = ring[side]
		var b: Vector2 = ring[(side + 1) % ring.size()]
		if CityMap.bays(a.distance_to(b)) == 0:
			continue
		# The first draw of TownYards._shop, which decides whether a veranda is wanted.
		random.seed = int(houses[index]["seed"]) * 7919 + index
		var deep: float = DOOR + (VERANDA if random.randf() < 0.55 else 0.0)
		var door: Array = [a, (b - a).normalized(), CityMap.outward(ring, side), a.distance_to(b), deep, index]
		_doors.append(door)
		var box := Rect2(a, Vector2.ZERO).expand(b).expand(a + door[2] * deep).expand(b + door[2] * deep).grow(2.0)
		for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for z: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				_grid.get_or_add(Vector2i(x, z), []).append(door)


## Metres from the wall that stay clear before this house's shops.
func depth(index: int) -> float:
	for door: Array in _doors:
		if door[5] == index:
			return door[4]
	return DOOR + VERANDA


## Whether a thing of radius r here stands before a shop door.
func at_door(at: Vector2, r: float) -> bool:
	for door: Array in _grid.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), []):
		var rel: Vector2 = at - (door[0] as Vector2)
		var u: float = rel.dot(door[1])
		var v: float = rel.dot(door[2])
		if u > 0.2 - r and u < float(door[3]) - 0.2 + r and v > -0.5 and v < float(door[4]) + r:
			return true
	return false


## Whether a thing of radius r here hides the clock tower from a street mouth.
func hides_tower(at: Vector2, r: float) -> bool:
	if _map.id != &"kisumu":
		return false
	for eye: Vector2 in SEEN_FROM:
		if Geometry2D.get_closest_point_to_segment(at, TOWER, eye).distance_to(at) < r + TOWER_HALF:
			return true
	return false


func in_the_way(at: Vector2, r: float) -> bool:
	return at_door(at, r) or hides_tower(at, r)


func _kind(kind: StringName) -> Array:
	if not _kinds.has(kind):
		var info: Dictionary = PlantLibrary.scene_info(kind)
		var category: String = info["category"]
		var shape: Shape3D = info["collision"]["shape"]
		var foot: float = 0.35
		if shape is CylinderShape3D:
			foot = (shape as CylinderShape3D).radius
		elif shape is CapsuleShape3D:
			foot = (shape as CapsuleShape3D).radius
		elif category == "bush" or category == "shrub":
			foot = minf(float(info["radius"]) * 0.65, 0.7)
		elif kind == &"hedge":
			foot = 0.45
		_kinds[kind] = [category, foot, float(info["radius"])]
	return _kinds[kind]


## Before a plant goes in: its foot off the doorways, its whole crown off the sight lines.
func plant_in_the_way(kind: StringName, at: Vector2, size: float) -> bool:
	var of: Array = _kind(kind)
	return at_door(at, maxf(float(of[1]) * size, 0.15)) or hides_tower(at, float(of[2]) * size)


## When all is planted: trees out of the fences and out of each other, no two alike side by side,
## and every foot on its slope. trees: kind -> Array[Transform3D]; fences: pairs of ends.
func settle(trees: Dictionary, fences: Array[PackedVector2Array]) -> void:
	var walls: Dictionary = {} # Vector2i -> Array of fences
	for fence: PackedVector2Array in fences:
		var box := Rect2(fence[0], Vector2.ZERO).expand(fence[1]).grow(1.5)
		for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			for z: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				walls.get_or_add(Vector2i(x, z), []).append(fence)
	var near: Dictionary = {} # Vector2i (SAME_NEAR) -> Array of [kind, place, turn, foot]
	for kind: StringName in trees:
		if kind == &"hedge":
			continue
		var of: Array = _kind(kind)
		if not String(of[0]) in ["tree", "shrub", "bush"]:
			continue
		var kept: Array = []
		for stands: Transform3D in trees[kind]:
			var at := Vector2(stands.origin.x, stands.origin.z)
			var foot: float = maxf(float(of[1]) * stands.basis.x.length(), 0.15)
			var out: bool = false
			for fence: PackedVector2Array in walls.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), []):
				out = out or Geometry2D.get_closest_point_to_segment(at, fence[0], fence[1]).distance_to(at) < foot + 0.3
			var cell := Vector2i(floori(at.x / SAME_NEAR), floori(at.y / SAME_NEAR))
			var alike: Array[float] = []
			for x: int in [-1, 0, 1]:
				for z: int in [-1, 0, 1]:
					for other: Array in near.get(cell + Vector2i(x, z), []):
						var apart: float = at.distance_to(other[1])
						out = out or apart < foot + float(other[3]) or (of[0] == "tree" and apart < 2.0)
						if other[0] == kind and apart < SAME_NEAR:
							alike.append(other[2])
			var low: float = INF
			var high: float = -INF
			for corner: Vector2 in [Vector2(-foot, -foot), Vector2(foot, -foot), Vector2(foot, foot), Vector2(-foot, foot)]:
				var ground: float = _map.height_at(Vector3(at.x + corner.x, 0.0, at.y + corner.y))
				low = minf(low, ground)
				high = maxf(high, ground)
			if out or high - low > UNEVEN * 2.0:
				continue
			stands.origin.y = maxf(low, high - UNEVEN) - 0.05
			for turned: int in 12:
				var yaw: float = stands.basis.get_euler().y
				if not alike.any(func(other: float) -> bool: return absf(angle_difference(yaw, other)) < SAME_TURN):
					break
				stands.basis = Basis(Vector3.UP, 0.53) * stands.basis
			near.get_or_add(cell, []).append([kind, at, stands.basis.get_euler().y, foot])
			kept.append(stands)
		trees[kind] = kept


## The height a street stall stands at, level with the middle of its ground; NAN where it would float
## or sink, stand before a door, or look like its neighbour. ring: its corners and middle.
func stall_seat(ring: PackedVector2Array, face: Vector2, stalls: Array[Transform3D]) -> float:
	var low: float = INF
	var high: float = -INF
	var middle := Vector2.ZERO
	for corner: Vector2 in ring:
		if at_door(corner, 0.1):
			return NAN
		middle += corner / ring.size()
		var ground: float = _map.height_at(Vector3(corner.x, 0.0, corner.y))
		low = minf(low, ground)
		high = maxf(high, ground)
	if high - low > UNEVEN * 2.0:
		return NAN
	var n: int = stalls.size()
	var yaw: float = Basis.looking_at(Vector3(face.x, 0.0, face.y)).get_euler().y
	for m: int in n:
		if middle.distance_to(Vector2(stalls[m].origin.x, stalls[m].origin.z)) < 10.0 and MarketStall.sells(m) == MarketStall.sells(n) \
				and (m * 3 + m / 4) % MarketStall.CLOTHS.size() == (n * 3 + n / 4) % MarketStall.CLOTHS.size() \
				and absf(angle_difference(yaw, stalls[m].basis.get_euler().y)) < SAME_TURN:
			return NAN
	return (low + high) * 0.5
