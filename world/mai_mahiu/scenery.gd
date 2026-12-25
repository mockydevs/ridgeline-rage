class_name MaiMahiuScenery
extends Node3D
## Things that stand on the ground (boulders, the highway's guard rail) and the changes to the
## terrain's shader; also starts the road markings. All deterministic.

const RAIL_OFFSET: float = 5.5 ## from the middle of the highway
const RAIL_POST: float = 3.0
const MOUTH_GAP: float = 11.0 ## m of rail left out round the end of a side road
const RAIL_TURN_DOWN: float = 2.6 ## m over which an end of rail goes into the ground
const ROCK_SHAPES: int = 4
const ROCK_CELL: float = 400.0 ## boulders are drawn in groups this wide
## Brings the painted canopy to the brightness and hue of the plants, seen side by side from the rim.
const CANOPY_TINT: Vector3 = Vector3(1.4, 1.3, 1.7)

const _UNIFORMS: String = """
uniform sampler2D cover_map : repeat_disable, filter_linear_mipmap;
// The bush seen from above, two tiles of it, the same picture the plants were made from.
uniform sampler2D canopy_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D canopy_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D canopy_a_normal : filter_linear_mipmap, repeat_enable;
uniform sampler2D canopy_b_normal : filter_linear_mipmap, repeat_enable;
uniform float canopy_tile = 40.0;
uniform vec3 canopy_tint = vec3(1.0);
// Grass between the bushes and along the trails.
uniform vec3 glade_colour : source_color = vec3(0.27, 0.29, 0.11);
uniform vec2 floor_heights = vec2(150.0, 215.0);
// Metres from the camera over which the painted canopy takes over from the plants.
uniform vec2 canopy_range = vec2(230.0, 420.0);

vec3 ground_sample(int slot, vec2 at, float metres, vec2 dx, vec2 dy) {
	return textureGrad(_texture_array_albedo, vec3(at / metres, float(slot)), dx / metres, dy / metres).rgb;
}

struct material {"""

