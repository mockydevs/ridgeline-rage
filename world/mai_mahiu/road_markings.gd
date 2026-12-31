class_name RoadMarkings
extends RefCounted
## Paint and wear on the tarmac, as Kenyan highways carry it: a broken white middle line on open
## road, an unbroken yellow one in bends and over blind crests, yellow edge lines, dark wheel
## tracks in each lane and dust creeping in from the shoulders. Gravel and murram get nothing: their
## wheel tracks are painted by the terrain.
##
## Thin ribbons a centimetre over the ground, not terrain paint: a shader on the terrain would have
## needed a map of the whole square to know where the middle line is (64 MB), while the ribbons are
## a few thousand triangles, drawn only near by. They follow RoadNet's smoothed middle, so traffic
## and paint agree.

const BEND_RADIUS: float = 180.0 ## m: tighter than this, no overtaking
const SIGHT_NEEDED: float = 130.0 ## m of road that must be seen to overtake
const SIGHT_MOST: float = 200.0
const EYE: float = 1.1 ## m: a driver's eye, and the roof of what comes the other way
const HIDING: float = 9.0 ## m a line of sight may stray from the road before cut and bush hide it
const SAMPLE: float = 4.0 ## m between the points a road is judged at
const LEAD: float = 24.0 ## m the unbroken line starts before the reason for it and runs on after
const SHORTEST_GAP: float = 40.0 ## m: a shorter opening between two unbroken stretches is closed
const STEP: float = 2.0 ## m between cross sections, halved where the ground asks for it
const HALF_WIDTH: float = 4.6 ## m of tarmac either side of the middle
const ACROSS: int = 8 ## quads across
const LIFT: float = 0.012 ## m over the ground
const CLOSE: float = 0.02 ## m of ground allowed to stand off a piece before it is quartered
const FINEST: int = 3 ## quarterings at most
const CHUNK: float = 160.0 ## m of road to one mesh
const SEEN_TO: float = 650.0 ## m
const LINE_IN: float = 0.4 ## m that an edge line lies within the tarmac of another main road before it is left out
const DUST_OUT: float = 1.7 ## m beyond that tarmac within which no dust gathers: the strip between two carriageways
const CELL: float = 16.0
const MOUTH: float = 9.0 ## m either side of a side road's middle where the edge line is broken

const SHADER: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float new_paint = 0.0; // 1: white along the edges and orange dashes, as on the new highways of the north

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Towards the eye along its own line of sight: nothing moves on screen, and the ribbon wins over
	// the ground even where a far level of the terrain stands a little proud of it.
	VERTEX += inverse(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - world) * 0.0025;
}

float band(float x, float at, float half_width, float soft) {
	return 1.0 - smoothstep(half_width - soft, half_width + soft, abs(x - at));
}

