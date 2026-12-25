class_name WeaponModel
extends MeshInstance3D
## What a weapon of the catalogue looks like, built from plain shapes at its real length. The origin is
## in the middle of the grip, where the right hand closes; it points along -z.

const STEEL := 0
const DARK := 1
const WOOD := 2
const BRIGHT := 3

static var _made: Dictionary[StringName, ArrayMesh] = {}
static var _looks: Array[StandardMaterial3D] = []

var def: WeaponDef


func _init(p_def: WeaponDef) -> void:
	def = p_def
	name = "Weapon"
	if not _made.has(def.id):
		_made[def.id] = _build(def)
	mesh = _made[def.id]


## Whether it goes to the shoulder.
static func is_long(d: WeaponDef) -> bool:
	return d.category in [WeaponDef.Category.SHOTGUN, WeaponDef.Category.SMG, WeaponDef.Category.RIFLE, WeaponDef.Category.MARKSMAN]


## From the grip to the end of the butt, m.
static func butt(d: WeaponDef) -> float:
	return 0.34 if d.category != WeaponDef.Category.SMG else 0.24


## Where the left hand holds a long one, under its fore-end.
static func fore_end(d: WeaponDef) -> Vector3:
	return Vector3(0.0, 0.035, -minf((d.length_m - butt(d)) * 0.50, 0.30))


static func muzzle(d: WeaponDef) -> Vector3:
	if is_long(d):
		return Vector3(0.0, 0.085, -(d.length_m - butt(d)))
	return Vector3(0.0, 0.075, -(d.length_m - 0.05)) if not d.is_melee() else Vector3(0.0, 0.0, -d.length_m * 0.8)


static func _build(d: WeaponDef) -> ArrayMesh:
	var parts: Array[SurfaceTool] = []
	for look: int in 4:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		parts.append(tool)
	var end: float = -muzzle(d).z
	match d.category:
		WeaponDef.Category.MELEE:
			_stick(parts, d)
		WeaponDef.Category.LESS_LETHAL:
			if d.id == &"pepper_spray":
				_tube(parts[DARK], 0.018, 0.10, Vector3(0.0, 0.0, 0.0), Vector3.UP)
				_tube(parts[BRIGHT], 0.012, 0.025, Vector3(0.0, 0.062, 0.0), Vector3.UP)
			else:
				_tube(parts[DARK], 0.018, d.length_m, Vector3(0.0, 0.0, -d.length_m * 0.32))
				_tube(parts[BRIGHT], 0.020, 0.03, Vector3(0.0, 0.0, -d.length_m * 0.80))
				_tube(parts[STEEL], 0.026, 0.012, Vector3(0.0, 0.0, -0.075))
		WeaponDef.Category.SIDEARM, WeaponDef.Category.SIGNAL:
			_pistol(parts, d, end)
		_:
			_long(parts, d, end)
	var mesh_ := ArrayMesh.new()
	for look: int in 4:
		parts[look].generate_normals()
		var before: int = mesh_.get_surface_count()
		parts[look].commit(mesh_)
		if mesh_.get_surface_count() > before:
			mesh_.surface_set_material(before, _look(look))
	return mesh_


static func _stick(parts: Array[SurfaceTool], d: WeaponDef) -> void:
	match d.id:
		&"panga":
			_tube(parts[WOOD], 0.016, 0.13, Vector3.ZERO)
			_block(parts[BRIGHT], Vector3(0.003, 0.055, 0.40), Vector3(0.0, 0.004, -0.265))
			_block(parts[BRIGHT], Vector3(0.003, 0.075, 0.12), Vector3(0.0, -0.004, -0.44))
		&"pipe_wrench":
			_tube(parts[STEEL], 0.014, 0.38, Vector3(0.0, 0.0, -0.13))
			_block(parts[STEEL], Vector3(0.026, 0.07, 0.04), Vector3(0.0, 0.012, -0.33))
			_block(parts[STEEL], Vector3(0.024, 0.02, 0.05), Vector3(0.0, 0.05, -0.36))
		&"rungu":
			_tube(parts[WOOD], 0.014, 0.44, Vector3(0.0, 0.0, -0.16))
			_ball(parts[WOOD], 0.042, Vector3(0.0, 0.0, -0.40))
		&"bakora":
			_tube(parts[WOOD], 0.013, maxf(d.length_m, 0.8), Vector3(0.0, 0.0, -maxf(d.length_m, 0.8) * 0.36))


