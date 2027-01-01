class_name RoadParapets
extends Node3D
## The concrete walls along a road bridge, with posts, a pipe rail on top and striped ends, as solid as they look.
## Told where by "bridges" in the place's place.json: {"at": [x, z], "long": m}, and by those in rivers.json.

const ASIDE: float = 5.5 ## m from the middle of the highway
const HIGH: float = 0.85
const THICK: float = 0.28
const FOOTWAY: float = 1.6 ## m from the edge of a smaller road to its wall
const BEAM: float = 0.5 ## m from the tarmac down to the opening under it
const PIECE: float = 4.0 ## m
const SPAN: float = 14.0 ## m from pillar to pillar, about
const CONCRETE := Color(0.66, 0.64, 0.59)

var walls: int = 0 ## pieces that stand
var pillars: int = 0


static func put_on(region: RegionMap, over_rivers: Array = []) -> RoadParapets:
	if region.bridges().is_empty() and over_rivers.is_empty():
		return null
	var made := RoadParapets.new()
	made.name = "Parapets"
	region.add_child(made)
	for bridge: Dictionary in region.bridges():
		made.build(region, Vector2(bridge["at"][0], bridge["at"][1]), float(bridge["long"]))
	over_rivers = over_rivers.filter(func(bridge: Dictionary) -> bool: return not region.bridges().any(func(other: Dictionary) -> bool:
			return Vector2(other["at"][0], other["at"][1]).distance_to(Vector2(bridge["at"][0], bridge["at"][2])) < float(other["long"])))
	if not over_rivers.is_empty():
		made._over_rivers(region, over_rivers)
	return made


func build(region: RegionMap, at: Vector2, long: float) -> void:
	var road: PackedVector2Array = _road_at(region, at)
	if road.size() < 2:
		return
	var curve := Curve2D.new()
	for point: Vector2 in road:
		curve.add_point(point)
	var middle: float = curve.get_closest_offset(at)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	add_child(body)
	var count: int = roundi(long / PIECE)
	for side: float in [-1.0, 1.0]:
		for n: int in count:
			var ends: Array[Vector3] = []
			for s: float in [middle - long * 0.5 + n * PIECE, middle - long * 0.5 + (n + 1) * PIECE]:
				var on: Vector2 = curve.sample_baked(s)
				var ahead: Vector2 = (curve.sample_baked(s + 1.0) - curve.sample_baked(s - 1.0)).normalized()
				var foot: Vector2 = on + Vector2(ahead.y, -ahead.x) * side * ASIDE
				# As high as the road, whatever the bank beside it does.
				ends.append(Vector3(foot.x, region.height_far(on.x, on.y), foot.y))
			_piece(tool, body, ends[0], ends[1], n == 0 or n == count - 1)
			walls += 1
	_show(tool)


## Smaller ones, each with a footway beside the tarmac and an opening for the water below.
func _over_rivers(region: RegionMap, bridges: Array) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	add_child(body)
	for bridge: Dictionary in bridges:
		var middle := Vector2(bridge["at"][0], bridge["at"][2])
		var way := Vector2(bridge["way"][0], bridge["way"][1]).normalized()
		var long: float = bridge["long"]
		var water: float = bridge["water"]
		var count: int = maxi(roundi(long / PIECE), 2)
		# A highway of two carriageways has walls of its own, this one stands outside them.
		var footway: float = FOOTWAY if float(bridge["half"]) < 10.0 else RoadDecks.LEDGE + 0.45
		for side: float in bridge["sides"]:
			var out := Vector2(-way.y, way.x) * side
			for n: int in count:
				var ends: Array[Vector3] = []
				for share: float in [float(n) / count, float(n + 1) / count]:
					var on: Vector2 = middle + way * (share - 0.5) * long
					var foot: Vector2 = on + out * (float(bridge["half"]) + footway)
					ends.append(Vector3(foot.x, region.height_far(on.x, on.y), foot.y))
				_piece(tool, body, ends[0], ends[1], n == 0 or n == count - 1)
				walls += 1
				var turned: Basis = Basis.looking_at(ends[1] - ends[0])
				var at: Vector3 = (ends[0] + ends[1]) * 0.5
				var piece: float = ends[0].distance_to(ends[1]) + 0.02
				# Down into the bed, and the footway with the ground gone from under it.
				ParkMesh.box(tool, Vector3(at.x, (at.y + water - 1.4) * 0.5, at.z), Vector3(THICK, maxf(at.y - water + 1.4, 0.5), piece), CONCRETE, turned)
				var slab := Vector3(footway - 0.3, 0.3, piece)
				var lies: Vector3 = at - Vector3(out.x, 0.0, out.y) * slab.x * 0.5 - Vector3.UP * 0.03
				ParkMesh.box(tool, lies, slab, CONCRETE.darkened(0.06), turned)
				var box := BoxShape3D.new()
				box.size = slab
				var shape := CollisionShape3D.new()
				shape.shape = box
				shape.transform = Transform3D(turned, lies)
				body.add_child(shape)
			var face: Vector2 = middle + out * (float(bridge["half"]) + footway)
			var top: float = region.height_far(middle.x, middle.y) - BEAM
			if top - water > 0.25:
				ParkMesh.box(tool, Vector3(face.x, (top + water - 1.0) * 0.5, face.y), Vector3(THICK + 0.06, top - water + 1.0, minf(float(bridge["wide"]), long - 2.5)),
						Color(0.035, 0.035, 0.03), Basis.looking_at(Vector3(way.x, 0.0, way.y)))
				_pillars(tool, face, way, out, minf(float(bridge["wide"]), long - 2.5), top, water)
	_show(tool)


