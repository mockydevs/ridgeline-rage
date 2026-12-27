class_name ParkViaduct
extends Node3D
## The single-track railway bridge across the park: box girders of 32 m on tapered concrete pillars.
## The line's y is the level of the deck (the rails); profile() makes one from flat points.

const SPAN: float = 32.0
const CLEAR: float = 12.0 ## m the deck stands over the ground at least, in profile()
const GRADE: float = 0.012 ## steepest the deck of profile() gets
const UNDER: float = 2.5 ## m from the rails down to the underside of the girder
const CAP: float = 1.9 ## m from the top of a shaft to the underside of the girder
const SUNK: float = 1.5 ## m a pillar goes into the ground
const FOOT := Vector2(3.6, 2.4) ## across and along, of a shaft at its foot
const TOP := Vector2(2.8, 2.0)
const ROAD_CLEAR: float = 6.0 ## m from a road's middle to a pillar's middle, beside the pillar's own half
const CHUNK: int = 6 ## spans that change their level of detail together
const DETAIL_TO: float = 320.0
const CONCRETE := Color(0.66, 0.64, 0.59)
const RUST := Color(0.34, 0.24, 0.19)
const PAINT := Color(0.40, 0.41, 0.40)

var pillars: Array = [] ## of {foot: Vector3, the buried middle; top: float, the y of its cap}
var _concrete: ShaderMaterial


## A level or gently sloping deck over flat points [[x, z], ...], a post every SPAN.
static func profile(flat: Array, ground: Callable) -> PackedVector3Array:
	var line := PackedVector3Array()
	var rest: float = 0.0
	for n: int in range(1, flat.size()):
		var a := Vector2(flat[n - 1][0], flat[n - 1][1])
		var b := Vector2(flat[n][0], flat[n][1])
		var long: float = a.distance_to(b)
		while rest < long:
			var at: Vector2 = a.lerp(b, rest / long)
			line.append(Vector3(at.x, float(ground.call(at.x, at.y)) + CLEAR, at.y))
			rest += SPAN
		rest -= long
	var last := Vector2(flat[-1][0], flat[-1][1])
	line.append(Vector3(last.x, float(ground.call(last.x, last.y)) + CLEAR, last.y))
	# Raised wherever a neighbour is too high above to climb to.
	for way: int in [1, -1]:
		for n: int in line.size() - 1:
			var i: int = n + 1 if way == 1 else line.size() - 2 - n
			var from: Vector3 = line[i - way]
			var flat_step: float = Vector2(line[i].x - from.x, line[i].z - from.z).length()
			line[i].y = maxf(line[i].y, from.y - GRADE * flat_step)
	return line


## line: the deck, in order. ground: func(x: float, z: float) -> float. roads: lines that no pillar may
## stand on, as in RegionMap.roads(). solid: the deck can be stood on, where a bank leads up to it.
func build(line: PackedVector3Array, ground: Callable, roads: Array = [], solid: bool = false) -> void:
	_concrete = ShaderMaterial.new()
	_concrete.shader = load("res://world/park/weathered.gdshader")
	var joints: PackedVector3Array = _joints(line, roads)
	var body := StaticBody3D.new()
	body.name = "Solid"
	add_child(body)
	var feet: Array = []
	for n: int in joints.size():
		var at: Vector3 = joints[n]
		var ahead: Vector3 = joints[mini(n + 1, joints.size() - 1)] - joints[maxi(n - 1, 0)]
		var turned := Basis(Vector3.UP, atan2(ahead.x, ahead.z))
		var low: float = INF
		for side: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var corner: Vector3 = at + turned * Vector3(side.x * FOOT.x * 0.5, 0.0, side.y * FOOT.y * 0.5)
			low = minf(low, ground.call(corner.x, corner.z))
		var base: float = low - SUNK
		var shaft: float = at.y - UNDER - CAP - base
		if shaft < 0.5:
			continue
		var foot := Vector3(at.x, base, at.z)
		pillars.append({"foot": foot, "top": at.y - UNDER})
		feet.append([turned, foot, shaft])
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for level: Array in [[FOOT, 0.0], [TOP, shaft + CAP]]:
			for point: Vector2 in _section(level[0]):
				points.append(Vector3(point.x, level[1], point.y))
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		shape.transform = Transform3D(turned, foot)
		body.add_child(shape)
	_build_pillars(feet)
	_build_spans(joints)
	if solid:
		_build_deck(body, joints)


