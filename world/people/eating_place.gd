class_name EatingPlace
extends Node3D
## Tables under a cloth where one sits down to fried fish with ugali and greens: benches, a can to wash
## the hands, a charcoal stove with a pan and somebody who turns the fish. A few guests eat; whoever comes
## walks to seat(), and sit_down() does the rest. One plate takes PLATE seconds.

signal plate_empty(person: Person)

const PLATE: float = 11.4 ## s from sitting down until it is empty: four mouthfuls and the hands put down
## Where there is one: its middle, how it is turned, its name (an invented one) and what stands there.
const ALL: Dictionary = {
	&"kisumu": {"at": Vector3(-800.6, 0.0, 471.0), "turn": 0.0, "board": "MAMA AKINYI", "says": "Samaki, ugali na mboga"}}
const TABLES: Array[float] = [-1.08, 1.08] ## along X
const TABLE := Vector3(1.55, 0.045, 0.70)
const BENCH := Vector3(1.50, 0.045, 0.27)
const SITS: float = 0.46 ## m the benches are high
const OFF: float = 0.635 ## m from the middle of a table to who sits at it
const APART: float = 0.37 ## m from the middle of a bench to each of the two on it
const STOVE := Vector3(2.95, 0.0, -0.10)
const COOK := Vector3(2.95, 0.0, 0.52)
const WASH := Vector3(-2.45, 0.0, 0.95)
const GROUND := Rect2(-2.95, -1.80, 7.30, 3.60) ## what it takes up, along X and Z from its middle
const GUESTS: Array[String] = ["man5", "woman2", "man4_b"]
const THEIRS: Array[int] = [0, 5, 6] ## the seats they have
const COOKS: String = "woman2_b"
const NEAR: float = 70.0 ## m from which the people are there at all

var guests: Array[Person] = []
var cook: Person
var _seats: Array[Transform3D] = []
var _whose: Array[Person] = [] ## who sits on each, or null
var _free: int = 1
var _rests: PackedFloat32Array = [] # s until a guest gets another plate
var _bodies: StaticBody3D
var _looked: float = 0.0
var _random := RandomNumberGenerator.new()


## Builds what belongs to this town and adds it to its map as "EatingPlace"; nothing elsewhere.
static func put_on(map: CityMap, id: StringName) -> EatingPlace:
	var old: Node = map.get_node_or_null(^"EatingPlace")
	if old != null:
		map.remove_child(old)
		old.queue_free()
	if not ALL.has(id):
		return null
	var here := EatingPlace.new()
	here.name = "EatingPlace"
	map.add_child(here)
	here._stand(map, ALL[id])
	return here


## Whether nobody else should stand or walk at `at` on the map of a town.
static func takes(id: StringName, at: Vector3, margin: float = 0.0) -> bool:
	if not ALL.has(id):
		return false
	var there: Vector3 = (at - (ALL[id]["at"] as Vector3)).rotated(Vector3.UP, -float(ALL[id]["turn"]))
	return GROUND.grow(margin).has_point(Vector2(there.x, there.z))


func has_seat() -> bool:
	return _whose.has(null)


## The next free seat, on the ground under it, facing the table.
func seat() -> Transform3D:
	var n: int = _whose.find(null)
	return global_transform * _seats[maxi(n, 0)]


## Puts them on the free seat nearest to them, with a plate before them.
func sit_down(person: Person, food: StringName) -> void:
	var best: int = _whose.find(person)
	for n: int in _seats.size():
		if _whose[n] == null and best < 0:
			best = n
		if _whose[n] == null and _whose[best] == null and _spot(n).distance_to(person.global_position) < _spot(best).distance_to(person.global_position):
			best = n
	if best < 0:
		return
	_whose[best] = person
	_to(person, global_transform * _seats[best], true)
	person.seat = SITS
	person.sitting = true
	var diner: Diner = Diner.of(person)
	if diner != null:
		diner.stop()
	diner = Diner.give(person, food)
	diner.emptied.connect(func() -> void: plate_empty.emit(person))


## Up, and behind the bench. The seat is free again.
func get_up(person: Person) -> void:
	var n: int = _whose.find(person)
	if n < 0:
		return
	_whose[n] = null
	var diner: Diner = Diner.of(person)
	if diner != null:
		diner.stop()
	person.sitting = false
	var behind: Transform3D = global_transform * _seats[n] * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.62))
	_to(person, behind, false)


## So many seats are never taken by guests.
func keep_free(count: int) -> void:
	_free = clampi(count, 0, _seats.size())
	while _whose.count(null) < _free and not guests.is_empty():
		var last: Person = guests.pop_back()
		get_up(last)
		last.queue_free()


