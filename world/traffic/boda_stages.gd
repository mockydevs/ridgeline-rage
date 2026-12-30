class_name BodaStages
extends RefCounted
## Where boda bodas wait: at a stage on open, level ground beside a road just off a junction,
## clear of every lane and racing trail. A junction with no room for one has none. Deterministic for
## a map.

const SHOWN: float = 220.0 ## m from the camera within which the bikes are drawn
const HALF_ROAD: Dictionary = {&"trunk": 4.6, &"tertiary": 3.4, &"unclassified": 2.6}
const SETBACK: float = 4.7 ## m from the road's edge to the middle of the shelter
const PAVE_HALF: float = 5.2 ## m of paving either side of the middle, along the road
## The same for each kind of stage: a Hub is longer.
const PLOT_HALF: Dictionary = {&"wing": PAVE_HALF, &"arch": PAVE_HALF, &"hub": 7.2}
const HUB_JOINS: int = 4 ## roads that must meet for a junction to have a Hub
const PAVE_BACK: float = -2.15 ## m: its back edge
const PAVE_LIFT: float = 0.015 ## m over the ground
const BOOT_OUT: float = 0.36 ## m from a waiting bike's middle to its rider's boots
const KERB: float = 0.06 ## m the kerb stands over the ground
const CELL: float = 0.4 ## m between the paving's cross lines
const EDGE_ROW: float = 0.4 ## m: the row of paving along the road
const PLOT_LEVEL: float = 0.3 ## m the ground of the plot may stray from the floor's plane
const CLEAR: float = 2.45 ## m at least from the middle of any lane
const TRAIL_CLEAR: float = 6.0 ## m at least from a racing line
const APART: float = 45.0 ## m between stages
const MOST: int = 6
const REACH: float = 200.0 ## m from a junction: further out, nobody would get off there
const MOUTH_REACH: float = 90.0 ## m from where a trail leaves the road
const EDGE: float = MaiMahiu.HALF - 40.0 ## m from the middle of the map: beyond, it is unfinished
const BUSH_MOST: float = 0.45 ## of the ground round about under bush: more is forest
const TILT: float = 0.08 ## the most a floor may lean, as a slope
const LEVEL: float = 0.03 ## m the ground under a shelter may stray from a flat floor
## The stages in turn, with their paint.
const STYLES: Array[Array] = [
	[&"wing", Color(0.05, 0.38, 0.18)], [&"arch", Color(0.72, 0.23, 0.07)], [&"wing", Color(0.06, 0.26, 0.60)],
	[&"arch", Color(0.02, 0.40, 0.42)], [&"wing", Color(0.95, 0.68, 0.03)],
]
## The one Hub of a map, where there is one.
const HUB_PAINT := Color(0.33, 0.07, 0.36)

## For the studio only: every stage found is made this kind.
static var studio_kind: StringName = &""

## UV is the place on the stage's plot (metres), along the kerb for kerb stones. UV2.x: 0 blocks,
## 1 kerb, 2 grass, and below 0 blocks, its size the plot's half length. UV2.y: metres to the tarmac.
const PAVING: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform sampler2D blocks : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D blocks_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float metres = 1.6;
uniform vec4 bikemark;
uniform vec4 drain;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float band(float x, float at, float half_width) {
	float soft = max(fwidth(x), 0.003);
	return 1.0 - smoothstep(half_width - soft, half_width + soft, abs(x - at));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// A little toward the eye, so that the ground never shows through from far off.
	VERTEX += inverse(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - world) * 0.0012;
}

