class_name OldTown
extends Node3D
## The houses of an old town by the sea: plastered yellow and white, two or three storeys, with wooden balconies on
## carved brackets, louvred shutters, heavy studded doors in arches, and roofs of rusty sheets.

const PAINTS: Array[Color] = [Color(0.83, 0.65, 0.30), Color(0.88, 0.76, 0.46), Color(0.86, 0.84, 0.78), Color(0.90, 0.86, 0.72),
	Color(0.78, 0.60, 0.33), Color(0.86, 0.85, 0.82), Color(0.82, 0.69, 0.57), Color(0.72, 0.78, 0.73), Color(0.87, 0.71, 0.38)]
const SHEETS: Array[Color] = [Color(0.40, 0.23, 0.16), Color(0.50, 0.36, 0.28), Color(0.55, 0.53, 0.50), Color(0.34, 0.21, 0.16)]
const WOODS: Array[Color] = [Color(0.20, 0.115, 0.07), Color(0.26, 0.15, 0.085), Color(0.78, 0.76, 0.71), Color(0.16, 0.22, 0.18)]
const SHUT := Color(0.055, 0.042, 0.035)
const STOREY: float = 3.4 ## m
const CELL: float = 64.0 ## m
const FINE: float = 100.0 ## m from which rails, shutters and carving are left out


## which: numbers of the buildings to draw.
func build(map: CityMap, which: PackedInt32Array) -> void:
	name = "OldTown"
	var cells: Dictionary = {}
	for index: int in which:
		var at: Array = map.buildings()[index]["shape"][0]
		var cell := Vector2i(floori(float(at[0]) / CELL), floori(float(at[1]) / CELL))
		if not cells.has(cell):
			cells[cell] = PackedInt32Array()
		(cells[cell] as PackedInt32Array).append(index)
		map.front_of(index)
	var work: Array[Callable] = []
	for cell: Vector2i in cells:
		var list := PackedInt32Array()
		for index: int in which:
			var at: Array = map.buildings()[index]["shape"][0]
			if Vector2i(floori(float(at[0]) / CELL), floori(float(at[1]) / CELL)) == cell:
				list.append(index)
		work.append(_draw.bind(map, list, Vector2(cell) * CELL + Vector2.ONE * CELL * 0.5))
	var stuff := ShaderMaterial.new()
	stuff.shader = preload("res://world/city/old_plaster.gdshader")
	for made: Array in Workers.together(work):
		var middle: Vector2 = made[3]
		var parts: LandmarkParts = made[0]
		var mesh: ArrayMesh = parts.stone.commit()
		mesh.surface_set_material(0, stuff)
		parts.glass.commit(mesh)
		if mesh.get_surface_count() > 1:
			mesh.surface_set_material(1, CityLandmarks.glass())
		var shown := MeshInstance3D.new()
		shown.mesh = mesh
		shown.position = Vector3(middle.x, 0.0, middle.y)
		add_child(shown)
		for n: int in [1, 2]:
			for many: MultiMeshInstance3D in (made[n] as Boxes).shown(stuff):
				many.position = shown.position
				if n == 2:
					many.visibility_range_end = FINE
					many.visibility_range_end_margin = 10.0
					many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(many)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var faces := ConcavePolygonShape3D.new()
		faces.backface_collision = true
		faces.set_faces((made[0] as LandmarkParts).faces)
		shape.shape = faces
		body.add_child(shape)
		body.position = Vector3(middle.x, 0.0, middle.y)
		add_child(body)


## On another thread: [walls and roofs, boxes always seen, boxes seen from near, the middle].
static func _draw(map: CityMap, which: PackedInt32Array, middle: Vector2) -> Array:
	var far := LandmarkParts.new()
	var far_boxes := Boxes.new()
	var near_boxes := Boxes.new()
	for index: int in which:
		_house(map, index, middle, far, far_boxes, near_boxes)
	return [far, far_boxes, near_boxes, middle]


