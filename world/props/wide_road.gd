class_name WideRoad
extends Node3D
## What a highway with two carriageways has and others have not: the raised strip between them with its kerbs,
## steel rails on either side of it that a car cannot cross, and lamp posts with an arm over each way. Also the paint
## of its lanes, which RoadMarkings gathers with the rest. For roads that give "lanes" and a "gap" (see RoadNet).

const PIECE: float = 8.0 ## m
const CHUNK: int = 20 ## pieces to one mesh
const SEEN_TO: float = 1100.0 ## m
const STRIP: float = 3.4 ## m, the raised strip is wide
const KERB: float = 0.2 ## m high
const RAIL: float = 0.72 ## m from the strip to the top of a rail
const LAMPS: float = 40.0 ## m from one lamp post to the next
const POST: float = 11.0 ## m high
const ARM: float = 2.6 ## m
const CONCRETE := Color(0.62, 0.60, 0.56)
const STEEL := Color(0.60, 0.62, 0.63)
const EARTH := Color(0.36, 0.27, 0.17)
const TURF := Color(0.25, 0.31, 0.12)

const PAINT: String = "
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - world) * 0.0025;
}
float band(float x, float at, float half_width, float soft) {
	return 1.0 - smoothstep(half_width - soft, half_width + soft, abs(x - at));
}
void fragment() {
	// UV: metres from the line beside the middle strip out to the verge, and along. COLOR.r: tenths of the lanes; g: 1 where a road comes in.
	float x = UV.x;
	float s = UV.y;
	float lanes = round(COLOR.r * 10.0);
	float wide = lanes * 3.5;
	float soft = max(fwidth(x), 0.004);
	float broad = texture(grain, world.xz * 0.013).r;
	float patch_ = texture(grain, world.xz * 0.11).r;
	float speck = texture(grain, world.xz * 0.9).r;
	float paint = mix(0.35, 1.0, smoothstep(0.25, 0.55, patch_ * 0.6 + speck * 0.4 + (broad - 0.5) * 0.7));
	float lane = clamp(floor(x / 3.5), 0.0, lanes - 1.0);
	float in_lane = x - (lane + 0.5) * 3.5;
	float line = round(x / 3.5);
	float between = step(0.5, line) * step(line, lanes - 0.5);
	float white = band(x, line * 3.5, 0.06, soft) * between * step(fract(s / 12.0), 1.0 / 3.0);
	float yellow = band(x, 0.0, 0.07, soft) + band(x, wide, 0.07, soft) * mix(1.0, step(fract(s / 2.0), 0.5), step(0.5, COLOR.g));
	float track = band(abs(in_lane), 0.78, 0.30, 0.22) * (0.16 + 0.12 * broad) * step(0.0, x) * step(x, wide);
	float oil = band(in_lane, 0.0, 0.22, 0.3) * 0.12 * smoothstep(0.35, 0.7, broad) * step(0.0, x) * step(x, wide);
	float dusty = smoothstep(wide + 0.1, wide + 1.4, x + (patch_ - 0.5) * 1.3) + (1.0 - smoothstep(-0.9, -0.1, x + (patch_ - 0.5) * 0.5));
	float dust = clamp(dusty, 0.0, 1.0) * 0.6 * (1.0 - smoothstep(wide + 1.3, wide + 1.55, x));
	float alpha = track + oil;
	vec3 colour = mix(vec3(0.010, 0.009, 0.008), vec3(0.30, 0.185, 0.105) * (0.8 + 0.5 * speck), dust / max(dust + alpha, 0.001));
	alpha = max(alpha, dust);
	colour = mix(colour, vec3(0.66, 0.65, 0.60), white * paint);
	colour = mix(colour, vec3(0.72, 0.43, 0.015), clamp(yellow, 0.0, 1.0) * paint);
	alpha = max(alpha, max(white, clamp(yellow, 0.0, 1.0)) * paint * 0.93);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = colour;
	ALPHA = alpha;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}
"


static func is_wide(road: Dictionary) -> bool:
	return int(road.get("lanes", 0)) > 0


static func put_on(region: RegionMap) -> WideRoad:
	var wide: Array = region.roads().filter(is_wide)
	if wide.is_empty():
		return null
	var made := WideRoad.new()
	made.name = "WideRoad"
	for road: Dictionary in wide:
		made.build(RoadNet.centre_line(road["points"]), RoadDecks.height_on(road, region.ground()))
	region.add_child(made) # last: a body in the world is made anew with each shape it gets
	return made


