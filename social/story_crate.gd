class_name StoryCrate
extends MeshInstance3D
## The fish seller's crate, small enough to carry in both hands: slats, a bed of leaves and tilapia.
## Its origin is in the middle of the bottom.

const SIZE := Vector3(0.44, 0.16, 0.30) ## m


func _init() -> void:
	var made := ArrayMesh.new()
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(wood, Vector3(SIZE.x, 0.014, SIZE.z), Vector3(0.0, 0.007, 0.0))
	for high: float in [0.045, 0.115]:
		for way: float in [-1.0, 1.0]:
			_box(wood, Vector3(SIZE.x, 0.046, 0.012), Vector3(0.0, high, way * (SIZE.z * 0.5 - 0.006)))
			_box(wood, Vector3(0.012, 0.046, SIZE.z - 0.024), Vector3(way * (SIZE.x * 0.5 - 0.006), high, 0.0))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_box(wood, Vector3(0.024, SIZE.y, 0.024), Vector3(x * (SIZE.x * 0.5 - 0.022), SIZE.y * 0.5, z * (SIZE.z * 0.5 - 0.022)))
	_add(made, wood, Color(0.42, 0.28, 0.15))
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(leaves, Vector3(SIZE.x - 0.03, 0.085, SIZE.z - 0.03), Vector3(0.0, 0.056, 0.0))
	_add(made, leaves, Color(0.09, 0.22, 0.05))
	mesh = made
	var fish: Mesh = Food.whole(&"tilapia", 0, true)
	for n: int in 4:
		var one := MeshInstance3D.new()
		one.mesh = fish
		one.material_override = Food.paint()
		one.transform = Transform3D(Basis(Vector3.UP, 0.12 * (n - 1.5) + (PI if n % 2 == 1 else 0.0)) * Basis(Vector3.RIGHT, -PI / 2.0),
				Vector3(0.02 * (n % 2), 0.118 + 0.004 * n, -0.093 + 0.062 * n))
		add_child(one)


static func _box(into: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	into.append_from(box, 0, Transform3D(Basis.IDENTITY, at))


static func _add(mesh_: ArrayMesh, tool: SurfaceTool, colour: Color) -> void:
	tool.commit(mesh_)
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = 0.75
	mesh_.surface_set_material(mesh_.get_surface_count() - 1, look)
