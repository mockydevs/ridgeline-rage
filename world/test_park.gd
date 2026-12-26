class_name TestPark
extends Node3D
## A 512 x 512 m riding test ground built in code.
## One height grid feeds the collision shape, the visible mesh and the queries.

const SIZE: int = 512 ## metres, equal to the number of 1 m cells per side
const POINTS: int = SIZE + 1
const HALF: int = 256
const CHUNK: int = 64

const RIM_START: float = 240.0
const RIM_HEIGHT: float = 12.0

## Ground footprints in the XZ plane (Rect2 y is world Z).
const FLAT_AREA: Rect2 = Rect2(-30.0, -200.0, 60.0, 400.0)
const BUMPS_AREA: Rect2 = Rect2(50.0, -150.0, 20.0, 120.0)
const ROCKS_AREA: Rect2 = Rect2(110.0, -110.0, 60.0, 60.0)
const STRIPS_ORIGIN: Vector2 = Vector2(50.0, 60.0)
const STRIP_WIDTH: float = 12.0
const STRIP_LENGTH: float = 120.0

const JUMPS_X: float = -80.0
const JUMPS_HALF_WIDTH: float = 7.0
## Start Z, height, take-off length, table length, landing length. Ridden towards -Z.
const JUMPS: Array[Array] = [
	[150.0, 1.0, 8.0, 6.0, 10.0],
	[90.0, 2.0, 12.0, 9.0, 14.0],
	[20.0, 3.0, 15.0, 12.0, 20.0],
]

const TRICK_JUMPS_X: float = -140.0
const TRICK_JUMPS_HALF_WIDTH: float = 8.0
## Start Z, height, take-off length, deck length, landing length, side skirt width.
## Kept under the 35 deg inner-park slope limit while giving big air and flip-ramp launch angles.
const TRICK_JUMPS: Array[Array] = [
	[165.0, 4.5, 20.0, 12.0, 24.0, 18.0], ## big jump
	[65.0, 5.2, 17.5, 3.0, 18.0, 25.0], ## steep flip ramp
]

const HILL_HEIGHT: float = 25.0
const HILL_BLEND: float = 8.0
const HILL_WEST_TOE: float = -232.0 ## steep side
const HILL_EAST_TOE: float = -69.4 ## gentle side
const HILL_SOUTH_TOE: float = -220.0
const HILL_NORTH_TOE: float = -56.0

const BERM_CENTER: Vector2 = Vector2(130.0, -185.0)
const BERM_INNER: float = 22.0
const BERM_CREST: float = 32.0
const BERM_OUTER: float = 42.0
const BERM_HEIGHT: float = 3.0

const SPAWN: Vector3 = Vector3(0.0, 0.0, 180.0)

const _ZONE_CENTERS: Dictionary = {
	&"flat": Vector2(0.0, 0.0),
	&"bumps": Vector2(60.0, -90.0),
	&"jumps": Vector2(JUMPS_X, 72.0),
	&"big_jump": Vector2(TRICK_JUMPS_X, 225.0), ## the run-up, facing it
	&"flip_ramp": Vector2(TRICK_JUMPS_X, 104.0),
	&"hill": Vector2(-176.0, -138.0),
	&"berm": Vector2(130.0, -217.0),
	&"surface_strips": Vector2(110.0, 120.0),
	&"rocks": Vector2(140.0, -80.0),
	&"range": Vector2(18.0, 214.0), ## beside the table of the shooting range
}

const _SHADER: String = """
shader_type spatial;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid_line(vec2 p, float spacing, float width) {
	vec2 q = p / spacing;
	vec2 w = fwidth(q);
	vec2 d = abs(fract(q - 0.5) - 0.5) / max(w, vec2(1e-5));
	float line = 1.0 - clamp(min(d.x, d.y) - width, 0.0, 1.0);
	// Fade out before the lines become denser than the pixels.
	return line * (1.0 - smoothstep(0.15, 0.5, max(w.x, w.y)));
}

void fragment() {
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float shade = max(grid_line(world_position.xz, 1.0, 0.0) * 0.12,
			grid_line(world_position.xz, 10.0, 0.5) * 0.3);
	ALBEDO = base * (1.0 - shade);
	ROUGHNESS = 0.95;
}
"""