static func _house(map: CityMap, index: int, middle: Vector2, far: LandmarkParts, far_boxes: Boxes, near_boxes: Boxes) -> void:
	var building: Dictionary = map.buildings()[index]
	var ring := PackedVector2Array()
	var low: float = INF
	for corner: Array in building["shape"]:
		var at := Vector2(corner[0], corner[1])
		low = minf(low, map.ground_at(at))
		ring.append(at - middle)
	var front: int = map.front_of(index)
	var heart: Vector2 = (ring[front] + ring[(front + 1) % ring.size()]) * 0.5
	var foot: float = map.ground_at(heart + middle) + CityMap.KERB
	ring = LandmarkParts.turned_right(ring)
	front = 0
	for i: int in ring.size():
		if ((ring[i] + ring[(i + 1) % ring.size()]) * 0.5).distance_to(heart) < 0.01:
			front = i
	var luck := RandomNumberGenerator.new()
	luck.seed = int(building["seed"]) * 7907 + index
	var floors: int = maxi(int(building["floors"]), 1)
	var paint: Color = PAINTS[luck.randi() % PAINTS.size()].darkened(luck.randf() * 0.12)
	var trim: Color = Color(0.86, 0.83, 0.75) if luck.randf() < 0.6 else paint.darkened(0.3)
	var wood: Color = WOODS[luck.randi() % WOODS.size()]
	var top: float = foot + STOREY * floors + 0.35
	far.wall(ring, low - 0.5, foot + 0.55, paint.darkened(0.62))
	far.wall(ring, foot + 0.55, top, paint)
	far.solid(ring, low - 0.5, top)
	for level: int in range(1, floors + 1):
		var y: float = foot + STOREY * level
		for i: int in ring.size():
			var next: int = (i + 1) % ring.size()
			var along: Vector2 = ring[next] - ring[i]
			near_boxes.box(LandmarkParts.up((ring[i] + ring[next]) * 0.5, y - 0.05), Vector3(along.length() + 0.16, 0.16, 0.16), trim, SeaFort._turned(along.normalized()))
	_roof(far, ring, top, luck, paint)
	for i: int in ring.size():
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var out: Vector2 = LandmarkParts.out_of(ring, i)
		var long: float = a.distance_to(b)
		# Where the next house stands wall to wall nobody has a window.
		if long < 2.6 or i != front and map.house_near((a + b) * 0.5 + middle + out * 1.4, index):
			continue
		_side(far, far_boxes, near_boxes, a, b, out, foot, floors, i == front, wood, trim, luck)


static func _roof(far: LandmarkParts, ring: PackedVector2Array, top: float, luck: RandomNumberGenerator, paint: Color) -> void:
	if ring.size() != 4 or luck.randf() < 0.3:
		# Flat, behind a low wall.
		far.wall(ring, top, top + 0.8, paint)
		var inner: PackedVector2Array = LandmarkParts.grown(ring, -0.25)
		for i: int in ring.size():
			var next: int = (i + 1) % ring.size()
			ParkMesh.quad(far.stone, LandmarkParts.up(ring[i], top + 0.8), LandmarkParts.up(ring[next], top + 0.8), LandmarkParts.up(inner[next], top + 0.8), LandmarkParts.up(inner[i], top + 0.8), Vector3.UP, paint.darkened(0.25))
			ParkMesh.quad(far.stone, LandmarkParts.up(inner[i], top + 0.05), LandmarkParts.up(inner[next], top + 0.05), LandmarkParts.up(inner[next], top + 0.8), LandmarkParts.up(inner[i], top + 0.8), LandmarkParts.up(-LandmarkParts.out_of(ring, i), 0.0), paint.darkened(0.15))
		far.roof(inner, top + 0.05, Color(0.44, 0.42, 0.38))
		return
	var sheet: Color = SHEETS[luck.randi() % SHEETS.size()]
	var eave: PackedVector2Array = LandmarkParts.grown(ring, 0.55)
	var turn: int = 0 if eave[0].distance_to(eave[1]) >= eave[1].distance_to(eave[2]) else 1
	var c: Array[Vector2] = []
	for n: int in 4:
		c.append(eave[(n + turn) % 4])
	# The ridge runs along the longer way; its ends are hipped.
	var half: float = c[1].distance_to(c[2]) * 0.5
	var from: Vector2 = (c[3] + c[0]) * 0.5
	var to: Vector2 = (c[1] + c[2]) * 0.5
	var into: float = minf(half * 0.7, from.distance_to(to) * 0.35)
	var ridge: Array[Vector3] = [LandmarkParts.up(from.move_toward(to, into), top + half * 0.48), LandmarkParts.up(to.move_toward(from, into), top + half * 0.48)]
	var low: Array[Vector3] = []
	for at: Vector2 in c:
		low.append(LandmarkParts.up(at, top - 0.1))
	for face: Array in [[low[0], low[1], ridge[1], ridge[0]], [low[2], low[3], ridge[0], ridge[1]]]:
		ParkMesh.quad(far.stone, face[0], face[1], face[2], face[3], Vector3.UP, sheet)
	ParkMesh.triangle(far.stone, low[1], low[2], ridge[1], Vector3.UP, sheet.darkened(0.08))
	ParkMesh.triangle(far.stone, low[3], low[0], ridge[0], Vector3.UP, sheet.darkened(0.08))
	far.roof(PackedVector2Array(c), top - 0.12, sheet.darkened(0.6), Vector3.DOWN)