## A wide river is crossed in spans: pillars stand in the opening, each with a broader cap under the deck and a foot
## that parts the water.
func _pillars(tool: SurfaceTool, face: Vector2, way: Vector2, out: Vector2, wide: float, top: float, water: float) -> void:
	var spans: int = roundi(wide / SPAN)
	var turned: Basis = Basis.looking_at(Vector3(way.x, 0.0, way.y))
	for n: int in range(1, spans):
		var at: Vector2 = face + way * (float(n) / spans - 0.5) * wide + out * 0.3
		ParkMesh.box(tool, Vector3(at.x, (top + water - 1.4) * 0.5, at.y), Vector3(0.7, top - water + 1.4, 1.3), CONCRETE.darkened(0.08), turned)
		ParkMesh.box(tool, Vector3(at.x, top - 0.2, at.y), Vector3(0.9, 0.4, 2.6), CONCRETE, turned)
		ParkMesh.box(tool, Vector3(at.x, water - 0.2, at.y), Vector3(1.3, 0.8, 1.9), CONCRETE.darkened(0.3), turned)
		pillars += 1


func _show(tool: SurfaceTool) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = tool.commit()
	var look := ShaderMaterial.new()
	look.shader = load("res://world/park/weathered.gdshader")
	shown.material_override = look
	add_child(shown)


static func _piece(tool: SurfaceTool, body: StaticBody3D, from: Vector3, to: Vector3, last: bool) -> void:
	var along: Vector3 = to - from
	var turned: Basis = Basis.looking_at(along)
	var at: Vector3 = (from + to) * 0.5
	const SUNK: float = 1.6 # it goes on down the side of the bridge
	ParkMesh.box(tool, at + Vector3.UP * (HIGH - SUNK) * 0.5, Vector3(THICK, HIGH + SUNK, along.length() + 0.02), CONCRETE, turned)
	ParkMesh.box(tool, at + Vector3.UP * HIGH, Vector3(THICK + 0.14, 0.12, along.length() + 0.02), CONCRETE.lightened(0.08), turned)
	ParkMesh.box(tool, from + Vector3.UP * (HIGH + 0.22), Vector3(0.12, 0.5, 0.12), CONCRETE.darkened(0.1), turned)
	ParkMesh.box(tool, at + Vector3.UP * (HIGH + 0.45), Vector3(0.09, 0.09, along.length() + 0.02), Color(0.75, 0.74, 0.70), turned)
	if last:
		for n: int in 6:
			ParkMesh.box(tool, from + along * ((n + 0.5) / 6.0) + Vector3.UP * (HIGH * 0.5 + 0.05), Vector3(THICK + 0.03, HIGH - 0.12, along.length() / 6.0),
					Color(0.62, 0.05, 0.05) if n % 2 == 0 else Color(0.9, 0.9, 0.87), turned)
	var box := BoxShape3D.new()
	box.size = Vector3(THICK, HIGH + 0.5 + SUNK, along.length())
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.transform = Transform3D(turned, at + Vector3.UP * (HIGH + 0.5 - SUNK) * 0.5)
	body.add_child(shape)


static func _road_at(region: RegionMap, at: Vector2) -> PackedVector2Array:
	var best := PackedVector2Array()
	var least: float = 30.0
	for road: Dictionary in region.roads():
		if road["kind"] != "trunk":
			continue
		var line: PackedVector2Array = []
		for point: Array in road["points"]:
			line.append(Vector2(point[0], point[1]))
		for point: Vector2 in line:
			if point.distance_to(at) < least:
				least = point.distance_to(at)
				best = line
	return best