var _heights: PackedFloat32Array = PackedFloat32Array() ## row-major, [z * POINTS + x]
var _surface_index: PackedByteArray = PackedByteArray() ## per grid point, index into _surface_ids
var _surface_ids: Array[StringName] = []


func _ready() -> void:
	if not _heights.is_empty():
		return
	_surface_ids = Surfaces.ids()
	_heights.resize(POINTS * POINTS) # resize zero-fills: flat ground at y = 0
	_surface_index.resize(POINTS * POINTS)
	_surface_index.fill(_surface_ids.find(&"grass"))
	_paint(FLAT_AREA, &"hardpack")
	_build_bumps()
	_build_jumps()
	_build_trick_jumps()
	_build_hill()
	_build_berm()
	_build_strips()
	_build_rocks()
	_build_rim()
	_build_collision()
	_build_mesh()
	_build_sky()


func zones() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(_ZONE_CENTERS.keys())
	return result


func zone_center(zone: StringName) -> Vector3:
	if not _ZONE_CENTERS.has(zone):
		push_warning("Unknown zone '%s'" % zone)
		return spawn_transform().origin
	var at: Vector2 = _ZONE_CENTERS[zone]
	return _on_ground(at.x, at.y)


## Middle of the strip paved with one surface.
func strip_center(id: StringName) -> Vector3:
	var index: int = maxi(Surfaces.ids().find(id), 0)
	return _on_ground(STRIPS_ORIGIN.x + (index + 0.5) * STRIP_WIDTH, STRIPS_ORIGIN.y + STRIP_LENGTH * 0.5)


func spawn_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, to_global(_on_ground(SPAWN.x, SPAWN.z)))


## Height of the ground under a world position, on the same triangles as the collision.
func height_at(world_position: Vector3) -> float:
	var local: Vector3 = to_local(world_position)
	var gx: float = clampf(local.x + HALF, 0.0, SIZE)
	var gz: float = clampf(local.z + HALF, 0.0, SIZE)
	var x: int = mini(int(gx), SIZE - 1)
	var z: int = mini(int(gz), SIZE - 1)
	var fx: float = gx - x
	var fz: float = gz - z
	var i: int = z * POINTS + x
	var height: float
	if fx + fz <= 1.0:
		height = _heights[i] + (_heights[i + 1] - _heights[i]) * fx + (_heights[i + POINTS] - _heights[i]) * fz
	else:
		var far: float = _heights[i + POINTS + 1]
		height = far + (_heights[i + POINTS] - far) * (1.0 - fx) + (_heights[i + 1] - far) * (1.0 - fz)
	return height + global_position.y


func normal_at(world_position: Vector3) -> Vector3:
	var local: Vector3 = to_local(world_position)
	var gx: float = clampf(local.x + HALF, 0.0, SIZE)
	var gz: float = clampf(local.z + HALF, 0.0, SIZE)
	var x: int = mini(int(gx), SIZE - 1)
	var z: int = mini(int(gz), SIZE - 1)
	var i: int = z * POINTS + x
	var dx: float
	var dz: float
	if (gx - x) + (gz - z) <= 1.0:
		dx = _heights[i + 1] - _heights[i]
		dz = _heights[i + POINTS] - _heights[i]
	else:
		dx = _heights[i + POINTS + 1] - _heights[i + POINTS]
		dz = _heights[i + POINTS + 1] - _heights[i + 1]
	return (global_basis * Vector3(-dx, 1.0, -dz)).normalized()


func surface_at(world_position: Vector3) -> SurfaceSpec:
	var local: Vector3 = to_local(world_position)
	var x: int = clampi(roundi(local.x + HALF), 0, SIZE)
	var z: int = clampi(roundi(local.z + HALF), 0, SIZE)
	return Surfaces.get_surface(_surface_ids[_surface_index[z * POINTS + x]])


## Local-space point on the ground.
func _on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(to_global(Vector3(x, 0.0, z))) - global_position.y, z)