func _spot(n: int) -> Vector3:
	return global_transform * _seats[n].origin


## The player is carried by a Walker; everybody else by their own feet.
func _to(person: Person, place: Transform3D, sits: bool) -> void:
	var walker := person.get_parent() as Walker
	if walker == null:
		person.global_transform = Transform3D(place.basis.orthonormalized(), place.origin)
	else:
		if sits:
			walker.add_collision_exception_with(_bodies)
		else:
			walker.remove_collision_exception_with(_bodies)
		walker.place(place.origin, -place.basis.z)
	person.motion.placed()


func _stand(map: CityMap, known: Dictionary) -> void:
	var middle: Vector3 = known["at"]
	middle.y = map.height_at(middle)
	transform = Transform3D(Basis(Vector3.UP, known["turn"]), middle)
	_random.seed = 5
	for table: float in TABLES:
		for side: float in [1.0, -1.0]:
			for along: float in [-APART, APART]:
				_seats.append(Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3(table + along, 0.0, side * OFF)))
				_whose.append(null)
	_bodies = StaticBody3D.new()
	add_child(_bodies)
	_wood(known)
	_things()
	for n: int in GUESTS.size():
		var guest := Person.new()
		add_child(guest)
		guest.setup_as(GUESTS[n])
		guest.seat = SITS
		guest.sitting = true
		guest.transform = _seats[THEIRS[n]]
		guest.motion.pastime.allowed = false
		_whose[THEIRS[n]] = guest
		guests.append(guest)
		_rests.append(0.0)
		var diner: Diner = Diner.give(guest, &"omena" if n == 2 else &"tilapia", 5.6 + 0.9 * n, 12)
		diner.eaten = n * 3
		diner._beat = 0.3 * n
	cook = Person.new()
	add_child(cook)
	cook.setup_as(COOKS)
	cook.position = COOK
	cook.motion.pastime.allowed = false
	CookHands.give(cook, STOVE - COOK)


func _process(delta: float) -> void:
	for n: int in guests.size():
		var diner: Diner = Diner.of(guests[n])
		if diner != null and diner.empty:
			_rests[n] += delta
			if _rests[n] > 25.0 + 10.0 * n:
				_rests[n] = 0.0
				diner.refill()
	_looked -= delta
	if _looked > 0.0:
		return
	_looked = 0.5
	var camera: Camera3D = get_viewport().get_camera_3d()
	var near: bool = camera == null or camera.global_position.distance_to(global_position) < NEAR
	for one: Person in guests + [cook]:
		if one.visible != near:
			one.visible = near
			one.process_mode = Node.PROCESS_MODE_INHERIT if near else Node.PROCESS_MODE_DISABLED


