class_name RoadParapets
extends Node3D
## The concrete walls along a road bridge, with posts, a pipe rail on top and striped ends, as solid as they look.
## Told where by "bridges" in the place's place.json: {"at": [x, z], "long": m}.

const ASIDE: float = 5.5 ## m from the middle of the highway
const HIGH: float = 0.85
const THICK: float = 0.28
const PIECE: float = 4.0 ## m
const CONCRETE := Color(0.66, 0.64, 0.59)

var walls: int = 0 ## pieces that stand


static func put_on(region: RegionMap) -> RoadParapets:
	if region.bridges().is_empty():
		return null
	var made := RoadParapets.new()
	made.name = "Parapets"
	region.add_child(made)
	for bridge: Dictionary in region.bridges():
		made.build(region, Vector2(bridge["at"][0], bridge["at"][1]), float(bridge["long"]))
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