## Grid columns/rows covered by a footprint, as x0, z0, x1, z1 inclusive.
func _grid_range(area: Rect2) -> Vector4i:
	return Vector4i(
		clampi(ceili(area.position.x) + HALF, 0, SIZE), clampi(ceili(area.position.y) + HALF, 0, SIZE),
		clampi(floori(area.end.x) + HALF, 0, SIZE), clampi(floori(area.end.y) + HALF, 0, SIZE))


func _paint(area: Rect2, id: StringName) -> void:
	var r: Vector4i = _grid_range(area)
	var index: int = _surface_ids.find(id)
	for z: int in range(r.y, r.w + 1):
		for x: int in range(r.x, r.z + 1):
			_surface_index[z * POINTS + x] = index


func _build_bumps() -> void:
	# Whoops: raised-cosine humps of 4-6 m, ridden along Z.
	var lengths: PackedInt32Array = [4, 5, 5, 6, 4, 6, 5, 4]
	var amplitudes: PackedFloat32Array = [0.35, 0.42, 0.50, 0.59, 0.40, 0.55, 0.45, 0.38]
	var profile: PackedFloat32Array = PackedFloat32Array()
	var hump: int = 0
	while profile.size() + lengths[hump % lengths.size()] <= int(BUMPS_AREA.size.y):
		var length: int = lengths[hump % lengths.size()]
		for step: int in length:
			profile.append(amplitudes[hump % amplitudes.size()] * 0.5 * (1.0 - cos(TAU * step / length)))
		hump += 1
	var side: float = 4.0
	var r: Vector4i = _grid_range(BUMPS_AREA.grow_individual(side, 0.0, side, 0.0))
	for z: int in range(r.y, r.w + 1):
		var along: int = z - HALF - int(BUMPS_AREA.position.y)
		if along < 0 or along >= profile.size():
			continue
		for x: int in range(r.x, r.z + 1):
			var wx: float = x - HALF
			var outside: float = maxf(BUMPS_AREA.position.x - wx, wx - BUMPS_AREA.end.x)
			_heights[z * POINTS + x] = profile[along] * (1.0 - smoothstep(0.0, side, outside))
	_paint(BUMPS_AREA, &"loose_dirt")


func _build_jumps() -> void:
	for jump: Array in JUMPS:
		var start: float = jump[0]
		var height: float = jump[1]
		var up: float = jump[2]
		var top: float = jump[3]
		var down: float = jump[4]
		var side: float = 3.0 * height + 2.0
		var length: float = up + top + down
		var area := Rect2(JUMPS_X - JUMPS_HALF_WIDTH - side, start - length,
				2.0 * (JUMPS_HALF_WIDTH + side), length)
		var r: Vector4i = _grid_range(area)
		for z: int in range(r.y, r.w + 1):
			var s: float = start - (z - HALF)
			var h: float
			if s < up:
				h = height * pow(s / up, 2.0) # concave take-off, launches at the lip
			elif s < up + top:
				h = height
			else:
				h = height * (1.0 - smoothstep(0.0, down, s - up - top))
			for x: int in range(r.x, r.z + 1):
				var outside: float = absf(x - HALF - JUMPS_X) - JUMPS_HALF_WIDTH
				_heights[z * POINTS + x] = h * (1.0 - smoothstep(0.0, side, outside))
		_paint(Rect2(JUMPS_X - JUMPS_HALF_WIDTH, start - length, 2.0 * JUMPS_HALF_WIDTH, length), &"dry_murram")


func _build_trick_jumps() -> void:
	for jump: Array in TRICK_JUMPS:
		var start: float = jump[0]
		var height: float = jump[1]
		var up: float = jump[2]
		var top: float = jump[3]
		var down: float = jump[4]
		var side: float = jump[5]
		var length: float = up + top + down
		var area := Rect2(TRICK_JUMPS_X - TRICK_JUMPS_HALF_WIDTH - side, start - length,
				2.0 * (TRICK_JUMPS_HALF_WIDTH + side), length)
		var r: Vector4i = _grid_range(area)
		for z: int in range(r.y, r.w + 1):
			var s: float = start - (z - HALF)
			var h: float
			if s < up:
				h = height * pow(maxf(s, 0.0) / up, 2.0)
			elif s < up + top:
				h = height
			else:
				h = height * (1.0 - smoothstep(0.0, down, s - up - top))
			for x: int in range(r.x, r.z + 1):
				var outside: float = absf(x - HALF - TRICK_JUMPS_X) - TRICK_JUMPS_HALF_WIDTH
				var shaped: float = h * (1.0 - smoothstep(0.0, side, outside))
				_heights[z * POINTS + x] = maxf(_heights[z * POINTS + x], shaped)
		_paint(Rect2(TRICK_JUMPS_X - TRICK_JUMPS_HALF_WIDTH, start - length,
				2.0 * TRICK_JUMPS_HALF_WIDTH, length), &"dry_murram")