## One side of a house: windows in rows, and on the street a door and perhaps balconies.
static func _side(far: LandmarkParts, far_boxes: Boxes, near_boxes: Boxes, a: Vector2, b: Vector2, out: Vector2, foot: float, floors: int, street: bool,
		wood: Color, trim: Color, luck: RandomNumberGenerator) -> void:
	var long: float = a.distance_to(b)
	var way: Vector2 = (b - a) / long
	var many: int = maxi(roundi(long / 2.7), 1)
	var arched: bool = luck.randf() < 0.45
	var turned: Basis = SeaFort._turned(way)
	var door: int = luck.randi() % many if street else -1
	for n: int in many:
		var at: Vector2 = a + way * long * (n + 0.5) / many
		for level: int in floors:
			var y: float = foot + STOREY * level
			if level == 0 and n == door:
				_door(far, far_boxes, near_boxes, at, way, out, foot, trim, turned)
				continue
			var size := Vector2(1.0, 1.75) if level > 0 else Vector2(0.95, 1.35)
			var sill: float = y + (0.75 if level > 0 else 1.05)
			var side: Vector2 = way * size.x * 0.5
			var front: Vector2 = at + out * 0.035
			far.pane([LandmarkParts.up(front - side, sill), LandmarkParts.up(front + side, sill), LandmarkParts.up(front + side, sill + size.y), LandmarkParts.up(front - side, sill + size.y)], LandmarkParts.up(out, 0.0),
					[Vector2(n * 2.0, level), Vector2(n * 2.0 + 1.0, level), Vector2(n * 2.0 + 1.0, level + 1.0), Vector2(n * 2.0, level + 1.0)], Color(0.035, 0.04, 0.045))
			near_boxes.box(LandmarkParts.up(at + out * 0.08, sill - 0.07), Vector3(size.x + 0.3, 0.12, 0.24), trim, turned)
			if arched and level > 0:
				near_boxes.head(at + out * 0.03, way, out, sill + size.y - 0.25, size.x * 0.5 + 0.12, 0.75, trim)
				near_boxes.head(at + out * 0.05, way, out, sill + size.y - 0.25, size.x * 0.5, 0.62, wood.darkened(0.3))
			else:
				near_boxes.box(LandmarkParts.up(at + out * 0.06, sill + size.y + 0.08), Vector3(size.x + 0.3, 0.14, 0.18), trim, turned)
			if level == 0:
				for k: int in 5:
					near_boxes.box(LandmarkParts.up(at + way * (k - 2) * 0.19 + out * 0.07, sill + size.y * 0.5), Vector3(0.025, size.y, 0.025), SHUT, turned)
			else:
				# Shutters: some lie back against the wall, some are pulled to.
				var opens: float = luck.randf()
				for hand: float in [1.0, -1.0]:
					var leaf: Vector2 = at + way * hand * (size.x * (0.77 if opens < 0.6 else 0.25)) + out * 0.075
					near_boxes.box(LandmarkParts.up(leaf, sill + size.y * 0.5), Vector3(size.x * 0.49, size.y, 0.045), wood, turned)
					for k: int in 6:
						near_boxes.box(LandmarkParts.up(leaf + out * 0.03, sill + size.y * (k + 0.5) / 6.0), Vector3(size.x * 0.38, 0.05, 0.03), wood.lightened(0.12), turned)
	if street and floors > 1 and long > 4.0:
		var kind: float = luck.randf()
		if kind < 0.45:
			for level: int in range(1, floors):
				_balcony(far, far_boxes, near_boxes, a + way * 0.25, b - way * 0.25, out, foot + STOREY * level, wood, turned, level == floors - 1)
		elif kind < 0.7:
			var at: Vector2 = a + way * long * (luck.randi() % many + 0.5) / many
			_balcony(far, far_boxes, near_boxes, at - way * 1.15, at + way * 1.15, out, foot + STOREY, wood, turned, true)


