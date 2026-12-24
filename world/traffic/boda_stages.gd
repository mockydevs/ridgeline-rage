class_name BodaStages
extends RefCounted
## Where boda bodas wait: a few of them in a row beside a road just off a junction, on flat ground
## and clear of every lane. Deterministic for a map.

const SHOWN: float = 220.0 ## m from the camera within which they are drawn
const HALF_ROAD: Dictionary = {&"trunk": 4.6, &"tertiary": 3.4, &"unclassified": 2.6}
const BEYOND: float = 1.9 ## m past the road's edge
const CLEAR: float = 2.45 ## m at least from the middle of any lane
const APART: float = 1.15 ## m between bodas in the row
const TRODDEN: float = 1.7 ## m of bare earth round each
const CLEARED: float = 3.0 ## m round each with no grass or bush
const EARTH: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

varying vec3 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 0.997;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	float broad = noise(at.xz * 1.7);
	float fine = noise(at.xz * 14.0);
	ALBEDO = mix(vec3(0.17, 0.095, 0.05), vec3(0.29, 0.18, 0.10), broad * 0.7 + fine * 0.3);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	ALPHA = clamp(COLOR.a * 1.5 - (noise(at.xz * 4.0) * 0.5 + fine * 0.2), 0.0, 1.0);
}
"""


static func fill(traffic: Traffic) -> void:
	var net: RoadNet = traffic.net
	var next_id: int = -2
	for node: int in net.node_positions.size():
		if net.node_degrees[node] <= 2:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = 40 + node
		var wanted: int = rng.randi_range(2, 4)
		for place: Array in _row(traffic, node, wanted):
			# Nobody lines up exactly.
			var face: Vector3 = (place[1] as Vector3).rotated(Vector3.UP, rng.randf_range(-0.3, 0.3))
			var v := TrafficVehicle.new()
			v.kind = VehicleKinds.of(&"boda")
			v.id = next_id
			next_id -= 1
			v.size = Vector3(v.kind.width, v.kind.height, v.kind.length)
			v.front = v.kind.length * 0.5
			v.back = v.kind.length * 0.5
			v.position = place[0]
			v.basis = Basis.looking_at(face)
			# The first always has its rider by it; one in three of the rest has stepped away.
			v.stage = 2 if rng.randf() < 0.33 and v.id != -2 else 1
			v.colour = rng.randi_range(0, BodaMeshes.VARIANTS - 1)
			v.halt = 1000.0
			traffic.parked.append(v)


## The trodden ground of the stages that have been filled, as circles (x, z, radius).
static func circles(traffic: Traffic, radius: float) -> PackedVector3Array:
	var found := PackedVector3Array()
	for v: TrafficVehicle in traffic.parked:
		found.append(Vector3(v.position.x, v.position.z, radius))
	return found


## Bare earth under the stages, ragged at its edges and lying on the ground.
static func earth(traffic: Traffic) -> MeshInstance3D:
	const CELL: float = 0.4
	var spots: PackedVector3Array = circles(traffic, TRODDEN)
	var cells: Dictionary = {}
	for spot: Vector3 in spots:
		for x: int in range(floori((spot.x - spot.z) / CELL), ceili((spot.x + spot.z) / CELL)):
			for z: int in range(floori((spot.y - spot.z) / CELL), ceili((spot.y + spot.z) / CELL)):
				cells[Vector2i(x, z)] = true
	var tool_ := SurfaceTool.new()
	tool_.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell: Vector2i in cells:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var p: Vector2 = Vector2(cell + corner) * CELL
			var strength: float = 0.0
			for spot: Vector3 in spots:
				strength = maxf(strength, 1.0 - smoothstep(spot.z * 0.45, spot.z, p.distance_to(Vector2(spot.x, spot.y))))
			tool_.set_color(Color(1.0, 1.0, 1.0, strength))
			tool_.set_normal(Vector3.UP)
			tool_.add_vertex(Vector3(p.x, float(traffic._height.call(Vector3(p.x, 0.0, p.y))) + 0.015, p.y))
	var shader := Shader.new()
	shader.code = EARTH
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = -2
	var patch := MeshInstance3D.new()
	patch.name = "StageEarth"
	patch.mesh = tool_.commit()
	if patch.mesh != null:
		patch.mesh.surface_set_material(0, material)
	patch.visibility_range_end = SHOWN
	return patch


## [position, way it faces] for a row beside one of the roads of a junction, side roads first: they
## have no guard rail to be on the wrong side of.
static func _row(traffic: Traffic, node: int, wanted: int) -> Array:
	var pieces: Array = traffic.net.pieces.filter(func(p: Dictionary) -> bool: return node in p["ends"])
	pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return HALF_ROAD.get(a["kind"], 3.0) < HALF_ROAD.get(b["kind"], 3.0))
	var best: Array = []
	var thickest: float = INF
	for piece: Dictionary in pieces:
		var line: PackedVector2Array = (piece["points"] as PackedVector2Array).duplicate()
		if piece["ends"][0] != node:
			line.reverse()
		line = RoadMarkings._even(line, 1.0)
		var offset: float = float(HALF_ROAD.get(piece["kind"], 3.0)) + BEYOND
		for start: int in range(12, mini(48, line.size() - 8), 3):
			for side: float in [1.0, -1.0]:
				var row: Array = []
				for k: int in wanted:
					var i: int = start + roundi(k * APART)
					var along: Vector2 = (line[i + 1] - line[i - 1]).normalized()
					var right := Vector2(-along.y, along.x)
					var p: Vector2 = line[start] + along * (k * APART) + right * side * offset
					var at: Variant = _level(traffic, p)
					if at == null:
						break
					# Nose to the road, at a slant.
					var face: Vector2 = (-right * side * 0.8 + along * 0.6).normalized()
					row.append([at, Vector3(face.x, 0.0, face.y)])
				if row.size() == wanted:
					var thick: float = _bush_about(traffic, row)
					if thick < thickest:
						thickest = thick
						best = row
	return best


## Bush on and just round a row, so that the one chosen is out in the open.
static func _bush_about(traffic: Traffic, row: Array) -> float:
	if not traffic.bush.is_valid():
		return 0.0
	var total: float = 0.0
	for place: Array in row:
		for step: Vector3 in [Vector3.ZERO, Vector3(1.5, 0, 0), Vector3(-1.5, 0, 0), Vector3(0, 0, 1.5), Vector3(0, 0, -1.5)]:
			total += float(traffic.bush.call((place[0] as Vector3) + step))
	return total


## The place on the ground, or null if it is in a lane, on a slope or in a racing trail's way.
static func _level(traffic: Traffic, p: Vector2) -> Variant:
	var at := Vector3(p.x, 0.0, p.y)
	at.y = float(traffic._height.call(at))
	for step: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		if absf(float(traffic._height.call(at + step)) - at.y) > 0.22:
			return null
	if not traffic.net.near(at, CLEAR).is_empty():
		return null
	for lane: RoadNet.Lane in traffic.net.lanes:
		for crossing: RoadNet.Crossing in lane.crossings:
			if Vector2(crossing.at.x - p.x, crossing.at.z - p.y).length() < 100.0:
				for q: Vector3 in crossing.line:
					if Vector2(q.x - p.x, q.z - p.y).length() < 6.0:
						return null
	return at
