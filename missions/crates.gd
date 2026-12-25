class_name Crates
extends MeshInstance3D
## Two crates of greens and tomatoes roped behind the saddle. In the bike's space; the origin is where
## they stand.

const SIZE: Vector3 = Vector3(0.46, 0.20, 0.34) ## m, one crate

static var _made: ArrayMesh


func _init() -> void:
	name = "Crates"
	mesh = _build()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


static func _build() -> ArrayMesh:
	if _made != null:
		return _made
	_made = ArrayMesh.new()
	var random := RandomNumberGenerator.new()
	random.seed = 5
	for layer: int in 2:
		var floor_at: float = layer * (SIZE.y + 0.012)
		var crate := SurfaceTool.new()
		crate.begin(Mesh.PRIMITIVE_TRIANGLES)
		_box(crate, Vector3(SIZE.x, 0.012, SIZE.z), Vector3(0.0, floor_at + 0.006, 0.0))
		# Three slats a side, and posts at the corners.
		for slat: int in 3:
			var y: float = floor_at + 0.035 + slat * 0.065
			for s: float in [-1.0, 1.0]:
				_box(crate, Vector3(SIZE.x, 0.046, 0.012), Vector3(0.0, y, s * (SIZE.z * 0.5 - 0.006)))
				_box(crate, Vector3(0.012, 0.046, SIZE.z - 0.024), Vector3(s * (SIZE.x * 0.5 - 0.006), y, 0.0))
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				_box(crate, Vector3(0.024, SIZE.y, 0.024), Vector3(x * (SIZE.x * 0.5 - 0.022), floor_at + SIZE.y * 0.5, z * (SIZE.z * 0.5 - 0.022)))
		_add(crate, Color(0.10, 0.27, 0.50) if layer == 0 else Color(0.60, 0.42, 0.24), 0.62)
	var tomatoes := SurfaceTool.new()
	tomatoes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ball := SphereMesh.new()
	ball.radial_segments = 10
	ball.rings = 5
	ball.radius = 0.034
	ball.height = 0.058
	var top: float = 2.0 * SIZE.y
	for x: int in 6:
		for z: int in 4:
			var at := Vector3(-0.185 + x * 0.034 + random.randf_range(-0.004, 0.004), top - 0.012 + random.randf_range(0.0, 0.014), -0.115 + z * 0.076)
			tomatoes.append_from(ball, 0, Transform3D(Basis(Vector3.UP, random.randf() * TAU), at))
	_add(tomatoes, Color(0.72, 0.09, 0.05), 0.3)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Sukuma wiki: bunches of broad leaves standing over the rim, each bent in the middle.
	for leaf: int in 60:
		var foot := Vector3(random.randf_range(0.04, 0.19), top - 0.04, random.randf_range(-0.13, 0.13))
		var turn := Basis(Vector3.UP, random.randf() * TAU) * Basis(Vector3.RIGHT, random.randf_range(0.15, 1.0))
		var long: float = random.randf_range(0.11, 0.18)
		var wide: float = long * 0.42
		var points: Array[Vector3] = [Vector3.ZERO, Vector3(-wide, long * 0.5, 0.012), Vector3(0.0, long * 0.55, -0.012), Vector3(wide, long * 0.5, 0.012), Vector3(0.0, long, 0.035)]
		for corner: int in [0, 1, 2, 0, 2, 3, 1, 4, 2, 2, 4, 3]:
			leaves.add_vertex(foot + turn * points[corner])
	leaves.generate_normals()
	_add(leaves, Color(0.10, 0.27, 0.06), 0.55, true)
	var rope := SurfaceTool.new()
	rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-0.12, 0.12]:
		for s: float in [-1.0, 1.0]:
			_box(rope, Vector3(0.012, 2.0 * SIZE.y + 0.03, 0.008), Vector3(x, SIZE.y, s * (SIZE.z * 0.5 + 0.006)))
	_add(rope, Color(0.05, 0.05, 0.05), 0.8)
	return _made


static func _box(into: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	into.append_from(box, 0, Transform3D(Basis.IDENTITY, at))


static func _add(tool: SurfaceTool, colour: Color, rough: float, both_sides: bool = false) -> void:
	tool.commit(_made)
	var look := StandardMaterial3D.new()
	look.albedo_color = colour
	look.roughness = rough
	if both_sides:
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
	_made.surface_set_material(_made.get_surface_count() - 1, look)
