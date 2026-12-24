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
const REACH: float = 200.0 ## m from a junction: further out, nobody would get off there
const MOUTH_REACH: float = 90.0 ## m from where a trail leaves the road
const EDGE: float = MaiMahiu.HALF - 40.0 ## m from the middle of the map: beyond, it is unfinished
const BUSH_MOST: float = 0.45 ## of the ground round about under bush: more is forest
const LEVEL: float = 0.03 ## m the ground under a shade may stray from a flat floor
## The shades in turn, with their paint.
const STYLES: Array[Array] = [
	[&"county", Color(0.07, 0.36, 0.17)], [&"curved", Color(0.06, 0.34, 0.24)], [&"home", Color(0.4, 0.2, 0.1)],
	[&"county", Color(0.93, 0.70, 0.04)], [&"county", Color(0.06, 0.22, 0.55)],
]
const EARTH_LIFT: float = 0.008 ## m the trampled earth lies above the ground, and the bikes with it
const EARTH: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

// The same two textures, tiled alike, as the terrain's dusty verge.
uniform sampler2D dust : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dust_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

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
	// UV is the place in the stage's own frame; UV2.x says there is a concrete slab to keep clear of.
	if (UV2.x > 0.5 && abs(UV.x) < 3.82 && abs(UV.y) < 1.63) {
		discard;
	}
	float broad = noise(at.xz * 0.7);
	float ragged = noise(at.xz * 2.6);
	vec3 ground = mix(texture(dust, at.xz / 3.0).rgb, texture(gravel, at.xz / 2.6).rgb, smoothstep(0.4, 0.75, noise(at.xz * 1.3)));
	ground *= mix(vec3(1.0, 0.93, 0.86), vec3(0.86, 0.87, 0.9), broad);
	// Tyre marks: where bikes swing in from the road and stop.
	float mark = 0.0;
	for (int n = 0; n < 6; n++) {
		float k = float(n);
		float lane = -2.9 + k * 1.15 + sin(UV.y * (0.6 + 0.1 * k) + k * 2.1) * 0.35 + (UV.y - 2.0) * (fract(k * 0.37) - 0.5) * 0.5;
		mark = max(mark, (1.0 - smoothstep(0.025, 0.07, abs(UV.x - lane))) * smoothstep(0.9, 2.2, UV.y) * noise(vec2(k * 7.0, UV.y * 1.7)));
	}
	ground *= 1.0 - 0.38 * mark;
	// Loose stones, each in its own little square, some dark and some pale.
	vec2 cell = floor(at.xz * 9.0);
	vec2 spot = vec2(hash(cell + 3.1), hash(cell + 8.7)) * 0.5 + 0.25;
	float stone = step(0.86, hash(cell)) * (1.0 - smoothstep(0.12, 0.24, length(fract(at.xz * 9.0) - spot)));
	ground = mix(ground, ground * (0.55 + 1.1 * hash(cell + 1.7)), stone);
	ALBEDO = ground;
	NORMAL_MAP = texture(dust_normal, at.xz / 3.0).rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	ALPHA = clamp(COLOR.a * 1.7 - (broad * 0.45 + ragged * 0.3), 0.0, 1.0);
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
			var stood: Transform3D = stand(traffic._height, spot["at"], spot["face"], v.kind.wheelbase)
			v.position = stood.origin
			v.basis = stood.basis
			v.stage = spot["stage"]
			v.colour = spot["colour"]
			v.halt = 1000.0
			traffic.parked.append(v)


## A parked bike on the ground: upright from side to side, and pitched so that both tyres touch,
## however the ground slopes. at is under the middle of the bike, face the way it looks.
static func stand(height: Callable, at: Vector3, face: Vector3, wheelbase: float) -> Transform3D:
	var ahead := Vector3(face.x, 0.0, face.z).normalized()
	var front: Vector3 = at
	var rear: Vector3 = at
	# The tyres come nearer together over the ground as the bike pitches, so look twice.
	var reach: float = wheelbase * 0.5
	for look: int in 2:
		front = at + ahead * reach
		rear = at - ahead * reach
		front.y = float(height.call(front))
		rear.y = float(height.call(rear))
		reach = wheelbase * 0.5 * cos(atan2(front.y - rear.y, reach * 2.0))
	return Transform3D(Basis.looking_at(front - rear), (front + rear) * 0.5 + Vector3.UP * EARTH_LIFT)


