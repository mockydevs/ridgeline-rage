extends MeshInstance3D
## Bolt-on parts in vehicle space. Bake the static fittings into one vertex-coloured
## surface on selection. Only the auxiliary lamp lenses need a separate material.

const BLACK := Color("222a31")
const STEEL := Color("89959f")
const CHROME := Color("d9e2e3")
const RUBBER := Color("12191d")
const AMBER := Color("ff9a31")
var body := SurfaceTool.new()
var glass := SurfaceTool.new()
var lens: StandardMaterial3D
var nose: float
var roof: float
var long_cab: bool


func fit(options: Array, sleeper: bool = false, low_roof: bool = false) -> void:
	name = "TruckEquipment"
	long_cab = sleeper
	nose = -3.34 if sleeper else -3.65
	roof = (3.78 if low_roof else 3.88) if sleeper else 2.98
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bumper(options[0])
	_lights(options[1])
	_horns(options[2])
	_trim(options[3])
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.metallic = .42
	metal.roughness = .32
	body.set_material(metal)
	var assembled := body.commit()
	if options[1] != 0:
		lens = StandardMaterial3D.new()
		lens.albedo_color = Color("a6c4d2")
		lens.emission_enabled = true
		lens.emission = Color("fff3cb") if options[1] == 1 else Color("d8f2ff")
		lens.emission_energy_multiplier = 0.0
		glass.set_material(lens)
		glass.commit(assembled)
	mesh = assembled
	body = null
	glass = null


func light(on: bool) -> void:
	if lens != null:
		lens.emission_energy_multiplier = 3.5 if on else 0.0


func _piece(shape: PrimitiveMesh, at: Vector3, orientation: Basis, tint: Color, lit: bool = false) -> void:
	var arrays := shape.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var target := glass if lit else body
	target.set_color(tint.srgb_to_linear())
	for i in arrays[Mesh.ARRAY_INDEX]:
		target.set_normal(orientation * normals[i])
		target.add_vertex(at + orientation * vertices[i])


func _box(at: Vector3, size: Vector3, colour: Color, lit: bool = false) -> void:
	var shape := BoxMesh.new()
	shape.size = size
	_piece(shape, at, Basis.IDENTITY, colour, lit)


func _tube(a: Vector3, b: Vector3, radius: float, colour: Color, end: float = -1., lit: bool = false) -> void:
	var tube := CylinderMesh.new()
	tube.radial_segments = 12
	tube.rings = 0
	tube.bottom_radius = radius
	tube.top_radius = radius if end < 0.0 else end
	tube.height = a.distance_to(b)
	_piece(tube, (a+b)*.5, Basis(Quaternion(Vector3.UP, a.direction_to(b))), colour, lit)


func _bumper(kind: int) -> void:
	if kind == 0:
		return
	var colour := CHROME if kind == 1 else BLACK
	var y := .68 if long_cab else .58
	for side in [-1., 1.]:
		var post := Vector3(side*.63, y, nose-.115)
		_box(post + Vector3(0, .065, .127), Vector3(.095, .16, .28), BLACK)
		_tube(post, post + Vector3(0, .54, .038), .043, colour)
		var bend := Vector3(side*1.07, y, nose-.078)
		_tube(bend, Vector3(side*1.17, y+.07, nose+.22), .04, colour)
		_box(post + Vector3(0, .26, -.021), Vector3(.107, .185, .081), RUBBER)
		if kind == 2:
			_tube(post + Vector3(0,.52,.04), Vector3(side*1.08, y+.33, nose-.066), .031, STEEL)
			_tube(bend, bend + Vector3(0,.34,.01), .03, BLACK)
			_box(bend + Vector3(0,.145,-.035), Vector3(.057,.08,.018), AMBER)
	_tube(Vector3(-1.08,y,nose-.078), Vector3(1.08,y,nose-.078), .041, colour)
	_tube(Vector3(-.64,y+.53,nose-.073), Vector3(.64,y+.53,nose-.073), .038, colour)
	if kind == 2:
		_box(Vector3(0,y-.047,nose-.02), Vector3(1.19,.145,.12), STEEL)
		for x in range(-3,4):
			_box(Vector3(x*.143,y-.049,nose-.083), Vector3(.092,.048,.012), RUBBER)


func _lights(kind: int) -> void:
	if kind == 1:
		for x in [-.47,.47]:
			var p := Vector3(x, 1.34 if long_cab else 1.235, nose-.114)
			_box(p + Vector3(0,-.094,.086), Vector3(.05,.11,.265), BLACK)
			_tube(p+Vector3.BACK*.1, p, .102, BLACK, .113)
			_tube(p, p+Vector3.FORWARD*.018, .109, CHROME)
			_tube(p+Vector3.FORWARD*.018, p+Vector3.FORWARD*.024, .088, Color.WHITE, -1., true)
	elif kind == 2:
		var centre := Vector3(0, roof+.089, nose+.665)
		_box(centre, Vector3(1.54,.115,.115), BLACK)
		for x in [-.65,.65]:
			_box(centre + Vector3(x,-.075,0), Vector3(.066,.143,.099), STEEL)
		for i in 16:
			_box(centre+Vector3((i-7.5)*.091,0,-.061), Vector3(.076,.063,.01), Color.WHITE, true)


func _horns(kind: int) -> void:
	if kind == 0:
		return
	for side in ([-1.] if kind == 1 else [-1.,1.]):
		var root := Vector3(side*.905, roof+.115, nose+1.385)
		var bell := root + Vector3.FORWARD*(.77 if side < 0 else .65)
		for dz in [-.035,-.405]:
			_box(root+Vector3(0,-.118,dz), Vector3(.056,.235,.068), BLACK)
		_tube(root+Vector3.BACK*.074, root, .055, STEEL)
		_tube(root, bell+Vector3.BACK*.198, .023, CHROME, .032)
		_tube(bell+Vector3.BACK*.198, bell, .032, CHROME, .092)
		_tube(bell, bell+Vector3.FORWARD*.004, .08, BLACK)


func _trim(kind: int) -> void:
	if kind == 3:
		_trim(1)
		_trim(2)
		return
	if kind == 1:
		for side in [-1.,1.]:
			var x: float = side * 1.24
			var z := -1.01 if long_cab else -1.38
			var end := .59 if long_cab else 1.49
			for y in [.49,.683]:
				_tube(Vector3(x,y,z), Vector3(x,y,end), .033, CHROME)
			for t in [.08,.5,.92]:
				var p := Vector3(x, .59, lerpf(z,end,t))
				_box(p, Vector3(.05,.28,.058), BLACK)
				_box(p+Vector3(.03*side,0,0), Vector3(.014,.049,.097), AMBER)
	elif kind == 2:
		var at := Vector3(0, 3.211 if long_cab else 2.731, nose+.18)
		_box(at, Vector3(2.22,.137,.191), BLACK)
		_box(at+Vector3(0,-.055,-.101), Vector3(2.19,.021,.018), CHROME)
		for i in range(-2,3):
			_box(at+Vector3(.484*i,.015,-.104),Vector3(.097,.036,.022), AMBER)