const _PAINT: String = """
	// Bush: darker, greener litter under it close by; from far off, the canopy itself.
	{
		vec2 cover_uv = (v_vertex.xz + vec2(2048.5)) / 4096.0;
		vec4 cover = texture(cover_map, cover_uv);
		float broad = texture(noise_texture, v_vertex.xz * 0.0021).r;
		float fine = texture(noise_texture, v_vertex.xz * 0.011).r;
		mat.albedo_height.rgb *= 1.0 - 0.45 * cover.g;
		float eye = length(v_vertex - v_camera_pos);
		float tar_edge = cover.a * (255.0 / 32.0) - 4.0;
		float dirt_edge = cover.b * (255.0 / 32.0) - 4.0;
		// How thick the bush is round about, ragged, so that nothing on a slope ends in a straight line.
		float round_about = textureLod(cover_map, cover_uv, 3.5).r;
		float green = smoothstep(0.15, 0.6, max(cover.r, round_about) + (fine - 0.5) * 0.7);
		// Verges are green too, though the map keeps them clear of bush.
		green = max(green, (1.0 - smoothstep(2.0, 5.0, min(dirt_edge, tar_edge) + (fine - 0.5) * 2.0)) * 0.8);
		float high = smoothstep(floor_heights.x - 20.0, floor_heights.y + 20.0, v_vertex.y + (broad - 0.5) * 90.0 + (fine - 0.5) * 30.0);
		float lum = dot(mat.albedo_height.rgb, vec3(0.3, 0.6, 0.1));
		vec3 glade = glade_colour * clamp(0.6 + lum * 3.0, 0.6, 1.1) * (0.8 + 0.4 * broad);
		mat.albedo_height.rgb = mix(mat.albedo_height.rgb, glade / max(color_map.rgb, vec3(0.3)), green * high * 0.85);
		// Steep ledges among the bush catch the low sun and stood out as hard tan stripes: moss and
		// scrub darken them in patches.
		float face = 1.0 - abs(normalize(cross(dFdx(v_vertex), dFdy(v_vertex))).y);
		float ledge = smoothstep(0.12, 0.35, face) * smoothstep(2.0, 3.8, min(dirt_edge, tar_edge)) * green * high;
		float moss = 0.7 + 0.3 * smoothstep(0.35, 0.65, texture(noise_texture, v_vertex.xz * 0.043).r);
		mat.albedo_height.rgb *= mix(vec3(1.0), vec3(0.2, 0.34, 0.22), ledge * moss);
		// Deep shade under the thick of it.
		mat.albedo_height.rgb *= mix(vec3(1.0), vec3(0.62, 0.72, 0.6), cover.r * high * (1.0 - smoothstep(canopy_range.x, canopy_range.y, eye)));
		float away = smoothstep(canopy_range.x, canopy_range.y, eye + (fine - 0.5) * 90.0);
		float bush = smoothstep(0.08, 0.45, max(cover.r, round_about * 0.8) + (fine - 0.5) * 0.3) * away;
		if (bush > 0.0) {
			float kind = smoothstep(0.42, 0.58, texture(noise_texture, v_vertex.xz * 0.0057).r);
			vec2 uv_a = v_vertex.xz / canopy_tile;
			// The second tile lies turned, so the two never repeat together.
			vec2 uv_b = vec2(v_vertex.z, -v_vertex.x) / canopy_tile + 0.37;
			vec3 canopy = mix(texture(canopy_a, uv_a).rgb, texture(canopy_b, uv_b).rgb, kind);
			vec3 wide = texture(canopy_a, uv_a * 0.21 + 0.5).rgb;
			canopy = mix(canopy, wide, 0.5 * smoothstep(700.0, 1900.0, eye));
			canopy *= canopy_tint * (0.7 + 0.6 * broad);
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, canopy / max(color_map.rgb, vec3(0.3)), bush);
			vec3 leaves = mix(texture(canopy_a_normal, uv_a).rgb, texture(canopy_b_normal, uv_b).rgb, kind);
			normal_map = mix(normal_map, leaves, bush * 0.7);
			mat.normal_map_depth = mix(mat.normal_map_depth, 1.2, bush);
			mat.normal_rough.a = mix(mat.normal_rough.a, 0.95, bush);
		}

		// Trails, tracks and the highway are drawn from the distance to their edges, which blends
		// smoothly where the one-metre control map would leave teeth.
		vec2 at = v_vertex.xz;
		vec2 dx = dFdx(at);
		vec2 dy = dFdy(at);
		float grain = texture(noise_texture, at * 0.19).r;
		float ragged = texture(noise_texture, at * 0.071).r;
		float dirt = cover.b * (255.0 / 32.0) - 4.0;
		float tar = cover.a * (255.0 / 32.0) - 4.0;
		if (dirt < 1.3 && tar > 0.1) {

			// Dusty brown earth, paler where wheels have packed it, loose stone along the sides.
			float on = 1.0 - smoothstep(0.0, 0.5, dirt);
			float lum = dot(mat.albedo_height.rgb, vec3(0.3, 0.6, 0.1));
			vec3 dusty = lum * mix(vec3(1.25, 1.0, 0.76), vec3(1.6, 1.36, 1.05), smoothstep(0.35, 0.7, broad));
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, dusty, 0.72 * on);
			float line = dirt + 1.35 + (broad - 0.5) * 0.5 + (ragged - 0.5) * 0.25;
			float wheel = (1.0 - smoothstep(0.12, 0.42, abs(line))) * on;
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, mat.albedo_height.rgb * 1.3 + vec3(0.05, 0.035, 0.015), wheel);
			normal_map = mix(normal_map, vec3(0.5, 0.5, 1.0), wheel * 0.6);
			float crown = (1.0 - smoothstep(-2.0, -1.65, dirt)) * smoothstep(0.35, 0.65, ragged);
			// The slope of this very triangle: the smoothed normal is too gentle at the foot of a cut.
			float bank = smoothstep(0.08, 0.2, 1.0 - abs(normalize(cross(dFdx(v_vertex), dFdy(v_vertex))).y));
			float side = smoothstep(-0.85, -0.45, dirt + (grain - 0.5) * 0.9) * on;
			float stones = max(side, crown * 0.6) * smoothstep(0.3, 0.6, grain) * (1.0 - bank);
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, ground_sample(2, at, 2.6, dx, dy) * vec3(0.95, 0.88, 0.8), stones);
			// Grass creeps in from the sides; on a cut bank it is bare earth instead.
			float creep = smoothstep(-0.3, 0.3, dirt + (grain - 0.55) * 1.3 + (ragged - 0.5) * 0.9 - 0.08);
			vec3 grass = ground_sample(3, at, 3.2, dx, dy) * mix(vec3(1.0), vec3(0.72, 0.95, 0.55), cover.r * 0.8);
			// (A bank keeps the terrain material, which is projected along it and does not streak.)
			float verge = creep * (1.0 - smoothstep(0.7, 1.3, dirt)) * (1.0 - bank);
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, grass, verge);
		}
		// An old highway in the sun is a pale, weathered grey, not the black of new tar.
		if (tar < 0.6) {
			float paved = 1.0 - smoothstep(-0.04, 0.04, tar + (grain - 0.5) * 0.45 + (ragged - 0.5) * 0.55);
			float grey = dot(mat.albedo_height.rgb, vec3(0.3, 0.6, 0.1));
			vec3 weathered = mix(mat.albedo_height.rgb, vec3(grey) * vec3(0.96, 1.0, 1.07), 0.7) * 1.55;
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, weathered, paved);
		}
		if (tar < 2.4 && tar > -1.5) {
			vec3 road = ground_sample(5, at, 5.0, dx, dy) * (1.0 - 0.45 * cover.g);
			vec3 shoulder = mix(ground_sample(6, at, 3.0, dx, dy), ground_sample(2, at, 2.6, dx, dy), smoothstep(0.4, 0.6, ragged));
			float broken = tar + (grain - 0.5) * 0.45 + (ragged - 0.5) * 0.55;
			float off = smoothstep(-0.04, 0.04, broken);
			float band = smoothstep(-1.4, -0.9, tar) * (1.0 - smoothstep(1.0, 2.3, tar + (ragged - 0.5)));
			mat.albedo_height.rgb = mix(mat.albedo_height.rgb, mix(road, shoulder, off), band);
			normal_map = mix(normal_map, vec3(0.5, 0.5, 1.0), band * (1.0 - off) * 0.7);
			mat.normal_rough.a = mix(mat.normal_rough.a, mix(0.78, 0.95, off), band);
		}
	}

	// Macro variation. 2 lookups"""


