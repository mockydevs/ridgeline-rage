class_name RoadDecks
extends Node3D
## Bridges that a highway of two carriageways crosses small roads on: a slab on piers with a wall at each side. The ground
## under them is left as it lies, so whoever drives or is drawn on such a road asks here how high it is. Told where by
## "decks" of the road in map.json: lines of [x, y, z] along its middle. Up to them it runs between "walls".
## A highway of one carriageway has them where it crosses a creek: that is one long bridge of two arched beams on a few
## great piers, with only water under it, and there the map itself is as high as the bridge (see RegionMap.ground).

const THICK: float = 1.05 ## m
const WALL: float = 0.95 ## m high
const OVER: float = 2.0 ## m that a slab reaches on to the bank at each end
const LEDGE: float = 2.4 ## m from the edge of the road out to the walls of its banks
const PIERS: float = 18.0 ## m between two rows, about
const REACH: float = 185.0 ## m, the most between two great piers
const DEEP: float = 8.5 ## m of beam over a great pier
const SLIM: float = 2.6 ## m of it half-way
const CONCRETE := Color(0.60, 0.58, 0.54)
const TARMAC := Color(0.215, 0.21, 0.20)

var keep_clear: Array = [] ## of [a, b, half]: pieces of the roads below, on which no pier may stand


## How high a road is at a place on it: on its bridges the bridge, elsewhere `height`.
static func height_on(road: Dictionary, height: Callable) -> Callable:
	if (road.get("decks", []) as Array).is_empty():
		return height
	var decks: Array = _told([road])
	return func(at: Vector3) -> float:
		var up: float = deck_at(decks, at)
		return height.call(at) if is_nan(up) else up


## The long bridges among some roads, for deck_at.
static func spans(roads: Array) -> Array:
	return _told(roads.filter(func(road: Dictionary) -> bool: return road.has("decks") and not WideRoad.is_wide(road)))


static func _told(roads: Array) -> Array:
	var decks: Array = [] # of [box, points, half]
	for road: Dictionary in roads:
		_tell(road, RoadNet.half_of(road, 4.6) + 0.6, decks)
	return decks


static func _tell(road: Dictionary, half: float, decks: Array) -> void:
	for deck: Array in road["decks"]:
		var points := PackedVector3Array()
		for p: Array in deck:
			points.append(Vector3(p[0], p[1], p[2]))
		points = _reaching(points)
		var box := Rect2(points[0].x, points[0].z, 0.0, 0.0)
		for p: Vector3 in points:
			box = box.expand(Vector2(p.x, p.z))
		decks.append([box.grow(half), points, half])


## How high the bridge is over a place, or NAN where there is none.
static func deck_at(decks: Array, at: Vector3) -> float:
	var flat := Vector2(at.x, at.z)
	for deck: Array in decks:
		if not (deck[0] as Rect2).has_point(flat):
			continue
		var points: PackedVector3Array = deck[1]
		for n: int in points.size() - 1:
			var a := Vector2(points[n].x, points[n].z)
			var b := Vector2(points[n + 1].x, points[n + 1].z)
			var t: float = (flat - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001)
			if t >= -0.001 and t <= 1.001 and flat.distance_to(a.lerp(b, t)) < float(deck[2]):
				return lerpf(points[n].y, points[n + 1].y, t)
	return NAN


static func _reaching(points: PackedVector3Array) -> PackedVector3Array:
	var last: int = points.size() - 1
	var made := points.duplicate()
	made.insert(0, points[0] + (points[0] - points[1]).normalized() * OVER)
	made.append(points[last] + (points[last] - points[last - 1]).normalized() * OVER)
	return made


