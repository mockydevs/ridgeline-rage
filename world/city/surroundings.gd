class_name CitySurroundings
extends Node3D
## What lies round a city, to be seen and not entered: the real hills out to the horizon, and the real houses and streets
## of the next kilometres with trees between them (map_data/around.json, see source/surroundings.js).

const HOUSE_CHUNK: float = 640.0 ## m, one MultiMesh
const HOUSES_TO: float = 3400.0 ## m
const TREES_TO: float = 1500.0
const SEAM: float = 130.0 ## m over which the heights of the city give way to the coarser ones
const CURTAIN: float = 5.0 ## m it hangs from the city's edge, behind which no gap shows
const TREE_STEP: float = 38.0 ## m between the places where a tree may stand
const STREET_STEP: float = 16.0
const INLAND: Array[StringName] = [&"tree_round_a", &"tree_round_b", &"grevillea", &"jacaranda", &"eucalyptus_b", &"mast_tree", &"nandi_flame", &"terminalia"]
const COAST: Array[StringName] = [&"palm", &"palm", &"tree_round_b", &"terminalia", &"mast_tree", &"nandi_flame"]
const WALLS: Array[Color] = [Color(0.80, 0.74, 0.62), Color(0.72, 0.66, 0.56), Color(0.83, 0.80, 0.73), Color(0.70, 0.56, 0.44), Color(0.66, 0.68, 0.64), Color(0.76, 0.62, 0.50)]
const ROOFS: Array[Color] = [Color(0.52, 0.52, 0.52), Color(0.60, 0.60, 0.58), Color(0.44, 0.24, 0.18), Color(0.36, 0.20, 0.15), Color(0.24, 0.32, 0.27), Color(0.27, 0.32, 0.42), Color(0.48, 0.38, 0.30)]

var houses: int = 0
var trees: int = 0
var inner: Array = [] ## the houses on the land of the city: one may run into these
var _half: float
var _land: Callable
var _near: Dictionary
var _far: Dictionary
var _edge: PackedVector3Array
var _cells: Dictionary = {} # Vector2i -> Array of the inner houses about there
var _look: Dictionary


static func known(path: String) -> bool:
	return FileAccess.file_exists(path)


## land: how high the city is at x, z inside. edge: the points of its rim in order. look: "grass" and "soil" colours, "palms".
func setup(path: String, half: float, land: Callable, edge: PackedVector3Array, look: Dictionary) -> void:
	var told: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	_half = half
	_land = land
	_edge = edge
	_look = look
	_near = {"step": float(told["near"]["step"]), "columns": int(told["near"]["columns"]), "heights": PackedFloat32Array(told["near"]["heights"])}
	_far = {"step": float(told["far"]["step"]), "columns": int(told["far"]["columns"]), "heights": PackedFloat32Array(told["far"]["heights"])}
	inner = (told["houses"] as Array).filter(func(house: Array) -> bool: return maxf(absf(house[0]), absf(house[1])) < _half)
	_build_walls()
	_build_land()
	_build_streets(told["streets"])
	_build_houses(told["houses"])
	_build_trees(told["houses"])


## How high the country is there, outside the city.
func height(x: float, z: float) -> float:
	var out: float = maxf(absf(x), absf(z)) - _half
	var reach: float = (_near["columns"] - 1) * _near["step"] * 0.5
	var high: float = _read(_near, x, z) if out + _half < reach - 1.0 else _read(_far, x, z)
	if out < SEAM:
		high = lerpf(_land.call(clampf(x, -_half, _half), clampf(z, -_half, _half)), high, smoothstep(0.0, SEAM, out))
	return high


static func _read(grid: Dictionary, x: float, z: float) -> float:
	var columns: int = grid["columns"]
	var heights: PackedFloat32Array = grid["heights"]
	var gx: float = clampf(x / grid["step"] + (columns - 1) * 0.5, 0.0, columns - 1.001)
	var gz: float = clampf(z / grid["step"] + (columns - 1) * 0.5, 0.0, columns - 1.001)
	var k: int = int(gz) * columns + int(gx)
	var u: float = gx - int(gx)
	return lerpf(lerpf(heights[k], heights[k + 1], u), lerpf(heights[k + columns], heights[k + columns + 1], u), gz - int(gz))