## Adds the bush cover to the shader Terrain3D made for itself.
static func paint_cover(material: Terrain3DMaterial, cover: ImageTexture, floor_heights: Vector2) -> void:
	material.shader_override_enabled = true
	var shader: Shader = material.shader_override
	if shader == null:
		return # no renderer to write one (a headless server)
	var code: String = shader.code
	code = code.replace("struct material {", _UNIFORMS)
	code = code.replace("// Macro variation. 2 lookups", _PAINT)
	# Textures are laid along a face from 30 degrees up, not only from 45: cut banks streaked. The
	# choice is made by each post's normal, which is steep at the foot of a bank where the ground
	# beside it is flat, and smeared the texture across it: the face itself must be steep too.
	code = code.replace("i_normal.y <= 0.7071067811865475",
			"i_normal.y <= 0.866 && abs(normalize(cross(dFdx(v_vertex), dFdy(v_vertex))).y) < 0.92")
	shader.code = code
	material.shader_override = shader
	material.set_shader_param(&"cover_map", cover)
	var canopy: Dictionary = PlantLibrary.canopy()
	material.set_shader_param(&"canopy_a", canopy["albedo_height"])
	material.set_shader_param(&"canopy_b", canopy["albedo_height_b"])
	material.set_shader_param(&"canopy_a_normal", canopy["normal_roughness"])
	material.set_shader_param(&"canopy_b_normal", canopy["normal_roughness_b"])
	material.set_shader_param(&"canopy_tile", canopy["tile_metres"])
	material.set_shader_param(&"canopy_tint", CANOPY_TINT)
	material.set_shader_param(&"glade_colour", PlantBiome.GLADE_COLOUR)
	material.set_shader_param(&"floor_heights", floor_heights)


