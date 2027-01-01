class_name TrafficLights
extends Node3D
## The traffic lights of a big city, where streets of several lanes cross. No map says where they stand, so a rule
## does: at least WAITING lanes come in from both ways, most of them big streets, and it is no roundabout.
## They only hold drivers back at the line. Who goes first in the junction is still for Traffic to say, so
## that a light can keep nobody inside one.

const GREEN: float = 32.0 ## s that the two ways have between them, the one with more lanes more of it
const LEAST: float = 0.3 ## of that, for either
const AMBER: float = 3.0
const CLEARS: float = 2.0 ## s that all are red
const WAITING: int = 4 ## lanes in, at least
const BIG: int = 3 ## of them on big streets
const MOST: int = 6 ## junctions that belong together, at most: more is a tangle, no crossing
const LONG: float = 24.0 ## m of lane under which it lies inside the crossing
const BENDS: float = 0.35 ## rad that a short one-way street turns by if it is a piece of a roundabout
const LINE: float = 2.6 ## m from the end of a lane to the line on the road, further back before a zebra crossing
const EDGE: float = 60.0 ## m from the edge of a city within which nobody drives far enough to see any
const ZEBRA: float = 2.7 ## m from the middle of a zebra crossing to that line
const BEFORE: float = 0.9 ## m that drivers stop short of it
const LENS: Array[Color] = [Color(1.0, 0.10, 0.05), Color(1.0, 0.55, 0.04), Color(0.08, 1.0, 0.45)]
const GLOW: String = "
shader_type spatial;
render_mode unshaded, shadows_disabled;
void fragment() { ALBEDO = COLOR.rgb; EMISSION = COLOR.rgb * COLOR.a; }
"

enum { RED, YELLOW, GO }

var sites: Array[Dictionary] = [] ## {at, lanes: {lane id -> which of the two ways}, feet: {lane id -> where its mast stands}, late: s it is behind the others, green: s of the first way}
var now: float = 0.0
var _site_of: Dictionary = {} ## lane id -> index of its site
var _lines: Dictionary = {} ## lane id -> m from its end to its line
var _city: CityMap
var _net: RoadNet
var _heads: Array[Vector2i] = [] ## by head: [site, way]
var _lenses: MultiMesh
var _shown: PackedInt32Array = [] ## by head: the light it shows, -1 for none yet


## Finds the crossings; in a city only those of which every street has room for a mast.
func setup(net: RoadNet, city: CityMap = null) -> void:
	name = "TrafficLights"
	_city = city
	_net = net
	var into: Dictionary = {} # junction -> lanes that come in
	var before: Dictionary = {} # lane -> junctions that lead onto it
	for lane: RoadNet.Lane in net.lanes:
		if lane.closed:
			continue
		if lane.node >= 0:
			before.get_or_add(lane.next[0], {})[lane.node] = true
			continue
		for link: int in lane.next:
			if net.node_degrees[net.lanes[link].node] > 2:
				into.get_or_add(net.lanes[link].node, {})[lane.id] = true
	# Junctions with too little street between them to wait on are one crossing.
	var group: Dictionary = {}
	for node: int in into:
		group[node] = node
	for node: int in into:
		for id: int in into[node]:
			if net.lanes[id].length < LONG:
				for other: int in before.get(id, {}):
					if group.has(other):
						group[_first(group, other)] = _first(group, node)
	var members: Dictionary = {}
	for node: int in into:
		members.get_or_add(_first(group, node), []).append(node)
	for nodes: Array in members.values():
		var ways: Dictionary = _ways(nodes, into, before)
		if ways.is_empty():
			continue
		var feet: Dictionary = {}
		if city != null:
			var local: Vector3 = city.to_local(net.node_positions[nodes[0]])
			if absf(local.x) > city.extent().x * 0.5 - EDGE or absf(local.z) > city.extent().y * 0.5 - EDGE:
				continue
			for id: int in ways:
				_lines[id] = _line_of(net.lanes[id])
			for id: int in ways:
				if net.lanes[id].outer < 0:
					feet[id] = _foot(net.lanes[id])
			if feet.values().has(Vector3.INF):
				continue
		for id: int in ways:
			_site_of[id] = sites.size()
		var share: float = clampf(ways.values().count(0) / float(ways.size()), LEAST, 1.0 - LEAST)
		sites.append({"at": net.node_positions[nodes[0]], "green": GREEN * share, "lanes": ways, "feet": feet, "late": fmod(sites.size() * 11.0, _round())})


static func _first(group: Dictionary, node: int) -> int:
	while group[node] != node:
		node = group[node]
	return node


static func _round() -> float:
	return GREEN + (AMBER + CLEARS) * 2.0


