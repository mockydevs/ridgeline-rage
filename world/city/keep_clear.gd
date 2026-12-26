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
const UNEVEN: float = 0.11 ## m a plant or a stall may float or sink
const STONE: float = 0.30 ## m of fall under a stall that stones make up
const LEG := Vector2(1.15, 0.62) ## m from a stall's middle to its legs, see market_stall.gd

var _map: CityMap
var _doors: Array[Array] = [] # a, along, out, long, deep
var _grid: Dictionary = {} # Vector2i -> Array of those
var _kinds: Dictionary = {} # kind -> [category, foot radius, crown radius]
var _used: Dictionary = {} # Vector2i -> rooms before shops that no stall may take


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
## and every foot on its slope. trees: kind -> Array[Transform3D]; fences: pairs of ends. No tree stays in
## a stall either.
func settle(trees: Dictionary, fences: Array[PackedVector2Array], stalls: Array[Transform3D]) -> void:
	var tables: Dictionary = {} # Vector2i -> Array of stalls
	for stall: Transform3D in stalls:
		var here := Vector2(stall.origin.x, stall.origin.z)
		for x: int in range(floori((here.x - 2.5) / CELL), floori((here.x + 2.5) / CELL) + 1):
			for z: int in range(floori((here.y - 2.5) / CELL), floori((here.y + 2.5) / CELL) + 1):
				tables.get_or_add(Vector2i(x, z), []).append(stall)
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
			for stall: Transform3D in tables.get(Vector2i(floori(at.x / CELL), floori(at.y / CELL)), []):
				var local: Vector3 = stall.affine_inverse() * Vector3(at.x, stall.origin.y, at.y)
				out = out or (absf(local.x) < MarketStall.SIZE.x * 0.5 + foot - 0.1 and absf(local.z) < MarketStall.SIZE.y * 0.5 + foot - 0.1)
			var cell := Vector2i(floori(at.x / SAME_NEAR), floori(at.y / SAME_NEAR))
			var alike: Array[float] = []
			for x: int in [-1, 0, 1]:
				for z: int in [-1, 0, 1]:
					for other: Array in near.get(cell + Vector2i(x, z), []):
						var apart: float = at.distance_to(other[1])
						out = out or apart < foot + float(other[3]) or (of[0] == "tree" and apart < 2.0)
						if other[0] == kind and apart < SAME_NEAR:
							alike.append(other[2])
			if out:
				continue
			var off_street: bool = _map.street_clearance(stands.origin) > foot * 1.5
			var low: float = INF
			var high: float = -INF
			for corner: Vector2 in [Vector2(-foot, -foot), Vector2(foot, -foot), Vector2(foot, foot), Vector2(-foot, foot)]:
				# Away from the streets the bare land is the ground, and is quicker to ask.
				var ground: float = _map.ground_at(at + corner) if off_street else _map.height_at(Vector3(at.x + corner.x, 0.0, at.y + corner.y))
				low = minf(low, ground)
				high = maxf(high, ground)
			if high - low > UNEVEN * 2.0:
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


## Street stalls. Only what people use stays clear before a shop: a metre before the wall or the
## veranda, the steps, and the way in at the middle. fronts and steps: see TownYards.
func set_fronts(fronts: Array[Array], door_steps: Dictionary) -> void:
	_used.clear()
	for front: Array in fronts:
		var a: Vector2 = front[0]
		var long: float = a.distance_to(front[1])
		var along: Vector2 = ((front[1] as Vector2) - a) / long
		var out: Vector2 = front[2]
		var reach: float = front[3]
		var built: int = door_steps.get(front[5], 0)
		var rooms: Array[Array] = [[0.4, long - 0.4, reach + 1.0], [long * 0.5 - 0.6, long * 0.5 + 0.6, reach + 1.55]]
		if built > 0:
			var half: float = minf(long * 0.4, 1.3) + 0.3
			rooms.append([long * 0.5 - half, long * 0.5 + half, reach + 0.3 * built + 0.3])
		for room: Array in rooms:
			var p: Vector2 = a + along * float(room[0])
			var q: Vector2 = a + along * float(room[1])
			var ring := PackedVector2Array([p, q, q + out * float(room[2]), p + out * float(room[2])])
			var box := Rect2(ring[0], Vector2.ZERO).expand(ring[1]).expand(ring[2]).expand(ring[3])
			for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
				for z: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
					_used.get_or_add(Vector2i(x, z), []).append(ring)