static var _stones: Dictionary = {} ## the shapes of the boulders, once made
var _rocks: Workers.Job ## laying out the boulders
var _rock_meshes: Array[ArrayMesh] = []
var _painting: int = -1 ## the worker task laying out the road markings, -1 when there is none
var _painted: Array = [] ## the worker puts the markings here: it touches no node of the map


func build(map: MaiMahiu, info: Dictionary) -> void:
	_build_rail(map, info)
	_build_rocks(map)
	# Laying out the paint takes a couple of seconds, so a worker does it while the ride goes on. It
	# reads only the height grid; the markings are in the map's own space, like the ground.
	var roads: Array = info["roads"]
	_painting = _paint_apart(roads, map.ground())


## Puts the road markings in place, waiting for them if they are still being laid out.
func finish_markings() -> void:
	if _painting < 0:
		return
	Workers.finish(_painting)
	_painting = -1
	add_child(_painted[0])


func _process(_delta: float) -> void:
	if _painting >= 0 and WorkerThreadPool.is_task_completed(_painting):
		finish_markings()


## The worker must be done before the height grid it reads goes.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rocks != null:
		_rocks.result()
	if what == NOTIFICATION_PREDELETE and _painting >= 0:
		Workers.finish(_painting)
		_painting = -1
		(_painted[0] as Node).free()


# Guard rail: rusty steel along the outside of the highway's bends and above its drops.

func _build_rail(map: MaiMahiu, info: Dictionary) -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.36, 0.22, 0.14)
	steel.metallic = 0.55
	steel.roughness = 0.62
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.02
	var streaks := NoiseTexture2D.new()
	streaks.noise = noise
	streaks.seamless = true
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.55, 0.42, 0.34))
	ramp.set_color(1, Color(1.25, 1.2, 1.15))
	streaks.color_ramp = ramp
	steel.albedo_texture = streaks
	steel.uv1_triplanar = true
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED

	var body := Node3D.new()
	body.name = "GuardRail"
	add_child(body)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var posts: Array[Transform3D] = []
	# Where another road comes in, the rail stops to let it.
	var mouths: PackedVector2Array = []
	for road: Dictionary in info["roads"]:
		if road["kind"] != "trunk" and RoadNet.OFFSETS.has(StringName(road["kind"])):
			for end: Array in [road["points"][0], road["points"][-1]]:
				mouths.append(Vector2(end[0], end[1]))
	for road: Dictionary in info["roads"]:
		if road["kind"] != "trunk":
			continue
		var line: PackedVector2Array = []
		for point: Array in road["points"]:
			line.append(Vector2(point[0], point[1]))
		var previous: Vector3 = Vector3.INF
		var run: PackedVector3Array = []
		for i: int in range(4, line.size() - 4):
			var ahead: Vector2 = (line[i + 4] - line[i]).normalized()
			var behind: Vector2 = (line[i] - line[i - 4]).normalized()
			var turn: float = behind.angle_to(ahead)
			var along: Vector2 = (line[i + 1] - line[i - 1]).normalized()
			var right := Vector2(-along.y, along.x)
			# The side the ground falls away on, or else the outside of the bend.
			var rise: float = map._local_height(line[i].x + right.x * 14.0, line[i].y + right.y * 14.0) \
					- map._local_height(line[i].x - right.x * 14.0, line[i].y - right.y * 14.0)
			var side: float = -signf(rise) if absf(rise) > 3.0 else (-signf(turn) if absf(turn) > 0.07 else 0.0)
			if side == 0.0:
				run = _end_rail(map, tool, body, run, posts)
				previous = Vector3.INF
				continue
			var at2: Vector2 = line[i] + right * side * RAIL_OFFSET
			if Array(mouths).any(func(m: Vector2) -> bool: return m.distance_to(at2) < MOUTH_GAP):
				run = _end_rail(map, tool, body, run, posts)
				previous = Vector3.INF
				continue
			var here := Vector3(at2.x, map._local_height(at2.x, at2.y), at2.y)
			if previous != Vector3.INF and previous.distance_to(here) < 6.0:
				_beam(tool, body, previous, here)
				posts.append(Transform3D(Basis.IDENTITY, here + Vector3(0.0, 0.38, 0.0)))
				if run.is_empty():
					run.append(previous)
				run.append(here)
			else:
				run = _end_rail(map, tool, body, run, posts)
			previous = here
		_end_rail(map, tool, body, run, posts)
	if posts.is_empty():
		return
	tool.generate_normals()
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	beam.mesh = tool.commit()
	beam.material_override = steel
	body.add_child(beam)
	var post := BoxMesh.new()
	post.size = Vector3(0.12, 0.8, 0.12)
	post.material = steel
	add_child(_scatter("Posts", post, posts, 900.0))