## Tables, benches, posts and the cloth over them, in the worn wood of the market.
func _wood(known: Dictionary) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plank: int = 0
	for table: float in TABLES:
		for n: int in 4:
			plank += 1
			_board(tool, Transform3D(Basis(Vector3.UP, 0.004 * (n % 3 - 1)), Vector3(table + 0.008 * (n % 2), Diner.TABLE - TABLE.y * 0.5 - 0.001 * (n % 2), (n - 1.5) * TABLE.z / 4.0)),
				Vector3(TABLE.x, TABLE.y, TABLE.z / 4.0 - 0.006), plank)
		for x: float in [-0.66, 0.66]:
			for z: float in [-0.27, 0.27]:
				plank += 1
				_board(tool, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(table + x, (Diner.TABLE - TABLE.y) * 0.5, z)), Vector3(Diner.TABLE - TABLE.y, 0.065, 0.065), plank)
			_board(tool, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(table + x, 0.63, 0.0)), Vector3(0.60, 0.09, 0.03), plank + 2)
		_board(tool, Transform3D(Basis.IDENTITY, Vector3(table, 0.24, 0.0)), Vector3(1.32, 0.06, 0.035), plank + 5)
		_box(Vector3(table, Diner.TABLE * 0.5, 0.0), Vector3(TABLE.x, Diner.TABLE, TABLE.z))
		for side: float in [-1.0, 1.0]:
			var z: float = side * (OFF + 0.02)
			plank += 1
			_board(tool, Transform3D(Basis.IDENTITY, Vector3(table, SITS - BENCH.y * 0.5, z)), BENCH, plank)
			for x: float in [-0.60, 0.60]:
				_board(tool, Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(table + x, (SITS - BENCH.y) * 0.5, z)), Vector3(SITS - BENCH.y, 0.04, 0.22), plank + 1)
			_box(Vector3(table, SITS * 0.5, z), Vector3(BENCH.x, SITS, BENCH.z))
	# Six posts, no two quite upright, and poles along the top.
	var tops: Array[Vector3] = []
	for x: float in [-2.25, 0.0, 2.25]:
		for z: float in [-1.45, 1.45]:
			var high: float = 2.55 if z < 0.0 else 2.25
			var top := Vector3(x + _random.randf_range(-0.04, 0.04), high, z + _random.randf_range(-0.04, 0.04))
			tops.append(top)
			_pole(tool, Vector3(x, -0.3, z), top + Vector3(0.0, 0.08, 0.0), 0.042)
			_box(Vector3(x, 1.1, z), Vector3(0.09, 2.2, 0.09))
	for pair: Array in [[0, 4], [1, 5], [0, 1], [2, 3], [4, 5]]:
		var a: Vector3 = tops[pair[0]]
		var b: Vector3 = tops[pair[1]]
		_pole(tool, a - (b - a).normalized() * 0.2, b + (b - a).normalized() * 0.2, 0.030)
	tool.generate_normals()
	tool.generate_tangents()
	_show(tool.commit(), MarketAtlas.frame_material(), 220.0)
	_show(_cloth(), MarketAtlas.cloth_material(), 220.0)
	# The name on two boards under the edge of the cloth, on the side one comes from.
	var sign_ := SurfaceTool.new()
	sign_.begin(Mesh.PRIMITIVE_TRIANGLES)
	_board(sign_, Transform3D(Basis(Vector3.BACK, 0.012), Vector3(0.0, 2.24, -1.52)), Vector3(1.9, 0.36, 0.025), 3, Color(0.42, 0.62, 0.72))
	sign_.generate_normals()
	sign_.generate_tangents()
	_show(sign_.commit(), MarketAtlas.frame_material(), 120.0)
	for line: Array in [[known["board"], 0.066, 150, Color(0.97, 0.94, 0.84)], [known["says"], -0.095, 84, Color(0.98, 0.86, 0.36)]]:
		var words := Label3D.new()
		words.text = line[0]
		words.font_size = line[2]
		words.pixel_size = 0.0011
		words.modulate = line[3]
		words.outline_size = 0
		words.shaded = true
		words.double_sided = false
		words.transform = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.BACK, -0.012), Vector3(0.0, 2.24 + line[1], -1.536))
		words.visibility_range_end = 60.0
		add_child(words)


## A cloth that hangs a little between the poles, with a hem that the wind has worn.
func _cloth() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var picture: Rect2 = MarketAtlas.frame(&"tarp")
	var point: Callable = func(u: float, v: float) -> Vector3:
		var x: float = lerpf(-2.5, 2.5, u)
		var z: float = lerpf(-1.72, 1.72, v)
		var sag: float = 0.16 * absf(sin(u * TAU)) * sin(v * PI) + 0.012 * sin(u * 23.0 + v * 9.0)
		var hem: float = 0.10 * (smoothstep(0.93, 1.0, v) + smoothstep(0.07, 0.0, v)) * (1.0 + 0.4 * sin(u * 31.0))
		return Vector3(x, lerpf(2.66, 2.33, v) - sag - hem, z)
	for column: int in 28:
		for row: int in 14:
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u: float = (column + step.x) / 28.0
				var v: float = (row + step.y) / 14.0
				tool.set_color(Color(0.86, 0.88, 0.92))
				tool.set_uv(picture.position + Vector2(u, v) * picture.size)
				tool.add_vertex(point.call(u, v))
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