## The lanes that wait at these junctions, each with the one of two ways it runs; empty where no lights belong.
func _ways(nodes: Array, into: Dictionary, before: Dictionary) -> Dictionary:
	if nodes.size() > MOST:
		return {}
	var waits: Array[RoadNet.Lane] = []
	var big: int = 0
	var main: RoadNet.Lane = null
	for node: int in nodes:
		for id: int in into[node]:
			var lane: RoadNet.Lane = _net.lanes[id]
			if lane.raised:
				return {}
			if lane.twin < 0 and lane.length < 70.0 and lane.heading(0.0).dot(lane.heading(lane.length)) < cos(BENDS):
				return {}
			if lane.length < LONG and before.has(id):
				continue
			waits.append(lane)
			big += int(lane.kind == &"high_street")
			if main == null or lane.rank > main.rank:
				main = lane
	if waits.size() < WAITING or big < BIG:
		return {}
	var ways: Dictionary = {}
	for lane: RoadNet.Lane in waits:
		ways[lane.id] = int(absf(lane.heading(lane.length).dot(main.heading(main.length))) < 0.707)
	return ways if ways.values().has(1) else {}


## What the light shows to one of the two ways of a site.
func shows(site: int, way: int) -> int:
	var first: float = sites[site]["green"]
	var at: float = fposmod(now + float(sites[site]["late"]) - way * (first + AMBER + CLEARS), _round())
	var green: float = first if way == 0 else GREEN - first
	return GO if at < green else (YELLOW if at < green + AMBER else RED)


func has(lane: int) -> bool:
	return _site_of.has(lane)


## Whether a driver at the end of this lane has to wait for a light.
func stops(lane: int) -> bool:
	if not _site_of.has(lane):
		return false
	var site: int = _site_of[lane]
	return shows(site, sites[site]["lanes"][lane]) != GO


## Metres from the end of a lane at which its drivers wait.
func waits_at(lane: int) -> float:
	return float(_lines.get(lane, LINE)) + BEFORE


## Metres from the end of a lane to its line: before the zebra crossing, if there is one.
func _line_of(lane: RoadNet.Lane) -> float:
	var back: float = LINE
	for zebra: Array in _city.zebras():
		var at: Vector3 = _city.to_global(Vector3(zebra[0], 0.0, zebra[1]))
		var end: Vector3 = lane.point(lane.length)
		if Vector2(at.x - end.x, at.z - end.z).length() > 20.0:
			continue
		var ahead: Vector3 = lane.heading(lane.length)
		var to: Vector3 = at - end
		if absf(to.dot(ahead.cross(Vector3.UP))) < float(zebra[4]) * 0.5 and to.dot(ahead) > -10.0 and to.dot(ahead) < 1.0:
			back = maxf(back, ZEBRA - to.dot(ahead))
	return minf(back, lane.length * 0.6)


func step(dt: float) -> void:
	now += dt
	if _lenses == null:
		return
	for n: int in _heads.size():
		var light: int = shows(_heads[n].x, _heads[n].y)
		if light == _shown[n]:
			continue
		_shown[n] = light
		for lens: int in 3:
			var tone: Color = LENS[lens]
			_lenses.set_instance_color(n * 3 + lens, Color(tone, 1.5) if lens == light else Color(tone.darkened(0.95), 0.0))


## Where the mast for the outermost lane of a street can stand: at its line, on the left, clear of the road, of
## houses and of what else stands there.
func _foot(lane: RoadNet.Lane) -> Vector3:
	for back: float in [0.0, 1.5, 3.0, 5.0, 7.0]:
		var s: float = maxf(lane.length - back - float(_lines[lane.id]), 0.0)
		var left: Vector3 = Vector3.UP.cross(lane.heading(s))
		var out: float = 1.2
		while out < 7.5:
			var at: Vector3 = lane.point(s) + left * out
			var local: Vector3 = _city.to_local(at)
			var spot := Vector2(local.x, local.z)
			if _city.road_clearance(local) >= 0.35:
				if _city.keep_clear().in_the_way(spot, 0.15) or _city.crowded(spot - Vector2(0.2, 0.0), spot + Vector2(0.2, 0.0), Vector2(0.0, 1.0), 0.2, -1):
					break
				at.y = _city.height_at(at)
				return at
			out += 0.2
	return Vector3.INF