## Finishes a length of rail: a post at its start, and both ends turned down into the ground, so
## that nothing is left standing in mid-air. Returns an empty run.
func _end_rail(map: MaiMahiu, tool: SurfaceTool, body: Node3D, run: PackedVector3Array,
		posts: Array[Transform3D]) -> PackedVector3Array:
	if run.size() < 2:
		return PackedVector3Array()
	posts.append(Transform3D(Basis.IDENTITY, run[0] + Vector3(0.0, 0.38, 0.0)))
	for ends: Array in [[run[0], run[1]], [run[run.size() - 1], run[run.size() - 2]]]:
		var end: Vector3 = ends[0]
		var out: Vector3 = end - (ends[1] as Vector3)
		out.y = 0.0
		var tip: Vector3 = end + out.normalized() * RAIL_TURN_DOWN
		tip.y = map._local_height(tip.x, tip.z) - 0.72
		_beam(tool, body, end, tip)
	return PackedVector3Array()


## One length of W-section beam between two posts, and its collision.
func _beam(tool: SurfaceTool, body: Node3D, a: Vector3, b: Vector3) -> void:
	var run: Vector3 = b - a
	var out: Vector3 = run.cross(Vector3.UP).normalized() * 0.04
	# Height and bulge of the profile.
	var profile: Array[Vector2] = [Vector2(0.45, 0.0), Vector2(0.53, 1.0), Vector2(0.60, -0.4),
		Vector2(0.67, 1.0), Vector2(0.75, 0.0)]
	for n: int in profile.size() - 1:
		var p: Vector3 = Vector3(0.0, profile[n].x, 0.0) + out * profile[n].y
		var q: Vector3 = Vector3(0.0, profile[n + 1].x, 0.0) + out * profile[n + 1].y
		for corner: Vector3 in [a + p, b + p, a + q, b + p, b + q, a + q]:
			tool.add_vertex(corner)
	var box := BoxShape3D.new()
	box.size = Vector3(0.1, 0.35, run.length())
	var collider := CollisionShape3D.new()
	collider.shape = box
	_solid(body, Transform3D(Basis.looking_at(run.normalized()), (a + b) * 0.5 + Vector3(0.0, 0.6, 0.0)), collider)


# Boulders: on the rock faces, below the rim and scattered beside the trail.

