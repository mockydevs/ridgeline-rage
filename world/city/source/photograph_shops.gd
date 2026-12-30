extends SceneTree
## What stands in the shop windows of a big city: twelve small rooms are furnished here, lit and photographed through their
## glass, and tower_wall.gdshader shows the pictures. assets/buildings/shop_windows.jpg; needs a window:
##   godot --path . --script world/city/source/photograph_shops.gd -- <folder of bare patterns from make_prints.py>

const ROOM := Vector3(4.2, 2.88, 2.2)
const CELL := Vector2i(512, 352)
const PLAIN: Array[Color] = [Color(0.86, 0.22, 0.16), Color(0.95, 0.72, 0.14), Color(0.12, 0.42, 0.66), Color(0.20, 0.55, 0.30), Color(0.93, 0.92, 0.88), Color(0.90, 0.46, 0.14), Color(0.45, 0.20, 0.45), Color(0.10, 0.12, 0.16)]

var _room: Node3D
var _parts: Dictionary = {}
var _luck := RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = CELL * 2
	var stock := (load("res://assets/buildings/shop_parts.glb") as PackedScene).instantiate()
	for part: MeshInstance3D in stock.find_children("*", "MeshInstance3D", true, false):
		_parts[String(part.name)] = part.mesh
	stock.free()
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color.BLACK
	air.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.environment.ambient_light_color = Color(0.9, 0.93, 1.0)
	air.environment.ambient_light_energy = 0.55
	air.environment.ssao_enabled = true
	root.add_child(air)
	for x: float in [-1.1, 1.1]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(x, 2.6, -0.5)
		lamp.light_color = Color(1.0, 0.93, 0.82)
		lamp.light_energy = 1.3
		lamp.omni_range = 5.0
		lamp.shadow_enabled = true
		root.add_child(lamp)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 1.5, 7.0)
	camera.fov = rad_to_deg(2.0 * atan(ROOM.y * 0.5 / 7.0))
	camera.v_offset = ROOM.y * 0.5 - 1.5
	root.add_child(camera)
	camera.make_current()
	var sheet := Image.create(CELL.x * 4, CELL.y * 3, false, Image.FORMAT_RGB8)
	var trades: Array[Callable] = [_groceries, _clothes, _phones, _chemist, _money, _cafe, _shoes, _books, _hair, _printing, _cloth, _hardware]
	for n: int in trades.size():
		_luck.seed = 40 + n
		_room = Node3D.new()
		root.add_child(_room)
		var paint: Color = [Color(0.80, 0.78, 0.70), Color(0.86, 0.84, 0.80), Color(0.62, 0.70, 0.78), Color(0.84, 0.90, 0.87), Color(0.70, 0.78, 0.72), Color(0.80, 0.62, 0.42),
				Color(0.80, 0.74, 0.66), Color(0.70, 0.60, 0.46), Color(0.88, 0.70, 0.74), Color(0.78, 0.82, 0.86), Color(0.86, 0.80, 0.66), Color(0.66, 0.66, 0.62)][n]
		_box(Vector3(0.0, ROOM.y * 0.5, -ROOM.z), Vector3(ROOM.x, ROOM.y, 0.05), paint)
		_box(Vector3(0.0, -0.02, -ROOM.z * 0.5), Vector3(ROOM.x, 0.05, ROOM.z), Color(0.50, 0.46, 0.41))
		_box(Vector3(0.0, ROOM.y, -ROOM.z * 0.5), Vector3(ROOM.x, 0.05, ROOM.z), Color(0.85, 0.85, 0.82))
		for side: float in [-1.0, 1.0]:
			_box(Vector3(side * ROOM.x * 0.5, ROOM.y * 0.5, -ROOM.z * 0.5), Vector3(0.05, ROOM.y, ROOM.z), paint.darkened(0.12))
		trades[n].call()
		for k: int in 6:
			await process_frame
		var picture: Image = root.get_texture().get_image()
		picture.convert(Image.FORMAT_RGB8)
		picture.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, CELL), Vector2i(n % 4, n / 4) * CELL)
		_room.free()
	print("shop windows: saved %d" % sheet.save_jpg("res://assets/buildings/shop_windows.jpg", 0.9))
	quit()


