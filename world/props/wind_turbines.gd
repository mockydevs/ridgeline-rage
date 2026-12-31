class_name WindTurbines
extends Node3D
## The wind farm on the Ngong Hills: white towers with three blades each, turning slowly in the wind.
## Told where by "turbines" in place.json: {at: [[x, z], ...], facing: degrees from north, clockwise}.
## The measures are those of the 850 kW machines that stand there: the hub 49 m up, the rotor 52 m across.

const HUB: float = 49.0
const BLADE: float = 26.0
const BEFORE: float = 3.4 ## m from the middle of the tower to the rotor

static var _paint: StandardMaterial3D
static var _spin: ShaderMaterial


static func put_on(region: Node3D, told: Dictionary, ground: Callable) -> WindTurbines:
	if told.is_empty():
		return null
	var made := WindTurbines.new()
	made.name = "WindTurbines"
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.albedo_color = Color(0.86, 0.87, 0.87)
		_paint.roughness = 0.45
		_spin = ShaderMaterial.new()
		_spin.shader = load("res://world/props/wind_rotor.gdshader")
	var places: Array[Transform3D] = []
	for at: Array in told["at"]:
		places.append(place(at, float(told.get("facing", 90.0)), ground))
	made._stand(tower_mesh(), places, _paint)
	made._stand(rotor_mesh(), places, _spin)
	var shape := CylinderShape3D.new()
	shape.radius = 1.6
	shape.height = 12.0
	var body := StaticBody3D.new()
	body.name = "Towers"
	for foot: Transform3D in places:
		var solid := CollisionShape3D.new()
		solid.shape = shape
		solid.position = foot.origin + Vector3.UP * 5.0
		body.add_child(solid)
	made.add_child(body)
	region.add_child(made)
	return made


## Where one stands: its foot a little in the ground, its rotor (the model's -Z) to the wind.
static func place(at: Array, facing: float, ground: Callable) -> Transform3D:
	var foot := Vector3(at[0], float(ground.call(Vector3(at[0], 0.0, at[1]))) - 0.6, at[1])
	return Transform3D(Basis(Vector3.UP, -deg_to_rad(facing)), foot)


func _stand(mesh: Mesh, places: Array[Transform3D], look: Material) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for n: int in places.size():
		many.set_instance_transform(n, places[n])
	var shown := MultiMeshInstance3D.new()
	shown.multimesh = many
	shown.material_override = look
	add_child(shown)


## The tower, the housing of the generator on top of it and the footing.
static func tower_mesh() -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ring_wall(made, [[-1.0, 2.6], [0.9, 2.6], [0.9, 1.5], [HUB - 1.4, 1.05], [HUB - 1.4, 0.0]], 20)
	made.generate_normals()
	made.index() # what is added next has an index
	var housing := BoxMesh.new()
	housing.size = Vector3(2.9, 2.9, 7.4)
	made.append_from(housing, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, HUB, 1.3)))
	return made.commit()


## Three blades and the nose, round the middle of the hub, turned by the shader. They lie in the plane of X and Y.
static func rotor_mesh() -> ArrayMesh:
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	made.set_smooth_group(-1)
	# From the root out: how far, how wide, how thick, the twist in degrees.
	var cuts: Array = [[0.6, 0.9, 0.9, 40.0], [2.2, 1.0, 0.8, 34.0], [5.5, 2.3, 0.5, 20.0], [12.0, 1.6, 0.3, 9.0], [20.0, 1.0, 0.18, 3.0], [BLADE, 0.25, 0.06, 0.0]]
	for blade: int in 3:
		var turn := Basis(Vector3.BACK, TAU * blade / 3.0)
		for n: int in cuts.size() - 1:
			var near: PackedVector3Array = _cut(cuts[n], turn)
			var far: PackedVector3Array = _cut(cuts[n + 1], turn)
			for k: int in 4:
				var next: int = (k + 1) % 4
				for corner: Vector3 in [near[k], far[k], far[next], near[k], far[next], near[next]]:
					made.add_vertex(corner)
	made.generate_normals()
	made.index() # what is added next has an index
	var nose := SphereMesh.new()
	nose.radius = 1.25
	nose.height = 3.0
	nose.radial_segments = 14
	nose.rings = 7
	made.append_from(nose, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	return made.commit()


static func _cut(told: Array, turn: Basis) -> PackedVector3Array:
	var twist := Basis(Vector3.UP, deg_to_rad(told[3]))
	var out := PackedVector3Array()
	for side: Vector2 in [Vector2(-0.35, 0.0), Vector2(0.0, 0.5), Vector2(0.65, 0.0), Vector2(0.0, -0.5)]:
		out.append(turn * (twist * Vector3(side.x * float(told[1]), 0.0, side.y * float(told[2])) + Vector3.UP * float(told[0])))
	return out


## A wall round the axis through [height, radius] pairs.
static func _ring_wall(made: SurfaceTool, line: Array, sides: int) -> void:
	for n: int in line.size() - 1:
		made.set_smooth_group(n)
		for side: int in sides:
			var a := Vector3.BACK.rotated(Vector3.UP, TAU * side / sides)
			var b := Vector3.BACK.rotated(Vector3.UP, TAU * (side + 1) / sides)
			var low: Array = line[n]
			var high: Array = line[n + 1]
			var quad: Array[Vector3] = [a * float(low[1]) + Vector3.UP * float(low[0]), b * float(low[1]) + Vector3.UP * float(low[0]),
					b * float(high[1]) + Vector3.UP * float(high[0]), a * float(high[1]) + Vector3.UP * float(high[0])]
			for corner: int in [0, 2, 1, 0, 3, 2]:
				made.add_vertex(quad[corner])