func _build_rocks(map: MaiMahiu) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var meshes: Array[ArrayMesh] = []
	var hulls: Array[PackedVector3Array] = []
	var stone := StandardMaterial3D.new()
	stone.albedo_texture = load(MaiMahiu.TEXTURE_DIR.path_join("rock_ledge_albedo.webp"))
	stone.albedo_color = Color(1.12, 1.02, 0.9)
	stone.normal_enabled = true
	stone.normal_texture = load(MaiMahiu.TEXTURE_DIR.path_join("rock_ledge_normal.webp"))
	stone.roughness = 0.92
	stone.uv1_triplanar = true
	stone.uv1_world_triplanar = true
	stone.uv1_scale = Vector3.ONE * 0.28
	if _stones.is_empty():
		for n: int in ROCK_SHAPES:
			var mesh: ArrayMesh = _rock_mesh(rng)
			mesh.surface_set_material(0, stone)
			meshes.append(mesh)
			# A few dozen points: the full mesh takes several milliseconds to make solid, boulder by boulder.
			hulls.append(mesh.create_convex_shape(true, true).points)
		_stones = {"meshes": meshes, "hulls": hulls, "chance": rng.state}
	else:
		# The same every time: the chance goes on from where it was after making them.
		meshes.assign(_stones["meshes"])
		hulls.assign(_stones["hulls"])
		rng.state = _stones["chance"]

	var trail: Curve3D = map.trail()
	var lines: Array[Curve3D] = map.shortcuts()
	lines.append(trail)
	# Worked out here once: after this the worker only reads it.
	trail.sample_baked_with_rotation(0.0)
	for line: Curve3D in lines:
		line.get_baked_points()
	_rocks = Workers.begin(_lay_rocks.bind(map, map.global_transform.affine_inverse(), rng, hulls, lines))
	_rock_meshes = meshes


## Where every boulder lies: {groups: Vector3i(cell, shape, cell) -> transforms, solids: [place, points of its hull]}.
## Runs on a worker: it asks the map for numbers only.
static func _lay_rocks(map: MaiMahiu, home: Transform3D, rng: RandomNumberGenerator, hulls: Array[PackedVector3Array], lines: Array[Curve3D]) -> Dictionary:
	var trail: Curve3D = lines[-1]
	# Points of every line, by 16 m cell, to keep boulders off them.
	var taken: Dictionary = {}
	for line: Curve3D in lines:
		for point: Vector3 in line.get_baked_points():
			var local: Vector3 = home * point
			var cell := Vector2i(floori(local.x / 16.0), floori(local.z / 16.0))
			if not taken.has(cell):
				taken[cell] = PackedVector2Array()
			taken[cell].append(Vector2(local.x, local.z))
	var places: Array[Vector3] = [] ## x, z, size
	# The steep faces: clusters wherever the ground is bare rock.
	for n: int in 26000:
		var x: float = rng.randf_range(-1950.0, 1950.0)
		var z: float = rng.randf_range(-1950.0, 1950.0)
		if map.local_normal(Vector3(x, 0.0, z)).normalized().y > 0.68:
			continue
		for k: int in rng.randi_range(1, 4):
			places.append(Vector3(x + rng.randf_range(-4.0, 4.0), z + rng.randf_range(-4.0, 4.0),
					pow(rng.randf(), 2.0) * 2.8 + 0.5))
	# Beside the trail, and big ones at the rim by the start.
	var offset: float = 5.0
	while offset < trail.get_baked_length():
		var frame: Transform3D = trail.sample_baked_with_rotation(offset)
		var right: Vector3 = frame.basis.x
		var side: float = 1.0 if rng.randf() < 0.5 else -1.0
		var size: float = rng.randf_range(0.25, 1.1)
		var at: Vector3 = frame.origin + right * side * (rng.randf_range(4.5, 9.0) + size)
		places.append(Vector3(at.x, at.z, size))
		if offset < 260.0:
			for k: int in 3:
				size = rng.randf_range(1.2, 3.2)
				at = frame.origin + right * (1.0 if k == 0 else -1.0) * (rng.randf_range(5.0, 22.0) + size)
				places.append(Vector3(at.x, at.z, size))
		offset += rng.randf_range(5.0, 14.0)

	var solids: Array = []
	var groups: Dictionary = {}
	for place: Vector3 in places:
		var at := Vector3(place.x, 0.0, place.y)
		var size: float = place.z
		if map.local_surface(at) == &"tarmac" or absf(at.x) > 2000.0 or absf(at.z) > 2000.0:
			continue
		at.y = map._local_height(at.x, at.z)
		var clearance: float = 100.0
		for cz: int in range(-2, 3):
			for cx: int in range(-2, 3):
				var cell := Vector2i(floori(at.x / 16.0) + cx, floori(at.z / 16.0) + cz)
				for point: Vector2 in taken.get(cell, PackedVector2Array()):
					clearance = minf(clearance, point.distance_to(Vector2(at.x, at.z)))
		if clearance < size + 3.2:
			continue
		var turn := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
		var scaled := Vector3(size, size * rng.randf_range(0.55, 0.9), size * rng.randf_range(0.7, 1.2))
		var shape: int = rng.randi_range(0, ROCK_SHAPES - 1)
		var where := Transform3D(turn * Basis.from_scale(scaled), at - Vector3(0.0, scaled.y * 0.4, 0.0))
		var key := Vector3i(floori(at.x / ROCK_CELL), shape, floori(at.z / ROCK_CELL))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(where)
		# Only those a thrown rider could reach need to be solid.
		if clearance < 30.0 and size > 0.45:
			var points: PackedVector3Array = hulls[shape].duplicate()
			for i: int in points.size():
				points[i] = where.basis * points[i]
			solids.append([where.origin, points])
	return {"groups": groups, "solids": solids}


