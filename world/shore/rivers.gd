class_name Rivers
extends Node3D
## The rivers of a place that have water all year, in the beds that are in its ground. Their lines are the real ones, with
## the height of the water at each point (map_data/rivers.json, see region/source/rivers.js). Where a road crosses on its
## bank, the water goes on behind it, as through a culvert.

const STEP: float = 4.0 ## m between two points of a line
const SQUARE: float = 64.0 ## m: what lies close by is looked up by squares of this size
const CHUNK: int = 32 ## points to one mesh
const EDGE: float = 6.0 ## m down from one point to the next
const FADE: float = 5.0 ## points over which it fades at its ends
const SEEN_TO: float = 1500.0 ## m
const WATER: Shader = preload("res://world/shore/river.gdshader")

## Each [middle: Vector2, to the right: Vector2, level, metres of water on the left, on the right].
var runs: Array = []
## Where roads with tarmac cross them (see RoadParapets).
var bridges: Array = []
## Where they fall over an edge (see Waterfalls).
var falls: Array = []
var _lines: Array = []
var _squares: Dictionary[Vector2i, Array] = {} # the places of the runs that reach into each
var _meshes: Array = [] # [middle, arrays]


static func of(id: StringName) -> Rivers:
	var made := Rivers.new()
	var path: String = "res://world/places/%s/map_data/rivers.json" % id
	if FileAccess.file_exists(path):
		var told: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		made._lines = told["rivers"]
		made.bridges = told["bridges"]
		made.falls = told.get("falls", [])
	return made


## Finds the water. height: Callable(Vector3) -> float. May be done on another core.
func plan(height: Callable) -> void:
	for line: Dictionary in _lines:
		_follow(line["points"], float(line["wide"]), height)
	_lines = []
	for run: Array in runs:
		for from: int in range(0, run.size() - 1, CHUNK):
			_meshes.append(_mesh(run, from, mini(from + CHUNK, run.size() - 1)))


func _follow(points: Array, wide: float, height: Callable) -> void:
	var run: Array = []
	for n: int in points.size():
		var at := Vector2(points[n][0], points[n][2])
		var level: float = points[n][1]
		var to: Array = points[mini(n + 2, points.size() - 1)]
		var from: Array = points[maxi(n - 2, 0)]
		var way: Vector2 = (Vector2(to[0], to[2]) - Vector2(from[0], from[2])).normalized()
		var right := Vector2(-way.y, way.x)
		var reach: Array[float] = [0.0, 0.0]
		# Between its real banks a river is not as wide everywhere.
		var half: float = (float(points[n][3]) if (points[n] as Array).size() > 3 else wide) * 0.5
		for side: int in 2:
			var off: float = 1.0
			while off < half + 2.0 and height.call(Vector3(at.x + right.x * off * (side * 2 - 1), 0.0, at.y + right.y * off * (side * 2 - 1))) < level:
				off += 0.75
			reach[side] = off + 0.5
		run.append([at, right, level, reach[0], reach[1]])
	if run.size() > 1:
		runs.append(run)


func keep_plants_out(planting: MapPlanting) -> void:
	for run: Array in runs:
		for n: int in run.size() - 1:
			var a: Array = run[n]
			var b: Array = run[n + 1]
			planting.add_water(maxf(a[2], b[2]), PackedVector2Array([a[0] - a[1] * (a[3] + 0.5), b[0] - b[1] * (b[3] + 0.5),
					b[0] + b[1] * (b[4] + 0.5), a[0] + a[1] * (a[4] + 0.5)]))


## How deep the water is there over ground so high, 0 on land.
func depth(at: Vector2, ground: float) -> float:
	if _squares.is_empty():
		_note_squares()
	for place: Array in _squares.get(Vector2i((at / SQUARE).floor()), []):
		var off: Vector2 = at - place[0]
		if absf(off.cross(place[1])) < STEP and off.dot(place[1]) > -place[3] and off.dot(place[1]) < place[4]:
			return maxf(float(place[2]) - ground, 0.0)
	return 0.0