## Where along a front a stall may be tried: metres from a and metres before the wall. The end that
## `part` names (below 0.5 the one at a), or the middle of a long front for 0.5.
func stall_places(long: float, reach: float, part: float) -> Array[Vector2]:
	var places: Array[Vector2] = []
	if part == 0.5:
		for off: float in [0.0, 1.8, -1.8, 3.2, -3.2]:
			places.append(Vector2(long * 0.5 + off, reach + 2.65))
		return places
	for far: float in [2.07, 2.45]:
		for u: float in [long * 0.17, 1.35, long * 0.3, 0.7]:
			places.append(Vector2(u if part < 0.5 else long - u, reach + far))
	return places


## The same way to face, turned a little if a stall close by would look the same.
func unlike(at: Vector2, face: Vector2, stalls: Array[Transform3D]) -> Vector2:
	var n: int = stalls.size()
	for turn: float in [0.0, 0.24, -0.24, 0.48, -0.48]:
		var turned: Vector2 = face.rotated(turn)
		var yaw: float = Basis.looking_at(Vector3(turned.x, 0.0, turned.y)).get_euler().y
		var alike: bool = false
		for m: int in n:
			alike = alike or (at.distance_to(Vector2(stalls[m].origin.x, stalls[m].origin.z)) < 10.5 and MarketStall.sells(m) == MarketStall.sells(n) \
					and (m * 3 + m / 4) % MarketStall.CLOTHS.size() == (n * 3 + n / 4) % MarketStall.CLOTHS.size() \
					and absf(angle_difference(yaw, stalls[m].basis.get_euler().y)) < SAME_TURN)
		if not alike:
			return turned
	return face


## The height a street stall stands at: that of its highest leg. NAN if it is in somebody's way or the
## ground falls more than a stone can make up. stones gets a flat one under every leg that needs it.
func stall_seat(ring: PackedVector2Array, at: Vector2, face: Vector2, stones: Array[Transform3D], most: float = STONE) -> float:
	var seen: Dictionary = {}
	for corner: Vector2 in [ring[0], ring[1], ring[2], ring[3], at]:
		for room: PackedVector2Array in _used.get(Vector2i(floori(corner.x / CELL), floori(corner.y / CELL)), []):
			if not seen.has(room):
				seen[room] = true
				if not Geometry2D.intersect_polygons(ring, room).is_empty():
					return NAN
	var side: Vector2 = face.orthogonal()
	var legs: Array[Vector2] = []
	var grounds: Array[float] = []
	var lows: Array[float] = []
	var seat: float = -INF
	var low: float = INF
	for corner: Vector2 in ring:
		var rel: Vector2 = corner - at
		var leg: Vector2 = at + side * LEG.x * signf(rel.dot(side)) + face * LEG.y * signf(rel.dot(face))
		var under: float = _map.height_at(Vector3(leg.x, 0.0, leg.y))
		var beyond: float = _map.height_at(Vector3(corner.x, 0.0, corner.y))
		legs.append(leg)
		grounds.append(under)
		lows.append(minf(under, beyond))
		seat = maxf(seat, maxf(under, beyond - UNEVEN))
		low = minf(low, lows[-1])
	if seat - low > most:
		return NAN
	for i: int in legs.size():
		if seat - lows[i] > UNEVEN * 0.9:
			var high: float = seat - grounds[i] + 0.03
			var turned := Basis(Vector3.UP, atan2(side.x, side.y) + 0.3 * (i - 1.5))
			stones.append(Transform3D(turned * Basis.from_scale(Vector3(0.3, high, 0.26)), Vector3(legs[i].x, seat - high * 0.5, legs[i].y)))
	return seat


## Whether a spot has the road on nearly every side of it: a traffic island.
func on_island(at: Vector2) -> bool:
	var open: int = 0
	for i: int in 8:
		var way: Vector2 = Vector2.from_angle(TAU * i / 8.0)
		var road: bool = false
		for n: int in range(1, 9):
			var spot: Vector2 = at + way * n * 2.0
			if _map.road_clearance(Vector3(spot.x, 0.0, spot.y)) < 0.0:
				road = true
				break
		open += 0 if road else 1
		if open > 1:
			return false
	return true