## Straight slope with rounded toe and crest; `inward` is the distance from the toe.
func _ramp(inward: float, angle_deg: float) -> float:
	var slope: float = tan(deg_to_rad(angle_deg))
	var length: float = HILL_HEIGHT / slope + HILL_BLEND
	if inward <= 0.0:
		return 0.0
	if inward >= length:
		return HILL_HEIGHT
	if inward < HILL_BLEND:
		return slope * inward * inward / (2.0 * HILL_BLEND)
	if inward > length - HILL_BLEND:
		return HILL_HEIGHT - slope * pow(length - inward, 2.0) / (2.0 * HILL_BLEND)
	return slope * (inward - HILL_BLEND * 0.5)


func _build_hill() -> void:
	var area := Rect2(HILL_WEST_TOE, HILL_SOUTH_TOE,
			HILL_EAST_TOE - HILL_WEST_TOE, HILL_NORTH_TOE - HILL_SOUTH_TOE)
	var r: Vector4i = _grid_range(area)
	var across: PackedFloat32Array = PackedFloat32Array()
	for x: int in range(r.x, r.z + 1):
		var wx: float = x - HALF
		across.append(minf(_ramp(wx - HILL_WEST_TOE, 30.0), _ramp(HILL_EAST_TOE - wx, 15.0)))
	for z: int in range(r.y, r.w + 1):
		var wz: float = z - HALF
		var ends: float = minf(_ramp(wz - HILL_SOUTH_TOE, 20.0), _ramp(HILL_NORTH_TOE - wz, 20.0))
		for x: int in range(r.x, r.z + 1):
			_heights[z * POINTS + x] = minf(across[x - r.x], ends)
	_paint(area, &"dry_murram")


func _build_berm() -> void:
	# Half circle on the -Z side of its centre, banked higher towards the outside.
	var r: Vector4i = _grid_range(Rect2(BERM_CENTER.x - BERM_OUTER, BERM_CENTER.y - BERM_OUTER,
			2.0 * BERM_OUTER, BERM_OUTER))
	var murram: int = _surface_ids.find(&"dry_murram")
	var taper: float = deg_to_rad(30.0)
	for z: int in range(r.y, r.w + 1):
		for x: int in range(r.x, r.z + 1):
			var offset := Vector2(x - HALF - BERM_CENTER.x, BERM_CENTER.y - (z - HALF))
			var radius: float = offset.length()
			if radius < BERM_INNER - 8.0 or radius > BERM_OUTER:
				continue
			var i: int = z * POINTS + x
			_surface_index[i] = murram
			var bank: float = 0.0
			if radius > BERM_CREST:
				bank = 1.0 - smoothstep(BERM_CREST, BERM_OUTER, radius)
			elif radius > BERM_INNER:
				bank = pow((radius - BERM_INNER) / (BERM_CREST - BERM_INNER), 2.0)
			var angle: float = offset.angle()
			_heights[i] = BERM_HEIGHT * bank * smoothstep(0.0, taper, minf(angle, PI - angle))


func _build_strips() -> void:
	for index: int in _surface_ids.size():
		# Painted half a metre inside the far edge so neighbours do not overwrite each other.
		_paint(Rect2(STRIPS_ORIGIN.x + index * STRIP_WIDTH, STRIPS_ORIGIN.y,
				STRIP_WIDTH - 0.5, STRIP_LENGTH), _surface_ids[index])


