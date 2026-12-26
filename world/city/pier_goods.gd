class_name PierGoods
extends StaticBody3D
## What stands about on a pier where boats load: crates of fish, sacks, drums, boxes on pallets, heaps of
## net. The ways to the boats stay free. One mesh for each pier; all of it is solid but the nets.

const KINDS: Array[StringName] = [&"fish", &"sacks", &"drums", &"cargo", &"net", &"fish", &"cargo"]
const APART: float = 4.6 ## m from one heap to the next
const EDGE: float = 1.5 ## m from the water
const ASIDE: float = 1.5 ## m the middle of a heap keeps from the vehicles' way and from the tables
const PATH: float = 2.6 ## m each side of the way out along the pier
const DRIVE: float = 6.5 ## m each side of the way in from the land, where bikes and cars come and are parked
const ROOM: float = 6.0 ## m round where the boats and those who wait for them are
const MOST: int = 34
const SEEN: float = 260.0 ## m
const CRATES: Array[Color] = [Color(0.10, 0.24, 0.50), Color(0.62, 0.47, 0.07), Color(0.50, 0.09, 0.07), Color(0.13, 0.34, 0.17)]
const JUTE: Array[Color] = [Color(0.50, 0.40, 0.25), Color(0.57, 0.48, 0.33), Color(0.66, 0.63, 0.56)]
const DRUMS: Array[Color] = [Color(0.07, 0.17, 0.36), Color(0.30, 0.13, 0.07), Color(0.12, 0.27, 0.17)]
const PLANKS: Array[Color] = [Color(0.45, 0.33, 0.20), Color(0.38, 0.27, 0.16), Color(0.52, 0.41, 0.27)]

var spots: PackedVector3Array = [] ## the middle of each heap, and in `wide` how far it reaches
var wide: PackedFloat32Array = []
var seats: Array[Transform3D] = [] ## on the edge of a low pile of sacks: on the ground under it, looking away from it
var seat_heights: PackedFloat32Array = []

var _random := RandomNumberGenerator.new()
var _kit := KitShapes.new()


## rings: the outlines of the piers. keep: places (x, z) with their radius that stay open. way: out along the pier.
func setup(place: StringName, rings: Array[PackedVector2Array], deck: float, stand: Vector3, way: Vector3, keep: PackedVector3Array) -> void:
	name = "PierGoods"
	collision_layer = 1
	collision_mask = 0
	_random.seed = hash(place) % 100000 + 11
	var along := Vector2(way.x, way.z).normalized()
	for ring: PackedVector2Array in rings:
		var box := Rect2(ring[0], Vector2.ZERO)
		for corner: Vector2 in ring:
			box = box.expand(corner)
		for attempt: int in 500:
			if spots.size() >= MOST:
				break
			var at := Vector2(_random.randf_range(box.position.x, box.end.x), _random.randf_range(box.position.y, box.end.y))
			if not Geometry2D.is_point_in_polygon(at, ring) or not _is_clear(at, ring, Vector2(stand.x, stand.z), along, keep) \
					or not Landings.may_stand(place, Vector3(at.x, deck, at.y), ASIDE):
				continue
			_heap(KINDS[spots.size() % KINDS.size()], Vector3(at.x, deck, at.y), along.angle())
	if spots.is_empty():
		return
	var shown: MeshInstance3D = _kit.part(KitShapes.look(0.78))
	shown.visibility_range_end = SEEN
	add_child(shown)


func _is_clear(at: Vector2, ring: PackedVector2Array, stand: Vector2, along: Vector2, keep: PackedVector3Array) -> bool:
	for n: int in ring.size():
		if Geometry2D.get_closest_point_to_segment(at, ring[n], ring[(n + 1) % ring.size()]).distance_to(at) < EDGE:
			return false
	if absf((at - stand).dot(along.orthogonal())) < (PATH if (at - stand).dot(along) > -4.0 else DRIVE):
		return false
	for place: Vector3 in keep:
		if at.distance_to(Vector2(place.x, place.y)) < place.z:
			return false
	for spot: Vector3 in spots:
		if at.distance_to(Vector2(spot.x, spot.z)) < APART:
			return false
	return true


## Whether somebody can stand there.
func is_free(at: Vector3, margin: float = 0.5) -> bool:
	for n: int in spots.size():
		if Vector2(at.x - spots[n].x, at.z - spots[n].z).length() < wide[n] + margin:
			return false
	return true