func _build_deck(body: StaticBody3D, joints: PackedVector3Array) -> void:
	for n: int in joints.size() - 1:
		var along: Vector3 = joints[n + 1] - joints[n]
		for part: Array in [[Vector3(5.2, UNDER - 0.22, along.length()), Vector3(0.0, -(UNDER + 0.22) * 0.5, 0.0)],
				[Vector3(0.18, 0.85, along.length()), Vector3(-2.52, 0.15, 0.0)], [Vector3(0.18, 0.85, along.length()), Vector3(2.52, 0.15, 0.0)]]:
			var box := BoxShape3D.new()
			box.size = part[0]
			var shape := CollisionShape3D.new()
			shape.shape = box
			var turned: Basis = Basis.looking_at(along)
			shape.transform = Transform3D(turned, (joints[n] + joints[n + 1]) * 0.5 + turned * (part[1] as Vector3))
			body.add_child(shape)


## Where the spans meet and pillars stand: every SPAN along the line, moved aside from roads.
func _joints(line: PackedVector3Array, roads: Array) -> PackedVector3Array:
	var run: PackedFloat32Array = [0.0]
	for n: int in range(1, line.size()):
		run.append(run[n - 1] + line[n - 1].distance_to(line[n]))
	var total: float = run[-1]
	var at := func(s: float) -> Vector3:
		var i: int = clampi(run.bsearch(s), 1, line.size() - 1)
		return line[i - 1].lerp(line[i], clampf((s - run[i - 1]) / maxf(run[i] - run[i - 1], 0.001), 0.0, 1.0))
	var clear: float = ROAD_CLEAR + FOOT.length() * 0.5
	var sorted: Dictionary = ParkMesh.sort_lines(roads, clear)
	var free := func(s: float) -> bool:
		var point: Vector3 = at.call(s)
		return not ParkMesh.is_near(Vector2(point.x, point.z), sorted, clear)
	var count: int = maxi(roundi(total / SPAN), 1)
	var step: float = total / count
	var joints := PackedVector3Array()
	var last: float = -INF
	for n: int in count + 1:
		var s: float = n * step
		var found: bool = free.call(s)
		var shift: float = 1.0
		while not found and shift <= step * 0.75:
			for way: float in [-1.0, 1.0]:
				var there: float = s + way * shift
				if not found and there >= 0.0 and there <= total and there > last + 8.0 and free.call(there):
					s = there
					found = true
			shift += 1.0
		# Where a road runs along under the bridge a pillar is left out, and the span is longer.
		if found and s > last + 8.0:
			joints.append(at.call(s))
			last = s
	return joints


static func _section(size: Vector2) -> PackedVector2Array:
	var x: float = size.x * 0.5
	var z: float = size.y * 0.5
	var c: float = 0.5
	return PackedVector2Array([Vector2(-x, -z + c), Vector2(-x + c, -z), Vector2(x - c, -z), Vector2(x, -z + c),
			Vector2(x, z - c), Vector2(x - c, z), Vector2(-x + c, z), Vector2(-x, z - c)])


## A shape of plan `low` at y0 that widens or narrows to `high` at y1.
static func _frustum(tool: SurfaceTool, low: Vector2, high: Vector2, y0: float, y1: float, colour: Color) -> void:
	var a: PackedVector2Array = _section(low)
	var b: PackedVector2Array = _section(high)
	for n: int in a.size():
		var m: int = (n + 1) % a.size()
		var out := Vector3(a[n].x + a[m].x, 0.0, a[n].y + a[m].y)
		ParkMesh.quad(tool, Vector3(a[n].x, y0, a[n].y), Vector3(a[m].x, y0, a[m].y), Vector3(b[m].x, y1, b[m].y), Vector3(b[n].x, y1, b[n].y), out, colour)
	for n: int in range(1, a.size() - 1):
		ParkMesh.triangle(tool, Vector3(b[0].x, y1, b[0].y), Vector3(b[n].x, y1, b[n].y), Vector3(b[n + 1].x, y1, b[n + 1].y), Vector3.UP, colour)


func _build_pillars(feet: Array) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frustum(tool, FOOT, TOP, 0.0, 1.0, CONCRETE)
	var shaft_mesh: ArrayMesh = tool.commit()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_frustum(tool, TOP, Vector2(4.4, 2.6), 0.0, 1.1, CONCRETE)
	_frustum(tool, Vector2(4.5, 2.7), Vector2(4.5, 2.7), 1.1, 1.65, CONCRETE.lightened(0.05))
	for x: float in [-1.1, 1.1]:
		ParkMesh.box(tool, Vector3(x, 1.77, 0.0), Vector3(0.7, 0.26, 0.9), Color(0.2, 0.2, 0.2))
	var cap_mesh: ArrayMesh = tool.commit()
	for first: int in range(0, feet.size(), CHUNK):
		var shafts: Array[Transform3D] = []
		var caps: Array[Transform3D] = []
		for n: int in range(first, mini(first + CHUNK, feet.size())):
			var turned: Basis = feet[n][0]
			var foot: Vector3 = feet[n][1]
			var shaft: float = feet[n][2]
			shafts.append(Transform3D(turned * Basis.from_scale(Vector3(1.0, shaft, 1.0)), foot))
			caps.append(Transform3D(turned, foot + Vector3.UP * shaft))
		_many(shaft_mesh, shafts, 0.0, 0.0)
		_many(cap_mesh, caps, 0.0, 0.0)