## The masts, their lamps and the lines on the road.
func build() -> void:
	var masts: Array[Transform3D] = []
	var arms: Array[Transform3D] = [] # those that also reach over the road
	var heads: Array[Transform3D] = []
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	paint.set_normal(Vector3.UP)
	for n: int in sites.size():
		for id: int in sites[n]["lanes"]:
			var lane: RoadNet.Lane = _net.lanes[id]
			var s: float = lane.length - float(_lines.get(id, LINE))
			var ahead: Vector3 = lane.heading(s)
			var right: Vector3 = ahead.cross(Vector3.UP)
			var half: float = 1.6 if lane.rank >= 0 else minf(maxf(absf(lane.offset), 1.4) - 0.1, 1.7)
			var corners: Array[Vector3] = []
			for end: Vector2 in [Vector2(-1.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)]:
				corners.append(lane.point(s + end.y * 0.35) + right * half * end.x + Vector3.UP * 0.02)
			for c: int in [0, 2, 1, 0, 3, 2]:
				paint.add_vertex(corners[c])
			if not sites[n]["feet"].has(id):
				continue
			var stand := Transform3D(Basis.looking_at(ahead), sites[n]["feet"][id])
			var way := Vector2i(n, sites[n]["lanes"][id])
			masts.append(stand)
			heads.append(stand * Transform3D(Basis.IDENTITY, Vector3(0.0, 2.9, 0.12)))
			_heads.append(way)
			if lane.inner >= 0:
				arms.append(stand)
				heads.append(stand * Transform3D(Basis.IDENTITY, Vector3(4.2, 5.35, 0.12)))
				_heads.append(way)
	if masts.is_empty():
		return
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.72, 0.71, 0.67)
	white.roughness = 0.8
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.set_material(white)
	var lines := MeshInstance3D.new()
	lines.name = "Lines"
	lines.mesh = paint.commit()
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.40, 0.41, 0.41)
	steel.metallic = 0.5
	steel.roughness = 0.55
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.035, 0.035, 0.035)
	black.roughness = 0.6
	_many("Masts", _pole(3.3, 0.055), steel, masts, true)
	_many("Arms", _pole(5.8, 0.075, 4.4), steel, arms, true)
	_many("Heads", _head(), black, heads, true)
	var glow := Shader.new()
	glow.code = GLOW
	var shine := ShaderMaterial.new()
	shine.shader = glow
	var disc := CylinderMesh.new()
	disc.top_radius = 0.1
	disc.bottom_radius = 0.1
	disc.height = 0.02
	disc.radial_segments = 16
	disc.rings = 1
	var spots: Array[Transform3D] = []
	for head: Transform3D in heads:
		for lens: int in 3:
			spots.append(head * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, (1 - lens) * 0.29, 0.1)))
	_lenses = _many("Lenses", disc, shine, spots, false, true)
	_shown.resize(_heads.size())
	_shown.fill(-1)
	step(0.0)
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = 0.08
	shape.height = 3.3
	for mast: Transform3D in masts:
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = mast.origin + Vector3.UP * 1.65
		body.add_child(collider)
	add_child(body)


static func _pole(high: float, thick: float, arm: float = 0.0) -> ArrayMesh:
	var tool := SurfaceTool.new()
	var pole := CylinderMesh.new()
	pole.top_radius = thick * 0.8
	pole.bottom_radius = thick
	pole.height = high
	pole.radial_segments = 10
	pole.rings = 1
	tool.append_from(pole, 0, Transform3D(Basis.IDENTITY, Vector3.UP * high * 0.5))
	if arm > 0.0:
		var bar := CylinderMesh.new()
		bar.top_radius = thick * 0.5
		bar.bottom_radius = thick * 0.7
		bar.height = arm
		bar.radial_segments = 8
		bar.rings = 1
		tool.append_from(bar, 0, Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(arm * 0.5, high - 0.1, 0.0)))
	return tool.commit()


## The box with a hood over each lamp; its lamps look towards +z.
static func _head() -> ArrayMesh:
	var tool := SurfaceTool.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.92, 0.17)
	tool.append_from(box, 0, Transform3D.IDENTITY)
	for lens: int in 3:
		var y: float = (1 - lens) * 0.29
		var hood := BoxMesh.new()
		hood.size = Vector3(0.25, 0.015, 0.16)
		tool.append_from(hood, 0, Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, y + 0.12, 0.16)))
		for side: float in [-1.0, 1.0]:
			var cheek := BoxMesh.new()
			cheek.size = Vector3(0.015, 0.14, 0.12)
			tool.append_from(cheek, 0, Transform3D(Basis.IDENTITY, Vector3(side * 0.12, y + 0.05, 0.14)))
	return tool.commit()


func _many(title: String, mesh: Mesh, material: Material, places: Array[Transform3D], shadows: bool, tones: bool = false) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = tones
	many.mesh = mesh
	many.instance_count = places.size()
	for n: int in places.size():
		many.set_instance_transform(n, places[n])
	var instance := MultiMeshInstance3D.new()
	# Nothing of it moves. And Godot 4.8 writes what it smooths from the main thread, which is not the one that draws.
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	instance.name = title
	instance.multimesh = many
	instance.material_override = material
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return many
