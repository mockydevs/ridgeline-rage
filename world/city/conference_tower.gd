class_name ConferenceTower
extends Node3D
## The conference centre at the heart of Nairobi: a round tower of terracotta, 105 m high, made of upright blocks
## with windows between them, a wider head where the restaurant turned, a cone on top; and beside it the pleated cone of
## its amphitheatre. The halls under both are drawn with the other buildings.

const HIGH: float = 105.2
const HEAD: float = 90.0 ## m, where the head begins
const WIDE: float = 15.5 ## m from the middle
const BLOCKS: int = 16
const CLAY := Color(0.42, 0.235, 0.135)
const DARK := Color(0.03, 0.035, 0.04)


func build(map: CityMap, spot: Dictionary) -> void:
	name = "ConferenceTower"
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := Vector2(spot["at"][0], spot["at"][1])
	var ground: float = map.ground_at(at)
	position = Vector3(at.x, ground, at.y)
	_drum(tool, WIDE - 1.5, WIDE - 1.5, 0.0, HEAD, DARK)
	for n: int in BLOCKS:
		var angle: float = TAU * n / BLOCKS
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var turned := Basis.looking_at(out)
		var deep: float = 3.4 if n % 2 == 0 else 2.4
		ParkMesh.box(tool, out * (WIDE - 1.6) + Vector3.UP * HEAD * 0.5, Vector3(3.3, HEAD, deep), CLAY.lightened(0.05 * (n % 2)), turned)
	for level: int in range(1, 28):
		_drum(tool, WIDE - 0.9, WIDE - 0.9, level * HEAD / 28.0 - 0.35, 0.7, CLAY.darkened(0.12))
	_drum(tool, WIDE + 0.5, WIDE + 4.0, HEAD, 2.5, CLAY)
	_drum(tool, WIDE + 3.6, WIDE + 3.6, HEAD + 2.5, 2.6, DARK)
	_drum(tool, WIDE + 4.2, WIDE + 4.2, HEAD + 5.1, 1.6, CLAY.lightened(0.06))
	_drum(tool, WIDE + 1.0, WIDE - 4.0, HEAD + 6.7, 3.0, CLAY)
	_drum(tool, 6.0, 9.5, HEAD + 9.7, HIGH - HEAD - 9.7, CLAY.darkened(0.08))
	var cone := Vector3(spot["hall"][0] - at.x, 0.0, spot["hall"][1] - at.y)
	cone.y = map.ground_at(Vector2(spot["hall"][0], spot["hall"][1])) - ground
	_pleats(tool, cone)
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.roughness = 0.85
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	shown.material_override = look
	add_child(shown)
	for row: Array in [[Vector3.ZERO, WIDE, HEAD], [cone, 15.0, 14.0]]:
		var body := StaticBody3D.new()
		var hold := CollisionShape3D.new()
		var round_one := CylinderShape3D.new()
		round_one.radius = row[1]
		round_one.height = row[2]
		hold.shape = round_one
		body.add_child(hold)
		body.position = (row[0] as Vector3) + Vector3.UP * float(row[2]) * 0.5
		add_child(body)


static func _drum(tool: SurfaceTool, low: float, high: float, from: float, tall: float, colour: Color) -> void:
	const SIDES: int = 48
	for n: int in SIDES:
		var a := Vector3(cos(TAU * n / SIDES), 0.0, sin(TAU * n / SIDES))
		var b := Vector3(cos(TAU * (n + 1) / SIDES), 0.0, sin(TAU * (n + 1) / SIDES))
		var foot := Vector3.UP * from
		var top := Vector3.UP * (from + tall)
		ParkMesh.quad(tool, a * low + foot, b * low + foot, b * high + top, a * high + top, (a + b).normalized(), colour)
		ParkMesh.triangle(tool, a * high + top, b * high + top, top, Vector3.UP, colour.lightened(0.08))
		ParkMesh.triangle(tool, a * low + foot, b * low + foot, foot, Vector3.DOWN, colour.darkened(0.3))


## The amphitheatre: a wall of slabs leaning out, and over it a steep roof in folds.
static func _pleats(tool: SurfaceTool, at: Vector3) -> void:
	const FOLDS: int = 24
	for n: int in FOLDS:
		var a := Vector3(cos(TAU * n / FOLDS), 0.0, sin(TAU * n / FOLDS))
		var b := Vector3(cos(TAU * (n + 0.5) / FOLDS), 0.0, sin(TAU * (n + 0.5) / FOLDS))
		var c := Vector3(cos(TAU * (n + 1) / FOLDS), 0.0, sin(TAU * (n + 1) / FOLDS))
		var up := Vector3.UP
		ParkMesh.quad(tool, at + a * 13.0, at + c * 13.0, at + c * 15.0 + up * 9.0, at + a * 15.0 + up * 9.0, b, CLAY.lightened(0.04 * (n % 2)))
		var peak: Vector3 = at + up * 31.0
		var low: Vector3 = at + b * 14.6 + up * 9.6
		var one: Vector3 = at + a * 17.5 + up * 8.6
		var two: Vector3 = at + c * 17.5 + up * 8.6
		ParkMesh.triangle(tool, one, low, peak, (a + up * 0.5 - (b - a) * 3.0).normalized(), CLAY.darkened(0.05))
		ParkMesh.triangle(tool, low, two, peak, (c + up * 0.5 - (b - c) * 3.0).normalized(), CLAY.lightened(0.05))
