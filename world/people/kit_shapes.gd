class_name KitShapes
extends RefCounted
## Makes one mesh of many small things: boxes with round edges, tubes and cylinders, each in its colour.

var _tool := SurfaceTool.new()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


## A box with edges rounded by `round_` m; fine: how many steps the rounding has.
func soft(size: Vector3, at: Variant, colour: Color, round_: float = 0.008, fine: int = 1) -> void:
	var place: Transform3D = at if at is Transform3D else Transform3D(Basis.IDENTITY, at)
	var half: Vector3 = size * 0.5
	round_ = minf(round_, minf(half.x, minf(half.y, half.z)) * 0.98)
	var inner: Vector3 = half - Vector3.ONE * round_
	for axis: int in 3:
		var u: int = (axis + 1) % 3
		var v: int = (axis + 2) % 3
		var us: PackedFloat32Array = _marks(half[u], round_, fine)
		var vs: PackedFloat32Array = _marks(half[v], round_, fine)
		for way: float in [-1.0, 1.0]:
			var spots: Array[Array] = []
			for a: float in us:
				for b: float in vs:
					var p := Vector3.ZERO
					p[axis] = half[axis] * way
					p[u] = a
					p[v] = b
					var core: Vector3 = p.clamp(-inner, inner)
					var out: Vector3 = (p - core).normalized()
					spots.append([place * (core + out * round_), (place.basis * out).normalized()])
			for i: int in us.size() - 1:
				for j: int in vs.size() - 1:
					var n: int = i * vs.size() + j
					_quad(spots[n], spots[n + 1], spots[n + vs.size() + 1], spots[n + vs.size()], colour)


static func _marks(half: float, round_: float, fine: int) -> PackedFloat32Array:
	var marks := PackedFloat32Array()
	for n: int in fine + 1:
		marks.append(-half + round_ * n / fine)
	for n: int in fine + 1:
		marks.append(half - round_ + round_ * n / fine)
	return marks


## A pipe along these points; flat: how much wider than thick it is, across `up`.
func tube(points: PackedVector3Array, radius: float, colour: Color, sides: int = 8, flat: float = 1.0, up: Vector3 = Vector3.UP) -> void:
	var last: Array[Array] = []
	for n: int in points.size():
		var along: Vector3 = (points[mini(n + 1, points.size() - 1)] - points[maxi(n - 1, 0)]).normalized()
		var across: Vector3 = along.cross(up)
		if across.length() < 0.05:
			across = along.cross(Vector3.RIGHT)
		across = across.normalized()
		var over: Vector3 = across.cross(along)
		var ring: Array[Array] = []
		for k: int in sides + 1:
			var turn: float = TAU * k / sides
			ring.append([points[n] + (across * cos(turn) * flat + over * sin(turn)) * radius, (across * cos(turn) / flat + over * sin(turn)).normalized()])
		if n == 0 or n == points.size() - 1:
			var out: Vector3 = -along if n == 0 else along
			for k: int in sides:
				_three([points[n], out], [ring[k][0], out], [ring[k + 1][0], out], colour)
		if n > 0:
			for k: int in sides:
				_quad(last[k], last[k + 1], ring[k + 1], ring[k], colour)
		last = ring


func cylinder(a: Vector3, b: Vector3, radius: float, colour: Color, sides: int = 16) -> void:
	tube(PackedVector3Array([a, b]), radius, colour, sides)


## Points on a smooth line through these.
static func smooth(through: PackedVector3Array, steps: int = 6) -> PackedVector3Array:
	var points := PackedVector3Array()
	for n: int in through.size() - 1:
		var before: Vector3 = through[maxi(n - 1, 0)]
		var after: Vector3 = through[mini(n + 2, through.size() - 1)]
		for k: int in steps:
			points.append(through[n].cubic_interpolate(through[n + 1], before, after, float(k) / steps))
	points.append(through[-1])
	return points


func _quad(a: Array, b: Array, c: Array, d: Array, colour: Color) -> void:
	_three(a, b, c, colour)
	_three(a, c, d, colour)


func _three(a: Array, b: Array, c: Array, colour: Color) -> void:
	var face: Vector3 = ((a[0] as Vector3) - c[0]).cross((a[0] as Vector3) - b[0])
	if face.length_squared() < 1e-16:
		return
	for one: Array in ([a, b, c] if face.dot((a[1] as Vector3) + b[1] + c[1]) > 0.0 else [a, c, b]):
		_tool.set_color(colour)
		_tool.set_normal(one[1])
		_tool.add_vertex(one[0])


func mesh(look: Material) -> ArrayMesh:
	_tool.index()
	var made: ArrayMesh = _tool.commit()
	made.surface_set_material(0, look)
	return made


func part(look: Material) -> MeshInstance3D:
	var one := MeshInstance3D.new()
	one.mesh = mesh(look)
	return one


static func look(rough: float, metal: float = 0.0, glows: float = 0.0) -> StandardMaterial3D:
	var it := StandardMaterial3D.new()
	it.vertex_color_use_as_albedo = true
	it.vertex_color_is_srgb = true
	it.roughness = rough
	it.metallic = metal
	if glows > 0.0:
		it.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		it.albedo_color = Color.WHITE * glows
	return it
