class_name RoadDecks
extends Node3D
## Bridges that a highway of two carriageways crosses small roads on: a slab on piers with a wall at each side. The ground
## under them is left as it lies, so whoever drives or is drawn on such a road asks here how high it is. Told where by
## "decks" of the road in map.json: lines of [x, y, z] along its middle.

const THICK: float = 1.05 ## m
const WALL: float = 0.95 ## m high
const OVER: float = 2.0 ## m that a slab reaches on to the bank at each end
const PIERS: float = 18.0 ## m between two rows, about
const CONCRETE := Color(0.60, 0.58, 0.54)
const TARMAC := Color(0.215, 0.21, 0.20)

var keep_clear: Array = [] ## of [a, b, half]: pieces of the roads below, on which no pier may stand


## How high a road is at a place on it: on its bridges the bridge, elsewhere `height`.
static func height_on(road: Dictionary, height: Callable) -> Callable:
	if (road.get("decks", []) as Array).is_empty():
		return height
	var half: float = RoadNet.half_of(road, 4.6) + 0.6
	var decks: Array = [] # of [box, points]
	for deck: Array in road["decks"]:
		var points := PackedVector3Array()
		for p: Array in deck:
			points.append(Vector3(p[0], p[1], p[2]))
		points = _reaching(points)
		var box := Rect2(points[0].x, points[0].z, 0.0, 0.0)
		for p: Vector3 in points:
			box = box.expand(Vector2(p.x, p.z))
		decks.append([box.grow(half), points])
	return func(at: Vector3) -> float:
		var flat := Vector2(at.x, at.z)
		for deck: Array in decks:
			if not (deck[0] as Rect2).has_point(flat):
				continue
			var points: PackedVector3Array = deck[1]
			for n: int in points.size() - 1:
				var a := Vector2(points[n].x, points[n].z)
				var b := Vector2(points[n + 1].x, points[n + 1].z)
				var t: float = (flat - a).dot(b - a) / maxf((b - a).length_squared(), 0.0001)
				if t >= -0.001 and t <= 1.001 and flat.distance_to(a.lerp(b, t)) < half:
					return lerpf(points[n].y, points[n + 1].y, t)
		return height.call(at)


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
	region.add_child(made)
	for road: Dictionary in region.roads():
		if WideRoad.is_wide(road):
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
			made.build(_reaching(points), RoadNet.half_of(road, 4.6) + 0.45, region.ground())
	return made


func build(points: PackedVector3Array, half: float, ground: Callable) -> void:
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
	_piers(tool, body, points, home, half, ground)
	body.position = home
	if DisplayServer.get_name() == "headless":
		return
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	shown.position = home
	var look := StandardMaterial3D.new()
	look.vertex_color_use_as_albedo = true
	look.vertex_color_is_srgb = true
	look.roughness = 0.9
	shown.material_override = look
	add_child(shown)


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
