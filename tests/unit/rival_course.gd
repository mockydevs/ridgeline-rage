class_name RivalCourse
extends Node3D
## A hard test trail for the computer rider, built in code: a fast start, a jump, a 15 degree gravel
## descent into a 7 m hairpin, linked S-bends, bumps and a second jump. It offers the same ground
## functions as TestPark, on a height field with collision.

const TRACK_HALF: float = 2.5 ## m either side of the centre that follow the line's height exactly
const REACH: int = 28 ## m around the line that are shaped
const MARGIN: int = 30
## Length, radius (0 is straight), side (+1 right), surface.
const SEGMENTS: Array[Array] = [
	[100.0, 0.0, 0.0, &"hardpack"],
	[47.12, 30.0, 1.0, &"hardpack"],
	[140.0, 0.0, 0.0, &"dry_murram"],
	[47.12, 30.0, 1.0, &"hardpack"],
	[115.0, 0.0, 0.0, &"gravel"],
	[21.99, 7.0, 1.0, &"dry_murram"],
	[40.0, 0.0, 0.0, &"dry_murram"],
	[28.27, 18.0, -1.0, &"hardpack"],
	[15.71, 20.0, -1.0, &"hardpack"],
	[31.42, 20.0, 1.0, &"hardpack"],
	[31.42, 20.0, -1.0, &"hardpack"],
	[15.71, 20.0, 1.0, &"hardpack"],
	[20.0, 0.0, 0.0, &"hardpack"],
	[28.27, 18.0, -1.0, &"hardpack"],
	[150.0, 0.0, 0.0, &"loose_dirt"],
	[39.27, 25.0, 1.0, &"hardpack"],
	[80.0, 0.0, 0.0, &"hardpack"],
]
## Segment, metres into it, height, take-off, table, landing.
const JUMPS: Array[Array] = [[2, 40.0, 0.9, 9.0, 5.0, 11.0], [14, 85.0, 1.2, 11.0, 7.0, 16.0]]
const BUMPS: Array = [14, 8.0, 40.0, 5.0, 0.22] ## segment, from, length, wavelength, height
## Segment, gradient (rise per metre); 15 degrees is 0.268. Segments not listed are level.
const GRADIENTS: Dictionary = {3: 0.05, 4: -0.268, 5: -0.14, 6: -0.05, 8: 0.07, 9: 0.07, 10: 0.07, 11: 0.07}

var curve: Curve3D = Curve3D.new()
var length: float = 0.0
var starts: PackedFloat32Array = PackedFloat32Array() ## progress at the start of each segment

var _width: int = 0
var _depth: int = 0
var _low: Vector2i = Vector2i.ZERO
var _heights: PackedFloat32Array = PackedFloat32Array()
var _surfaces: Array[StringName] = []
var _surface_index: PackedByteArray = PackedByteArray()
var _near: PackedFloat32Array = PackedFloat32Array() ## distance of each grid point from the line
var _shown: bool = false


func _init(shown: bool = false) -> void:
	_shown = shown


func _ready() -> void:
	# Far to the side of the test park, which other tests leave standing around the origin. Off the
	# whole metres too: a slightly tilted ray that runs exactly along a grid line of a Godot height
	# map misses the ground, and a rival on a straight holds its line that exactly.
	var at := Vector2(2000.37, 0.43)
	var heading: float = 0.0
	var line := PackedVector2Array([at])
	var segment_of := PackedInt32Array([0])
	var total: float = 0.0
	for index: int in SEGMENTS.size():
		var segment: Array = SEGMENTS[index]
		starts.append(total)
		var run: float = segment[0]
		var steps: int = ceili(run)
		var ds: float = run / steps
		var turn: float = 0.0 if segment[1] == 0.0 else float(segment[2]) * ds / float(segment[1])
		for i: int in steps:
			at += Vector2(sin(heading + turn * 0.5), -cos(heading + turn * 0.5)) * ds
			heading += turn
			line.append(at)
			segment_of.append(index)
		total += run
	length = total

	var along := PackedFloat32Array()
	for i: int in line.size():
		along.append(0.0 if i == 0 else along[i - 1] + line[i].distance_to(line[i - 1]))
	var level := PackedFloat32Array([0.0])
	for i: int in range(1, line.size()):
		# Averaged over 12 m so that gradients ease in.
		var gradient: float = 0.0
		for k: int in range(-6, 6):
			gradient += float(GRADIENTS.get(segment_of[clampi(i + k, 0, line.size() - 1)], 0.0)) / 12.0
		level.append(level[i - 1] + gradient * (along[i] - along[i - 1]))
	var heights := PackedFloat32Array()
	for i: int in line.size():
		heights.append(level[i] + _features(along[i]))
		curve.add_point(Vector3(line[i].x, heights[i], line[i].y))
	curve.bake_interval = 0.5
	_build_grid(line, along, heights, segment_of)
	_build_collision()
	if _shown:
		_build_mesh()