## A gallery of wood before a storey: brackets under it, posts and crossed rails, and a roof with a fringe over the topmost.
static func _balcony(far: LandmarkParts, far_boxes: Boxes, near_boxes: Boxes, a: Vector2, b: Vector2, out: Vector2, y: float, wood: Color, turned: Basis, last: bool) -> void:
	const DEEP: float = 1.15
	var long: float = a.distance_to(b)
	var way: Vector2 = (b - a) / long
	var middle: Vector2 = (a + b) * 0.5 + out * DEEP * 0.5
	far_boxes.box(LandmarkParts.up(middle, y - 0.02), Vector3(long, 0.13, DEEP), wood.darkened(0.1), turned)
	var bays: int = maxi(roundi(long / 1.6), 1)
	for n: int in bays + 1:
		var at: Vector2 = a + way * long * n / bays
		var edge: Vector2 = at + out * (DEEP - 0.06)
		near_boxes.beam(LandmarkParts.up(at + out * 0.03, y - 0.95), LandmarkParts.up(at + out * DEEP * 0.85, y - 0.1), 0.1, wood)
		far_boxes.beam(LandmarkParts.up(edge, y), LandmarkParts.up(edge, y + 2.75), 0.09, wood)
		if n == bays:
			continue
		var other: Vector2 = edge + way * long / bays
		near_boxes.beam(LandmarkParts.up(edge, y + 0.18), LandmarkParts.up(other, y + 0.9), 0.045, wood)
		near_boxes.beam(LandmarkParts.up(edge, y + 0.9), LandmarkParts.up(other, y + 0.18), 0.045, wood)
		# Carved corners under the beam.
		for hand: Array in [[edge, 1.0], [other, -1.0]]:
			near_boxes.beam(LandmarkParts.up(hand[0], y + 2.3), LandmarkParts.up((hand[0] as Vector2) + way * 0.4 * float(hand[1]), y + 2.7), 0.06, wood)
	var rail: Vector2 = (a + b) * 0.5 + out * (DEEP - 0.06)
	for high: float in [0.15, 0.95, 2.72]:
		far_boxes.box(LandmarkParts.up(rail, y + high), Vector3(long, 0.08, 0.08), wood, turned)
	for end: Vector2 in [a, b]:
		near_boxes.beam(LandmarkParts.up(end, y + 0.95), LandmarkParts.up(end + out * DEEP, y + 0.95), 0.07, wood)
	if last:
		var lip: Vector2 = out * (DEEP + 0.35)
		var sheet := Color(0.42, 0.27, 0.20)
		for side: float in [1.0, -1.0]:
			ParkMesh.quad(far.stone, LandmarkParts.up(a + out * 0.02, y + 3.2 + 0.01 * side), LandmarkParts.up(b + out * 0.02, y + 3.2 + 0.01 * side), LandmarkParts.up(b + lip, y + 2.78 + 0.01 * side), LandmarkParts.up(a + lip, y + 2.78 + 0.01 * side), Vector3.UP * side, sheet if side > 0.0 else sheet.darkened(0.5))
		for n: int in int(long / 0.32):
			var at: Vector2 = a + way * (n + 0.5) * long / int(long / 0.32) + lip
			near_boxes.box(LandmarkParts.up(at, y + 2.69), Vector3(0.21, 0.2, 0.025), wood, turned)