## The stages of a map: {"kind", "paint", "frame" (of the shade), "road" (half its width), "piece",
## "anchor", "bikes"}. People get off at junctions and where a track leaves the road, so a stage is
## near one of those, two at the most and then on different roads.
static func places(traffic: Traffic) -> Array[Dictionary]:
	var spots: Array = candidates(traffic)
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var found: Array[Dictionary] = []
	for spot: Array in spots:
		if found.size() >= MOST:
			break
		var frame: Transform3D = spot[1]
		var here: int = 0
		var crowded: bool = false
		for other: Dictionary in found:
			crowded = crowded or (other["frame"] as Transform3D).origin.distance_to(frame.origin) < APART \
					or (other["anchor"] == spot[4] and other["piece"] == spot[3])
			here += int(other["anchor"] == spot[4])
		if crowded or here >= 2 or not _free(traffic, frame):
			continue
		var style: Array = STYLES[found.size() % STYLES.size()]
		found.append({"frame": frame, "road": spot[2], "piece": spot[3], "anchor": spot[4], "kind": style[0],
				"paint": style[1], "bikes": _bikes(traffic, frame, 40 + found.size())})
	return found


## Every open, level spot near enough to where people get off: [score (lower is better), frame, half
## the road's width, the road piece, the place it serves]. Lanes and trails are not yet looked at.
static func candidates(traffic: Traffic) -> Array:
	var net: RoadNet = traffic.net
	# x, z, how far out it still serves; junctions first, so that they claim what is near them.
	var anchors: Array[Vector3] = []
	for node: int in net.node_positions.size():
		if net.node_degrees[node] > 2:
			anchors.append(Vector3(net.node_positions[node].x, net.node_positions[node].z, REACH))
	for lane: RoadNet.Lane in net.lanes:
		for crossing: RoadNet.Crossing in lane.crossings:
			if not anchors.any(func(a: Vector3) -> bool:
					return Vector2(a.x - crossing.at.x, a.y - crossing.at.z).length() < 60.0):
				anchors.append(Vector3(crossing.at.x, crossing.at.z, MOUTH_REACH))
	var spots: Array = []
	for n: int in net.pieces.size():
		var piece: Dictionary = net.pieces[n]
		var line: PackedVector2Array = RoadMarkings._even(piece["points"], 1.0)
		var half: float = HALF_ROAD.get(piece["kind"], 3.0)
		for i: int in range(4, line.size() - 4, 3):
			var serves: int = -1
			var away: float = 0.0
			for a: int in anchors.size():
				away = Vector2(anchors[a].x, anchors[a].y).distance_to(line[i])
				if away <= anchors[a].z:
					serves = a
					break
			if serves < 0 or away < 14.0:
				continue
			var along: Vector2 = (line[i + 3] - line[i - 3]).normalized()
			for side: float in [1.0, -1.0]:
				var out: Vector2 = Vector2(-along.y, along.x) * side
				var centre: Vector2 = line[i] + out * (half + SETBACK)
				# Past the detailed map there is neither verge nor plants, and the road breaks off.
				if maxf(absf(centre.x), absf(centre.y)) > EDGE:
					continue
				var bush: float = _bush_about(traffic, centre, -out)
				if bush > BUSH_MOST:
					continue
				var frame: Variant = _floor(traffic, centre, -out)
				if frame != null:
					spots.append([bush + away * 0.002, frame, half, n, serves])
	return spots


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
			if Vector2(crossing.at.x - at.x, crossing.at.z - at.z).length() < 16.0:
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
		var slab := Vector2(float(stage["kind"] != &"home"), 0.0)
		for column: int in 28:
			for row: int in 17:
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1),
						Vector2i(1, 1)]:
					var x: float = -5.6 + (column + corner.x) * CELL
					var z: float = -2.0 + (row + corner.y) * CELL
					var strength: float = minf(1.0 - smoothstep(3.4, 5.6, absf(x)), smoothstep(-2.0, -1.0, z))
					strength *= 1.0 - smoothstep(SETBACK - 0.1, SETBACK + 0.15, z)
					var p: Vector3 = frame * Vector3(x, 0.0, z)
					p.y = float(traffic._height.call(p)) + EARTH_LIFT
					tool_.set_color(Color(1.0, 1.0, 1.0, strength))
					tool_.set_normal(Vector3.UP)
					tool_.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
					tool_.set_uv(Vector2(x, z))
					tool_.set_uv2(slab)
					tool_.add_vertex(p)
	var patch := MeshInstance3D.new()
	patch.name = "StageEarth"
	if not traffic.stages.is_empty():
		var shader := Shader.new()
		shader.code = EARTH
		var material := ShaderMaterial.new()
		material.shader = shader
		for texture: Array in [["dust", "dust_albedo"], ["gravel", "gravel_albedo"], ["dust_normal", "dust_normal"]]:
			material.set_shader_parameter(texture[0], load(MaiMahiu.TEXTURE_DIR.path_join("%s.webp" % texture[1])))
		material.render_priority = -2
		patch.mesh = tool_.commit()
		patch.mesh.surface_set_material(0, material)
	return patch