func _features(s: float) -> float:
	var height: float = 0.0
	for jump: Array in JUMPS:
		var x: float = s - starts[jump[0]] - float(jump[1])
		var rise: float = jump[2]
		var up: float = jump[3]
		var top: float = jump[4]
		var down: float = jump[5]
		if x > 0.0 and x < up:
			height += rise * pow(x / up, 2.0)
		elif x >= up and x < up + top:
			height += rise
		elif x >= up + top and x < up + top + down:
			height += rise * (1.0 - smoothstep(0.0, down, x - up - top))
	var into: float = s - starts[BUMPS[0]] - float(BUMPS[1])
	if into > 0.0 and into < float(BUMPS[2]):
		height += float(BUMPS[4]) * 0.5 * (1.0 - cos(TAU * into / float(BUMPS[3])))
	return height


## Progress at which a jump's take-off ends.
func lip_of(jump: int) -> float:
	return starts[JUMPS[jump][0]] + float(JUMPS[jump][1]) + float(JUMPS[jump][3])


func _build_grid(line: PackedVector2Array, along: PackedFloat32Array, heights: PackedFloat32Array,
		segment_of: PackedInt32Array) -> void:
	var low: Vector2 = line[0]
	var high: Vector2 = line[0]
	for p: Vector2 in line:
		low = low.min(p)
		high = high.max(p)
	_low = Vector2i(floori(low.x) - MARGIN, floori(low.y) - MARGIN)
	_width = ceili(high.x) + MARGIN - _low.x + 1
	_depth = ceili(high.y) + MARGIN - _low.y + 1
	var cells: int = _width * _depth
	# The two nearest stretches of line for every grid point, so that legs passing close blend.
	var first := PackedInt32Array()
	var second := PackedInt32Array()
	var first_d := PackedFloat32Array()
	var second_d := PackedFloat32Array()
	first.resize(cells)
	second.resize(cells)
	first_d.resize(cells)
	second_d.resize(cells)
	first.fill(-1)
	second.fill(-1)
	first_d.fill(1e9)
	second_d.fill(1e9)
	for i: int in line.size():
		var p: Vector2 = line[i]
		var cx: int = roundi(p.x) - _low.x
		var cz: int = roundi(p.y) - _low.y
		for z: int in range(maxi(cz - REACH, 0), mini(cz + REACH + 1, _depth)):
			for x: int in range(maxi(cx - REACH, 0), mini(cx + REACH + 1, _width)):
				var c: int = z * _width + x
				var dx: float = x + _low.x - p.x
				var dz: float = z + _low.y - p.y
				var d: float = dx * dx + dz * dz
				if d < first_d[c]:
					if first[c] >= 0 and along[i] - along[first[c]] > 20.0:
						second[c] = first[c]
						second_d[c] = first_d[c]
					first[c] = i
					first_d[c] = d
				elif d < second_d[c] and along[i] - along[first[c]] > 20.0:
					second[c] = i
					second_d[c] = d

	_surfaces = Surfaces.ids()
	_heights.resize(cells)
	_surface_index.resize(cells)
	_near.resize(cells)
	var grass: int = _surfaces.find(&"grass")
	for c: int in cells:
		var i: int = first[c]
		if i < 0:
			_heights[c] = 0.0
			_surface_index[c] = grass
			_near[c] = 1e3
			continue
		@warning_ignore("integer_division")
		var at := Vector2(c % _width + _low.x, c / _width + _low.y)
		var height: float = _project(line, heights, i, at)
		var d1: float = sqrt(first_d[c])
		if second[c] >= 0:
			var other: float = _project(line, heights, second[c], at)
			var share: float = smoothstep(0.0, 6.0, sqrt(second_d[c]) - d1)
			height = lerpf((height + other) * 0.5, height, share)
		_heights[c] = height
		_near[c] = d1
		_surface_index[c] = _surfaces.find(SEGMENTS[segment_of[i]][3]) if d1 <= TRACK_HALF + 0.5 else grass