static func put_on(region: RegionMap) -> RoadDecks:
	var roads: Array = region.roads().filter(func(road: Dictionary) -> bool: return road.has("decks"))
	if roads.is_empty():
		return null
	var made := RoadDecks.new()
	made.name = "RoadDecks"
	for road: Dictionary in region.roads():
		if WideRoad.is_wide(road) or road.has("decks"):
			continue
		for n: int in (road["points"] as Array).size() - 1:
			var a := Vector2(road["points"][n][0], road["points"][n][1])
			for one: Dictionary in roads:
				if one["decks"].any(func(deck: Array) -> bool: return a.distance_to(Vector2(deck[deck.size() / 2][0], deck[deck.size() / 2][2])) < 120.0):
					made.keep_clear.append([a, Vector2(road["points"][n + 1][0], road["points"][n + 1][1]), float(RoadsidePlaces.ROAD_HALF.get(StringName(road["kind"]), 2.0))])
					break
	for road: Dictionary in roads:
		for deck: Array in road["decks"]:
			var points := PackedVector3Array()
			for p: Array in deck:
				points.append(Vector3(p[0], p[1], p[2]))
			made.build(_reaching(points), RoadNet.half_of(road, 4.6) + 0.45, region.bare_ground(), not WideRoad.is_wide(road))
		for run: Array in road.get("walls", []):
			var points := PackedVector3Array()
			for p: Array in run:
				points.append(Vector3(p[0], p[1], p[2]))
			made.wall(points, RoadNet.half_of(road, 4.6), region.bare_ground())
	region.add_child(made) # last: a body in the world is made anew with each shape it gets
	return made


func build(points: PackedVector3Array, half: float, ground: Callable, long: bool = false) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	add_child(body)
	var home: Vector3 = points[points.size() / 2]
	for n: int in points.size() - 1:
		var a: Vector3 = points[n] - home
		var b: Vector3 = points[n + 1] - home
		var ra: Vector3 = WideRoad._side(points, n)
		var rb: Vector3 = WideRoad._side(points, n + 1)
		var down := Vector3.DOWN * THICK
		ParkMesh.quad(tool, a - ra * half, b - rb * half, b + rb * half, a + ra * half, Vector3.UP, TARMAC)
		ParkMesh.quad(tool, a - ra * half + down, b - rb * half + down, b + rb * half + down, a + ra * half + down, Vector3.DOWN, CONCRETE.darkened(0.25))
		var along: Vector3 = b - a
		for side: float in [-1.0, 1.0]:
			var out: float = half * side
			ParkMesh.quad(tool, a + ra * out + down, b + rb * out + down, b + rb * out, a + ra * out, ra * side, CONCRETE.darkened(0.08))
			var foot: Vector3 = (a + ra * out + b + rb * out) * 0.5
			ParkMesh.box(tool, foot + Vector3.UP * WALL * 0.5, Vector3(0.3, WALL, along.length() + 0.05), CONCRETE, Basis.looking_at(along))
			ParkMesh.box(tool, foot + Vector3.UP * (WALL + 0.25), Vector3(0.09, 0.09, along.length() + 0.05), Color(0.62, 0.63, 0.64), Basis.looking_at(along))
			var box := BoxShape3D.new()
			box.size = Vector3(0.3, WALL + 0.4, along.length() + 0.05)
			var wall: int = body.create_shape_owner(body)
			body.shape_owner_set_transform(wall, Transform3D(Basis.looking_at(along), foot + Vector3.UP * (WALL + 0.4) * 0.5))
			body.shape_owner_add_shape(wall, box)
		var slab := BoxShape3D.new()
		slab.size = Vector3(half * 2.0, THICK, along.length() + 0.05)
		var under: int = body.create_shape_owner(body)
		var turned := Basis.looking_at(along)
		body.shape_owner_set_transform(under, Transform3D(turned, (a + b) * 0.5 - turned.y * THICK * 0.5))
		body.shape_owner_add_shape(under, slab)
	if long:
		_arches(tool, body, points, home, half, ground)
	else:
		_piers(tool, body, points, home, half, ground)
	body.position = home
	_abutments(tool, points, home, half, ground)
	_show(tool, home)


## A wall across under each end, before the bank.
func _abutments(tool: SurfaceTool, points: PackedVector3Array, home: Vector3, half: float, ground: Callable) -> void:
	for last: bool in [false, true]:
		var end: Vector3 = points[-1] if last else points[0]
		var inward: Vector3 = ((points[-2] if last else points[1]) - end).normalized()
		var right := Vector3(-inward.z, 0.0, inward.x).normalized()
		var at: Vector3 = end + inward * (OVER + 2.6)
		var wide: float = half + LEDGE
		var low: float = INF
		for part: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			low = minf(low, float(ground.call(at + inward * 2.0 + right * wide * part)))
		var tall: float = at.y - THICK * 0.5 - low + 0.5
		if tall > 0.5:
			ParkMesh.box(tool, Vector3(at.x, at.y - THICK * 0.5 - tall * 0.5, at.z) - home, Vector3(wide * 2.0, tall, 0.5), CONCRETE.darkened(0.08), Basis.looking_at(Vector3(inward.x, 0.0, inward.z)))