void fragment() {
	float x = UV.x;
	float z = UV.y;
	// In the plot's own metres: at the map's size the hash loses its low digits and the noise turns into
	// a regular sawtooth.
	vec2 here = UV + vec2(23.0, 41.0);
	float broad = noise(here * 0.9);
	float fine = noise(here * 7.0);
	float grit = noise(here * 55.0);
	vec3 murram = vec3(0.34, 0.19, 0.10);
	vec3 albedo;
	float rough = 0.88;
	float metal = 0.0;
	if (UV2.x > 1.5) {
		albedo = mix(vec3(0.10, 0.17, 0.035), vec3(0.45, 0.36, 0.12), noise(world.xz * 0.17)) * (0.55 + 0.8 * UV.y);
		rough = 0.95;
		// A blade is lit alike from both sides.
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	} else if (UV2.x > 0.5) {
		// Concrete kerb stones 600 mm long, a dark joint between and their ends eased down to it.
		float stone = floor(x / 0.6);
		albedo = vec3(0.45, 0.43, 0.39) * (0.86 + 0.25 * hash(vec2(stone, 3.0)) + 0.18 * (grit - 0.5));
		float joint = abs(fract(x / 0.6 + 0.5) - 0.5) * 0.6; // m from the nearest joint
		albedo *= (1.0 - 0.72 * (1.0 - smoothstep(0.005, 0.009, joint))) * (0.82 + 0.18 * smoothstep(0.008, 0.03, joint));
		albedo = mix(albedo, murram, smoothstep(0.55, 0.9, broad) * 0.4);
	} else {
		vec2 st = UV / metres;
		vec3 block = texture(blocks, st).rgb;
		NORMAL_MAP = texture(blocks_normal, st).rgb;
		// Two greys: pale where people stand, dark where the bikes do, and a dark course round the rim.
		float bays = step(1.68, z);
		float wide = -UV2.x;
		float rim = max(max(step(wide - 0.21, abs(x)), step(z, (-2.15) + 0.21)), step(UV2.y, 0.1));
		vec3 grey = mix(vec3(0.60, 0.57, 0.52), vec3(0.27, 0.27, 0.27), max(bays, rim));
		grey = mix(grey, vec3(0.46, 0.20, 0.13), step(abs(z - 1.55), 0.1) * (1.0 - rim));
		albedo = block * grey;
		// Painted bays: a line between each, one across their backs, the yellow line by the road.
		// Paint gone in ragged patches; what is left has clean edges.
		float patchy = noise(here * 4.3) * 0.65 + noise(here * 11.0) * 0.35;
		float worn = smoothstep(0.27, 0.34, patchy) * (0.88 + 0.12 * noise(here * 2.0));
		float along = step(1.72, z) * step(z, 4.0);
		float white = 0.0;
		for (int n = 0; n < 7; n++) {
			white = max(white, band(x, -3.72 + 1.24 * float(n), 0.035) * along);
		}
		white = max(white, band(z, 1.75, 0.035) * step(abs(x), 3.755));
		// The bike in each bay.
		float bay = clamp(floor((x + 3.72) / 1.24), 0.0, 5.0);
		vec2 mark = vec2(x - (-3.1 + 1.24 * bay), z - 4.1) / 0.68 + 0.5;
		if (mark.x > 0.0 && mark.x < 1.0 && mark.y > 0.0 && mark.y < 1.0 && abs(x) < 3.72) {
			white = max(white, textureGrad(atlas, bikemark.xy + mark * bikemark.zw, dFdx(UV) / 0.68 * bikemark.zw,
					dFdy(UV) / 0.68 * bikemark.zw).r);
		}
		float yellow = band(UV2.y, 0.19, 0.055);
		albedo = mix(albedo, vec3(0.78, 0.76, 0.70) * (0.9 + 0.2 * grit), white * worn);
		// The road's line is thinner paint in places, but never broken.
		float kept = 0.82 + 0.18 * worn;
		albedo = mix(albedo, vec3(0.80, 0.52, 0.02) * (0.9 + 0.2 * grit), yellow * kept);
		rough = mix(rough, 0.62, max(white * worn, yellow * kept));
		// Where bikes swing in from the road and stand: rubber, and drips of oil.
		float tyres = 0.0;
		float oil = 0.0;
		for (int n = 0; n < 6; n++) {
			float k = float(n);
			float lane = -3.1 + 1.24 * k + sin(z * (0.5 + 0.11 * k) + k * 2.1) * 0.2 * (z - 2.4)
					+ (z - 2.4) * (fract(k * 0.37) - 0.5) * 0.35;
			tyres = max(tyres, band(x, lane, 0.045) * smoothstep(2.2, 3.4, z) * smoothstep(0.25, 0.8, noise(vec2(k * 7.0, z * 1.6))));
			vec2 drip = vec2(x - (-3.1 + 1.24 * k) + 0.06, (z - 2.55) * 0.7);
			oil = max(oil, smoothstep(0.17, 0.02, length(drip) - 0.07 * noise(here * 13.0)) * step(0.3, hash(vec2(k, 11.0))));
		}
		albedo *= 1.0 - 0.34 * tyres - 0.45 * oil;
		rough = mix(rough, 0.45, oil);
		// Murram walked and ridden in from the sides.
		float near_edge = max(smoothstep(wide - 1.1, wide, abs(x)), smoothstep((-2.15) + 0.8, (-2.15), z));
		near_edge = max(near_edge, smoothstep(0.55, 0.0, UV2.y));
		float dust = smoothstep(0.42, 0.95, broad * 0.6 + fine * 0.4 + near_edge * 0.34) * 0.6;
		albedo = mix(albedo, murram * (0.85 + 0.3 * grit), dust);
		// The drain's iron grate.
		vec2 grate = vec2(x + 4.35, z - 3.75) / 0.42 + 0.5;
		if (grate.x > 0.0 && grate.x < 1.0 && grate.y > 0.0 && grate.y < 1.0) {
			albedo = textureLod(atlas, drain.xy + grate * drain.zw, 1.0).rgb;
			metal = 0.6;
			rough = 0.5;
			NORMAL_MAP = vec3(0.5, 0.5, 1.0);
		}
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.3;
}
"""


static func fill(traffic: Traffic) -> void:
	if traffic.stages.is_empty():
		traffic.stages = places(traffic)
	park(traffic)


## Puts the bikes on the stages there are.
static func park(traffic: Traffic) -> void:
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


## A parked bike on the paving, lying with the ground: pitched so that both tyres stand on
## it, however the ground slopes. at is under the middle of the bike, face the way it looks.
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
	var basis := Basis.looking_at(front - rear)
	# A slope across the bike tips it about the line through its tyres, so that a centre stand has
	# both feet down and neither of a rider's boots hangs or sinks.
	var right := Vector3(-ahead.z, 0.0, ahead.x)
	var across: float = float(height.call(at + right * BOOT_OUT)) - float(height.call(at - right * BOOT_OUT))
	basis = basis.rotated(-basis.z, -atan2(across, BOOT_OUT * 2.0))
	return Transform3D(basis, (front + rear) * 0.5 + Vector3.UP * PAVE_LIFT)


## The stages of a map: {"kind", "paint", "frame" (of the shelter), "road" (half its width), "piece",
## "anchor", "bikes"}. People get off at junctions and where a track leaves the road, so a stage is
## near one of those, two at the most and then on different roads.
static func places(traffic: Traffic) -> Array[Dictionary]:
	var search := Search.new(traffic)
	search.go(traffic)
	return search.found


## Looks through the candidates, the best first. In a town there are thousands, so that it can be done a
## little at a time; how the work is cut up makes no difference to what is found.
class Search extends RefCounted:
	var found: Array[Dictionary] = []
	var _spots: Array
	var _next: int = 0

	func _init(traffic: Traffic) -> void:
		_spots = BodaStages.candidates(traffic)
		_spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])

	## True once everything has been looked at. budget: microseconds, 0 for as long as it takes.
	func go(traffic: Traffic, budget: int = 0) -> bool:
		var started: int = Time.get_ticks_usec()
		while _next < _spots.size() and found.size() < MOST:
			_look(traffic, _spots[_next])
			_next += 1
			if budget > 0 and Time.get_ticks_usec() - started > budget:
				break
		return _next >= _spots.size() or found.size() >= MOST

	func _look(traffic: Traffic, spot: Array) -> void:
		var here: int = 0
		for other: Dictionary in found:
			if other["anchor"] == spot[4]:
				here += 1
				if here >= 2 or other["piece"] == spot[3]:
					return
		# Only now: fitting a floor takes many looks at the ground, and few spots are ever asked for one.
		var fitted: Variant = BodaStages._floor(traffic, spot[1], spot[6])
		if fitted == null:
			return
		var frame: Transform3D = fitted
		for other: Dictionary in found:
			if (other["frame"] as Transform3D).origin.distance_to(frame.origin) < APART:
				return
		if not BodaStages._free(traffic, frame):
			return
		var others: int = found.filter(func(s: Dictionary) -> bool: return s["kind"] != &"hub").size()
		var style: Array = STYLES[others % STYLES.size()]
		# A Hub goes to one big junction, if the whole of its longer plot is as open.
		if others == found.size() and spot[5] >= HUB_JOINS and BodaStages._free(traffic, frame, PLOT_HALF[&"hub"]):
			style = [&"hub", HUB_PAINT]
		if BodaStages.studio_kind != &"":
			style = [BodaStages.studio_kind, HUB_PAINT if BodaStages.studio_kind == &"hub" else style[1]]
		found.append({"frame": frame, "road": spot[2], "piece": spot[3], "anchor": spot[4], "kind": style[0],
				"paint": style[1], "bikes": BodaStages._bikes(traffic, frame, 40 + found.size())})


## Every open spot near enough to where people get off: [score (lower is better), middle, half the
## road's width, the road piece, the place it serves, the roads meeting there, the way it faces].
## Whether it is level and clear of lanes and trails is not yet looked at.
static func candidates(traffic: Traffic) -> Array:
	var net: RoadNet = traffic.net
	# x, z, how far out it still serves; junctions first, so that they claim what is near them.
	var anchors: Array[Vector3] = []
	var joins: PackedInt32Array = []
	for node: int in net.node_positions.size():
		if net.node_degrees[node] > 2:
			anchors.append(Vector3(net.node_positions[node].x, net.node_positions[node].z, REACH))
			joins.append(net.node_degrees[node])
	for lane: RoadNet.Lane in net.lanes:
		for crossing: RoadNet.Crossing in lane.crossings:
			if not anchors.any(func(a: Vector3) -> bool:
					return Vector2(a.x - crossing.at.x, a.y - crossing.at.z).length() < 60.0):
				anchors.append(Vector3(crossing.at.x, crossing.at.z, MOUTH_REACH))
				joins.append(0)
	# Which of them reach into each square, in their order: a big map has hundreds.
	var about: Dictionary = {}
	for a: int in anchors.size():
		var low := Vector2i(((Vector2(anchors[a].x, anchors[a].y) - Vector2.ONE * anchors[a].z) / REACH).floor())
		var high := Vector2i(((Vector2(anchors[a].x, anchors[a].y) + Vector2.ONE * anchors[a].z) / REACH).floor())
		for x: int in range(low.x, high.x + 1):
			for y: int in range(low.y, high.y + 1):
				(about.get_or_add(Vector2i(x, y), []) as Array).append(a)
	var spots: Array = []
	for n: int in net.pieces.size():
		var piece: Dictionary = net.pieces[n]
		var line: PackedVector2Array = RoadMarkings._even(piece["points"], 1.0)
		var half: float = RoadNet.half_of(piece, HALF_ROAD.get(piece["kind"], 3.0))
		for i: int in range(4, line.size() - 4, 3):
			var serves: int = -1
			var away: float = 0.0
			for a: int in about.get(Vector2i((line[i] / REACH).floor()), []):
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
				if absf(centre.x) > traffic.edge or absf(centre.y) > maxf(traffic.edge, traffic.edge_south):
					continue
				var bush: float = _bush_about(traffic, centre, -out)
				if bush > BUSH_MOST:
					continue
				spots.append([bush + away * 0.002, centre, half, n, serves, joins[serves], -out])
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


## The shelter's floor, fitted to the ground and facing `ahead`, or null where the ground is not flat.
static func _floor(traffic: Traffic, centre: Vector2, ahead: Vector2) -> Variant:
	var across := Vector2(-ahead.y, ahead.x)
	# Five looks are enough to turn most places down: no floor that passes below can fail here.
	var level: float = _height_of(traffic, centre)
	for arm: Vector2 in [across * 3.75, ahead * 1.6]:
		var one: float = _height_of(traffic, centre + arm)
		var other: float = _height_of(traffic, centre - arm)
		if absf(one + other - level * 2.0) > LEVEL * 4.0 + 0.001 or absf(one - other) > TILT * arm.length() * 2.0 + LEVEL * 2.0 + 0.001:
			return null
	var samples: Array[Vector3] = [] # across, ahead, height
	var sum := Vector3.ZERO
	for x: float in [-3.75, -2.5, -1.25, 0.0, 1.25, 2.5, 3.75]:
		for z: float in [-1.6, -0.8, 0.0, 0.8, 1.6]:
			var p: Vector2 = centre + across * x + ahead * z
			var y: float = _height_of(traffic, p)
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
	if tilt.length() > TILT:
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


static func _height_of(traffic: Traffic, at: Vector2) -> float:
	return float(traffic._height.call(Vector3(at.x, 0.0, at.y)))


## Whether the whole plot, from behind the shelter to the tarmac, is clear of lanes, trails and
## crossings, and no step from the road.
static func _free(traffic: Traffic, frame: Transform3D, half: float = PAVE_HALF) -> bool:
	var across: Array[float] = [-4.4, -2.9, -1.45, 0.0, 1.45, 2.9, 4.4, -half - 0.1, half + 0.1]
	if half > PAVE_HALF:
		across.append_array([-5.85, 5.85])
	# Only the trail points that any part of the plot could be too near to.
	var middle: Vector3 = frame.origin
	var beside: PackedVector2Array = []
	for trail: PackedVector3Array in traffic.trails:
		for q: Vector3 in trail:
			if absf(q.x - middle.x) < 20.0 and absf(q.z - middle.z) < 20.0:
				beside.append(Vector2(q.x, q.z))
	for x: float in across:
		for z: float in [-2.2, -0.4, 1.0, 2.4, 3.6, SETBACK - 0.2]:
			var p: Vector3 = frame * Vector3(x, 0.0, z)
			var ground: float = float(traffic._height.call(p))
			if absf(ground - p.y) > PLOT_LEVEL:
				return false
			p.y = ground
			if not traffic.net.near(p, CLEAR).is_empty():
				return false
			for q: Vector2 in beside:
				if q.distance_squared_to(Vector2(p.x, p.z)) < TRAIL_CLEAR * TRAIL_CLEAR:
					return false
	var at: Vector3 = frame.origin
	for lane: RoadNet.Lane in traffic.net.lanes:
		for crossing: RoadNet.Crossing in lane.crossings:
			if Vector2(crossing.at.x - at.x, crossing.at.z - at.z).length() < 16.0:
				return false
	return true


## Two to six of them in the painted bays, nose to the road, none quite in line.
static func _bikes(traffic: Traffic, frame: Transform3D, seed_value: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var places_: Array[float] = [-3.1, -1.86, -0.62, 0.62, 1.86, 3.1]
	var wanted: int = rng.randi_range(2, 6)
	var bikes: Array[Dictionary] = []
	for n: int in wanted:
		var x: float = places_.pop_at(rng.randi_range(0, places_.size() - 1))
		var at: Vector3 = frame * Vector3(x + rng.randf_range(-0.08, 0.08), 0.0, rng.randf_range(2.68, 2.85))
		at.y = float(traffic._height.call(at))
		var ahead := Vector3(frame.basis.z.x, 0.0, frame.basis.z.z).normalized()
		# The first always has its rider on it; one in three of the rest has stepped away.
		bikes.append({"at": at, "face": ahead.rotated(Vector3.UP, rng.randf_range(-0.12, 0.12)),
				"stage": 2 if n > 0 and rng.randf() < 0.33 else 1,
				"colour": rng.randi_range(0, BodaMeshes.VARIANTS - 1)})
	return bikes


## Circles (x, z, radius) over every plot, inside which nothing may grow.
static func clearings(traffic: Traffic) -> PackedVector3Array:
	var found := PackedVector3Array()
	for stage: Dictionary in traffic.stages:
		var frame: Transform3D = stage["frame"]
		var half: float = PLOT_HALF[stage["kind"]] - 0.2
		for x: float in [-half, -half * 0.5, 0.0, half * 0.5, half]:
			for z: float in [-1.9, 0.8, 3.5]:
				var p: Vector3 = frame * Vector3(x, 0.0, z)
				found.append(Vector3(p.x, p.z, 2.8))
	return found


## The block paving of every stage, from behind the shelter to the edge of the tarmac, lying on the
## ground, with kerb stones round the back and ends and grass coming up beyond them.
static func paving(traffic: Traffic) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = "StagePaving"
	if traffic.stages.is_empty():
		return mesh
	var tool_ := SurfaceTool.new()
	tool_.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n: int in traffic.stages.size():
		_pave(tool_, traffic, traffic.stages[n], 90 + n)
	var shader := Shader.new()
	shader.code = PAVING
	var material := ShaderMaterial.new()
	material.shader = shader
	var made: Dictionary = BodaStage.info()
	for map: Array in [["blocks", "paving_colour"], ["blocks_normal", "paving_normal"], ["atlas", "atlas_colour"]]:
		material.set_shader_parameter(map[0], load(BodaStage.DIR.path_join("%s.png" % map[1])))
	material.set_shader_parameter(&"metres", float(made["paving_metres"]))
	for rect: String in ["bikemark", "drain"]:
		var r: Array = made[rect]
		material.set_shader_parameter(rect, Vector4(r[0], r[1], r[2], r[3]))
	tool_.generate_tangents()
	mesh.mesh = tool_.commit()
	mesh.mesh.surface_set_material(0, material)
	return mesh


## Where the tarmac begins, straight ahead of the point x along the stage.
static func road_edge(traffic: Traffic, stage: Dictionary, line: PackedVector2Array, x: float) -> float:
	var frame: Transform3D = stage["frame"]
	var half: float = stage["road"]
	var low: float = 3.0
	var high: float = 6.5
	for n: int in 20:
		var z: float = (low + high) * 0.5
		var p: Vector3 = frame * Vector3(x, 0.0, z)
		var here := Vector2(p.x, p.z)
		var away: float = INF
		for i: int in line.size() - 1:
			away = minf(away, here.distance_to(Geometry2D.get_closest_point_to_segment(here, line[i], line[i + 1])))
		if away > half:
			low = z
		else:
			high = z
	return (low + high) * 0.5


## A point of the plot laid on the ground, `lift` above it.
static func _ground(traffic: Traffic, frame: Transform3D, x: float, z: float, lift: float) -> Vector3:
	var p: Vector3 = frame * Vector3(x, 0.0, z)
	p.y = float(traffic._height.call(p)) + lift
	return p


static func _corner(tool_: SurfaceTool, at: Vector3, uv: Vector2, kind: float, to_road: float,
		normal: Vector3 = Vector3.UP) -> void:
	tool_.set_normal(normal)
	tool_.set_uv(uv)
	tool_.set_uv2(Vector2(kind, to_road))
	tool_.add_vertex(at)


## A quad of four corners (0 1 over 2 3), turned so that its lit side faces `facing`.
static func _quad(tool_: SurfaceTool, at: Array, uv: Array, kind: float, to_road: Array, facing: Vector3) -> void:
	var out: Vector3 = (at[2] - at[0]).cross(at[1] - at[0]).normalized()
	var order: Array = [0, 1, 3, 0, 3, 2]
	if out.dot(facing) < 0.0:
		out = -out
		order = [1, 0, 2, 1, 2, 3]
	for i: int in order:
		_corner(tool_, at[i], uv[i], kind, to_road[i], out)


static func _pave(tool_: SurfaceTool, traffic: Traffic, stage: Dictionary, seed_value: int) -> void:
	var frame: Transform3D = stage["frame"]
	var half: float = PLOT_HALF[stage["kind"]]
	var line: PackedVector2Array = RoadMarkings._even(traffic.net.pieces[stage["piece"]]["points"], 1.0)
	var near := PackedVector2Array()
	for p: Vector2 in line:
		if p.distance_to(Vector2(frame.origin.x, frame.origin.z)) < 18.0:
			near.append(p)
	var columns: Array[float] = []
	var edges: PackedFloat32Array = []
	var across: int = int(ceil(half * 2.0 / CELL))
	for c: int in across + 1:
		columns.append(-half + half * 2.0 * c / across)
		edges.append(road_edge(traffic, stage, near, columns[c]))
	var rows: int = int(ceil((SETBACK - PAVE_BACK) / CELL))
	for c: int in across:
		for r: int in rows:
			var at: Array = []
			var uv: Array = []
			var to_road: Array = []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var x: float = columns[c + corner.x]
				# The last row is a fixed width, so that the line along the road has neither steps nor kinks.
				var last: float = edges[c + corner.x] - EDGE_ROW
				var z: float = edges[c + corner.x] if r + corner.y == rows else lerpf(PAVE_BACK, last,
						float(r + corner.y) / (rows - 1))
				at.append(_ground(traffic, frame, x, z, PAVE_LIFT))
				uv.append(Vector2(x, z))
				to_road.append(edges[c + corner.x] - z)
			_quad(tool_, at, uv, -half, to_road, Vector3.UP)
	# Kerb stones along the back and both ends, their top edges rounded; a face going down hides any
	# fall of the land. Where two runs meet each is carried out to the corner, so that none stands open.
	var runs: Array = [[Vector2(-half, PAVE_BACK), Vector2(half, PAVE_BACK), Vector2(0.0, -1.0), true, true],
			[Vector2(-half, edges[0] - 0.35), Vector2(-half, PAVE_BACK), Vector2(-1.0, 0.0), false, true],
			[Vector2(half, PAVE_BACK), Vector2(half, edges[across] - 0.35), Vector2(1.0, 0.0), true, false]]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for run: Array in runs:
		var from: Vector2 = run[0]
		var to: Vector2 = run[1]
		var out: Vector2 = run[2]
		var length: float = from.distance_to(to)
		var steps: int = int(ceil(length / CELL))
		for s: int in steps:
			var a: Vector2 = from.lerp(to, float(s) / steps)
			var b: Vector2 = from.lerp(to, float(s + 1) / steps)
			var u := Vector2(length * s / steps, length * (s + 1) / steps)
			# Inner foot, the rounded inner edge, the top, the rounded outer edge and the face going down.
			var section: Array = [[0.0, PAVE_LIFT], [0.004, KERB - 0.016], [0.014, KERB - 0.004], [0.03, KERB],
					[0.105, KERB], [0.125, KERB - 0.006], [0.14, KERB - 0.022], [0.145, -0.2]]
			var outward: Vector3 = frame.basis.x * out.x + frame.basis.z * out.y
			var facing: Array[Vector3] = [Vector3.UP - outward, Vector3.UP - outward, Vector3.UP - outward * 0.3, Vector3.UP,
					Vector3.UP + outward * 0.3, Vector3.UP + outward, outward]
			var along_run: Vector2 = (to - from).normalized()
			for k: int in section.size() - 1:
				var p0: Array = section[k]
				var p1: Array = section[k + 1]
				# At a corner each point goes on along the run as far as it stands out from the paving.
				var back0: Vector2 = -along_run * (float(p0[0]) if s == 0 and run[3] else 0.0)
				var back1: Vector2 = -along_run * (float(p1[0]) if s == 0 and run[3] else 0.0)
				var on0: Vector2 = along_run * (float(p0[0]) if s == steps - 1 and run[4] else 0.0)
				var on1: Vector2 = along_run * (float(p1[0]) if s == steps - 1 and run[4] else 0.0)
				var q: Array[Vector2] = [a + out * float(p0[0]) + back0, b + out * float(p0[0]) + on0,
						a + out * float(p1[0]) + back1, b + out * float(p1[0]) + on1]
				_quad(tool_, [_ground(traffic, frame, q[0].x, q[0].y, p0[1]), _ground(traffic, frame, q[1].x, q[1].y, p0[1]),
						_ground(traffic, frame, q[2].x, q[2].y, p1[1]), _ground(traffic, frame, q[3].x, q[3].y, p1[1])],
						[Vector2(u.x, k * 0.1), Vector2(u.y, k * 0.1), Vector2(u.x, k * 0.1 + 0.1), Vector2(u.y, k * 0.1 + 0.1)],
						1.0, [9.0, 9.0, 9.0, 9.0], facing[k])
		# Tufts of grass against the outer face.
		for t: int in int(length * 5.0):
			var along: Vector2 = from.lerp(to, rng.randf()) + out * rng.randf_range(0.14, 0.34)
			var tall: float = rng.randf_range(0.07, 0.2)
			for blade: int in 6:
				var turn: float = rng.randf() * TAU
				var lean := Vector2(cos(turn), sin(turn))
				var foot: Vector2 = along + lean * rng.randf_range(0.0, 0.05)
				var wide := Vector2(-lean.y, lean.x) * 0.007
				var tip: Vector2 = foot + lean * tall * rng.randf_range(0.2, 0.8)
				var high: float = tall * rng.randf_range(0.6, 1.2)
				_corner(tool_, _ground(traffic, frame, foot.x - wide.x, foot.y - wide.y, 0.0), Vector2(turn, 0.0), 2.0, 9.0)
				_corner(tool_, _ground(traffic, frame, foot.x + wide.x, foot.y + wide.y, 0.0), Vector2(turn, 0.0), 2.0, 9.0)
				_corner(tool_, _ground(traffic, frame, tip.x, tip.y, high), Vector2(turn, 1.0), 2.0, 9.0)