func _heap(kind: StringName, at: Vector3, heading: float) -> void:
	var turn := Basis(Vector3.UP, -heading + (PI * 0.5 if _random.randf() < 0.5 else 0.0) + _random.randf_range(-0.12, 0.12))
	var place := Transform3D(turn, at)
	var size := Vector3.ZERO
	match kind:
		&"fish":
			size = _fish(place)
		&"sacks":
			size = _sacks(place)
			if size.y < 0.9:
				seats.append(place * Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.0, size.z * 0.5 - 0.14)))
				seat_heights.append(size.y)
		&"drums":
			size = _drums(place)
		&"cargo":
			size = _cargo(place)
		&"net":
			_net(place)
	spots.append(at)
	wide.append(maxf(Vector2(size.x, size.z).length() * 0.5, 0.9))
	if size == Vector3.ZERO:
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = place * Transform3D(Basis.IDENTITY, Vector3.UP * size.y * 0.5)
	add_child(shape)


func _box(place: Transform3D, size: Vector3, at: Vector3, colour: Color, turn: float = 0.0, round_: float = 0.01) -> void:
	_kit.soft(size, place * Transform3D(Basis(Vector3.UP, turn), at), colour.lightened(_random.randf_range(-0.0, 0.08)), round_)


## Plastic crates, open above, some with fish in them.
func _fish(place: Transform3D) -> Vector3:
	var across: int = _random.randi_range(2, 3)
	var top: float = 0.0
	for x: int in across:
		for z: int in 2:
			var high: int = _random.randi_range(2, 4)
			var colour: Color = CRATES[_random.randi() % CRATES.size()]
			for y: int in high:
				var at := Vector3((x - (across - 1) * 0.5) * 0.62 + _random.randf_range(-0.012, 0.012), y * 0.29, (z - 0.5) * 0.43)
				_crate(place, at, colour if _random.randf() < 0.7 else CRATES[_random.randi() % CRATES.size()], y == high - 1)
			top = maxf(top, high * 0.29)
	return Vector3(across * 0.62, top, 0.86)


func _crate(place: Transform3D, at: Vector3, colour: Color, is_top: bool) -> void:
	var wall: float = 0.022
	for side: float in [-1.0, 1.0]:
		_box(place, Vector3(0.60, 0.27, wall), at + Vector3(0.0, 0.14, side * 0.189), colour, 0.0, 0.006)
		_box(place, Vector3(wall, 0.27, 0.36), at + Vector3(side * 0.289, 0.14, 0.0), colour, 0.0, 0.006)
		_box(place, Vector3(0.62, 0.028, 0.034), at + Vector3(0.0, 0.265, side * 0.196), colour.lightened(0.06), 0.0, 0.006)
		_box(place, Vector3(0.12, 0.035, 0.004), at + Vector3(0.0, 0.215, side * 0.2015), colour.darkened(0.75), 0.0, 0.001)
	_box(place, Vector3(0.57, 0.02, 0.37), at + Vector3(0.0, 0.02, 0.0), colour.darkened(0.3), 0.0, 0.004)
	if not is_top:
		return
	if _random.randf() < 0.65:
		_box(place, Vector3(0.55, 0.05, 0.35), at + Vector3(0.0, 0.15, 0.0), Color(0.62, 0.66, 0.68), 0.0, 0.02) # ice
		for n: int in 7:
			var from := Vector3(_random.randf_range(-0.20, 0.05), 0.19 + n * 0.004, (n - 3) * 0.045)
			var colour_fish := Color(0.36, 0.40, 0.40).lerp(Color(0.55, 0.53, 0.45), _random.randf())
			_kit.tube(PackedVector3Array([place * (at + from), place * (at + from + Vector3(0.05, 0.006, 0.0)), place * (at + from + Vector3(0.14, 0.004, 0.004)), place * (at + from + Vector3(0.20, 0.0, 0.006))]), 0.022, colour_fish, 6, 0.6)


func _sacks(place: Transform3D) -> Vector3:
	var layers: int = _random.randi_range(3, 5)
	for y: int in layers:
		for n: int in 3 - int(y >= 4):
			var turned: bool = y % 2 == 1
			var off: float = (n - (1.0 if y < 4 else 0.5)) * 0.50
			var at := Vector3(0.0 if turned else off, y * 0.205 + 0.11, off * 0.96 if turned else 0.0) + Vector3(_random.randf_range(-0.03, 0.03), 0.0, _random.randf_range(-0.03, 0.03))
			_box(place, Vector3(0.52, 0.235, 0.98) if not turned else Vector3(1.02, 0.235, 0.50), at, JUTE[_random.randi() % JUTE.size()], _random.randf_range(-0.05, 0.05), 0.10)
	return Vector3(1.45, layers * 0.205, 1.05)