func _mesh(mesh: Mesh, at: Vector3, look: Material = null, turn: float = 0.0, size: Vector3 = Vector3.ONE) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.transform = Transform3D(Basis(Vector3.UP, turn).scaled(size), at)
	shown.material_override = look
	_room.add_child(shown)


func _of(colour: Color, shine: float = 0.0) -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = 0.8 - shine * 0.6
	return look


func _box(at: Vector3, size: Vector3, colour: Color, turn: float = 0.0, shine: float = 0.0) -> void:
	var box := BoxMesh.new()
	box.size = size
	_mesh(box, at, _of(colour, shine), turn)


func _can(foot: Vector3, high: float, wide: float, colour: Color, top: float = 1.0) -> void:
	var can := CylinderMesh.new()
	can.height = high
	can.bottom_radius = wide
	can.top_radius = wide * top
	can.radial_segments = 16
	_mesh(can, foot + Vector3.UP * high * 0.5, _of(colour, 0.5))


func _ball(at: Vector3, wide: float, colour: Color) -> void:
	var ball := SphereMesh.new()
	ball.radius = wide
	ball.height = wide * 2.0
	_mesh(ball, at, _of(colour, 0.2))


func _some(from: Array[Color] = PLAIN) -> Color:
	return from[_luck.randi() % from.size()].lerp(Color(0.6, 0.55, 0.5), _luck.randf() * 0.25)


## Boards on the back wall or in the window, and on each what `put` lays there.
func _shelves(left: float, right: float, heights: Array, z: float, deep: float, colour: Color, put: Callable) -> void:
	var back: float = z - deep * 0.5
	for x: float in [left, right]:
		_box(Vector3(x, heights[-1] * 0.5 + 0.2, z), Vector3(0.04, heights[-1] + 0.4, deep), colour)
	for high: float in heights:
		_box(Vector3((left + right) * 0.5, high - 0.02, z), Vector3(right - left, 0.04, deep), colour)
		var x: float = left + 0.06
		while x < right - 0.1:
			x += put.call(Vector3(x, high, back + deep * 0.62)) as float


func _packet(at: Vector3) -> float:
	var wide: float = _luck.randf_range(0.09, 0.2)
	var high: float = _luck.randf_range(0.14, 0.30)
	var colour: Color = _some()
	if _luck.randf() < 0.45:
		_can(at + Vector3(wide * 0.5, 0.0, 0.0), high, wide * 0.42, colour, _luck.randf_range(0.35, 1.0))
		_can(at + Vector3(wide * 0.5, high * 0.3, 0.0), high * 0.3, wide * 0.43, Color(0.95, 0.94, 0.9))
	else:
		_box(at + Vector3(wide * 0.5, high * 0.5, 0.0), Vector3(wide * 0.92, high, 0.14), colour)
		_box(at + Vector3(wide * 0.5, high * 0.6, 0.071), Vector3(wide * 0.7, high * 0.28, 0.004), Color(0.96, 0.95, 0.9))
	return wide


## A garment as it was tailored, on a stand.
func _garment(called: String, texture: String, x: float, z: float, turn: float, tint: Color = Color.WHITE, lift: float = 0.0) -> void:
	var look := StandardMaterial3D.new()
	look.albedo_texture = ImageTexture.create_from_image(Image.load_from_file("res://assets/people/shirts/%s.jpg" % texture))
	look.albedo_color = tint
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(load("res://assets/people/shirts/%s.res" % called), Vector3(x, lift, z), look, turn)
	_can(Vector3(x, 0.0, z), 1.0 + lift, 0.018, Color(0.75, 0.75, 0.76))
	_can(Vector3(x, 0.0, z), 0.03, 0.16, Color(0.75, 0.75, 0.76))
	_can(Vector3(x, 1.38 + lift, z), 0.12, 0.05, Color(0.80, 0.70, 0.55), 0.9)
	_ball(Vector3(x, 1.52 + lift, z), 0.05, Color(0.80, 0.70, 0.55))