## Height of the line where it passes closest to a point near sample i.
func _project(line: PackedVector2Array, heights: PackedFloat32Array, i: int, at: Vector2) -> float:
	var best: float = 1e9
	var height: float = heights[i]
	for from: int in [i - 1, i]:
		if from < 0 or from >= line.size() - 1:
			continue
		var ab: Vector2 = line[from + 1] - line[from]
		var t: float = clampf((at - line[from]).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var miss: float = at.distance_squared_to(line[from] + ab * t)
		if miss < best:
			best = miss
			height = lerpf(heights[from], heights[from + 1], t)
	return height


## Cell and fractions of a world position.
func _cell(at: Vector3) -> Vector4:
	var gx: float = clampf(at.x - _low.x, 0.0, _width - 1.001)
	var gz: float = clampf(at.z - _low.y, 0.0, _depth - 1.001)
	return Vector4(int(gx), int(gz), gx - int(gx), gz - int(gz))


func height_at(world_position: Vector3) -> float:
	var cell: Vector4 = _cell(world_position)
	var i: int = int(cell.y) * _width + int(cell.x)
	if cell.z + cell.w <= 1.0:
		return _heights[i] + (_heights[i + 1] - _heights[i]) * cell.z + (_heights[i + _width] - _heights[i]) * cell.w
	var far: float = _heights[i + _width + 1]
	return far + (_heights[i + _width] - far) * (1.0 - cell.z) + (_heights[i + 1] - far) * (1.0 - cell.w)


func normal_at(world_position: Vector3) -> Vector3:
	var cell: Vector4 = _cell(world_position)
	var i: int = int(cell.y) * _width + int(cell.x)
	var far: bool = cell.z + cell.w > 1.0
	var dx: float = _heights[i + _width + 1] - _heights[i + _width] if far else _heights[i + 1] - _heights[i]
	var dz: float = _heights[i + _width + 1] - _heights[i + 1] if far else _heights[i + _width] - _heights[i]
	return Vector3(-dx, 1.0, -dz).normalized()


func surface_at(world_position: Vector3) -> SurfaceSpec:
	var x: int = clampi(roundi(world_position.x) - _low.x, 0, _width - 1)
	var z: int = clampi(roundi(world_position.z) - _low.y, 0, _depth - 1)
	return Surfaces.get_surface(_surfaces[_surface_index[z * _width + x]])


func _build_collision() -> void:
	var shape := HeightMapShape3D.new()
	shape.map_width = _width
	shape.map_depth = _depth
	shape.map_data = _heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	# The shape is centred on its node.
	body.position = Vector3(_low.x + (_width - 1) * 0.5, 0.0, _low.y + (_depth - 1) * 0.5)
	body.add_child(collider)
	add_child(body)


func _build_mesh() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: int in _depth:
		for x: int in _width:
			var i: int = z * _width + x
			var color: Color = Surfaces.get_surface(_surfaces[_surface_index[i]]).color
			# A dark centre line and a chequer of metres show speed and position in pictures.
			if _near[i] < 0.6:
				color = color.darkened(0.3)
			if (x + z) % 2 == 0:
				color = color.darkened(0.07)
			tool.set_color(color)
			tool.add_vertex(Vector3(x + _low.x, _heights[i], z + _low.y))
	for z: int in _depth - 1:
		for x: int in _width - 1:
			var a: int = z * _width + x
			for index: int in [a, a + 1, a + _width, a + 1, a + _width + 1, a + _width]:
				tool.add_index(index)
	tool.generate_normals()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.95
	var instance := MeshInstance3D.new()
	instance.mesh = tool.commit()
	instance.material_override = material
	add_child(instance)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.62, 0.75, 0.9)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	environment.ambient_light_energy = 0.6
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 50.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