func _drums(place: Transform3D) -> Vector3:
	var count: int = _random.randi_range(3, 5)
	for n: int in count:
		var at := Vector3((n / 2 - 0.75) * 0.63, 0.0, (n % 2 - 0.5) * 0.62)
		var colour: Color = DRUMS[_random.randi() % DRUMS.size()]
		_kit.cylinder(place * at, place * (at + Vector3.UP * 0.88), 0.29, colour, 20)
		for ring: float in [0.012, 0.30, 0.58, 0.872]:
			_kit.cylinder(place * (at + Vector3.UP * (ring - 0.012)), place * (at + Vector3.UP * (ring + 0.012)), 0.300, colour.lightened(0.05), 20)
		_kit.cylinder(place * (at + Vector3(0.16, 0.88, 0.0)), place * (at + Vector3(0.16, 0.905, 0.0)), 0.035, Color(0.25, 0.25, 0.25), 10)
	return Vector3(1.9, 0.88, 1.2)


## Wooden boxes on a pallet, one or two, some under a sheet.
func _cargo(place: Transform3D) -> Vector3:
	var wood: Color = PLANKS[_random.randi() % PLANKS.size()]
	for n: int in 3:
		_box(place, Vector3(1.24, 0.09, 0.10), Vector3(0.0, 0.055, (n - 1) * 0.46), wood.darkened(0.25))
	for n: int in 7:
		_box(place, Vector3(0.12, 0.022, 1.04), Vector3((n - 3) * 0.185, 0.112, 0.0), wood.darkened(0.1))
	var high: float = _random.randf_range(0.78, 1.15)
	var base: float = 0.123
	if _random.randf() < 0.3:
		_box(place, Vector3(1.14, high, 0.98), Vector3(0.0, base + high * 0.5, 0.0), [Color(0.10, 0.23, 0.36), Color(0.16, 0.27, 0.15)][_random.randi() % 2], 0.0, 0.05)
		for x: float in [-0.3, 0.3]:
			_box(place, Vector3(0.018, high + 0.012, 0.992), Vector3(x, base + high * 0.5, 0.0), Color(0.62, 0.60, 0.52), 0.0, 0.004)
		return Vector3(1.24, base + high, 1.04)
	_box(place, Vector3(1.08, high - 0.02, 0.92), Vector3(0.0, base + high * 0.5, 0.0), wood.darkened(0.55), 0.0, 0.004)
	var boards: int = roundi(high / 0.15)
	for y: int in boards:
		var tall: float = high / boards
		var colour: Color = PLANKS[_random.randi() % PLANKS.size()]
		for side: float in [-1.0, 1.0]:
			_box(place, Vector3(1.12, tall - 0.012, 0.02), Vector3(0.0, base + (y + 0.5) * tall, side * 0.468), colour, 0.0, 0.003)
			_box(place, Vector3(0.02, tall - 0.012, 0.94), Vector3(side * 0.55, base + (y + 0.5) * tall, 0.0), colour, 0.0, 0.003)
	for x: float in [-0.52, 0.52]:
		for z: float in [-0.485, 0.485]:
			_box(place, Vector3(0.08, high, 0.022), Vector3(x, base + high * 0.5, z), wood.lightened(0.04), 0.0, 0.003)
	for n: int in 6:
		_box(place, Vector3(0.18, 0.02, 0.96), Vector3((n - 2.5) * 0.187, base + high + 0.01, 0.0), PLANKS[_random.randi() % PLANKS.size()], 0.0, 0.003)
	return Vector3(1.24, base + high, 1.04)


## A net that lies in loops, with its floats.
func _net(place: Transform3D) -> void:
	var colour: Color = [Color(0.10, 0.25, 0.22), Color(0.15, 0.20, 0.32), Color(0.40, 0.33, 0.20)][_random.randi() % 3]
	for n: int in 9:
		var loop: PackedVector3Array = []
		var reach := Vector2(_random.randf_range(0.35, 0.85), _random.randf_range(0.30, 0.65))
		var off := Vector3(_random.randf_range(-0.2, 0.2), 0.05 + n * 0.028, _random.randf_range(-0.2, 0.2))
		var first: float = _random.randf() * TAU
		for k: int in 15:
			var a: float = first + TAU * k / 14.0
			loop.append(place * (off + Vector3(cos(a) * reach.x * (1.0 + 0.12 * sin(a * 3.0 + n)), sin(a * 2.0 + n) * 0.02, sin(a) * reach.y)))
		_kit.tube(loop, 0.05, colour.lightened(_random.randf() * 0.06), 6, 1.6)
	for n: int in 7:
		var a: float = TAU * n / 7.0 + _random.randf() * 0.4
		var at: Vector3 = place * Vector3(cos(a) * 0.62, 0.20, sin(a) * 0.48)
		_kit.soft(Vector3(0.12, 0.09, 0.09), at, Color(0.80, 0.76, 0.66) if n % 3 != 0 else Color(0.70, 0.22, 0.08), 0.04, 2)