func _poster(x: float, y: float, wide: float, high: float, ground: Color, z: float = -ROOM.z + 0.04) -> void:
	_box(Vector3(x, y, z), Vector3(wide, high, 0.02), ground)
	_box(Vector3(x, y + high * 0.33, z + 0.012), Vector3(wide * 0.8, high * 0.14, 0.004), Color(0.97, 0.96, 0.92))
	for n: int in 3:
		_box(Vector3(x - wide * 0.1, y - high * (0.18 + 0.1 * n), z + 0.012), Vector3(wide * (0.6 - 0.1 * n), high * 0.04, 0.004), Color(0.97, 0.96, 0.92))
	_ball(Vector3(x, y + high * 0.05, z), minf(wide, high) * 0.14, ground.lightened(0.5))


func _counter(x: float, wide: float, z: float, colour: Color) -> void:
	_box(Vector3(x, 0.5, z), Vector3(wide, 1.0, 0.5), colour)
	_box(Vector3(x, 1.02, z), Vector3(wide + 0.06, 0.05, 0.56), colour.lightened(0.45), 0.0, 0.6)


func _groceries() -> void:
	_shelves(-2.0, 2.0, [0.35, 0.8, 1.25, 1.7, 2.15], -1.9, 0.4, Color(0.92, 0.92, 0.9), _packet)
	_shelves(-1.9, -0.2, [0.3, 0.72], -0.5, 0.4, Color(0.7, 0.55, 0.36), _packet)
	for n: int in 3:
		var colour: Color = [Color(0.95, 0.55, 0.10), Color(0.80, 0.15, 0.10), Color(0.45, 0.65, 0.15)][n]
		_box(Vector3(0.35 + n * 0.62, 0.3, -0.45), Vector3(0.56, 0.6, 0.5), Color(0.55, 0.38, 0.2))
		for k: int in 26:
			_ball(Vector3(0.35 + n * 0.62 + _luck.randf_range(-0.22, 0.22), 0.62 + _luck.randf() * 0.09, -0.45 + _luck.randf_range(-0.2, 0.2)), 0.055, colour.lerp(Color.YELLOW, _luck.randf() * 0.25))


func _clothes() -> void:
	_garment("man3_buttoned", "man3", -1.45, -0.7, 0.25, Color(0.25, 0.42, 0.62))
	_garment("woman_shirt", "woman", -0.5, -0.55, -0.15, Color(0.80, 0.24, 0.22))
	_garment("woman5_shirt", "woman5", 0.45, -0.7, 0.1, Color(0.93, 0.76, 0.25))
	_garment("man4_polo", "man4", 1.45, -0.6, -0.3, Color(0.20, 0.42, 0.30))
	_can(Vector3(-1.9, 1.85, -1.75), 0.02, 0.02, Color.GRAY)
	_box(Vector3(0.0, 1.95, -1.8), Vector3(3.8, 0.03, 0.03), Color(0.75, 0.75, 0.76), 0.0, 0.8)
	var x: float = -1.85
	while x < 1.85:
		_box(Vector3(x, 1.52, -1.8), Vector3(0.05, _luck.randf_range(0.6, 0.85), 0.42), _some(), _luck.randf_range(-0.15, 0.15))
		x += 0.075