static func _pistol(parts: Array[SurfaceTool], d: WeaponDef, end: float) -> void:
	var up: float = 0.075
	# The grip leans back; slide, frame, guard, sights.
	_block(parts[DARK], Vector3(0.030, 0.105, 0.046), Vector3(0.0, -0.002, 0.006), Basis(Vector3.RIGHT, 0.26))
	if d.category == WeaponDef.Category.SIGNAL:
		_tube(parts[BRIGHT], 0.021, end, Vector3(0.0, up, -end * 0.5 + 0.01))
		_block(parts[DARK], Vector3(0.034, 0.04, 0.06), Vector3(0.0, up - 0.012, 0.0))
	else:
		var slide: float = minf(end, 0.19) + 0.035
		_block(parts[STEEL], Vector3(0.027, 0.032, slide), Vector3(0.0, up, -slide * 0.5 + 0.035))
		_block(parts[DARK], Vector3(0.026, 0.020, slide * 0.86), Vector3(0.0, up - 0.025, -slide * 0.43 + 0.02))
		if end > slide:
			_tube(parts[DARK], 0.017, end - slide + 0.05, Vector3(0.0, up, -(end + slide) * 0.5 + 0.01))
		_block(parts[DARK], Vector3(0.004, 0.007, 0.006), Vector3(0.0, up + 0.019, -slide + 0.045))
		for s: float in [-1.0, 1.0]:
			_block(parts[DARK], Vector3(0.005, 0.007, 0.006), Vector3(s * 0.007, up + 0.019, 0.022))
	_guard(parts[DARK], up)


static func _guard(tool: SurfaceTool, up: float) -> void:
	_block(tool, Vector3(0.008, 0.004, 0.056), Vector3(0.0, up - 0.068, -0.048))
	_block(tool, Vector3(0.008, 0.034, 0.004), Vector3(0.0, up - 0.052, -0.076))
	_block(tool, Vector3(0.005, 0.022, 0.006), Vector3(0.0, up - 0.045, -0.042), Basis(Vector3.RIGHT, -0.3))


