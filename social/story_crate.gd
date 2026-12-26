class_name StoryCrate
extends MeshInstance3D
## The fish seller's crate, small enough to carry in both hands: worn slats, a bed of leaves and
## fresh tilapia. Its origin is in the middle of the bottom.

const SIZE := Vector3(0.44, 0.16, 0.30) ## m
const LEAVES: int = 11

var _tool := SurfaceTool.new()
var _luck := RandomNumberGenerator.new()


func _init() -> void:
	_luck.seed = 7
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_slat(Vector3(SIZE.x, 0.014, SIZE.z), Vector3(0.0, 0.007, 0.0))
	for high: float in [0.045, 0.115]:
		for way: float in [-1.0, 1.0]:
			_slat(Vector3(SIZE.x, 0.046, 0.012), Vector3(0.0, high, way * (SIZE.z * 0.5 - 0.006)))
			_slat(Vector3(0.012, 0.046, SIZE.z - 0.024), Vector3(way * (SIZE.x * 0.5 - 0.006), high, 0.0))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_slat(Vector3(0.024, SIZE.y, 0.024), Vector3(x * (SIZE.x * 0.5 - 0.022), SIZE.y * 0.5, z * (SIZE.z * 0.5 - 0.022)))
	for n: int in LEAVES:
		var along: float = lerpf(-0.15, 0.15, float(n % 6) / 5.0)
		var turn := Basis(Vector3.UP, _luck.randf_range(-0.5, 0.5) + (PI if n % 2 == 1 else 0.0))
		_leaf(Transform3D(turn, Vector3(along, 0.090 + 0.0015 * n, 0.02 * (-1.0 if n % 2 == 0 else 1.0))))
	_tool.generate_normals()
	_tool.generate_tangents()
	mesh = _tool.commit()
	var paint: StandardMaterial3D = MarketAtlas.goods_material()
	material_override = paint
	var fish: Mesh = Food.model(&"tilapia", 0, 16, 12, &"tilapia")
	for n: int in 4:
		var one := MeshInstance3D.new()
		one.mesh = fish
		one.material_override = paint
		one.transform = Transform3D(Basis(Vector3.UP, 0.12 * (n - 1.5) + (PI if n % 2 == 1 else 0.0)) * Basis(Vector3.RIGHT, -PI / 2.0),
				Vector3(0.02 * (n % 2), 0.122 + 0.004 * n, -0.093 + 0.062 * n))
		add_child(one)


## A piece of wood, the grain along its longest side, every one from another shade.
func _slat(size: Vector3, at: Vector3) -> void:
	var picture: Rect2 = MarketAtlas.goods(&"wood")
	_tool.set_color(Color.WHITE.darkened(_luck.randf_range(0.0, 0.25)))
	for axis: int in 3:
		var a: int = (axis + 1) % 3
		var b: int = (axis + 2) % 3
		if size[b] > size[a]:
			var swap: int = a
			a = b
			b = swap
		for way: float in [-1.0, 1.0]:
			var corners: Array[Vector3] = []
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var p := Vector3.ZERO
				p[axis] = way * size[axis] * 0.5
				p[a] = (corner.x - 0.5) * size[a]
				p[b] = (corner.y - 0.5) * size[b]
				corners.append(at + p)
			var out := Vector3.ZERO
			out[axis] = way
			_quad(corners, [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], picture, out)


## A leaf across the crate, its edges curled up.
func _leaf(at: Transform3D) -> void:
	var picture: Rect2 = MarketAtlas.goods(&"sukuma")
	_tool.set_color(Color.WHITE.darkened(_luck.randf_range(0.0, 0.3)))
	for row: int in 5:
		for side: int in 4:
			var corners: Array[Vector3] = []
			var places: Array[Vector2] = []
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var u: float = (side + corner.x) / 4.0
				var v: float = (row + corner.y) / 5.0
				var wide: float = 0.055 * pow(maxf(sin(PI * clampf(v * 0.88 + 0.07, 0.0, 1.0)), 0.0), 0.75)
				var across: float = u * 2.0 - 1.0
				corners.append(at * Vector3(across * wide, 0.016 * across * across + 0.006 * sin(v * 9.0 + u * 5.0), (v - 0.5) * 0.24))
				places.append(Vector2(u, v))
			_quad(corners, places, picture, Vector3.UP)


func _quad(corners: Array[Vector3], places: Array, picture: Rect2, out: Vector3) -> void:
	var order: Array = [0, 1, 2, 0, 2, 3]
	# Godot's front is clockwise.
	if (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(out) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for n: int in order:
		_tool.set_smooth_group(0xFFFFFFFF)
		_tool.set_uv(picture.position + (places[n] as Vector2) * picture.size)
		_tool.add_vertex(corners[n])