func _phones() -> void:
	for n: int in 3:
		_box(Vector3(-1.35 + n * 1.35, 2.0, -2.12), Vector3(1.15, 0.68, 0.06), Color(0.02, 0.02, 0.025), 0.0, 0.8)
		_box(Vector3(-1.35 + n * 1.35, 2.0, -2.085), Vector3(1.09, 0.62, 0.004), [Color(0.10, 0.45, 0.75), Color(0.85, 0.40, 0.12), Color(0.15, 0.60, 0.35)][n])
		_ball(Vector3(-1.35 + n * 1.35 + 0.2, 1.95, -2.12), 0.14, Color(0.98, 0.9, 0.6))
	_counter(0.0, 3.8, -1.45, Color(0.16, 0.24, 0.34))
	for n: int in 3:
		var high: float = 0.55 + 0.32 * n
		_box(Vector3(0.0, high, -0.35 - 0.24 * n), Vector3(3.8, 0.03, 0.26), Color(0.90, 0.95, 0.97), 0.0, 0.7)
		for k: int in 15:
			if _luck.randf() < 0.88:
				var at := Vector3(-1.75 + k * 0.25, high + 0.1, -0.35 - 0.24 * n)
				_box(at, Vector3(0.085, 0.17, 0.012), Color(0.03, 0.03, 0.035), 0.0, 0.8)
				_box(at + Vector3(0.0, 0.0, 0.008), Vector3(0.074, 0.15, 0.002), _some().lightened(0.2))
	_box(Vector3(0.0, 0.26, -0.4), Vector3(3.8, 0.5, 0.4), Color(0.16, 0.24, 0.34))


func _chemist() -> void:
	var soft: Array[Color] = [Color(0.95, 0.95, 0.95), Color(0.45, 0.72, 0.85), Color(0.40, 0.72, 0.52), Color(0.94, 0.80, 0.45), Color(0.88, 0.45, 0.42)]
	_shelves(-2.0, 2.0, [0.5, 0.85, 1.2, 1.55, 1.9, 2.25], -1.95, 0.3, Color(0.97, 0.97, 0.97), func(at: Vector3) -> float:
		var wide: float = _luck.randf_range(0.06, 0.13)
		_box(at + Vector3(wide * 0.5, 0.09, 0.0), Vector3(wide * 0.9, _luck.randf_range(0.13, 0.22), 0.1), _some(soft))
		return wide)
	_counter(0.3, 3.2, -1.1, Color(0.90, 0.93, 0.92))
	_box(Vector3(0.3, 0.55, -0.84), Vector3(0.5, 0.16, 0.02), Color(0.05, 0.55, 0.30))
	_box(Vector3(0.3, 0.55, -0.84), Vector3(0.16, 0.5, 0.02), Color(0.05, 0.55, 0.30))
	for n: int in 5:
		_can(Vector3(-1.75 + 0.2 * n, 0.0, -0.5), 0.55 + 0.1 * (n % 3), 0.07, _some(soft), 0.6)
	_poster(1.6, 1.0, 0.6, 0.9, Color(0.10, 0.55, 0.42), -0.3)


func _money() -> void:
	_box(Vector3(0.0, 1.45, -1.5), Vector3(4.1, 0.04, 0.05), Color(0.3, 0.3, 0.32))
	_counter(0.0, 4.1, -1.4, Color(0.10, 0.34, 0.24))
	for n: int in 4:
		_box(Vector3(-1.5 + n, 1.95, -1.5), Vector3(0.04, 1.8, 0.05), Color(0.3, 0.3, 0.32))
	_box(Vector3(-0.9, 2.2, -2.1), Vector3(1.7, 1.0, 0.04), Color(0.03, 0.04, 0.05))
	for n: int in 6:
		for k: int in 3:
			_box(Vector3(-1.45 + k * 0.5, 2.58 - n * 0.145, -2.07), Vector3([0.36, 0.26, 0.26][k], 0.06, 0.004), [Color(0.95, 0.95, 0.9), Color(0.95, 0.65, 0.1), Color(0.3, 0.9, 0.4)][k])
	_poster(1.25, 2.0, 0.9, 1.2, Color(0.12, 0.50, 0.24))
	_poster(-1.55, 0.95, 0.75, 1.1, Color(0.85, 0.42, 0.08), -0.25)
	for n: int in 3:
		_can(Vector3(0.0 + n * 0.75, 0.0, -0.6), 0.9, 0.03, Color(0.78, 0.7, 0.4))
		if n < 2:
			_box(Vector3(0.375 + n * 0.75, 0.82, -0.6), Vector3(0.75, 0.05, 0.02), Color(0.6, 0.1, 0.1))


