class_name Railway
extends Node3D
## The standard gauge railway of a place, where its map has one: the track on its banks, the bridges, and the
## trains. The banks and cuttings themselves are part of the ground (see world/region/source/rail.js).

const CHUNK: int = 24 ## pieces of track that change their level of detail together
const DETAIL_TO: float = 240.0
const TRACK_TO: float = 1800.0

var line: PackedVector3Array = [] ## the top of the rails, from north to south
var bridges: Array = [] ## [from, to] of the points between which it runs on one
var trains: Trains


## Puts it up on a place that has one.
static func put_on(region: RegionMap) -> Railway:
	if region.rail().is_empty():
		return null
	var made := Railway.new()
	made.name = "Railway"
	region.add_child(made)
	made.setup(region)
	return made


func setup(region: RegionMap) -> void:
	var about: Dictionary = region.rail()[0]
	for point: Array in about["points"]:
		line.append(Vector3(point[0], point[1], point[2]))
	bridges = about["bridges"]
	var clear: Array = region.roads().duplicate()
	var ridden: Array = []
	for at: Vector3 in region.trail_points():
		ridden.append([at.x, at.z])
	clear.append({"points": ridden})
	for bridge: Array in bridges:
		var viaduct := ParkViaduct.new()
		add_child(viaduct)
		viaduct.build(line.slice(int(bridge[0]), int(bridge[1]) + 1), region.height_far, clear, true)
	if DisplayServer.get_name() != "headless":
		_build_track()
	trains = Trains.new()
	trains.name = "Trains"
	add_child(trains)
	trains.setup(line)


func on_bridge(point: int) -> bool:
	return bridges.any(func(bridge: Array) -> bool: return point >= int(bridge[0]) and point < int(bridge[1]))


func _build_track() -> void:
	var look := ShaderMaterial.new()
	look.shader = load("res://world/park/weathered.gdshader")
	var near: ArrayMesh = _piece(true)
	var far: ArrayMesh = _piece(false)
	var run: Array[Transform3D] = []
	for n: int in line.size() - 1:
		if not on_bridge(n):
			var along: Vector3 = line[n + 1] - line[n]
			var right: Vector3 = Vector3.UP.cross(along).normalized()
			run.append(Transform3D(Basis(right, along.cross(right).normalized(), along), line[n]))
		if run.size() >= CHUNK or not run.is_empty() and (on_bridge(n) or n == line.size() - 2):
			_many(near, run, 0.0, DETAIL_TO, look)
			_many(far, run, DETAIL_TO, TRACK_TO, look)
			run.clear()


func _many(mesh: Mesh, at: Array[Transform3D], from: float, to: float, look: Material) -> void:
	var middle: Vector3 = at[at.size() / 2].origin
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = at.size()
	for n: int in at.size():
		many.set_instance_transform(n, at[n].translated(-middle))
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.position = middle
	shown.material_override = look
	shown.visibility_range_begin = from
	shown.visibility_range_end = to
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)


## The track between two points, z from 0 to 1: stones, sleepers and rails.
static func _piece(detailed: bool) -> ArrayMesh:
	var stone := Color(0.40, 0.37, 0.34)
	var rust := Color(0.34, 0.24, 0.19)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	ParkMesh.extrude(tool, PackedVector2Array([Vector2(-2.7, -0.75), Vector2(2.7, -0.75), Vector2(1.65, -0.2), Vector2(-1.65, -0.2)]), 0.0, 1.0, stone)
	if not detailed:
		ParkMesh.box(tool, Vector3(0.0, -0.1, 0.5), Vector3(1.9, 0.16, 1.0), rust.lerp(stone, 0.5))
		return tool.commit()
	for side: float in [-1.0, 1.0]:
		ParkMesh.box(tool, Vector3(side * 0.75, -0.13, 0.5), Vector3(0.15, 0.04, 1.0), rust)
		ParkMesh.box(tool, Vector3(side * 0.75, -0.055, 0.5), Vector3(0.07, 0.11, 1.0), Color(0.55, 0.50, 0.46))
	for n: int in 12:
		ParkMesh.box(tool, Vector3(0.0, -0.2, (n + 0.5) / 12.0), Vector3(2.5, 0.12, 0.035), Color(0.55, 0.53, 0.48))
	return tool.commit()