## One span, from z = 0 to SPAN, the rails at y = 0.
static func _span_mesh(detailed: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var end: float = SPAN - 0.06
	# The box girder, then the slab that hangs out over it, then the side walls.
	ParkMesh.extrude(tool, PackedVector2Array([Vector2(-1.35, -UNDER), Vector2(1.35, -UNDER), Vector2(1.75, -0.7), Vector2(-1.75, -0.7)]), 0.06, end, CONCRETE)
	ParkMesh.extrude(tool, PackedVector2Array([Vector2(-1.75, -0.7), Vector2(1.75, -0.7), Vector2(2.6, -0.45), Vector2(2.6, -0.22), Vector2(-2.6, -0.22), Vector2(-2.6, -0.45)]), 0.06, end, CONCRETE.darkened(0.04))
	for side: float in [-1.0, 1.0]:
		ParkMesh.box(tool, Vector3(side * 2.52, 0.15, SPAN * 0.5), Vector3(0.18, 0.85, SPAN - 0.12), CONCRETE.lightened(0.08))
	if not detailed:
		ParkMesh.box(tool, Vector3(0.0, -0.11, SPAN * 0.5), Vector3(2.3, 0.22, SPAN - 0.12), RUST.lerp(CONCRETE, 0.4))
		return tool.commit()
	for side: float in [-1.0, 1.0]:
		# Rail: foot and head, on a concrete upstand.
		ParkMesh.box(tool, Vector3(side * 0.75, -0.18, SPAN * 0.5), Vector3(0.42, 0.08, SPAN), CONCRETE.darkened(0.15))
		ParkMesh.box(tool, Vector3(side * 0.75, -0.02, SPAN * 0.5), Vector3(0.15, 0.04, SPAN), RUST)
		ParkMesh.box(tool, Vector3(side * 0.75, 0.04, SPAN * 0.5), Vector3(0.07, 0.10, SPAN), Color(0.55, 0.50, 0.46))
		ParkMesh.box(tool, Vector3(side * 2.52, 1.30, SPAN * 0.5), Vector3(0.07, 0.07, SPAN), PAINT)
		ParkMesh.box(tool, Vector3(side * 2.52, 0.93, SPAN * 0.5), Vector3(0.04, 0.04, SPAN), PAINT)
		for n: int in 16:
			ParkMesh.box(tool, Vector3(side * 2.52, 0.95, n * 2.0 + 1.0), Vector3(0.06, 0.75, 0.06), PAINT)
		# Drain pipe mouths under the slab.
		for n: int in 4:
			ParkMesh.box(tool, Vector3(side * 2.2, -0.68, n * 8.0 + 4.0), Vector3(0.12, 0.28, 0.12), Color(0.25, 0.25, 0.25))
	for n: int in 49:
		ParkMesh.box(tool, Vector3(0.0, -0.11, n * 0.65 + 0.4), Vector3(2.5, 0.10, 0.26), Color(0.48, 0.45, 0.40))
	return tool.commit()


func _build_spans(joints: PackedVector3Array) -> void:
	var near: ArrayMesh = _span_mesh(true)
	var far: ArrayMesh = _span_mesh(false)
	for first: int in range(0, joints.size() - 1, CHUNK):
		var spans: Array[Transform3D] = []
		for n: int in range(first, mini(first + CHUNK, joints.size() - 1)):
			var along: Vector3 = joints[n + 1] - joints[n]
			var right: Vector3 = Vector3.UP.cross(along).normalized()
			var up: Vector3 = along.cross(right).normalized()
			spans.append(Transform3D(Basis(right, up, along / SPAN), joints[n]))
		_many(near, spans, 0.0, DETAIL_TO)
		_many(far, spans, DETAIL_TO, 0.0)


## The instances of one stretch, its node in the middle of them, from where the distance is measured.
func _many(mesh: Mesh, at: Array[Transform3D], from: float, to: float) -> void:
	var middle := Vector3.ZERO
	for transform_one: Transform3D in at:
		middle += transform_one.origin / at.size()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = at.size()
	for n: int in at.size():
		many.set_instance_transform(n, at[n].translated(-middle))
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.position = middle
	shown.material_override = _concrete
	shown.visibility_range_begin = from
	shown.visibility_range_end = to
	if from > 0.0:
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