static func _long(parts: Array[SurfaceTool], d: WeaponDef, end: float) -> void:
	var up: float = 0.085
	var back: float = butt(d)
	var wooden: bool = d.id in [&"double_barrel", &"marksman_rifle", &"pump_shotgun"]
	var stock: SurfaceTool = parts[WOOD if wooden else DARK]
	_block(parts[STEEL], Vector3(0.042, 0.062, 0.21), Vector3(0.0, up - 0.012, -0.055))
	_guard(parts[DARK], up)
	if wooden:
		# One piece from the wrist to the butt, dropping towards it.
		_block(stock, Vector3(0.036, 0.046, 0.15), Vector3(0.0, 0.032, 0.085), Basis(Vector3.RIGHT, 0.30))
		_block(stock, Vector3(0.040, 0.095, back - 0.12), Vector3(0.0, 0.014, back * 0.5 + 0.055), Basis(Vector3.RIGHT, 0.07))
	else:
		_block(stock, Vector3(0.030, 0.105, 0.044), Vector3(0.0, -0.004, 0.008), Basis(Vector3.RIGHT, 0.30))
		_tube(parts[STEEL], 0.014, back - 0.06, Vector3(0.0, up - 0.012, back * 0.5 + 0.02))
		_block(stock, Vector3(0.034, 0.10, 0.10), Vector3(0.0, up - 0.045, back - 0.05))
	_block(parts[DARK], Vector3(0.040, 0.11, 0.018), Vector3(0.0, 0.022 if wooden else up - 0.045, back))
	var hold: Vector3 = fore_end(d)
	var fore: SurfaceTool = stock
	_block(fore, Vector3(0.042, 0.044, 0.21), Vector3(0.0, hold.y + 0.026, hold.z))
	if d.id == &"double_barrel":
		for s: float in [-1.0, 1.0]:
			_tube(parts[STEEL], 0.0125, end - 0.12, Vector3(s * 0.0125, up, -(end + 0.12) * 0.5))
		return
	var bore: float = 0.0135 if d.category == WeaponDef.Category.SHOTGUN else 0.0095
	_tube(parts[STEEL], bore, end - 0.13, Vector3(0.0, up, -(end + 0.13) * 0.5))
	match d.id:
		&"pump_shotgun":
			_tube(parts[STEEL], 0.012, end * 0.78 - 0.13, Vector3(0.0, up - 0.028, -(end * 0.78 + 0.13) * 0.5))
		&"marksman_rifle":
			_tube(parts[DARK], 0.017, 0.26, Vector3(0.0, up + 0.052, -0.06))
			_tube(parts[DARK], 0.025, 0.05, Vector3(0.0, up + 0.052, -0.20))
			_tube(parts[DARK], 0.022, 0.04, Vector3(0.0, up + 0.052, 0.07))
			for z: float in [-0.12, 0.02]:
				_block(parts[STEEL], Vector3(0.016, 0.034, 0.018), Vector3(0.0, up + 0.026, z))
			_tube(parts[BRIGHT], 0.006, 0.05, Vector3(0.042, up - 0.006, 0.02), Vector3(1.0, -0.5, 0.0))
			_block(parts[DARK], Vector3(0.028, 0.05, 0.07), Vector3(0.0, up - 0.065, -0.10))
		_:
			var curved: float = 0.17 if d.category == WeaponDef.Category.RIFLE else 0.20
			_block(parts[DARK], Vector3(0.024, curved, 0.056), Vector3(0.0, up - 0.045 - curved * 0.5, -0.115), Basis(Vector3.RIGHT, -0.18))
			_block(parts[DARK], Vector3(0.018, 0.012, 0.26), Vector3(0.0, up + 0.026, -0.10))
			_block(parts[DARK], Vector3(0.006, 0.045, 0.012), Vector3(0.0, up + 0.022, -end + 0.05))
			_block(parts[DARK], Vector3(0.022, 0.026, 0.02), Vector3(0.0, up + 0.040, 0.0))
			_tube(parts[DARK], bore + 0.004, 0.05, Vector3(0.0, up, -end + 0.02))


static func _block(into: SurfaceTool, size: Vector3, at: Vector3, turned := Basis.IDENTITY) -> void:
	var box := BoxMesh.new()
	box.size = size
	into.append_from(box, 0, Transform3D(turned, at))


static func _ball(into: SurfaceTool, radius: float, at: Vector3) -> void:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = 14
	ball.rings = 8
	into.append_from(ball, 0, Transform3D(Basis.IDENTITY, at))


static func _tube(into: SurfaceTool, radius: float, long: float, at: Vector3, along := Vector3.FORWARD) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = long
	tube.radial_segments = 14
	tube.rings = 0
	var y: Vector3 = along.normalized()
	var x: Vector3 = y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	into.append_from(tube, 0, Transform3D(Basis(x, y, x.cross(y)), at))


static func _look(which: int) -> StandardMaterial3D:
	if _looks.is_empty():
		for one: Array in [[Color(0.10, 0.105, 0.115), 0.85, 0.36], [Color(0.035, 0.036, 0.04), 0.0, 0.62],
				[Color(0.27, 0.13, 0.055), 0.0, 0.48], [Color(0.62, 0.62, 0.60), 0.8, 0.34]]:
			var look := StandardMaterial3D.new()
			look.albedo_color = one[0]
			look.metallic = one[1]
			look.roughness = one[2]
			_looks.append(look)
	return _looks[which]