func _cafe() -> void:
	_counter(0.5, 3.0, -1.8, Color(0.36, 0.20, 0.10))
	_poster(-1.4, 1.95, 0.9, 1.1, Color(0.10, 0.09, 0.08))
	_shelves(-0.6, 1.9, [1.6, 2.05], -2.0, 0.26, Color(0.40, 0.24, 0.12), func(at: Vector3) -> float:
		_can(at + Vector3(0.07, 0.0, 0.0), _luck.randf_range(0.12, 0.28), 0.05, _some([Color(0.95, 0.93, 0.88), Color(0.55, 0.25, 0.10), Color(0.25, 0.40, 0.25)] as Array[Color]), 0.8)
		return 0.17)
	for x: float in [-1.2, 1.1]:
		_can(Vector3(x, 0.0, -0.75), 0.74, 0.04, Color(0.12, 0.12, 0.12))
		_can(Vector3(x, 0.72, -0.75), 0.04, 0.42, Color(0.55, 0.34, 0.18))
		_can(Vector3(x - 0.14, 0.76, -0.66), 0.09, 0.045, Color(0.96, 0.95, 0.92), 1.2)
		_can(Vector3(x + 0.12, 0.76, -0.6), 0.02, 0.12, Color(0.96, 0.95, 0.92), 1.2)
		_ball(Vector3(x + 0.12, 0.80, -0.6), 0.05, Color(0.72, 0.42, 0.14))
		for side: float in [-1.0, 1.0]:
			_box(Vector3(x + side * 0.62, 0.45, -0.75), Vector3(0.38, 0.05, 0.4), Color(0.75, 0.18, 0.12))
			_box(Vector3(x + side * 0.80, 0.72, -0.75), Vector3(0.04, 0.55, 0.4), Color(0.75, 0.18, 0.12))
			for leg: float in [-0.16, 0.16]:
				_can(Vector3(x + side * 0.62 + leg, 0.0, -0.6), 0.45, 0.015, Color(0.12, 0.12, 0.12))
	for x: float in [-1.2, 0.0, 1.2]:
		_can(Vector3(x, 2.25, -0.9), 0.2, 0.2, Color(0.95, 0.65, 0.2), 0.3)
		_can(Vector3(x, 2.45, -0.9), 0.45, 0.008, Color(0.1, 0.1, 0.1))


func _shoe(at: Vector3) -> float:
	var colour: Color = _some([Color(0.10, 0.08, 0.07), Color(0.42, 0.22, 0.10), Color(0.93, 0.93, 0.92), Color(0.70, 0.12, 0.12), Color(0.14, 0.24, 0.45), Color(0.80, 0.62, 0.40)] as Array[Color])
	for side: float in [0.0, 0.11]:
		_box(at + Vector3(0.06 + side, 0.02, 0.0), Vector3(0.085, 0.03, 0.27), Color(0.92, 0.91, 0.88) if _luck.randf() < 0.5 else colour.darkened(0.5), 0.35)
		_ball(at + Vector3(0.09 + side, 0.055, 0.08), 0.05, colour)
		_box(at + Vector3(0.05 + side, 0.08, -0.05), Vector3(0.078, 0.10, 0.13), colour, 0.35)
	return 0.32


