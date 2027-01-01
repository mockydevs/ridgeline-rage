class_name EquatorSign
extends RefCounted
## The round yellow board beside a main road where it crosses the equator. It stands wherever a place lies on the line.

const KINDS: Array[String] = ["trunk", "primary"]
const ASIDE: float = 7.5 ## m from the middle of the road
const APART: float = 400.0 ## m between two crossings that both have a board
const CLEAR: float = 5.0 ## m around it without plants
const ROUND: float = 1.15 ## m from the middle of the board to its edge
const HIGH: float = 2.6 ## m from the ground to the middle of the board
const YELLOW := Color(0.93, 0.68, 0.06)
const GREEN := Color(0.03, 0.24, 0.10)


## Where the main roads cross: [{at, along: the way of the road there}]. line: z of the equator.
static func crossings(roads: Array, line: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for road: Dictionary in roads:
		if not KINDS.has(road["kind"]):
			continue
		var points: Array = road["points"]
		for n: int in points.size() - 1:
			var a := Vector2(points[n][0], points[n][1])
			var b := Vector2(points[n + 1][0], points[n + 1][1])
			if (a.y < line) == (b.y < line):
				continue
			var at: Vector2 = a.lerp(b, (line - a.y) / (b.y - a.y))
			if found.all(func(other: Dictionary) -> bool: return at.distance_to(other["at"]) > APART):
				found.append({"at": at, "along": (b - a).normalized()})
	return found


## Where the boards of a place stand: [{at, along}].
static func places(map: RegionMap) -> Array[Dictionary]:
	var line: float = -map.offset().y
	if absf(line) > map.extent().y * 0.5 - 20.0:
		return []
	var found: Array[Dictionary] = crossings(map.roads(), line)
	for crossing: Dictionary in found:
		crossing["at"] += Vector2(-crossing["along"].y, crossing["along"].x) * ASIDE
	return found


## Ground without plants, so that each can be read: [x, z, radius], around it and towards whoever comes.
static func bare(map: RegionMap) -> PackedVector3Array:
	var spots := PackedVector3Array()
	for place: Dictionary in places(map):
		for along: float in [-10.0, -5.0, 0.0, 5.0, 10.0]:
			var at: Vector2 = place["at"] + place["along"] * along
			spots.append(Vector3(at.x, at.y, CLEAR))
	return spots


static func put_on(map: RegionMap) -> void:
	var ground: Callable = map.ground()
	for place: Dictionary in places(map):
		var along: Vector2 = place["along"]
		var at: Vector2 = place["at"]
		var board := MeshInstance3D.new()
		board.name = "EquatorSign"
		board.mesh = _mesh()
		board.transform = Transform3D(Basis.looking_at(Vector3(along.x, 0.0, along.y)), Vector3(at.x, float(ground.call(Vector3(at.x, 0.0, at.y))), at.y))
		board.visibility_range_end = 500.0
		for side: float in [1.0, -1.0]:
			_words(board, "EQUATOR", 0.12, 0.0040, side)
			_words(board, "0°  LATITUDE", -0.38, 0.0021, side)
		map.add_child(board, true)


static func _words(board: Node3D, words: String, up: float, size: float, side: float) -> void:
	var text := Label3D.new()
	text.text = words
	text.font_size = 110
	text.pixel_size = size
	text.modulate = GREEN
	text.outline_size = 0
	text.shaded = true
	text.double_sided = false
	text.position = Vector3(0.0, HIGH + up, 0.045 * side)
	text.rotation.y = 0.0 if side > 0.0 else PI
	board.add_child(text)


static func _mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-0.7, 0.7]:
		ParkMesh.box(tool, Vector3(x, HIGH * 0.5 - 0.4, 0.0), Vector3(0.09, HIGH + 0.9, 0.05), Color(0.5, 0.5, 0.5))
	for layer: Array in [[ROUND, GREEN, 0.03], [ROUND * 0.93, YELLOW, 0.036]]:
		for side: float in [1.0, -1.0]:
			var middle := Vector3(0.0, HIGH, float(layer[2]) * side)
			for n: int in 32:
				var a: Vector3 = middle + Vector3(cos(TAU * n / 32.0), sin(TAU * n / 32.0), 0.0) * float(layer[0])
				var b: Vector3 = middle + Vector3(cos(TAU * (n + 1) / 32.0), sin(TAU * (n + 1) / 32.0), 0.0) * float(layer[0])
				ParkMesh.triangle(tool, middle, a, b, Vector3(0.0, 0.0, side), layer[1])
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.6
	tool.set_material(look)
	return tool.commit()