func _build_rocks() -> void:
	_paint(ROCKS_AREA, &"dry_rock")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r: Vector4i = _grid_range(ROCKS_AREA)
	for cell_z: int in range(r.y + 1, r.w - 4, 4):
		for cell_x: int in range(r.x + 1, r.z - 4, 4):
			var height: float = rng.randf_range(0.08, 0.30)
			var x0: int = cell_x + rng.randi_range(0, 1)
			var z0: int = cell_z + rng.randi_range(0, 1)
			var width: int = rng.randi_range(2, 3)
			var depth: int = rng.randi_range(2, 3)
			for z: int in range(z0, z0 + depth):
				for x: int in range(x0, x0 + width):
					_heights[z * POINTS + x] = height


func _build_rim() -> void:
	var inner: int = int(RIM_START)
	for z: int in POINTS:
		var az: int = absi(z - HALF)
		# Rows crossing the interior only need their two ends.
		var columns: Array = range(POINTS) if az > inner else range(HALF - inner) + range(HALF + inner + 1, POINTS)
		for x: int in columns:
			var edge: int = maxi(absi(x - HALF), az)
			_heights[z * POINTS + x] = maxf(_heights[z * POINTS + x],
					RIM_HEIGHT * smoothstep(RIM_START, float(HALF), float(edge)))


func _build_collision() -> void:
	# HeightMapShape3D is centred on its node with 1 unit between points, so no offset or scale.
	var shape := HeightMapShape3D.new()
	shape.map_width = POINTS
	shape.map_depth = POINTS
	shape.map_data = _heights
	var collider := CollisionShape3D.new()
	collider.name = "Collider"
	collider.shape = shape
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(collider)
	add_child(body)


func _build_mesh() -> void:
	var shader := Shader.new()
	shader.code = _SHADER
	var material := ShaderMaterial.new()
	material.shader = shader

	var palette: PackedColorArray = PackedColorArray()
	for id: StringName in _surface_ids:
		palette.append(Surfaces.get_surface(id).color)

	# Same diagonal as the collision triangles, wound clockwise seen from above.
	var side: int = CHUNK + 1
	var indices: PackedInt32Array = PackedInt32Array()
	indices.resize(CHUNK * CHUNK * 6)
	var n: int = 0
	for z: int in CHUNK:
		for x: int in CHUNK:
			var a: int = z * side + x
			indices[n] = a
			indices[n + 1] = a + 1
			indices[n + 2] = a + side
			indices[n + 3] = a + 1
			indices[n + 4] = a + side + 1
			indices[n + 5] = a + side
			n += 6

	@warning_ignore("integer_division")
	var chunks: int = SIZE / CHUNK
	for cz: int in chunks:
		for cx: int in chunks:
			var vertices: PackedVector3Array = PackedVector3Array()
			var normals: PackedVector3Array = PackedVector3Array()
			var colors: PackedColorArray = PackedColorArray()
			vertices.resize(side * side)
			normals.resize(side * side)
			colors.resize(side * side)
			var v: int = 0
			for z: int in range(cz * CHUNK, cz * CHUNK + side):
				for x: int in range(cx * CHUNK, cx * CHUNK + side):
					var i: int = z * POINTS + x
					vertices[v] = Vector3(x - HALF, _heights[i], z - HALF)
					# Central differences, shared across chunk borders to avoid seams.
					var dx: float = _heights[i + (1 if x < SIZE else 0)] - _heights[i - (1 if x > 0 else 0)]
					var dz: float = _heights[i + (POINTS if z < SIZE else 0)] - _heights[i - (POINTS if z > 0 else 0)]
					normals[v] = Vector3(-dx, 2.0, -dz).normalized()
					colors[v] = palette[_surface_index[i]]
					v += 1
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var instance := MeshInstance3D.new()
			instance.name = "Chunk_%d_%d" % [cx, cz]
			instance.mesh = mesh
			instance.material_override = material
			add_child(instance)


func _build_sky() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.25, 0.48, 0.82)
	sky_material.sky_horizon_color = Color(0.85, 0.80, 0.70)
	sky_material.ground_horizon_color = Color(0.80, 0.72, 0.60)
	sky_material.ground_bottom_color = Color(0.35, 0.27, 0.18)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.85, 0.80, 0.72)
	environment.fog_density = 0.0005
	environment.ambient_light_energy = 0.55
	environment.fog_sky_affect = 0.15
	var world := WorldEnvironment.new()
	world.name = "Sky"
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-38.0, 60.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)