func build(line: PackedVector2Array, height: Callable) -> void:
	var even: PackedVector2Array = RoadMarkings._even(line, PIECE)
	var feet := PackedVector3Array()
	for at: Vector2 in even:
		var p := Vector3(at.x, 0.0, at.y)
		feet.append(Vector3(at.x, float(height.call(p)), at.y))
	var body := StaticBody3D.new()
	add_child(body)
	var starts: Array = range(0, feet.size() - 1, CHUNK)
	if DisplayServer.get_name() != "headless":
		var work: Array[Callable] = []
		for start: int in starts:
			work.append(_draw.bind(feet, start, mini(start + CHUNK, feet.size() - 1)))
		var look := StandardMaterial3D.new()
		look.vertex_color_use_as_albedo = true
		look.vertex_color_is_srgb = true
		look.roughness = 0.85
		for made: Array in Workers.together(work):
			var shown := MeshInstance3D.new()
			shown.mesh = (made[0] as SurfaceTool).commit()
			shown.position = made[1]
			shown.material_override = look
			shown.visibility_range_end = SEEN_TO
			add_child(shown)
		_lamps(feet)
	for n: int in feet.size() - 1:
		var along: Vector3 = feet[n + 1] - feet[n]
		var box := BoxShape3D.new()
		box.size = Vector3(STRIP - 0.3, KERB + RAIL + 0.6, along.length() + 0.05)
		var shape: int = body.create_shape_owner(body)
		body.shape_owner_set_transform(shape, Transform3D(Basis.looking_at(along), (feet[n] + feet[n + 1]) * 0.5 + Vector3.UP * (KERB + RAIL - 0.6) * 0.5))
		body.shape_owner_add_shape(shape, box)


static func _side(feet: PackedVector3Array, n: int) -> Vector3:
	var along: Vector3 = feet[mini(n + 1, feet.size() - 1)] - feet[maxi(n - 1, 0)]
	return Vector3(-along.z, 0.0, along.x).normalized()


## On another thread: [mesh in the making, where it stands].
static func _draw(feet: PackedVector3Array, from: int, to: int) -> Array:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var home: Vector3 = feet[(from + to) / 2]
	for n: int in range(from, to):
		var a: Vector3 = feet[n] - home
		var b: Vector3 = feet[n + 1] - home
		var ra: Vector3 = _side(feet, n)
		var rb: Vector3 = _side(feet, n + 1)
		var up := Vector3.UP * KERB
		var turf: Color = EARTH.lerp(TURF, 0.35 + 0.5 * absf(sin(n * 1.7) * cos(n * 0.61)))
		for side: float in [-1.0, 1.0]:
			var edge: float = side * STRIP * 0.5
			var inner: float = side * (STRIP * 0.5 - 0.22)
			ParkMesh.quad(tool, a + ra * edge - up, b + rb * edge - up, b + rb * edge + up, a + ra * edge + up, ra * side, CONCRETE.darkened(0.12 if n % 2 == 0 else 0.0))
			ParkMesh.quad(tool, a + ra * edge + up, b + rb * edge + up, b + rb * inner + up, a + ra * inner + up, Vector3.UP, CONCRETE)
			ParkMesh.quad(tool, a + ra * inner + up, b + rb * inner + up, b + up * 1.35, a + up * 1.35, Vector3.UP, turf)
			# The rail: a bent sheet of steel on posts, its face to the traffic.
			var on: float = side * (STRIP * 0.5 - 0.38)
			var face: float = on + side * 0.09
			for level: Array in [[0.40, 0.50, face, face - side * 0.05], [0.50, 0.58, face - side * 0.05, face - side * 0.05], [0.58, RAIL, face - side * 0.05, face]]:
				ParkMesh.quad(tool, a + ra * float(level[2]) + up + Vector3.UP * float(level[0]), b + rb * float(level[2]) + up + Vector3.UP * float(level[0]),
						b + rb * float(level[3]) + up + Vector3.UP * float(level[1]), a + ra * float(level[3]) + up + Vector3.UP * float(level[1]), ra * side, STEEL)
			ParkMesh.quad(tool, a + ra * on + up + Vector3.UP * 0.40, b + rb * on + up + Vector3.UP * 0.40, b + rb * on + up + Vector3.UP * RAIL,
					a + ra * on + up + Vector3.UP * RAIL, -ra * side, STEEL.darkened(0.25))
			for part: float in [0.0, 0.5]:
				var foot: Vector3 = a.lerp(b, part) + ra.lerp(rb, part) * on
				ParkMesh.box(tool, foot + Vector3.UP * (KERB + RAIL * 0.45), Vector3(0.1, RAIL * 0.9, 0.1), STEEL.darkened(0.3))
	return [tool, home]


