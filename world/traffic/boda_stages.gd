class_name BodaStages
extends RefCounted
## Where boda bodas wait: under a shade on open, level ground beside a road just off a junction,
## clear of every lane and racing trail. A junction with no room for one has none. Deterministic for
## a map.

const SHOWN: float = 220.0 ## m from the camera within which the bikes are drawn
const HALF_ROAD: Dictionary = {&"trunk": 4.6, &"tertiary": 3.4, &"unclassified": 2.6}
const SETBACK: float = 4.7 ## m from the road's edge to the middle of the shade
const CLEAR: float = 2.45 ## m at least from the middle of any lane
const TRAIL_CLEAR: float = 6.0 ## m at least from a racing line
const APART: float = 45.0 ## m between stages
const MOST: int = 6
const REACH: int = 200 ## m from a junction: further out, nobody would get off there
const BUSH_MOST: float = 0.45 ## of the ground round about under bush: more is forest
const LEVEL: float = 0.03 ## m the ground under a shade may stray from a flat floor
## The shades in turn, with their paint.
const STYLES: Array[Array] = [
	[&"county", Color(0.07, 0.36, 0.17)], [&"curved", Color(0.06, 0.34, 0.24)], [&"home", Color(0.4, 0.2, 0.1)],
	[&"county", Color(0.93, 0.70, 0.04)], [&"county", Color(0.06, 0.22, 0.55)],
]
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
	float broad = noise(at.xz * 1.1);
	float fine = noise(at.xz * 14.0);
	ALBEDO = mix(vec3(0.19, 0.075, 0.032), vec3(0.34, 0.155, 0.07), broad * 0.7 + fine * 0.3);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	ALPHA = clamp(COLOR.a * 1.6 - (noise(at.xz * 3.0) * 0.55 + fine * 0.2), 0.0, 1.0);
}
"""


static func fill(traffic: Traffic) -> void:
	if traffic.stages.is_empty():
		traffic.stages = places(traffic)
	var next_id: int = -2
	for stage: Dictionary in traffic.stages:
		for spot: Dictionary in stage["bikes"]:
			var v := TrafficVehicle.new()
			v.kind = VehicleKinds.of(&"boda")
			v.id = next_id
			next_id -= 1
			v.size = Vector3(v.kind.width, v.kind.height, v.kind.length)
			v.front = v.kind.length * 0.5
			v.back = v.kind.length * 0.5
			v.position = spot["at"]
			v.basis = Basis.looking_at(spot["face"])
			v.stage = spot["stage"]
			v.colour = spot["colour"]
			v.halt = 1000.0
			traffic.parked.append(v)


## The stages of a map: {"kind", "paint", "frame" (of the shade), "road" (half its width), "bikes"}.
## The nearest to a junction and the most open come first.
static func places(traffic: Traffic) -> Array[Dictionary]:
	var net: RoadNet = traffic.net
	var junctions := PackedVector2Array()
	for node: int in net.node_positions.size():
		if net.node_degrees[node] > 2:
			junctions.append(Vector2(net.node_positions[node].x, net.node_positions[node].z))
	var spots: Array = [] # [score, frame, half the road]
	for piece: Dictionary in net.pieces:
		var line: PackedVector2Array = RoadMarkings._even(piece["points"], 1.0)
		var half: float = HALF_ROAD.get(piece["kind"], 3.0)
		for i: int in range(4, line.size() - 4, 3):
			var away: float = INF
			for junction: Vector2 in junctions:
				away = minf(away, junction.distance_to(line[i]))
			if away < 14.0 or away > REACH:
				continue
			var along: Vector2 = (line[i + 3] - line[i - 3]).normalized()
			for side: float in [1.0, -1.0]:
				var out: Vector2 = Vector2(-along.y, along.x) * side
				var centre: Vector2 = line[i] + out * (half + SETBACK)
				var bush: float = _bush_about(traffic, centre, -out)
				if bush > BUSH_MOST:
					continue
				var frame: Variant = _floor(traffic, centre, -out)
				if frame != null:
					spots.append([bush + away * 0.002, frame, half])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var found: Array[Dictionary] = []
	for spot: Array in spots:
		if found.size() >= MOST:
			break
		var frame: Transform3D = spot[1]
		if found.any(func(o: Dictionary) -> bool: return (o["frame"] as Transform3D).origin.distance_to(frame.origin) < APART) \
				or not _free(traffic, frame):
			continue
		var style: Array = STYLES[found.size() % STYLES.size()]
		found.append({"frame": frame, "road": spot[2], "kind": style[0], "paint": style[1],
				"bikes": _bikes(traffic, frame, 40 + found.size())})
	return found


## Share of bush round a place, behind and to the sides: the plot itself will be cleared.
static func _bush_about(traffic: Traffic, centre: Vector2, ahead: Vector2) -> float:
	if not traffic.bush.is_valid():
		return 0.0
	var across := Vector2(-ahead.y, ahead.x)
	var total: float = 0.0
	var count: int = 0
	for x: float in [-9.0, -4.5, 0.0, 4.5, 9.0]:
		for z: float in [-8.0, -4.0, 0.0]:
			var p: Vector2 = centre + across * x + ahead * z
			total += float(traffic.bush.call(Vector3(p.x, 0.0, p.y)))
			count += 1
	return total / count


## The shade's floor, fitted to the ground and facing `ahead`, or null where the ground is not flat.
static func _floor(traffic: Traffic, centre: Vector2, ahead: Vector2) -> Variant:
	var across := Vector2(-ahead.y, ahead.x)
	var samples: Array[Vector3] = [] # across, ahead, height
	var sum := Vector3.ZERO
	for x: float in [-3.75, -2.5, -1.25, 0.0, 1.25, 2.5, 3.75]:
		for z: float in [-1.6, -0.8, 0.0, 0.8, 1.6]:
			var p: Vector2 = centre + across * x + ahead * z
			var y: float = float(traffic._height.call(Vector3(p.x, 0.0, p.y)))
			samples.append(Vector3(x, z, y))
			sum += Vector3(x * y, z * y, y)
	# The samples are even about the middle, so the slopes fit apart.
	var xx: float = 0.0
	var zz: float = 0.0
	for s: Vector3 in samples:
		xx += s.x * s.x
		zz += s.y * s.y
	var tilt := Vector2(sum.x / xx, sum.y / zz)
	var middle: float = sum.z / samples.size()
	if tilt.length() > 0.08:
		return null
	for s: Vector3 in samples:
		if absf(s.z - middle - tilt.x * s.x - tilt.y * s.y) > LEVEL:
			return null
	var x_axis: Vector3 = Vector3(across.x, tilt.x, across.y).normalized()
	var z_axis := Vector3(ahead.x, tilt.y, ahead.y)
	z_axis = (z_axis - x_axis * z_axis.dot(x_axis)).normalized()
	var up: Vector3 = z_axis.cross(x_axis).normalized()
	if up.y < 0.0:
		x_axis = -x_axis
		up = -up
	return Transform3D(Basis(x_axis, up, z_axis), Vector3(centre.x, middle + 0.02, centre.y))


## Whether the whole plot, from behind the shade to the tarmac, is clear of lanes, trails and
## crossings, and no step from the road.
static func _free(traffic: Traffic, frame: Transform3D) -> bool:
	for x: float in [-4.4, -2.9, -1.45, 0.0, 1.45, 2.9, 4.4]:
		for z: float in [-1.8, -0.4, 1.0, 2.4, 3.6, SETBACK - 0.2]:
			var p: Vector3 = frame * Vector3(x, 0.0, z)
			var ground: float = float(traffic._height.call(p))
			if absf(ground - p.y) > 0.3:
				return false
			p.y = ground
			if not traffic.net.near(p, CLEAR).is_empty():
				return false
			for trail: PackedVector3Array in traffic.trails:
				for q: Vector3 in trail:
					if Vector2(q.x - p.x, q.z - p.z).length_squared() < TRAIL_CLEAR * TRAIL_CLEAR:
						return false
	var at: Vector3 = frame.origin
	for lane: RoadNet.Lane in traffic.net.lanes:
		for crossing: RoadNet.Crossing in lane.crossings:
			if Vector2(crossing.at.x - at.x, crossing.at.z - at.z).length() < 40.0:
				return false
	return true


## Two to six of them in front of the shade, nose to the road, none quite in line.
static func _bikes(traffic: Traffic, frame: Transform3D, seed_value: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var places_: Array[float] = [-3.1, -1.9, -0.65, 0.6, 1.85, 3.1]
	var wanted: int = rng.randi_range(2, 6)
	var bikes: Array[Dictionary] = []
	for n: int in wanted:
		var x: float = places_.pop_at(rng.randi_range(0, places_.size() - 1))
		var at: Vector3 = frame * Vector3(x, 0.0, rng.randf_range(2.6, 3.0))
		at.y = float(traffic._height.call(at))
		var ahead := Vector3(frame.basis.z.x, 0.0, frame.basis.z.z).normalized()
		# The first always has its rider by it; one in three of the rest has stepped away.
		bikes.append({"at": at, "face": ahead.rotated(Vector3.UP, rng.randf_range(-0.45, 0.45)),
				"stage": 2 if n > 0 and rng.randf() < 0.33 else 1,
				"colour": rng.randi_range(0, BodaMeshes.VARIANTS - 1)})
	return bikes


## Circles (x, z, radius) over every plot, inside which nothing may grow.
static func clearings(traffic: Traffic) -> PackedVector3Array:
	var found := PackedVector3Array()
	for stage: Dictionary in traffic.stages:
		var frame: Transform3D = stage["frame"]
		for x: float in [-4.0, -2.0, 0.0, 2.0, 4.0]:
			for z: float in [-1.8, 0.8, 3.4]:
				var p: Vector3 = frame * Vector3(x, 0.0, z)
				found.append(Vector3(p.x, p.z, 2.8))
	return found


## Trampled red earth from each shade out to the tarmac, ragged at its edges.
static func earth(traffic: Traffic) -> MeshInstance3D:
	const CELL: float = 0.4
	var tool_ := SurfaceTool.new()
	tool_.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stage: Dictionary in traffic.stages:
		var frame: Transform3D = stage["frame"]
		for column: int in 28:
			for row: int in 17:
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1),
						Vector2i(1, 1)]:
					var x: float = -5.6 + (column + corner.x) * CELL
					var z: float = -2.0 + (row + corner.y) * CELL
					var strength: float = minf(1.0 - smoothstep(3.4, 5.6, absf(x)), smoothstep(-2.0, -1.0, z))
					strength *= 1.0 - smoothstep(SETBACK - 0.1, SETBACK + 0.15, z)
					var p: Vector3 = frame * Vector3(x, 0.0, z)
					p.y = float(traffic._height.call(p)) + 0.008
					tool_.set_color(Color(1.0, 1.0, 1.0, strength))
					tool_.set_normal(Vector3.UP)
					tool_.add_vertex(p)
	var patch := MeshInstance3D.new()
	patch.name = "StageEarth"
	if not traffic.stages.is_empty():
		var shader := Shader.new()
		shader.code = EARTH
		var material := ShaderMaterial.new()
		material.shader = shader
		material.render_priority = -2
		patch.mesh = tool_.commit()
		patch.mesh.surface_set_material(0, material)
	return patch