## Two heavy leaves with rows of brass studs and a carved post between them, in an arch, over a red step.
static func _door(far: LandmarkParts, far_boxes: Boxes, near_boxes: Boxes, at: Vector2, way: Vector2, out: Vector2, foot: float, trim: Color, turned: Basis) -> void:
	var wood := Color(0.17, 0.095, 0.055)
	far_boxes.head(at + out * 0.03, way, out, foot, 1.02, 3.0, trim.darkened(0.15))
	far_boxes.head(at + out * 0.05, way, out, foot, 0.84, 2.82, wood.darkened(0.25))
	for hand: float in [1.0, -1.0]:
		var leaf: Vector2 = at + way * hand * 0.40 + out * 0.08
		near_boxes.box(LandmarkParts.up(leaf, foot + 1.02), Vector3(0.72, 2.0, 0.06), wood, turned)
		for k: int in 12:
			near_boxes.box(LandmarkParts.up(leaf + way * (k % 3 - 1) * 0.22 + out * 0.045, foot + 0.35 + 0.44 * (k / 3)), Vector3(0.05, 0.05, 0.05), Color(0.52, 0.40, 0.18), turned)
	near_boxes.box(LandmarkParts.up(at + out * 0.11, foot + 1.05), Vector3(0.12, 2.1, 0.08), wood.lightened(0.1), turned)
	near_boxes.box(LandmarkParts.up(at + out * 0.09, foot + 2.12), Vector3(1.66, 0.18, 0.1), wood.lightened(0.1), turned)
	far_boxes.box(LandmarkParts.up(at + out * 0.2, foot - 0.05), Vector3(2.0, 0.26, 0.5), Color(0.46, 0.17, 0.13), turned)


## The same box again and again, and a few round-headed boards: hundreds of thousands of them, too many to draw one by one.
class Boxes extends RefCounted:
	static var _meshes: Dictionary = {} # Vector2(half, high) of a board, or Vector2.ZERO for the box -> Mesh

	var _places: Dictionary = {} # the same -> PackedFloat32Array as MultiMesh.buffer wants it


	func box(at: Vector3, size: Vector3, colour: Color, turned: Basis = Basis.IDENTITY) -> void:
		_put(Vector2.ZERO, turned.x * size.x, turned.y * size.y, turned.z * size.z, at, colour)


	func beam(from: Vector3, to: Vector3, thick: float, colour: Color) -> void:
		var along: Vector3 = to - from
		var z: Vector3 = along.normalized()
		var x: Vector3 = (Vector3.UP if absf(z.y) < 0.99 else Vector3.RIGHT).cross(z).normalized()
		_put(Vector2.ZERO, x * thick, z.cross(x) * thick, along, (from + to) * 0.5, colour)


	func head(at: Vector2, way: Vector2, out: Vector2, foot: float, half: float, high: float, colour: Color) -> void:
		var z := Vector3(out.x, 0.0, out.y)
		_put(Vector2(half, high), Vector3.UP.cross(z), Vector3.UP, z, LandmarkParts.up(at, foot), colour)


	func _put(what: Vector2, x: Vector3, y: Vector3, z: Vector3, at: Vector3, colour: Color) -> void:
		if not _places.has(what):
			_places[what] = PackedFloat32Array()
		_places[what].append_array([x.x, y.x, z.x, at.x, x.y, y.y, z.y, at.y, x.z, y.z, z.z, at.z, colour.r, colour.g, colour.b, 1.0])


	func shown(stuff: Material) -> Array[MultiMeshInstance3D]:
		var result: Array[MultiMeshInstance3D] = []
		for what: Vector2 in _places:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.use_colors = true
			many.mesh = _mesh(what)
			many.instance_count = (_places[what] as PackedFloat32Array).size() / 16
			many.buffer = _places[what]
			var instance := MultiMeshInstance3D.new()
			instance.multimesh = many
			instance.material_override = stuff
			result.append(instance)
		return result


	static func _mesh(what: Vector2) -> Mesh:
		if not _meshes.has(what):
			var parts := LandmarkParts.new()
			if what == Vector2.ZERO:
				ParkMesh.box(parts.stone, Vector3.ZERO, Vector3.ONE, Color.WHITE)
			else:
				CityLandmarks._round_head(parts, Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, 0.0, what.x, what.y, Color.WHITE)
			_meshes[what] = parts.stone.commit()
		return _meshes[what]