## The two walls of a bank, each with a ledge from the tarmac out to it and a parapet on top.
func wall(points: PackedVector3Array, half: float, ground: Callable) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	var home: Vector3 = points[points.size() / 2]
	body.position = home
	add_child(body)
	for side: float in [-1.0, 1.0]:
		var rows: Array[PackedVector3Array] = [] # from the tarmac, the top of the wall, its foot
		for n: int in points.size():
			var out: Vector3 = WideRoad._side(points, n) * side
			var top: Vector3 = points[n] + out * (half + LEDGE)
			var foot: Vector3 = points[n] + out * (half + LEDGE + 2.2)
			foot.y = minf(float(ground.call(foot)), top.y) - 0.6
			rows.append(PackedVector3Array([points[n] + out * (half + 0.3) - home, top - home, Vector3(top.x, foot.y, top.z) - home]))
		for n: int in points.size() - 1:
			var a: PackedVector3Array = rows[n]
			var b: PackedVector3Array = rows[n + 1]
			var out: Vector3 = WideRoad._side(points, n) * side
			var lift := Vector3.UP * 0.03
			ParkMesh.quad(tool, a[0] + lift, b[0] + lift, b[1] + lift, a[1] + lift, Vector3.UP, CONCRETE.darkened(0.2))
			ParkMesh.quad(tool, a[2], b[2], b[1], a[1], out, CONCRETE.darkened(0.04 if n % 2 == 0 else 0.10))
			var along: Vector3 = b[1] - a[1]
			var middle: Vector3 = (a[1] + b[1]) * 0.5
			ParkMesh.box(tool, middle + Vector3.UP * WALL * 0.5, Vector3(0.3, WALL, along.length() + 0.05), CONCRETE, Basis.looking_at(along))
			var tall: float = middle.y - minf(a[2].y, b[2].y)
			_solid(body, Vector3(0.3, tall + WALL + 0.4, along.length() + 0.05), Basis.looking_at(along), middle + Vector3.UP * (WALL + 0.4 - tall) * 0.5)
			var over: Vector3 = (a[0] + b[0] + a[1] + b[1]) * 0.25
			_solid(body, Vector3(LEDGE, 0.4, along.length() + 0.05), Basis.looking_at(along), over + Vector3.DOWN * 0.18)
	_show(tool, home)