## Stove, pan and fish, pots, and the can for washing hands.
func _things() -> void:
	var kit := KitShapes.new()
	var iron := KitShapes.new()
	# The stove: half a drum on three stones, with a door for the charcoal.
	kit.cylinder(STOVE + Vector3(0.0, 0.10, 0.0), STOVE + Vector3(0.0, 0.62, 0.0), 0.285, Color(0.19, 0.12, 0.09), 24)
	for n: int in 3:
		var turn: float = TAU * n / 3.0
		kit.soft(Vector3(0.16, 0.12, 0.14), STOVE + Vector3(cos(turn) * 0.2, 0.05, sin(turn) * 0.2), Color(0.36, 0.33, 0.30), 0.04, 2)
	kit.soft(Vector3(0.20, 0.14, 0.03), STOVE + Vector3(0.0, 0.26, -0.275), Color(0.05, 0.035, 0.03), 0.01)
	# A wide pan with oil, fish side by side in it.
	iron.cylinder(STOVE + Vector3(0.0, 0.62, 0.0), STOVE + Vector3(0.0, 0.645, 0.0), 0.29, Color(0.10, 0.10, 0.10), 32)
	var rim := PackedVector3Array()
	for n: int in 33:
		rim.append(STOVE + Vector3(cos(TAU * n / 32.0) * 0.305, 0.675, sin(TAU * n / 32.0) * 0.305))
	iron.tube(rim, 0.034, Color(0.13, 0.13, 0.13), 8)
	kit.cylinder(STOVE + Vector3(0.0, 0.64, 0.0), STOVE + Vector3(0.0, 0.662, 0.0), 0.275, Color(0.42, 0.25, 0.06), 32)
	# A small table beside it: the pot of ugali with its lid, a pot of greens, a tray.
	var side: Vector3 = STOVE + Vector3(0.78, 0.0, 0.10)
	kit.soft(Vector3(0.70, 0.04, 0.60), side + Vector3(0.0, 0.70, 0.0), Color(0.33, 0.22, 0.13), 0.006)
	for x: float in [-0.30, 0.30]:
		for z: float in [-0.25, 0.25]:
			kit.soft(Vector3(0.05, 0.68, 0.05), side + Vector3(x, 0.34, z), Color(0.27, 0.18, 0.11), 0.005)
	iron.cylinder(side + Vector3(-0.15, 0.72, -0.08), side + Vector3(-0.15, 0.90, -0.08), 0.15, Color(0.62, 0.63, 0.64), 28)
	iron.cylinder(side + Vector3(-0.15, 0.90, -0.08), side + Vector3(-0.15, 0.915, -0.08), 0.157, Color(0.70, 0.71, 0.72), 28)
	iron.soft(Vector3(0.05, 0.03, 0.02), side + Vector3(-0.15, 0.93, -0.08), Color(0.10, 0.10, 0.10), 0.008)
	iron.cylinder(side + Vector3(0.18, 0.72, 0.10), side + Vector3(0.18, 0.83, 0.10), 0.12, Color(0.55, 0.56, 0.57), 28)
	kit.cylinder(side + Vector3(0.18, 0.80, 0.10), side + Vector3(0.18, 0.835, 0.10), 0.108, Color(0.07, 0.19, 0.04), 20)
	# A sack of charcoal, open.
	kit.soft(Vector3(0.40, 0.62, 0.34), STOVE + Vector3(0.95, 0.31, -0.72), Color(0.46, 0.40, 0.30), 0.12, 4)
	kit.soft(Vector3(0.28, 0.08, 0.24), STOVE + Vector3(0.95, 0.62, -0.72), Color(0.045, 0.045, 0.05), 0.03, 2)
	# To wash the hands: a bucket with a lid and a tap on a stool, a basin under it, soap on the lid.
	for x: float in [-0.14, 0.14]:
		for z: float in [-0.14, 0.14]:
			kit.soft(Vector3(0.04, 0.68, 0.04), WASH + Vector3(x, 0.34, z), Color(0.30, 0.20, 0.12), 0.005)
	kit.soft(Vector3(0.40, 0.035, 0.40), WASH + Vector3(0.0, 0.69, 0.0), Color(0.36, 0.24, 0.15), 0.006)
	kit.cylinder(WASH + Vector3(0.0, 0.71, 0.0), WASH + Vector3(0.0, 1.04, 0.0), 0.155, Color(0.05, 0.22, 0.52), 28)
	kit.cylinder(WASH + Vector3(0.0, 1.04, 0.0), WASH + Vector3(0.0, 1.065, 0.0), 0.165, Color(0.85, 0.86, 0.86), 28)
	iron.tube(PackedVector3Array([WASH + Vector3(0.0, 0.77, -0.15), WASH + Vector3(0.0, 0.77, -0.215), WASH + Vector3(0.0, 0.735, -0.225)]), 0.012, Color(0.72, 0.60, 0.28), 8)
	kit.soft(Vector3(0.075, 0.025, 0.05), WASH + Vector3(0.05, 1.078, -0.04), Color(0.80, 0.88, 0.55), 0.01, 2)
	var basin := PackedVector3Array()
	for n: int in 29:
		basin.append(WASH + Vector3(cos(TAU * n / 28.0) * 0.22, 0.155, -0.40 + sin(TAU * n / 28.0) * 0.22))
	kit.tube(basin, 0.012, Color(0.62, 0.10, 0.10), 6)
	kit.cylinder(WASH + Vector3(0.0, 0.0, -0.40), WASH + Vector3(0.0, 0.13, -0.40), 0.205, Color(0.62, 0.10, 0.10), 28)
	kit.cylinder(WASH + Vector3(0.0, 0.12, -0.40), WASH + Vector3(0.0, 0.136, -0.40), 0.195, Color(0.42, 0.46, 0.46), 28)
	# On the tables: salt, chillies in a bottle, water.
	for table: float in TABLES:
		var at := Vector3(table, Diner.TABLE, 0.02)
		kit.cylinder(at + Vector3(-0.03, 0.0, 0.0), at + Vector3(-0.03, 0.07, 0.0), 0.021, Color(0.88, 0.88, 0.86), 14)
		kit.cylinder(at + Vector3(-0.03, 0.07, 0.0), at + Vector3(-0.03, 0.088, 0.0), 0.022, Color(0.70, 0.12, 0.10), 14)
		kit.cylinder(at + Vector3(0.035, 0.0, 0.02), at + Vector3(0.035, 0.12, 0.02), 0.026, Color(0.60, 0.10, 0.04), 14)
		kit.cylinder(at + Vector3(0.035, 0.12, 0.02), at + Vector3(0.035, 0.165, 0.02), 0.011, Color(0.80, 0.76, 0.66), 10)
	_show(kit.mesh(KitShapes.look(0.72)), null, 90.0)
	_show(iron.mesh(KitShapes.look(0.38, 0.75)), null, 90.0)
	for n: int in 3:
		var fish: MeshInstance3D = _show(Food.fried_fish(0.0), Food.cooked(), 25.0)
		fish.transform = Transform3D(Basis(Vector3.UP, 0.10 * (n - 1)), STOVE + Vector3([0.01, -0.02, 0.02][n], 0.664, -0.135 + 0.135 * n))
	_box(STOVE + Vector3(0.0, 0.35, 0.0), Vector3(0.62, 0.7, 0.62))
	_box(side + Vector3(0.0, 0.36, 0.0), Vector3(0.70, 0.72, 0.60))
	_box(WASH + Vector3(0.0, 0.5, 0.0), Vector3(0.42, 1.0, 0.42))