## Which places of a river reach into each square, so that only those close by are looked at.
func _note_squares() -> void:
	for run: Array in runs:
		for place: Array in run:
			var a: Vector2 = place[0] - place[1] * float(place[3])
			var box := Rect2(a, Vector2.ZERO).expand(place[0] + place[1] * float(place[4])).grow(STEP)
			for x: int in range(floori(box.position.x / SQUARE), floori(box.end.x / SQUARE) + 1):
				for y: int in range(floori(box.position.y / SQUARE), floori(box.end.y / SQUARE) + 1):
					(_squares.get_or_add(Vector2i(x, y), []) as Array).append(place)


static func _mesh(run: Array, from: int, to: int) -> Array:
	var home := Vector3(run[from][0].x, run[from][2], run[from][0].y)
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var ways := PackedFloat32Array()
	var indices := PackedInt32Array()
	for n: int in range(from, to + 1):
		var right: Vector2 = run[n][1]
		# red: how steeply it falls, alpha: it dries up at its ends
		var fall: float = (float(run[maxi(n - 1, 0)][2]) - float(run[mini(n + 1, run.size() - 1)][2])) / (STEP * 2.0)
		var left: float = minf(1.0, minf(n, run.size() - 1 - n) / FADE)
		# green: how deep it is, from the edge to the middle
		for off: float in [-float(run[n][3]), -float(run[n][3]) * 0.55, 0.0, float(run[n][4]) * 0.55, float(run[n][4])]:
			var at: Vector2 = run[n][0] + right * off
			vertices.append(Vector3(at.x, run[n][2], at.y) - home)
			uvs.append(Vector2(off, n * STEP))
			colours.append(Color(clampf(fall * 8.0, 0.0, 1.0), [0.0, 0.7, 1.0, 0.7, 0.0][(vertices.size() - 1) % 5], 0.0, left))
			ways.append_array([right.x, 0.0, right.y, 1.0])
		if n < to and float(run[n][2]) - float(run[n + 1][2]) < EDGE: # over an edge the water falls free
			var i: int = (n - from) * 5
			for k: int in 4:
				indices.append_array([i + k, i + k + 1, i + k + 5, i + k + 1, i + k + 6, i + k + 5])
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	# Seen from above its front faces run clockwise.
	if (vertices[indices[1]] - vertices[indices[0]]).cross(vertices[indices[2]] - vertices[indices[0]]).y > 0.0:
		indices.reverse()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = ways
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return [home, arrays]


static func _ripples() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.022
	noise.fractal_octaves = 3
	var made := NoiseTexture2D.new()
	made.width = 256
	made.height = 256
	made.seamless = true
	made.as_normal_map = true
	made.bump_strength = 5.0
	made.generate_mipmaps = true
	made.noise = noise
	return made


## Where the water meets its banks: rings as of ponds, for the reeds.
func shores() -> Array[Dictionary]:
	var made: Array[Dictionary] = []
	for run: Array in runs:
		for from: int in range(0, run.size() - 1, CHUNK):
			var ring := PackedVector2Array()
			var level: float = 0.0
			var to: int = mini(from + CHUNK, run.size() - 1)
			for n: int in range(from, to + 1):
				ring.append(run[n][0] - run[n][1] * run[n][3])
				ring.append(run[n][0] + run[n][1] * run[n][4])
				level += float(run[n][2]) / (to - from + 1)
			made.append({"level": level, "ring": ring, "levels": _twice(run, from, to)})
	return made


static func _twice(run: Array, from: int, to: int) -> PackedFloat32Array:
	var made := PackedFloat32Array()
	for n: int in range(from, to + 1):
		made.append(run[n][2])
		made.append(run[n][2])
	return made


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or _meshes.is_empty():
		_meshes = []
		return
	var water := ShaderMaterial.new()
	water.shader = WATER
	water.set_shader_parameter(&"ripples", _ripples())
	for made: Array in _meshes:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made[1])
		var shown := MeshInstance3D.new()
		shown.mesh = mesh
		shown.position = made[0]
		shown.material_override = water
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_end = SEEN_TO
		add_child(shown)
	_meshes = []