## Puts the boulders where the worker has found room for them.
func finish_rocks() -> void:
	if _rocks == null:
		return
	var laid: Dictionary = _rocks.result()
	_rocks = null
	var body := Node3D.new()
	body.name = "Boulders"
	add_child(body)
	for solid: Array in laid["solids"]:
		var hull := ConvexPolygonShape3D.new()
		hull.points = solid[1]
		var collider := CollisionShape3D.new()
		collider.shape = hull
		_solid(body, Transform3D(Basis.IDENTITY, solid[0]), collider)
	var groups: Dictionary = laid["groups"]
	for key: Vector3i in groups:
		var list: Array[Transform3D] = []
		list.assign(groups[key])
		add_child(_scatter("Rocks_%d_%d_%d" % [key.x, key.y, key.z], _rock_meshes[key.y], list, 900.0))
	_rock_meshes = [] # not clear(): the shapes are kept for the next visit


## A static body of its own on the ground layer.
static func _solid(parent: Node3D, at: Transform3D, collider: CollisionShape3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.transform = at
	body.add_child(collider)
	parent.add_child(body)


## A lump of weathered stone about a metre in radius: rounded, with a few flat broken faces.
static func _rock_mesh(rng: RandomNumberGenerator) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.9
	var cuts: Array[Plane] = []
	for n: int in 7:
		var normal := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		cuts.append(Plane(normal, rng.randf_range(0.62, 0.9)))
	var rings: int = 16
	var around: int = 22
	var vertices: PackedVector3Array = []
	for j: int in rings + 1:
		var lat: float = PI * j / rings - PI * 0.5
		for i: int in around:
			var lon: float = TAU * i / around
			var v := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			v *= 1.0 + 0.3 * noise.get_noise_3dv(v) + 0.12 * noise.get_noise_3dv(v * 3.1)
			for cut: Plane in cuts:
				var past: float = cut.distance_to(v)
				if past > 0.0:
					v -= cut.normal * past * 0.85
			vertices.append(v)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for j: int in rings:
		for i: int in around:
			var a: int = j * around + i
			var b: int = j * around + (i + 1) % around
			for k: int in [a, b, a + around, b, b + around, a + around]:
				tool.add_vertex(vertices[k])
	tool.generate_normals()
	return tool.commit()


static func _scatter(label: String, mesh: Mesh, where: Array[Transform3D], range_end: float) -> MultiMeshInstance3D:
	var centre := Vector3.ZERO
	for transform_: Transform3D in where:
		centre += transform_.origin
	centre /= float(where.size())
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = where.size()
	for i: int in where.size():
		many.set_instance_transform(i, Transform3D(where[i].basis, where[i].origin - centre))
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = many
	node.position = centre
	node.visibility_range_end = range_end + ROCK_CELL * 0.7
	return node


## Static, so that what runs on the other thread holds no reference to this node.
static func _paint(roads: Array, height: Callable, into: Array) -> void:
	into.append(RoadMarkings.build(roads, height))


func _paint_apart(roads: Array, height: Callable) -> int:
	return WorkerThreadPool.add_task(MaiMahiuScenery._paint.bind(roads, height, _painted))