func _show(mesh: Mesh, look: Material, seen: float) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = look
	shown.visibility_range_end = seen
	add_child(shown)
	return shown


func _box(at: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	shape.position = at
	_bodies.add_child(shape)


## A sawn board, the grain along its X.
static func _board(tool: SurfaceTool, place: Transform3D, size: Vector3, n: int, tint: Color = Color(0.92, 0.86, 0.80)) -> void:
	var picture: Rect2 = MarketAtlas.plank(n)
	var part: float = minf(size.x / 1.7, 1.0)
	var starts: float = fposmod(n * 0.37, 1.0) * (1.0 - part)
	tool.set_color(tint.darkened(0.05 * (n % 4)))
	for axis: int in 3:
		var u: int = 0 if axis != 0 else 1
		var v: int = 3 - axis - u
		for way: float in [-1.0, 1.0]:
			for corner: Vector2 in ([Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1)] as Array[Vector2]):
				var c: Vector2 = corner
				var out := Vector3.ZERO
				out[axis] = way
				var p := Vector3.ZERO
				p[axis] = way
				p[u] = c.x
				p[v] = c.y
				# The front of a triangle runs clockwise as seen from outside.
				var turned: float = Vector3.RIGHT.cross(Vector3.UP).z
				var normal: Vector3 = _axis(u).cross(_axis(v)) * turned
				if normal[axis] * way < 0.0:
					p[u] = c.y
					p[v] = c.x
					c = Vector2(c.y, c.x)
				tool.set_uv(picture.position + Vector2(starts + (c.x * 0.5 + 0.5) * part, (c.y * 0.5 + 0.5) * minf(size[v] / 0.18, 1.0)) * picture.size)
				tool.add_vertex(place * (p * size * 0.5))


static func _axis(n: int) -> Vector3:
	return [Vector3.RIGHT, Vector3.UP, Vector3.BACK][n]


static func _pole(tool: SurfaceTool, from: Vector3, to: Vector3, thick: float) -> void:
	var picture: Rect2 = MarketAtlas.frame(&"bark")
	var along: Vector3 = (to - from).normalized()
	var side: Vector3 = along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.BACK).normalized()
	tool.set_color(Color(0.95, 0.90, 0.85))
	for n: int in 9:
		for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
			var turn: float = TAU * (n + step.x) / 9.0
			tool.set_uv(picture.position + Vector2((n + step.x) / 9.0 * 0.5, float(step.y)) * picture.size)
			tool.add_vertex((to if step.y == 1 else from) + side.rotated(along, turn) * thick * (0.88 if step.y == 1 else 1.0))