void fragment() {
	// UV is metres: across from the middle (right positive) and along the road.
	float x = UV.x;
	float s = UV.y;
	float soft = max(fwidth(x), 0.004);
	float broad = texture(grain, world.xz * 0.013).r;
	float patch_ = texture(grain, world.xz * 0.11).r;
	float speck = texture(grain, world.xz * 0.9).r;
	// Paint wears off in scabs, far more in some stretches than in others.
	float worn = smoothstep(0.30, 0.62, patch_ * 0.6 + speck * 0.4 + (broad - 0.5) * 0.9);
	float paint = mix(mix(0.25, 0.8, new_paint), 1.0, worn);
	vec3 colour = vec3(0.0);
	float alpha = 0.0;

	float solid = COLOR.r; // 1: no overtaking
	float white_paint = 0.0;
	float yellow_paint = 0.0;
	if (COLOR.b > 0.5) {
		// A stop or give-way bar across a side road.
		white_paint = 1.0;
	} else {
		float lanes = step(0.5, COLOR.a);
		// What another main road takes away here: the dust left and right, the edge lines, the middle.
		int gone = int(round(COLOR.b * 64.0));
		float dust_here = float((gone & (x < 0.0 ? 1 : 2)) == 0);
		float edge_here = float((gone & (x < 0.0 ? 4 : 8)) == 0);
		float middle_here = float((gone & 16) == 0);
		float middle = band(x, 0.0, 0.065, soft) * lanes * middle_here;
		float dash = step(fract(s / 9.0), 1.0 / 3.0);
		yellow_paint = middle * solid;
		white_paint = middle * (1.0 - solid) * dash * (1.0 - new_paint);
		yellow_paint = max(yellow_paint, middle * dash * new_paint);
		// Edge lines, broken across the mouth of a side road. COLOR.g: 0 left mouth, 1 right.
		float left_open = 1.0 - step(0.25, COLOR.g);
		float right_open = step(0.75, COLOR.g);
		float ticks = step(fract(s / 2.0), 0.5);
		float edge = band(x, -3.85, 0.06, soft) * mix(1.0, ticks, left_open)
				+ band(x, 3.85, 0.06, soft) * mix(1.0, ticks, right_open);
		edge *= edge_here;
		yellow_paint = max(yellow_paint, edge * lanes * (1.0 - new_paint));
		white_paint = max(white_paint, edge * lanes * new_paint);
		// Tyres polish and darken two tracks in each lane, with a drip of oil between them.
		float from_lane = abs(abs(x) - 2.2);
		float track = band(from_lane, 0.78, 0.30, 0.22) * (0.2 + 0.14 * broad);
		float oil = band(from_lane, 0.0, 0.22, 0.3) * 0.16 * smoothstep(0.35, 0.7, broad);
		alpha = (track + oil) * lanes;
		colour = vec3(0.010, 0.009, 0.008);
		// Dust and grit blown and dragged in over the broken edge.
		float dusty = smoothstep(3.55, 4.55, abs(x) + (patch_ - 0.5) * 1.3 + (speck - 0.5) * 0.7) * dust_here;
		float fade = 1.0 - smoothstep(4.35, 4.6, abs(x));
		float dust = dusty * fade * 0.8 * lanes;
		colour = mix(colour, vec3(0.30, 0.185, 0.105) * (0.8 + 0.5 * speck), dust / max(dust + alpha, 0.001));
		alpha = max(alpha, dust);
		paint *= 1.0 - 0.7 * dusty;
	}
	float white = white_paint * paint;
	float yellow = yellow_paint * paint;
	colour = mix(colour, vec3(0.62, 0.61, 0.56), white);
	colour = mix(colour, mix(vec3(0.72, 0.43, 0.015), vec3(0.74, 0.29, 0.02), new_paint), yellow);
	alpha = max(alpha, max(white, yellow) * 0.93);
	if (alpha < 0.01) {
		discard;
	}
	ALBEDO = colour;
	ALPHA = alpha;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}