func _shoes() -> void:
	_shelves(-2.0, 2.0, [0.5, 0.95, 1.4, 1.85, 2.3], -1.9, 0.36, Color(0.94, 0.92, 0.88), _shoe)
	_shelves(-1.95, 1.95, [0.25, 0.62], -0.5, 0.42, Color(0.55, 0.36, 0.2), _shoe)


func _book(at: Vector3) -> float:
	var wide: float = _luck.randf_range(0.025, 0.06)
	var high: float = _luck.randf_range(0.20, 0.30)
	_box(at + Vector3(wide * 0.5, high * 0.5, 0.0), Vector3(wide * 0.94, high, 0.18), _some())
	return wide


func _books() -> void:
	_shelves(-2.0, 2.0, [0.3, 0.72, 1.14, 1.56, 1.98, 2.4], -1.95, 0.3, Color(0.42, 0.26, 0.14), _book)
	for n: int in 3:
		_box(Vector3(-1.3 + n * 1.3, 0.35, -0.6), Vector3(1.05, 0.7, 0.55), Color(0.50, 0.32, 0.18))
		for k: int in 4:
			_box(Vector3(-1.68 + n * 1.3 + k * 0.25, 0.86, -0.6), Vector3(0.21, 0.30, 0.04), _some())
			_box(Vector3(-1.68 + n * 1.3 + k * 0.25, 0.91, -0.578), Vector3(0.15, 0.05, 0.004), Color(0.97, 0.96, 0.92))


func _hair() -> void:
	for x: float in [-1.3, 0.0, 1.3]:
		_box(Vector3(x, 1.65, -2.14), Vector3(0.92, 1.22, 0.04), Color(0.25, 0.16, 0.12))
		_box(Vector3(x, 1.65, -2.11), Vector3(0.82, 1.12, 0.02), Color(0.62, 0.72, 0.78), 0.0, 1.0)
		_box(Vector3(x, 0.95, -2.0), Vector3(1.0, 0.05, 0.3), Color(0.9, 0.9, 0.9))
		for k: int in 5:
			_can(Vector3(x - 0.35 + k * 0.16, 0.97, -2.0), _luck.randf_range(0.1, 0.24), 0.035, _some(), 0.7)
		_can(Vector3(x, 0.0, -1.15), 0.05, 0.26, Color(0.75, 0.75, 0.76))
		_can(Vector3(x, 0.0, -1.15), 0.5, 0.04, Color(0.75, 0.75, 0.76))
		_box(Vector3(x, 0.55, -1.15), Vector3(0.5, 0.14, 0.5), Color(0.55, 0.08, 0.14), 0.0, 0.5)
		_box(Vector3(x, 0.95, -1.0), Vector3(0.48, 0.65, 0.1), Color(0.55, 0.08, 0.14), 0.0, 0.5)
		for side: float in [-0.29, 0.29]:
			_box(Vector3(x + side, 0.74, -1.2), Vector3(0.06, 0.06, 0.42), Color(0.1, 0.1, 0.1))


func _printing() -> void:
	for x: float in [-1.35, 0.0, 1.35]:
		_box(Vector3(x, 0.72, -1.7), Vector3(1.2, 0.05, 0.6), Color(0.75, 0.62, 0.42))
		_box(Vector3(x, 0.36, -1.95), Vector3(1.2, 0.7, 0.04), Color(0.60, 0.48, 0.32))
		_box(Vector3(x, 1.12, -1.8), Vector3(0.62, 0.38, 0.04), Color(0.05, 0.05, 0.06))
		_box(Vector3(x, 1.12, -1.775), Vector3(0.57, 0.33, 0.004), Color(0.35, 0.62, 0.88))
		_can(Vector3(x, 0.74, -1.8), 0.2, 0.03, Color(0.05, 0.05, 0.06))
		_box(Vector3(x, 0.46, -1.0), Vector3(0.42, 0.06, 0.42), Color(0.12, 0.2, 0.42))
		_box(Vector3(x, 0.76, -0.8), Vector3(0.40, 0.42, 0.05), Color(0.12, 0.2, 0.42))
		_can(Vector3(x, 0.0, -1.0), 0.45, 0.03, Color(0.1, 0.1, 0.1))
	_box(Vector3(1.45, 0.5, -0.5), Vector3(0.8, 1.0, 0.55), Color(0.88, 0.88, 0.86))
	_box(Vector3(1.45, 1.04, -0.5), Vector3(0.7, 0.1, 0.5), Color(0.25, 0.27, 0.3))
	for n: int in 5:
		_poster(-1.6 + n * 0.8, 2.15, 0.55, 0.75, _some())