func _lamps(feet: PackedVector3Array) -> void:
	var step: int = roundi(LAMPS / PIECE)
	var places: Array[Transform3D] = []
	for n: int in range(step, feet.size() - 1, step):
		places.append(Transform3D(Basis(Vector3.UP, atan2(-_side(feet, n).z, _side(feet, n).x)), feet[n] + Vector3.UP * KERB))
	stand(self, places, CHUNK / step * 2)


## Lamp posts with an arm to either side, so many to one mesh.
static func stand(on: Node3D, places: Array[Transform3D], each: int) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	ParkMesh.box(tool, Vector3(0.0, 0.25, 0.0), Vector3(0.5, 0.5, 0.5), CONCRETE)
	ParkMesh.post(tool, Vector3.ZERO, POST, 0.11, 0.06, 8, STEEL)
	for side: float in [-1.0, 1.0]:
		ParkMesh.beam(tool, Vector3(0.0, POST - 0.1, 0.0), Vector3(side * ARM, POST + 0.35, 0.0), 0.07, STEEL)
		ParkMesh.box(tool, Vector3(side * (ARM + 0.35), POST + 0.38, 0.0), Vector3(0.8, 0.1, 0.3), STEEL.darkened(0.2))
	var mesh: ArrayMesh = tool.commit()
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.6
	mesh.surface_set_material(0, look)
	for start: int in range(0, places.size(), each):
		var some: Array[Transform3D] = places.slice(start, start + each)
		var home: Vector3 = some[some.size() / 2].origin
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = some.size()
		for i: int in some.size():
			many.set_instance_transform(i, Transform3D(some[i].basis, some[i].origin - home))
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.position = home
		node.visibility_range_end = SEEN_TO
		on.add_child(node)


## The lines of its lanes, as [name, strips], for RoadMarkings.
static func gather(paint: Array, label: String, road: Dictionary, line: PackedVector2Array, mouths: Array, height: Callable, side: float) -> void:
	height = RoadDecks.height_on(road, height)
	var lanes: int = road["lanes"]
	var from: float = float(road["gap"]) * 0.5
	var even: PackedVector2Array = RoadMarkings._even(line, 4.0)
	const OUT: Array[float] = [-1.0, 0.3, 3.2, 3.8, 6.7, 7.3, 10.2, 10.8, 13.7, 14.3]
	var strips := RoadMarkings.Strips.new()
	var part: int = 0
	var previous: Array = []
	for n: int in even.size():
		var d: Vector2 = (even[mini(n + 1, even.size() - 1)] - even[maxi(n - 1, 0)]).normalized()
		var right := Vector2(-d.y, d.x) * side
		var row: Array[Vector3] = []
		var across: Array[float] = []
		for x: float in OUT:
			if x < lanes * RoadNet.LANE:
				across.append(x)
		across.append(lanes * RoadNet.LANE + RoadNet.SHOULDER)
		for x: float in across:
			row.append(RoadMarkings._on_ground(even[n] + right * (from + x), height))
		var open: bool = mouths.any(func(mouth: Dictionary) -> bool:
			return even[n].distance_to(mouth["at"]) < RoadMarkings.MOUTH and (mouth["way"] as Vector2).dot(right) > 0.0)
		if not previous.is_empty():
			for k: int in across.size() - 1:
				strips.quad([previous[k], previous[k + 1], row[k], row[k + 1]], [Vector2(across[k], (n - 1) * 4.0), Vector2(across[k + 1], (n - 1) * 4.0),
						Vector2(across[k], n * 4.0), Vector2(across[k + 1], n * 4.0)], Color(lanes / 10.0, 1.0 if open else 0.0, 0.0), height)
		previous = row
		if n > 0 and n % 40 == 0 or n == even.size() - 1:
			paint.append(["Wide%s_%d_%d" % [label, int(side), part], strips])
			strips = RoadMarkings.Strips.new()
			part += 1