"""


## Where a road may be overtaken on. points: the smoothed middle; height: Callable(Vector3) -> float.
## Returns {at: metres along of each sample, solid: PackedByteArray, 1 where the line is unbroken}.
static func analyse(points: PackedVector2Array, height: Callable) -> Dictionary:
	var line: PackedVector2Array = _even(points, SAMPLE)
	var count: int = line.size()
	var at := PackedFloat32Array()
	var ground := PackedFloat32Array()
	var total: float = 0.0
	for i: int in count:
		if i > 0:
			total += line[i].distance_to(line[i - 1])
		at.append(total)
		ground.append(float(height.call(Vector3(line[i].x, 0.0, line[i].y))))
	var solid := PackedByteArray()
	solid.resize(count)
	for i: int in count:
		var reach: int = mini(3, mini(i, count - 1 - i))
		if reach > 0 and RoadNet._circle(line[i - reach], line[i], line[i + reach]) < BEND_RADIUS:
			solid[i] = 1
	for way: int in [1, -1]:
		for i: int in count:
			if solid[i] == 1:
				continue
			var j: int = i + way * 4
			while j >= 0 and j < count and absf(at[j] - at[i]) <= SIGHT_NEEDED:
				if not _sees(line, ground, height, i, j):
					solid[i] = 1
					break
				j += way * 3
			# And the last stretch up to what is needed.
			var far: int = i + way * ceili(SIGHT_NEEDED / SAMPLE)
			if solid[i] == 0 and far >= 0 and far < count and not _sees(line, ground, height, i, far):
				solid[i] = 1
	# Start early, end late, and leave no opening too short to use.
	var lead: int = roundi(LEAD / SAMPLE)
	var wide: PackedByteArray = solid.duplicate()
	for i: int in count:
		if solid[i] == 1:
			for j: int in range(maxi(i - lead, 0), mini(i + lead + 1, count)):
				wide[j] = 1
	var last: int = -1
	for i: int in count:
		if wide[i] == 0:
			continue
		if last >= 0 and at[i] - at[last] < SHORTEST_GAP:
			for j: int in range(last + 1, i):
				wide[j] = 1
		last = i
	return {"at": at, "solid": wide}


static func _sees(line: PackedVector2Array, ground: PackedFloat32Array, height: Callable, i: int, j: int) -> bool:
	var a: Vector2 = line[i]
	var b: Vector2 = line[j]
	for k: int in range(mini(i, j) + 2, maxi(i, j) - 1, 2):
		var on: Vector2 = Geometry2D.get_closest_point_to_segment(line[k], a, b)
		if on.distance_to(line[k]) > HIDING:
			return false
		var f: float = a.distance_to(on) / maxf(a.distance_to(b), 0.01)
		var eye: float = lerpf(ground[i], ground[j], f) + EYE
		# The road itself over a crest, or the cut bank on the inside of a bend.
		if ground[k] > eye or float(height.call(Vector3(on.x, 0.0, on.y))) > eye:
			return false
	return true


static func _even(points: PackedVector2Array, step: float) -> PackedVector2Array:
	var total: float = RoadNet._length(points)
	var count: int = maxi(ceili(total / step), 1)
	var result := PackedVector2Array()
	var at: int = 0
	var done: float = 0.0
	for i: int in count + 1:
		var s: float = total * i / count
		while at < points.size() - 2 and done + points[at].distance_to(points[at + 1]) < s:
			done += points[at].distance_to(points[at + 1])
			at += 1
		var span: float = maxf(points[at].distance_to(points[at + 1]), 0.001)
		result.append(points[at].lerp(points[at + 1], clampf((s - done) / span, 0.0, 1.0)))
	return result


## Every highway of the list judged: number in the list -> what analyse() found, with its line.
static func judge(roads: Array, height: Callable) -> Dictionary:
	var numbers: Array = range(roads.size()).filter(func(n: int) -> bool: return roads[n]["kind"] == "trunk")
	var work: Array[Callable] = []
	for n: int in numbers:
		work.append(func() -> Dictionary:
			var line: PackedVector2Array = RoadNet.centre_line(roads[n]["points"])
			var found: Dictionary = analyse(line, height)
			found["line"] = line
			if roads[n].get("one", false): # nobody comes the other way
				var free := PackedByteArray()
				free.resize((found["solid"] as PackedByteArray).size())
				found["solid"] = free
			return found)
	var made: Array = Workers.reckoned(work)
	var result: Dictionary = {}
	for i: int in numbers.size():
		result[numbers[i]] = made[i]
	return result


## The meshes of everything painted, under one node. roads: the map's list; height as above.
static func build(roads: Array, height: Callable) -> Node3D:
	var net := RoadNet.new()
	net.build(roads, height)
	return show_paint(gather(roads, height, net, judge(roads, height)))


## All the paint, as [name, Strips]: can be done on another core. net and judged: made of the same roads.
static func gather(roads: Array, height: Callable, net: RoadNet, judged: Dictionary) -> Array:
	var mouths: Array[Dictionary] = _mouths(net)
	var main_roads: Dictionary = _main_roads(roads, judged)
	var work: Array[Callable] = []
	var n: int = 0
	for road: int in judged:
		if WideRoad.is_wide(roads[road]):
			for side: float in [-1.0, 1.0]:
				work.append(_apart.bind(func(paint: Array) -> void:
					WideRoad.gather(paint, str(n), roads[road], judged[road]["line"], _beside(mouths, judged[road]["line"]), height, side)))
		else:
			work.append(_apart.bind(func(paint: Array) -> void:
				_ribbon(paint, "Road%d" % n, judged[road]["line"], judged[road], _beside(mouths, judged[road]["line"]), height, main_roads, road)))
		n += 1
	work.append(_apart.bind(func(paint: Array) -> void: _bars(paint, mouths, height)))
	var all: Array = []
	for some: Array in Workers.reckoned(work):
		all.append_array(some)
	return all


## The middles of the main roads by squares of the map: cell -> Array of [from, to, road, first or last of it].
static func _main_roads(roads: Array, judged: Dictionary) -> Dictionary:
	var cells: Dictionary = {}
	for road: int in judged:
		if WideRoad.is_wide(roads[road]):
			continue
		var line: PackedVector2Array = _even(judged[road]["line"], SAMPLE)
		for i: int in line.size() - 1:
			var box := Rect2(line[i], Vector2.ZERO).expand(line[i + 1]).grow(HALF_WIDTH + DUST_OUT)
			var piece: Array = [line[i], line[i + 1], road, i == 0, i == line.size() - 2]
			for z: int in range(floori(box.position.y / CELL), floori(box.end.y / CELL) + 1):
				for x: int in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
					cells.get_or_add(Vector2i(x, z), []).append(piece)
	return cells


## How far it is from the middle of the nearest main road but this one. Where that one only ends beside the place, it is
## the same way going on, and does not count.
static func _to_another(main_roads: Dictionary, road: int, at: Vector2) -> float:
	var least: float = INF
	for piece: Array in main_roads.get(Vector2i((at / CELL).floor()), []):
		if piece[2] == road:
			continue
		var from: Vector2 = piece[0]
		var way: Vector2 = (piece[1] as Vector2) - from
		var t: float = (at - from).dot(way) / maxf(way.length_squared(), 0.0001)
		if piece[3] and t < 0.0 or piece[4] and t > 1.0:
			continue
		least = minf(least, at.distance_to(from + way * clampf(t, 0.0, 1.0)))
	return least


## What is not painted here for another main road, for the shader: 1 and 2 the dust on the left and right, 4 and 8 the
## edge lines, 16 the middle.
static func _gone(section: Array, main_roads: Dictionary, road: int) -> int:
	var gone: int = 0
	var middle: Vector2 = section[0]
	var right: Vector2 = section[1]
	for side: int in 2:
		var out: Vector2 = right * (1.0 if side == 1 else -1.0)
		if _to_another(main_roads, road, middle + out * HALF_WIDTH) < HALF_WIDTH + DUST_OUT:
			gone |= 1 << side
		if _to_another(main_roads, road, middle + out * 3.85) < HALF_WIDTH - LINE_IN:
			gone |= 4 << side
	if _to_another(main_roads, road, middle) < HALF_WIDTH - LINE_IN:
		gone |= 16
	return gone


static func _apart(fill: Callable) -> Array:
	var paint: Array = []
	fill.call(paint)
	return paint


## Those of the side roads that come in somewhere near a line.
static func _beside(mouths: Array[Dictionary], line: PackedVector2Array) -> Array[Dictionary]:
	var box := Rect2(line[0], Vector2.ZERO)
	for at: Vector2 in line:
		box = box.expand(at)
	box = box.grow(MOUTH + 1.0)
	return mouths.filter(func(mouth: Dictionary) -> bool: return box.has_point(mouth["at"]))


## What was gathered, to be seen.
static func show_paint(paint: Array, fresh: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "RoadMarkings"
	var material := _material(SHADER)
	material.set_shader_parameter(&"new_paint", 1.0 if fresh else 0.0)
	var wide: ShaderMaterial = null
	for one: Array in paint:
		var is_wide: bool = String(one[0]).begins_with("Wide")
		if is_wide and wide == null:
			wide = _material(WideRoad.PAINT)
		(one[1] as Strips).add_to(root, one[0], wide if is_wide else material)
	return root


static func _material(code: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = code
	material.shader = shader
	# Before the dust and the other see-through things.
	material.render_priority = -2
	var noise := FastNoiseLite.new()
	noise.seed = 21
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	material.set_shader_parameter(&"grain", texture)
	return material


## Where side roads meet the highway: {at, way (unit, from the junction out along the side road),
## kind, points}.
static func _mouths(net: RoadNet) -> Array[Dictionary]:
	var trunk_nodes: Dictionary = {} # node -> half the width of the highway
	for piece: Dictionary in net.pieces:
		if piece["kind"] == &"trunk":
			for node: int in piece["ends"]:
				if net.node_degrees[node] > 2:
					trunk_nodes[node] = RoadNet.half_of(piece, HALF_WIDTH)
	var result: Array[Dictionary] = []
	for piece: Dictionary in net.pieces:
		if piece["kind"] == &"trunk":
			continue
		for end: int in 2:
			var node: int = piece["ends"][end]
			if not trunk_nodes.has(node):
				continue
			var points: PackedVector2Array = (piece["points"] as PackedVector2Array).duplicate()
			if end == 1:
				points.reverse()
			var out: PackedVector2Array = _even(points, 1.0)
			var at: Vector3 = net.node_positions[node]
			var far: Vector2 = out[mini(12, out.size() - 1)]
			result.append({"at": Vector2(at.x, at.z), "way": (far - out[0]).normalized(), "kind": piece["kind"],
					"points": out, "half": trunk_nodes[node]})
	return result


static func _ribbon(paint: Array, label: String, line: PackedVector2Array, judged: Dictionary,
		mouths: Array[Dictionary], height: Callable, main_roads: Dictionary = {}, road: int = -1) -> void:
	var even: PackedVector2Array = _even(line, STEP)
	var at: PackedFloat32Array = judged["at"]
	var solid: PackedByteArray = judged["solid"]
	var sections: Array = [] # [middle, right, s]
	var s: float = 0.0
	for i: int in even.size():
		if i > 0:
			s += even[i].distance_to(even[i - 1])
		var d: Vector2 = (even[mini(i + 1, even.size() - 1)] - even[maxi(i - 1, 0)]).normalized()
		# -Z is north: right of (dx, dz) is (-dz, dx).
		sections.append([even[i], Vector2(-d.y, d.x), s])

	var strips := Strips.new()
	var begun: float = 0.0
	var part: int = 0
	var previous: Array = []
	for n: int in sections.size():
		var section: Array = sections[n]
		var here: float = section[2]
		var index: int = clampi(at.bsearch(here), 0, at.size() - 1)
		# Read by the shader: unbroken or not, which edge line is open, not a bar but what is left out, lane paint.
		var colour := Color(solid[index], _open_side(section, mouths), _gone(section, main_roads, road) / 64.0, 1.0)
		var row: Array[Vector3] = []
		for k: int in ACROSS + 1:
			var across: float = lerpf(-HALF_WIDTH, HALF_WIDTH, float(k) / ACROSS)
			row.append(_on_ground((section[0] as Vector2) + (section[1] as Vector2) * across, height))
		if not previous.is_empty():
			var before: Array[Vector3] = previous[0]
			for k: int in ACROSS:
				var u0: float = lerpf(-HALF_WIDTH, HALF_WIDTH, float(k) / ACROSS)
				var u1: float = lerpf(-HALF_WIDTH, HALF_WIDTH, float(k + 1) / ACROSS)
				strips.quad([before[k], before[k + 1], row[k], row[k + 1]],
						[Vector2(u0, previous[1]), Vector2(u1, previous[1]), Vector2(u0, here), Vector2(u1, here)],
						colour, height)
		previous = [row, here]
		if here - begun >= CHUNK or n == sections.size() - 1:
			paint.append(["%s_%d" % [label, part], strips])
			strips = Strips.new()
			begun = here
			part += 1


## 0: the edge line on the left is open here, 1: on the right, 0.5: neither.
static func _open_side(section: Array, mouths: Array[Dictionary]) -> float:
	var middle: Vector2 = section[0]
	for mouth: Dictionary in mouths:
		if middle.distance_to(mouth["at"]) < MOUTH:
			return 1.0 if (mouth["way"] as Vector2).dot(section[1]) > 0.0 else 0.0
	return 0.5


static func _on_ground(p: Vector2, height: Callable) -> Vector3:
	var at := Vector3(p.x, 0.0, p.y)
	at.y = float(height.call(at)) + LIFT
	return at


## Triangles of paint being gathered, quartered wherever the ground bends away under a piece.
class Strips extends RefCounted:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	## Corners on the ground: near left, near right, far left, far right; near and far along the way.
	func quad(at: Array[Vector3], uv: Array, colour: Color, height: Callable, depth: int = 0) -> void:
		var a: Vector3 = at[0]
		var b: Vector3 = at[1]
		var c: Vector3 = at[2]
		var d: Vector3 = at[3]
		if depth < FINEST:
			# Where the halves of the piece stand off the ground: its four sides and both diagonals.
			var ab: Vector3 = (a + b) * 0.5
			var cd: Vector3 = (c + d) * 0.5
			var ac: Vector3 = (a + c) * 0.5
			var bd: Vector3 = (b + d) * 0.5
			var ad: Vector3 = (a + d) * 0.5
			var bc: Vector3 = (b + c) * 0.5
			var off: bool = false
			for p: Vector3 in [bc, ac, bd, ad, ab, cd]:
				if absf(p.y - LIFT - float(height.call(p))) > CLOSE:
					off = true
					break
			if off:
				ab.y = float(height.call(ab)) + LIFT
				cd.y = float(height.call(cd)) + LIFT
				ac.y = float(height.call(ac)) + LIFT
				bd.y = float(height.call(bd)) + LIFT
				bc.y = float(height.call(bc)) + LIFT
				var u_ab: Vector2 = (uv[0] as Vector2).lerp(uv[1], 0.5)
				var u_cd: Vector2 = (uv[2] as Vector2).lerp(uv[3], 0.5)
				var u_ac: Vector2 = (uv[0] as Vector2).lerp(uv[2], 0.5)
				var u_bd: Vector2 = (uv[1] as Vector2).lerp(uv[3], 0.5)
				var u_mid: Vector2 = u_ac.lerp(u_bd, 0.5)
				quad([a, ab, ac, bc], [uv[0], u_ab, u_ac, u_mid], colour, height, depth + 1)
				quad([ab, b, bc, bd], [u_ab, uv[1], u_mid, u_bd], colour, height, depth + 1)
				quad([ac, bc, c, cd], [u_ac, u_mid, uv[2], u_cd], colour, height, depth + 1)
				quad([bc, bd, cd, d], [u_mid, u_bd, u_cd, uv[3]], colour, height, depth + 1)
				return
		var first: int = points.size()
		points.append_array([a, b, c, d])
		uvs.append_array([uv[0], uv[1], uv[2], uv[3]])
		colours.append_array([colour, colour, colour, colour])
		# Clockwise seen from above is Godot's front, whichever way round the corners came.
		var turned: bool = (c - a).cross(b - a).y > 0.0
		for k: int in ([0, 1, 2, 2, 1, 3] if turned else [0, 2, 1, 2, 3, 1]):
			indices.append(first + k)

	func add_to(root: Node3D, label: String, material: Material) -> void:
		if indices.is_empty():
			return
		var normals := PackedVector3Array()
		normals.resize(points.size())
		normals.fill(Vector3.UP)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.name = label
		node.mesh = mesh
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = SEEN_TO
		root.add_child(node)


## Stop lines where a tarmac road waits for the highway, give-way ticks where a gravel one does, and
## the start of a middle line on the tarmac side road. Traffic keeps left: the lane coming up to the
## junction is on the left of somebody driving towards it.
static func _bars(paint: Array, mouths: Array[Dictionary], height: Callable) -> void:
	var n: int = 0
	for mouth: Dictionary in mouths:
		# A mesh to each junction: the draw distance is measured from the middle of a mesh.
		var strips := Strips.new()
		var points: PackedVector2Array = mouth["points"]
		var tar: bool = mouth["kind"] == &"tertiary"
		# Beyond the highway's edge line, on tarmac.
		var back: int = (6 if tar else 5) + ceili(float(mouth["half"]) - HALF_WIDTH)
		if points.size() < back + 2:
			continue
		var at: Vector2 = points[back]
		var out: Vector2 = (points[back + 1] - points[back - 1]).normalized()
		# Left of the way towards the junction (-out).
		var left := Vector2(-out.y, out.x)
		if tar:
			_bar(strips, at + left * 0.15, at + left * 3.1, out * 0.3, height)
			for i: int in range(back + 2, mini(back + 30, points.size() - 1)):
				var d: Vector2 = (points[i + 1] - points[i]).normalized()
				var across := Vector2(-d.y, d.x) * 0.05
				_bar(strips, points[i] - across, points[i] + across, d, height)
		else:
			for k: int in 4:
				_bar(strips, at + left * (0.1 + k * 0.62), at + left * (0.5 + k * 0.62), out * 0.2, height)
		paint.append(["Junction%d" % n, strips])
		n += 1


## A painted rectangle from a to b, `deep` wide, following the ground.
static func _bar(strips: Strips, a: Vector2, b: Vector2, deep: Vector2, height: Callable) -> void:
	var count: int = maxi(ceili(a.distance_to(b) / 0.8), 1)
	for i: int in count:
		var p: Vector2 = a.lerp(b, float(i) / count)
		var q: Vector2 = a.lerp(b, float(i + 1) / count)
		strips.quad([_on_ground(p, height), _on_ground(q, height), _on_ground(p + deep, height), _on_ground(q + deep, height)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO],
				Color(0.0, 0.5, 1.0, 1.0), height)