static func _solid(body: StaticBody3D, size: Vector3, turned: Basis, at: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var shape: int = body.create_shape_owner(body)
	body.shape_owner_set_transform(shape, Transform3D(turned, at))
	body.shape_owner_add_shape(shape, box)


func _show(tool: SurfaceTool, at: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	shown.position = at
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.9
	shown.material_override = look
	add_child(shown)


## Two beams from end to end, deep over each great pier and slim half-way between, and the piers: pairs of broad blades
## on a footing that the tide washes round.
func _arches(tool: SurfaceTool, body: StaticBody3D, points: PackedVector3Array, home: Vector3, half: float, ground: Callable) -> void:
	var curve := Curve3D.new()
	for p: Vector3 in points:
		curve.add_point(p)
	var long: float = curve.get_baked_length()
	var bays: int = maxi(ceili(long / REACH), 2)
	# The bays at the two ends are shorter than those between.
	var bay: float = long / (bays - 2 + 1.36)
	var stand := PackedFloat32Array()
	for n: int in bays - 1:
		stand.append(bay * (0.68 + n))
	var deep: Callable = func(s: float) -> float:
		var away: float = INF
		for at: float in stand:
			away = minf(away, absf(s - at))
		return SLIM + (DEEP - SLIM) * pow(clampf(1.0 - away / (bay * 0.5), 0.0, 1.0), 2.0)
	var steps: int = ceili(long / 6.0)
	for n: int in steps:
		var s: Array[float] = [long * n / steps, long * (n + 1) / steps]
		var ring: Array[PackedVector3Array] = []
		for at: float in s:
			var on: Vector3 = curve.sample_baked(at) - home + Vector3.DOWN * THICK * 0.9
			var ahead: Vector3 = (curve.sample_baked(at + 0.5) - curve.sample_baked(at - 0.5)).normalized()
			var right := Vector3(-ahead.z, 0.0, ahead.x).normalized()
			var low: Vector3 = Vector3.DOWN * float(deep.call(at))
			ring.append(PackedVector3Array([on - right * half * 0.62, on + right * half * 0.62, on + right * half * 0.5 + low, on - right * half * 0.5 + low, right]))
		var a: PackedVector3Array = ring[0]
		var b: PackedVector3Array = ring[1]
		ParkMesh.quad(tool, a[1] , b[1], b[2], a[2], a[4], CONCRETE.darkened(0.04 if n % 2 == 0 else 0.07))
		ParkMesh.quad(tool, a[0], b[0], b[3], a[3], -a[4], CONCRETE.darkened(0.04 if n % 2 == 0 else 0.07))
		ParkMesh.quad(tool, a[3], b[3], b[2], a[2], Vector3.DOWN, CONCRETE.darkened(0.2))
	for at: float in stand:
		var on: Vector3 = curve.sample_baked(at)
		var ahead: Vector3 = (curve.sample_baked(at + 0.5) - curve.sample_baked(at - 0.5)).normalized()
		var turned := Basis.looking_at(Vector3(ahead.x, 0.0, ahead.z))
		var foot: float = float(ground.call(on)) - 1.0
		var top: float = on.y - THICK - DEEP + 0.4
		for side: float in [-1.0, 1.0]:
			var blade: Vector3 = Vector3(on.x, (top + foot) * 0.5, on.z) + turned.z * side * 2.6
			ParkMesh.box(tool, blade - home, Vector3(half * 1.05, top - foot, 1.3), CONCRETE.darkened(0.06), turned)
			_solid(body, Vector3(half * 1.05, top - foot, 1.3), turned, blade - home)
		var base: Vector3 = Vector3(on.x, foot + 1.9, on.z)
		ParkMesh.box(tool, base - home, Vector3(half * 1.9, 3.8, 9.5), CONCRETE.darkened(0.22), turned)
		_solid(body, Vector3(half * 1.9, 3.8, 9.5), turned, base - home)


## Rows of round piers under a beam, but none on a road.
func _piers(tool: SurfaceTool, body: StaticBody3D, points: PackedVector3Array, home: Vector3, half: float, ground: Callable) -> void:
	var curve := Curve3D.new()
	for p: Vector3 in points:
		curve.add_point(p)
	var long: float = curve.get_baked_length()
	var rows: int = maxi(roundi(long / PIERS) - 1, 1)
	for row: int in rows:
		var s: float = long * (row + 1) / (rows + 1)
		var at: Vector3 = curve.sample_baked(s)
		var ahead: Vector3 = (curve.sample_baked(s + 0.5) - curve.sample_baked(s - 0.5)).normalized()
		var right := Vector3(-ahead.z, 0.0, ahead.x).normalized()
		var top: float = at.y - THICK
		ParkMesh.box(tool, at - home + Vector3.DOWN * (THICK + 0.45), Vector3(half * 1.8, 0.9, 1.3), CONCRETE.darkened(0.12), Basis.looking_at(ahead))
		for part: float in [-0.75, -0.25, 0.25, 0.75]:
			var foot: Vector3 = at + right * half * part
			foot.y = float(ground.call(foot))
			if top - foot.y < 2.0 or not _is_clear(Vector2(foot.x, foot.z)):
				continue
			ParkMesh.post(tool, foot - home + Vector3.DOWN * 0.5, top - foot.y, 0.55, 0.55, 12, CONCRETE.darkened(0.05))
			var round_one := CylinderShape3D.new()
			round_one.radius = 0.55
			round_one.height = top - foot.y
			var shape: int = body.create_shape_owner(body)
			body.shape_owner_set_transform(shape, Transform3D(Basis.IDENTITY, foot - home + Vector3.UP * (top - foot.y) * 0.5))
			body.shape_owner_add_shape(shape, round_one)


func _is_clear(at: Vector2) -> bool:
	return keep_clear.all(func(piece: Array) -> bool:
		return Geometry2D.get_closest_point_to_segment(at, piece[0], piece[1]).distance_to(at) > float(piece[2]) + 1.4)
