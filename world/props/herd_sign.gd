class_name HerdSign
extends RefCounted
## The warning sign before a place where animals cross, or before a stretch known for its accidents: a red-edged
## triangle on a post, with an elephant on it or a plain mark, and words on a board under it where there are any.

const BEFORE: float = 170.0 ## m from the crossing
const ASIDE: float = 6.6 ## m from the middle of the road, on the left of who comes
const SIDE: float = 0.62 ## m from the middle of the board to a corner
const HIGH: float = 1.95 ## m from the ground to the middle of the board

const ELEPHANT: Array[Vector2] = [Vector2(-0.27, 0.05), Vector2(-0.22, 0.14), Vector2(-0.10, 0.17), Vector2(0.04, 0.155), Vector2(0.09, 0.18),
		Vector2(0.18, 0.17), Vector2(0.235, 0.10), Vector2(0.25, 0.0), Vector2(0.262, -0.10), Vector2(0.30, -0.13), Vector2(0.285, -0.165),
		Vector2(0.235, -0.13), Vector2(0.215, -0.02), Vector2(0.17, 0.02), Vector2(0.13, -0.01), Vector2(0.125, -0.17), Vector2(0.055, -0.17),
		Vector2(0.045, -0.05), Vector2(-0.09, -0.05), Vector2(-0.10, -0.17), Vector2(-0.17, -0.17), Vector2(-0.185, -0.03), Vector2(-0.24, -0.02), Vector2(-0.26, -0.09)]

static var _meshes: Dictionary = {}


## Puts one up on each side of a crossing. road: its line; ground: (x, z) -> m.
static func put_up(under: Node3D, road: PackedVector2Array, crossing: Vector2, elephants: bool, ground: Callable, words: String = "", before: float = BEFORE) -> int:
	var middle: int = 0
	for n: int in road.size():
		if road[n].distance_squared_to(crossing) < road[middle].distance_squared_to(crossing):
			middle = n
	var up: int = 0
	for way: int in [-1, 1]:
		var n: int = middle
		var gone: float = 0.0
		while gone < before and n + way > 0 and n + way < road.size() - 1:
			gone += road[n].distance_to(road[n + way])
			n += way
		if gone < before:
			continue
		var on: Vector2 = (road[n - way] - road[n]).normalized() # the way somebody drives who is coming to it
		var at: Vector2 = road[n] + Vector2(on.y, -on.x) * ASIDE
		var sign_ := MeshInstance3D.new()
		sign_.mesh = _mesh(elephants)
		sign_.transform = Transform3D(Basis.looking_at(Vector3(on.x, 0.0, on.y)), Vector3(at.x, float(ground.call(at.x, at.y)), at.y))
		sign_.visibility_range_end = 400.0
		if words != "":
			_board(sign_, words)
		under.add_child(sign_)
		up += 1
	return up


static func _board(sign_: MeshInstance3D, words: String) -> void:
	var board := MeshInstance3D.new()
	var plate := BoxMesh.new()
	plate.size = Vector3(1.3, 0.56, 0.02)
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.86, 0.62, 0.05)
	look.roughness = 0.6
	plate.material = look
	board.mesh = plate
	board.position = Vector3(0.0, HIGH - 0.66, 0.0)
	sign_.add_child(board)
	var text := Label3D.new()
	text.text = words
	text.font_size = 96
	text.pixel_size = 0.0019
	text.modulate = Color(0.03, 0.03, 0.03)
	text.outline_size = 0
	text.shaded = true
	text.position = Vector3(0.0, HIGH - 0.66, 0.013)
	sign_.add_child(text)


## The face looks towards +z, back to who comes along -z.
static func _mesh(elephants: bool) -> ArrayMesh:
	if _meshes.has(elephants):
		return _meshes[elephants]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	ParkMesh.box(tool, Vector3(0.0, HIGH * 0.5 - 0.3, -0.05), Vector3(0.07, HIGH + 0.9, 0.05), Color(0.55, 0.55, 0.55))
	for layer: Array in [[SIDE, Color(0.72, 0.04, 0.05), 0.0], [SIDE * 0.74, Color(0.93, 0.93, 0.90), 0.006]]:
		var corner: Array[Vector3] = []
		for k: int in 3:
			corner.append(Vector3(sin(TAU * k / 3.0), cos(TAU * k / 3.0), 0.0) * float(layer[0]) + Vector3(0.0, HIGH, layer[2]))
		ParkMesh.triangle(tool, corner[0], corner[1], corner[2], Vector3.BACK, layer[1])
		if layer[2] == 0.0:
			ParkMesh.triangle(tool, corner[0], corner[1], corner[2], Vector3.FORWARD, Color(0.4, 0.4, 0.4))
	var black := Color(0.02, 0.02, 0.02)
	if elephants:
		var shape := PackedVector2Array(ELEPHANT)
		var parts: PackedInt32Array = Geometry2D.triangulate_polygon(shape)
		for n: int in range(0, parts.size(), 3):
			var points: Array[Vector3] = []
			for k: int in 3:
				points.append(Vector3(shape[parts[n + k]].x * 0.72, shape[parts[n + k]].y * 0.72 + HIGH - 0.06, 0.012))
			ParkMesh.triangle(tool, points[0], points[1], points[2], Vector3.BACK, black)
	else:
		ParkMesh.box(tool, Vector3(0.0, HIGH + 0.04, 0.012), Vector3(0.07, 0.26, 0.004), black)
		ParkMesh.box(tool, Vector3(0.0, HIGH - 0.17, 0.012), Vector3(0.07, 0.07, 0.004), black)
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.6
	tool.set_material(look)
	_meshes[elephants] = tool.commit()
	return _meshes[elephants]