func _cloth() -> void:
	var prints: Array[ImageTexture] = []
	for path: String in ["man6_c", "woman_b", "woman6_c", "man3"]:
		var picture := Image.load_from_file("%s/%s.png" % [OS.get_cmdline_user_args()[0], path])
		prints.append(ImageTexture.create_from_image(picture))
	for n: int in 9:
		var look: StandardMaterial3D = _of(_some())
		if n % 2 == 0:
			look = _of(Color.WHITE)
			look.albedo_texture = prints[(n / 2) % prints.size()]
			look.uv1_scale = Vector3(9.0, 14.0, 1.0)
		var hung := BoxMesh.new()
		hung.size = Vector3(0.40, 2.1, 0.05)
		_mesh(hung, Vector3(-1.76 + n * 0.44, 1.7, -1.6), look, _luck.randf_range(-0.2, 0.2))
	for n: int in 26:
		var roll := CylinderMesh.new()
		roll.height = 0.95
		roll.top_radius = 0.075
		roll.bottom_radius = 0.075
		var shown := MeshInstance3D.new()
		shown.mesh = roll
		shown.material_override = _of(_some())
		shown.transform = Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(-1.9 + n * 0.152, 0.5, -0.7 - 0.12 * (n % 2)))
		_room.add_child(shown)


func _hardware() -> void:
	_shelves(-2.0, 0.6, [0.4, 0.85, 1.3, 1.75, 2.2], -1.9, 0.4, Color(0.45, 0.45, 0.44), func(at: Vector3) -> float:
		var tin: float = _luck.randf_range(0.08, 0.12)
		_can(at + Vector3(tin, 0.0, 0.0), tin * 2.0, tin, Color(0.78, 0.78, 0.78))
		_can(at + Vector3(tin, 0.03, 0.0), tin * 1.4, tin * 1.02, _some())
		return tin * 2.15)
	_box(Vector3(1.35, 1.6, -2.1), Vector3(1.35, 1.7, 0.03), Color(0.72, 0.62, 0.46))
	for n: int in 12:
		var at := Vector3(0.9 + 0.3 * (n % 4), 2.15 - 0.5 * (n / 4), -2.0)
		_box(at, Vector3(0.035, 0.32, 0.03), Color(0.65, 0.35, 0.12))
		_box(at + Vector3(0.0, 0.17, 0.0), Vector3(0.15, 0.06, 0.04), Color(0.3, 0.32, 0.34), 0.0, 0.6)
	for n: int in 4:
		_can(Vector3(-1.6 + 0.42 * n, 0.0, -0.55), 0.34, 0.15, _some(), 1.2)
	for n: int in 6:
		_can(Vector3(0.6 + 0.09 * n, 0.0, -0.6 - 0.05 * (n % 2)), 1.35, 0.035, Color(0.85, 0.86, 0.88) if n % 2 else Color(0.2, 0.4, 0.7))
	_box(Vector3(1.6, 0.32, -0.6), Vector3(0.6, 0.18, 0.42), Color(0.72, 0.70, 0.64))
	_box(Vector3(1.6, 0.12, -0.6), Vector3(0.6, 0.18, 0.42), Color(0.66, 0.64, 0.58))