func _lines() -> PackedFloat32Array:
	var lines: PackedFloat32Array = []
	var inner: int = ceili(_half / 36.0)
	for n: int in range(-inner, inner + 1):
		lines.append(_half * n / inner)
	var out: float = 0.0
	var step: float = 40.0
	var last: float = (_far["columns"] - 1) * _far["step"] * 0.5
	while _half + out + step < last:
		out += step
		lines.append(_half + out)
		lines.append(-_half - out)
		if out > 2400.0:
			step = minf(step * 1.15, 900.0)
	lines.sort()
	return lines


func _build_land() -> void:
	var lines: PackedFloat32Array = _lines()
	var count: int = lines.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for z: float in lines:
		for x: float in lines:
			vertices.append(Vector3(x, height(x, z), z))
	for j: int in count:
		for i: int in count:
			var k: int = j * count + i
			var east: Vector3 = vertices[k + (1 if i < count - 1 else 0)] - vertices[k - (1 if i > 0 else 0)]
			var south: Vector3 = vertices[k + (count if j < count - 1 else 0)] - vertices[k - (count if j > 0 else 0)]
			normals.append(south.cross(east).normalized())
			if i == count - 1 or j == count - 1 or maxf(absf(lines[i] + lines[i + 1]), absf(lines[j] + lines[j + 1])) * 0.5 < _half:
				continue
			indices.append_array([k, k + 1, k + count, k + 1, k + count + 1, k + count])
	for n: int in _edge.size():
		var a: Vector3 = _edge[n]
		var b: Vector3 = _edge[(n + 1) % _edge.size()]
		var first: int = vertices.size()
		vertices.append_array([a, b, a + Vector3.DOWN * CURTAIN, b + Vector3.DOWN * CURTAIN])
		normals.append_array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		indices.append_array([first, first + 1, first + 2, first + 1, first + 3, first + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://world/city/surroundings_land.gdshader")
	ground.set_shader_parameter(&"grass", _look["grass"])
	ground.set_shader_parameter(&"soil", _look["soil"])
	ground.set_shader_parameter(&"town", _half + 1700.0)
	_show("Country", arrays, ground)


func _build_streets(streets: Array) -> void:
	var vertices := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for street: Array in streets:
		var colour := Color(0.20, 0.195, 0.185) if int(street[1]) == 1 else Color(0.50, 0.37, 0.25)
		var half: float = float(street[0]) * 0.5
		var line := PackedVector2Array()
		for n: int in range(2, street.size() - 1, 2):
			var to := Vector2(street[n], street[n + 1])
			if not line.is_empty():
				var from: Vector2 = line[-1]
				var steps: int = ceili(from.distance_to(to) / STREET_STEP)
				for k: int in range(1, steps):
					line.append(from.lerp(to, float(k) / steps))
			line.append(to)
		for n: int in line.size():
			var along: Vector2 = (line[mini(n + 1, line.size() - 1)] - line[maxi(n - 1, 0)]).normalized()
			var across: Vector2 = Vector2(-along.y, along.x) * half
			var k: int = vertices.size()
			var high: float = height(line[n].x, line[n].y)
			for side: float in [-1.0, 1.0]:
				vertices.append(Vector3(line[n].x + across.x * side, high, line[n].y + across.y * side))
				colours.append(colour)
			if n > 0:
				indices.append_array([k - 2, k - 1, k, k - 1, k + 1, k])
	if vertices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/city/surroundings_street.gdshader")
	_show("Streets", arrays, paint)


## The houses on the city's own land stop whoever runs into them.
func _build_walls() -> void:
	if inner.is_empty():
		return
	var faces := PackedVector3Array()
	for house: Array in inner:
		var turned := Basis(Vector3.UP, deg_to_rad(float(house[2])))
		var foot := Vector3(house[0], height(house[0], house[1]) - 1.5, house[1])
		var high: float = float(house[5]) * 3.0 + 1.5
		var corners: Array[Vector3] = []
		for p: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			corners.append(foot + turned * Vector3(p.x * float(house[3]), 0.0, p.y * float(house[4])))
		var up := Vector3.UP * high
		for n: int in 4:
			var a: Vector3 = corners[n]
			var b: Vector3 = corners[(n + 1) % 4]
			faces.append_array([a, b, b + up, a, b + up, a + up])
		faces.append_array([corners[0] + up, corners[1] + up, corners[2] + up, corners[0] + up, corners[2] + up, corners[3] + up])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	var solid := CollisionShape3D.new()
	solid.shape = shape
	body.add_child(solid)
	add_child(body)


## Whether one of these houses stands there, or less than `margin` m away.
func house_at(at: Vector2, margin: float) -> bool:
	if _cells.is_empty():
		for house: Array in inner:
			var reach: float = Vector2(house[3], house[4]).length() * 0.5 + 4.0
			for x: int in range(floori((float(house[0]) - reach) / 32.0), floori((float(house[0]) + reach) / 32.0) + 1):
				for z: int in range(floori((float(house[1]) - reach) / 32.0), floori((float(house[1]) + reach) / 32.0) + 1):
					if not _cells.has(Vector2i(x, z)):
						_cells[Vector2i(x, z)] = []
					(_cells[Vector2i(x, z)] as Array).append(house)
	for house: Array in _cells.get(Vector2i((at / 32.0).floor()), []):
		var off: Vector2 = (at - Vector2(house[0], house[1])).rotated(deg_to_rad(float(house[2])))
		if absf(off.x) < float(house[3]) * 0.5 + margin and absf(off.y) < float(house[4]) * 0.5 + margin:
			return true
	return false


## A box of one metre with a roof of one metre on it; the shader gives it its size. UV2.x: 1 on the roof.
static func _house_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad: Callable = func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3, roof: float) -> void:
		tool.set_normal(out.normalized())
		tool.set_uv2(Vector2(roof, 0.0))
		for p: Vector3 in ([a, b, c, a, c, d] if (b - a).cross(c - a).dot(out) < 0.0 else [a, c, b, a, d, c]):
			tool.add_vertex(p)
	for side: float in [-0.5, 0.5]:
		quad.call(Vector3(-0.5, 0, side), Vector3(0.5, 0, side), Vector3(0.5, 1, side), Vector3(-0.5, 1, side), Vector3(0, 0, side), 0.0)
		quad.call(Vector3(side, 0, -0.5), Vector3(side, 0, 0.5), Vector3(side, 1, 0.5), Vector3(side, 1, -0.5), Vector3(side, 0, 0), 0.0)
		quad.call(Vector3(-0.53, 0.97, side * 1.08), Vector3(0.53, 0.97, side * 1.08), Vector3(0.53, 2, 0), Vector3(-0.53, 2, 0), Vector3(0, 0.6, side * 2.0), 1.0)
		quad.call(Vector3(side, 1, -0.5), Vector3(side, 1, 0.5), Vector3(side, 2, 0), Vector3(side, 2, 0), Vector3(side, 0, 0), 0.0)
	return tool.commit()


func _build_houses(list: Array) -> void:
	var chunks: Dictionary = {}
	for house: Array in list:
		var key := Vector2i(floori(float(house[0]) / HOUSE_CHUNK), floori(float(house[1]) / HOUSE_CHUNK))
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append(house)
	houses = list.size()
	var mesh: ArrayMesh = _house_mesh()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/city/surroundings_house.gdshader")
	for key: Vector2i in chunks:
		var members: Array = chunks[key]
		var home := Vector3((key.x + 0.5) * HOUSE_CHUNK, 0.0, (key.y + 0.5) * HOUSE_CHUNK)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.use_custom_data = true
		multi.mesh = mesh
		multi.instance_count = members.size()
		var lowest: float = INF
		var highest: float = -INF
		for n: int in members.size():
			var house: Array = members[n]
			var x: float = house[0]
			var z: float = house[1]
			var floors: int = int(house[5])
			var high: float = floors * 3.0 + 1.5
			var flat: bool = floors > 2
			var roof: float = 0.3 if flat else minf(float(house[4]) * 0.22, 3.0)
			var foot: float = height(x, z) - 1.5 # m of it in the ground, for slopes
			lowest = minf(lowest, foot)
			highest = maxf(highest, foot + high + roof)
			# The box up to the eaves is as high as the wall, the roof above it one of the same unit: see the shader.
			multi.set_instance_transform(n, Transform3D(Basis(Vector3.UP, deg_to_rad(float(house[2]))) * Basis.from_scale(Vector3(house[3], high, house[4])), Vector3(x, foot, z) - home))
			var pick: int = absi(hash(Vector2i(int(x), int(z))))
			multi.set_instance_color(n, WALLS[pick % WALLS.size()])
			var cover: Color = Color(0.55, 0.53, 0.49) if flat else ROOFS[(pick / 7) % ROOFS.size()]
			multi.set_instance_custom_data(n, Color(cover.r, cover.g, cover.b, roof / high))
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = multi
		shown.material_override = paint
		shown.position = home
		shown.custom_aabb = AABB(Vector3(-HOUSE_CHUNK * 0.5 - 40.0, lowest, -HOUSE_CHUNK * 0.5 - 40.0), Vector3(HOUSE_CHUNK + 80.0, highest - lowest, HOUSE_CHUNK + 80.0))
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_end = HOUSES_TO
		add_child(shown)


func _build_trees(list: Array) -> void:
	var taken: Dictionary = {}
	for house: Array in list:
		taken[Vector2i(floori(float(house[0]) / 12.0), floori(float(house[1]) / 12.0))] = true
	var random := RandomNumberGenerator.new()
	random.seed = 91
	var noise := FastNoiseLite.new()
	noise.seed = 17
	noise.frequency = 0.0035
	var kinds: Array[StringName] = COAST if _look["palms"] else INLAND
	var chunks: Dictionary = {}
	var reach: float = _half + 2300.0
	var count: int = int(reach * 2.0 / TREE_STEP)
	for i: int in count * count:
		var at := Vector2(i % count + random.randf(), i / count + random.randf()) * TREE_STEP - Vector2(reach, reach)
		var roll: float = random.randf()
		var kind: StringName = kinds[random.randi() % kinds.size()]
		var size: float = random.randf_range(0.7, 1.15)
		if maxf(absf(at.x), absf(at.y)) < _half + 6.0 or roll > 0.62 + noise.get_noise_2d(at.x, at.y) * 1.1 or taken.has(Vector2i((at / 12.0).floor())):
			continue
		var high: float = height(at.x, at.y)
		if high < 0.8 and _look["water"]:
			continue
		var board: Dictionary = PlantLibrary.scene_info(kind)["billboard"]
		if board.is_empty():
			continue
		var key := Vector2i((at / HOUSE_CHUNK).floor())
		if not chunks.has(key):
			chunks[key] = []
		(chunks[key] as Array).append([Vector3(at.x, high - 0.1, at.y), size, int(board["slot"]), random.randf_range(-0.12, 0.1)])
		trees += 1
	var mesh: ArrayMesh = PlantLibrary.ranged_mesh(PlantLibrary.card_mesh(), Vector3(0.0, TREES_TO, 200.0))
	for key: Vector2i in chunks:
		var members: Array = chunks[key]
		var home := Vector3((key.x + 0.5) * HOUSE_CHUNK, (members[0][0] as Vector3).y, (key.y + 0.5) * HOUSE_CHUNK)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = mesh
		multi.instance_count = members.size()
		for n: int in members.size():
			multi.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * float(members[n][1])), (members[n][0] as Vector3) - home))
			multi.set_instance_custom_data(n, Color(members[n][3], members[n][3], members[n][3], members[n][2] + 1.0))
		var shown := MultiMeshInstance3D.new()
		shown.multimesh = multi
		shown.position = home
		shown.custom_aabb = AABB(Vector3(-HOUSE_CHUNK, -150.0, -HOUSE_CHUNK), Vector3(HOUSE_CHUNK * 2.0, 320.0, HOUSE_CHUNK * 2.0))
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_end = TREES_TO + HOUSE_CHUNK
		add_child(shown)


func _show(called: String, arrays: Array, material: Material) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shown := MeshInstance3D.new()
	shown.name = called
	shown.mesh = mesh
	shown.material_override = material
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
