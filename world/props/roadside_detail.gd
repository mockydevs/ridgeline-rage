class_name RoadsideDetail
extends Node3D
## Modular, instanced Kenyan roadside micro-detail: overhead catenary power lines and 9 detailed
## multi-part procedural props (slatted benches, moulded plastic kiosk chairs, chamfered mileposts,
## striped culvert guards, hollow stacked tyres, ribbed water tanks with taps, spoked mkokoteni
## handcarts, arrow-tipped brown Roadbook signs, and the viewpoint chai tin from docs/STORY.md).
## Purely visual and collision-free, batched into one MultiMeshInstance3D per kind plus contact AO.

const KINDS: Array[StringName] = [
	&"bench",
	&"plastic_chair",
	&"milepost",
	&"culvert",
	&"tyre_stack",
	&"water_tank",
	&"handcart",
	&"roadbook_sign",
	&"chai_tin",
]
const CONTACT_SIZES: Dictionary = {
	&"bench": Vector2(1.95, 0.80),
	&"plastic_chair": Vector2(0.76, 0.78),
	&"milepost": Vector2(0.66, 0.60),
	&"culvert": Vector2(1.30, 0.76),
	&"tyre_stack": Vector2(1.06, 1.06),
	&"water_tank": Vector2(2.45, 2.45),
	&"handcart": Vector2(1.50, 2.60),
	&"roadbook_sign": Vector2(0.72, 0.72),
	&"chai_tin": Vector2(0.32, 0.32),
}

static var _mesh_cache: Dictionary = {}
static var _wire_material: StandardMaterial3D


## Connects nearby power-pole tops with realistic catenary-sagging wires in a single draw call.
## Each entry in `poles` is the pole top position in local space.
func build_power_lines(poles: PackedVector3Array, max_span: float = 55.0,
		sag_ratio: float = 0.04, wire_count: int = 3, segments: int = 6) -> MeshInstance3D:
	var count: int = poles.size()
	if count < 2:
		return null
	var span_sq: float = max_span * max_span
	var segs: int = maxi(segments, 2)
	var wires: int = clampi(wire_count, 1, 4)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	var added_spans: int = 0
	for i: int in count:
		var a: Vector3 = poles[i]
		var links: Array[Vector2] = []
		for j: int in range(i + 1, count):
			var d_sq: float = a.distance_squared_to(poles[j])
			if d_sq > 1.0 and d_sq <= span_sq:
				links.append(Vector2(d_sq, float(j)))
		links.sort()
		for k: int in mini(links.size(), 2):
			var b: Vector3 = poles[int(links[k].y)]
			var span: float = a.distance_to(b)
			var sag: float = span * clampf(sag_ratio, 0.005, 0.15)
			var side: Vector3 = (b - a).cross(Vector3.UP)
			side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
			for w: int in wires:
				var off: float = (float(w) - float(wires - 1) * 0.5) * 0.34
				var wire_off: Vector3 = side * off
				for s: int in segs:
					var t0: float = float(s) / float(segs)
					var t1: float = float(s + 1) / float(segs)
					var p0: Vector3 = a.lerp(b, t0) + wire_off - Vector3.UP * (4.0 * sag * t0 * (1.0 - t0))
					var p1: Vector3 = a.lerp(b, t1) + wire_off - Vector3.UP * (4.0 * sag * t1 * (1.0 - t1))
					st.add_vertex(p0)
					st.add_vertex(p1)
			added_spans += 1
	if added_spans == 0:
		return null
	if _wire_material == null:
		_wire_material = StandardMaterial3D.new()
		_wire_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_wire_material.albedo_color = Color(0.08, 0.08, 0.09)
	st.set_material(_wire_material)
	var mesh_node := MeshInstance3D.new()
	mesh_node.name = "PowerLines"
	mesh_node.mesh = st.commit()
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_node.visibility_range_end = 260.0
	add_child(mesh_node)
	return mesh_node


## Batches roadside furniture items ({&"kind": StringName, &"transform": Transform3D}) into
## one MultiMeshInstance3D per kind, plus one shared contact-AO batch underneath them.
func build_props(items: Array[Dictionary], add_contact_ao: bool = true,
		view_distance: float = 160.0) -> Dictionary:
	var grouped: Dictionary = {}
	var ao_transforms: Array[Transform3D] = []
	for item: Dictionary in items:
		var kind: StringName = StringName(item.get(&"kind", item.get("kind", &"")))
		if not KINDS.has(kind):
			continue
		var xf_var: Variant = item.get(&"transform", item.get("transform", Transform3D.IDENTITY))
		if not (xf_var is Transform3D):
			continue
		var xf: Transform3D = xf_var
		if not grouped.has(kind):
			grouped[kind] = []
		(grouped[kind] as Array).append(xf)
		if add_contact_ao and CONTACT_SIZES.has(kind):
			var sz: Vector2 = CONTACT_SIZES[kind]
			var ao_basis: Basis = xf.basis.orthonormalized().scaled(Vector3(sz.x, 1.0, sz.y))
			ao_transforms.append(Transform3D(ao_basis, xf.origin + Vector3.UP * 0.025))
	var created: Dictionary = {}
	for kind: StringName in grouped:
		var list: Array = grouped[kind]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh_for(kind)
		mm.instance_count = list.size()
		for i: int in list.size():
			mm.set_instance_transform(i, list[i])
		var node := MultiMeshInstance3D.new()
		node.name = "Props_%s" % kind
		node.multimesh = mm
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind != &"chai_tin" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = view_distance
		add_child(node)
		created[kind] = node
	if add_contact_ao and not ao_transforms.is_empty():
		var ao_node: MultiMeshInstance3D = SurfaceWeather.contact_multimesh(ao_transforms, 0.44, view_distance)
		add_child(ao_node)
		created[&"contact_ao"] = ao_node
	return created


static func mesh_for(kind: StringName) -> ArrayMesh:
	if _mesh_cache.has(kind):
		return _mesh_cache[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		&"bench":
			_build_bench(st)
		&"plastic_chair":
			_build_plastic_chair(st)
		&"milepost":
			_build_milepost(st)
		&"culvert":
			_build_culvert(st)
		&"tyre_stack":
			_build_tyre_stack(st)
		&"water_tank":
			_build_water_tank(st)
		&"handcart":
			_build_handcart(st)
		&"roadbook_sign":
			_build_roadbook_sign(st)
		&"chai_tin":
			_build_chai_tin(st)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	match kind:
		&"plastic_chair":
			mat.roughness = 0.36
			mat.metallic = 0.04
		&"water_tank":
			mat.roughness = 0.50
			mat.metallic = 0.08
		&"tyre_stack":
			mat.roughness = 0.92
			mat.metallic = 0.02
		&"chai_tin":
			mat.roughness = 0.34
			mat.metallic = 0.72
		_:
			mat.roughness = 0.78
			mat.metallic = 0.08
	st.set_material(mat)
	st.index()
	var built: ArrayMesh = st.commit()
	_mesh_cache[kind] = built
	return built


# ---- Detailed Hard-Surface Builders ----

static func _build_bench(st: SurfaceTool) -> void:
	var wood_a := Color(0.46, 0.31, 0.17)
	var wood_b := Color(0.40, 0.27, 0.15)
	var wood_c := Color(0.35, 0.23, 0.12)
	var iron := Color(0.18, 0.19, 0.20)
	var bolt := Color(0.55, 0.56, 0.58)
	# Seat slats with narrow ventilation gaps.
	var seat_zs: Array[float] = [-0.145, -0.048, 0.048, 0.145]
	for i: int in seat_zs.size():
		_box(st, Vector3(1.66, 0.036, 0.082), Vector3(0.0, 0.455, seat_zs[i]), wood_a if i % 2 == 0 else wood_b)
	# Angled backrest slats.
	var back_pts: Array[Vector2] = [Vector2(0.62, -0.185), Vector2(0.735, -0.205), Vector2(0.85, -0.225)]
	for i: int in back_pts.size():
		_box(st, Vector3(1.66, 0.088, 0.030), Vector3(0.0, back_pts[i].x, back_pts[i].y),
				wood_a if i == 1 else wood_c, Vector3(-0.17, 0.0, 0.0))
	# Twin steel/iron A-frame legs with feet pads, cross rail, and upright backrest stays.
	for sx: float in [-0.66, 0.66]:
		# Front and rear angled legs.
		_box(st, Vector3(0.055, 0.47, 0.055), Vector3(sx, 0.23, 0.165), iron, Vector3(-0.08, 0.0, 0.0))
		_box(st, Vector3(0.055, 0.47, 0.055), Vector3(sx, 0.23, -0.145), iron, Vector3(0.08, 0.0, 0.0))
		# Feet pads grounding cleanly at y = 0.
		_box(st, Vector3(0.095, 0.022, 0.095), Vector3(sx, 0.011, 0.182), iron)
		_box(st, Vector3(0.095, 0.022, 0.095), Vector3(sx, 0.011, -0.162), iron)
		# Seat support bearer + lower stretcher.
		_box(st, Vector3(0.052, 0.048, 0.40), Vector3(sx, 0.415, 0.005), iron)
		_box(st, Vector3(0.040, 0.036, 0.34), Vector3(sx, 0.165, 0.01), iron)
		# Backrest upright stay.
		_box(st, Vector3(0.048, 0.49, 0.044), Vector3(sx, 0.655, -0.205), iron, Vector3(-0.17, 0.0, 0.0))
		# Armrest caps.
		_box(st, Vector3(0.068, 0.032, 0.36), Vector3(sx, 0.62, 0.01), wood_b)
		_box(st, Vector3(0.042, 0.18, 0.042), Vector3(sx, 0.52, 0.165), iron)
		# Bolt heads along seat & backrest.
		for sz: float in seat_zs:
			_cyl(st, 0.010, 0.012, Vector3(sx, 0.476, sz), bolt, 6)
		for bp: Vector2 in back_pts:
			_cyl(st, 0.009, 0.012, Vector3(sx, bp.x, bp.y + 0.019), bolt, 6, Vector3(PI * 0.5 - 0.17, 0.0, 0.0))
	# Longitudinal under-seat diagonal stretcher bar.
	_box(st, Vector3(1.30, 0.036, 0.036), Vector3(0.0, 0.17, -0.02), iron)


static func _build_plastic_chair(st: SurfaceTool) -> void:
	var main_blue := Color(0.16, 0.42, 0.69)
	var dark_blue := Color(0.12, 0.33, 0.56)
	var light_blue := Color(0.22, 0.49, 0.76)
	# Contoured seat pan with rounded front waterfall lip.
	_box(st, Vector3(0.45, 0.034, 0.41), Vector3(0.0, 0.435, 0.01), main_blue)
	_cyl(st, 0.024, 0.45, Vector3(0.0, 0.428, 0.212), light_blue, 8, Vector3(0.0, 0.0, PI * 0.5))
	# Moulded side skirts under seat.
	_box(st, Vector3(0.028, 0.055, 0.40), Vector3(-0.215, 0.40, 0.005), dark_blue)
	_box(st, Vector3(0.028, 0.055, 0.40), Vector3(0.215, 0.40, 0.005), dark_blue)
	# Tapered splayed legs.
	for sx: float in [-1.0, 1.0]:
		_taper_leg(st, Vector3(sx * 0.20, 0.42, 0.18), Vector3(sx * 0.235, 0.0, 0.22), 0.024, 0.017, dark_blue)
		_taper_leg(st, Vector3(sx * 0.20, 0.42, -0.17), Vector3(sx * 0.24, 0.0, -0.225), 0.024, 0.017, dark_blue)
		# Curved armrest sweep & front pillar.
		_box(st, Vector3(0.052, 0.026, 0.38), Vector3(sx * 0.248, 0.625, 0.005), light_blue, Vector3(0.03, 0.0, 0.0))
		_box(st, Vector3(0.036, 0.20, 0.038), Vector3(sx * 0.235, 0.525, 0.17), main_blue, Vector3(-0.08, 0.0, -sx * 0.06))
	# Backrest side rails + 3 slightly curved horizontal slats (open airflow cutouts).
	for sx: float in [-0.195, 0.195]:
		_box(st, Vector3(0.044, 0.43, 0.034), Vector3(sx, 0.645, -0.205), dark_blue, Vector3(-0.14, 0.0, 0.0))
	for i: int in 3:
		var y: float = 0.56 + float(i) * 0.115
		var z: float = -0.195 - float(i) * 0.016
		_box(st, Vector3(0.41, 0.068, 0.024), Vector3(0.0, y, z), light_blue if i == 2 else main_blue, Vector3(-0.14, 0.0, 0.0))
	# Curved top rail cap.
	_cyl(st, 0.020, 0.43, Vector3(0.0, 0.855, -0.238), light_blue, 8, Vector3(0.0, 0.0, PI * 0.5))


static func _build_milepost(st: SurfaceTool) -> void:
	var concrete := Color(0.56, 0.54, 0.50)
	var white := Color(0.84, 0.83, 0.79)
	var rust := Color(0.60, 0.25, 0.16)
	var plate := Color(0.14, 0.15, 0.16)
	# Buried splayed plinth base.
	_frustum(st, Vector2(0.38, 0.24), Vector2(0.30, 0.20), 0.10, Vector3(0.0, 0.05, 0.0), concrete)
	# Main weathered white shaft.
	_frustum(st, Vector2(0.28, 0.19), Vector2(0.25, 0.16), 0.44, Vector3(0.0, 0.32, 0.0), white)
	# Painted rust-terracotta upper band + chamfered crown cap.
	_frustum(st, Vector2(0.256, 0.166), Vector2(0.242, 0.152), 0.16, Vector3(0.0, 0.62, 0.0), rust)
	_cyl(st, 0.118, 0.148, Vector3(0.0, 0.70, 0.0), rust, 10, Vector3(PI * 0.5, 0.0, 0.0))
	# Recessed dark km plaque on road-facing front.
	_box(st, Vector3(0.16, 0.12, 0.016), Vector3(0.0, 0.46, 0.092), plate)
	_box(st, Vector3(0.12, 0.025, 0.020), Vector3(0.0, 0.48, 0.094), white)
	_box(st, Vector3(0.09, 0.022, 0.020), Vector3(0.0, 0.435, 0.094), white)


static func _build_culvert(st: SurfaceTool) -> void:
	var concrete := Color(0.52, 0.50, 0.47)
	var yellow := Color(0.84, 0.66, 0.14)
	var black := Color(0.10, 0.10, 0.11)
	var reflector := Color(0.92, 0.88, 0.70)
	# Concrete foundation apron.
	_box(st, Vector3(1.16, 0.08, 0.42), Vector3(0.0, 0.04, 0.0), concrete)
	# Tapered culvert guard body.
	_frustum(st, Vector2(1.06, 0.34), Vector2(0.96, 0.28), 0.38, Vector3(0.0, 0.27, 0.0), yellow)
	# Alternating vertical/angled hazard stripes.
	for sx: float in [-0.32, 0.0, 0.32]:
		_box(st, Vector3(0.16, 0.36, 0.33), Vector3(sx, 0.27, 0.0), black)
	# Chamfered coping cap on top.
	_frustum(st, Vector2(1.02, 0.33), Vector2(0.92, 0.25), 0.055, Vector3(0.0, 0.485, 0.0), concrete)
	# Recessed cat-eye reflector studs.
	for sx: float in [-0.42, 0.42]:
		_box(st, Vector3(0.05, 0.05, 0.022), Vector3(sx, 0.34, 0.155), reflector)


static func _build_tyre_stack(st: SurfaceTool) -> void:
	var rubber := Color(0.10, 0.10, 0.11)
	var tread := Color(0.14, 0.13, 0.13)
	var dusty := Color(0.24, 0.19, 0.16)
	var offsets: Array[Vector3] = [
		Vector3(0.0, 0.115, 0.0),
		Vector3(0.032, 0.342, -0.022),
		Vector3(-0.024, 0.568, 0.018),
	]
	for n: int in offsets.size():
		var col: Color = dusty if n == 0 else (rubber if n == 1 else tread)
		_torus(st, 0.235, 0.108, offsets[n], col, 16, 8)
		# Shoulder tread ribs around the outer circumference.
		_torus(st, 0.244, 0.095, offsets[n] + Vector3.UP * 0.005, rubber if n == 0 else tread, 16, 6)


static func _build_water_tank(st: SurfaceTool) -> void:
	var tank_blk := Color(0.085, 0.105, 0.115)
	var tank_rib := Color(0.125, 0.145, 0.155)
	var plinth := Color(0.49, 0.46, 0.42)
	var brass := Color(0.68, 0.52, 0.22)
	var steel := Color(0.38, 0.40, 0.42)
	# Concrete/masonry circular plinth base.
	_cyl(st, 1.04, 0.16, Vector3(0.0, 0.08, 0.0), plinth, 18)
	_cyl(st, 0.99, 0.04, Vector3(0.0, 0.175, 0.0), plinth.darkened(0.08), 18)
	# Main cylindrical tank shell.
	_cyl(st, 0.92, 1.72, Vector3(0.0, 1.05, 0.0), tank_blk, 20)
	# 9 circumferential stiffening ribs.
	for i: int in 9:
		var y: float = 0.32 + float(i) * 0.18
		_torus(st, 0.925, 0.028, Vector3(0.0, y, 0.0), tank_rib, 20, 6)
	# Tapered domed top shoulder & crown.
	_frustum_cyl(st, 0.92, 0.68, 0.18, Vector3(0.0, 1.99, 0.0), tank_blk, 20)
	_frustum_cyl(st, 0.68, 0.30, 0.10, Vector3(0.0, 2.13, 0.0), tank_rib, 20)
	# Bolted inspection manhole lid + bar.
	_cyl(st, 0.24, 0.09, Vector3(0.0, 2.20, 0.0), tank_blk.lightened(0.05), 12)
	_box(st, Vector3(0.38, 0.028, 0.045), Vector3(0.0, 2.255, 0.0), steel)
	# Side inlet stub + lower brass outflow pipe & tap handle.
	_cyl(st, 0.036, 0.22, Vector3(0.98, 1.66, 0.0), steel, 8, Vector3(0.0, 0.0, PI * 0.5))
	_cyl(st, 0.034, 0.26, Vector3(0.0, 0.30, 1.00), brass, 8, Vector3(PI * 0.5, 0.0, 0.0))
	_cyl(st, 0.026, 0.10, Vector3(0.0, 0.26, 1.12), brass, 8)
	_box(st, Vector3(0.11, 0.022, 0.022), Vector3(0.0, 0.355, 1.08), Color(0.66, 0.16, 0.12))


static func _build_handcart(st: SurfaceTool) -> void:
	var timber := Color(0.46, 0.31, 0.18)
	var timber_dk := Color(0.34, 0.22, 0.12)
	var iron := Color(0.17, 0.17, 0.18)
	var tyre := Color(0.10, 0.10, 0.11)
	var hub := Color(0.44, 0.24, 0.14)
	# Planked wooden flatbed (5 boards with seams).
	for i: int in 5:
		var x: float = (float(i) - 2.0) * 0.195
		_box(st, Vector3(0.175, 0.045, 1.72), Vector3(x, 0.56, 0.0), timber if i % 2 == 0 else timber_dk)
	# Chassis longitudinal bearers & steel crossmembers.
	for sx: float in [-0.36, 0.36]:
		_box(st, Vector3(0.068, 0.075, 1.82), Vector3(sx, 0.505, 0.05), timber_dk)
	# Sideboards + vertical stakes + corner rope cleats.
	for sx: float in [-0.47, 0.47]:
		_box(st, Vector3(0.036, 0.24, 1.72), Vector3(sx, 0.70, 0.0), timber)
		_box(st, Vector3(0.046, 0.042, 1.74), Vector3(sx, 0.835, 0.0), timber_dk)
		for sz: float in [-0.74, 0.0, 0.74]:
			_box(st, Vector3(0.056, 0.34, 0.056), Vector3(sx * 1.04, 0.69, sz), iron)
	# Headboard at rear (-z).
	_box(st, Vector3(0.96, 0.26, 0.040), Vector3(0.0, 0.71, -0.84), timber_dk)
	# Twin angled pull-handles + cross grip bar.
	for sx: float in [-0.36, 0.36]:
		_box(st, Vector3(0.055, 0.055, 0.86), Vector3(sx, 0.60, 1.24), timber_dk, Vector3(-0.22, 0.0, 0.0))
	_cyl(st, 0.024, 0.78, Vector3(0.0, 0.695, 1.63), iron, 10, Vector3(0.0, 0.0, PI * 0.5))
	# Front rest stand prop leg grounding cleanly at y = 0.
	_box(st, Vector3(0.045, 0.49, 0.045), Vector3(0.0, 0.245, 0.76), iron)
	_box(st, Vector3(0.18, 0.025, 0.08), Vector3(0.0, 0.0125, 0.76), iron)
	# Steel axle beam.
	_cyl(st, 0.026, 1.22, Vector3(0.0, 0.38, -0.02), iron, 10, Vector3(0.0, 0.0, PI * 0.5))
	# Spoked wheels with real hollow rubber tyres & rim hubs.
	for sx: float in [-0.56, 0.56]:
		_torus(st, 0.315, 0.064, Vector3(sx, 0.38, -0.02), tyre, 18, 8, Vector3(0.0, 0.0, PI * 0.5))
		_torus(st, 0.255, 0.022, Vector3(sx, 0.38, -0.02), iron, 18, 6, Vector3(0.0, 0.0, PI * 0.5))
		_cyl(st, 0.065, 0.11, Vector3(sx, 0.38, -0.02), hub, 10, Vector3(0.0, 0.0, PI * 0.5))
		for k: int in 8:
			var ang: float = float(k) * PI * 0.25
			_box(st, Vector3(0.022, 0.50, 0.024), Vector3(sx, 0.38, -0.02), timber_dk, Vector3(ang, 0.0, 0.0))


static func _build_roadbook_sign(st: SurfaceTool) -> void:
	var concrete := Color(0.54, 0.52, 0.48)
	var post := Color(0.27, 0.26, 0.25)
	var brown := Color(0.36, 0.21, 0.11)
	var cream := Color(0.92, 0.86, 0.74)
	var iron := Color(0.18, 0.19, 0.20)
	# Buried concrete collar plinth.
	_cyl(st, 0.18, 0.14, Vector3(0.0, 0.07, 0.0), concrete, 10)
	# Steel upright post + cap.
	_cyl(st, 0.044, 2.02, Vector3(0.0, 1.01, 0.0), post, 10)
	_cyl(st, 0.056, 0.04, Vector3(0.0, 2.03, 0.0), iron, 10)
	# Mounting clamp brackets.
	for by: float in [1.58, 1.84]:
		_cyl(st, 0.058, 0.042, Vector3(0.0, by, 0.0), iron, 10)
		_box(st, Vector3(0.16, 0.040, 0.078), Vector3(0.08, by, 0.0), iron)
	# Chamfered brown tourist signpost board + raised cream border.
	_box(st, Vector3(0.92, 0.34, 0.042), Vector3(0.20, 1.71, 0.0), brown)
	_box(st, Vector3(0.84, 0.026, 0.050), Vector3(0.20, 1.84, 0.0), cream)
	_box(st, Vector3(0.84, 0.026, 0.050), Vector3(0.20, 1.58, 0.0), cream)
	# Right-facing arrow point tip.
	_box(st, Vector3(0.24, 0.24, 0.040), Vector3(0.66, 1.71, 0.0), brown, Vector3(0.0, 0.0, PI * 0.25))
	# Two clean cream lettering lines + tiny rain-cap lip.
	_box(st, Vector3(0.64, 0.046, 0.052), Vector3(0.16, 1.75, 0.0), cream)
	_box(st, Vector3(0.46, 0.036, 0.052), Vector3(0.07, 1.66, 0.0), cream)
	_box(st, Vector3(0.98, 0.024, 0.11), Vector3(0.20, 1.892, 0.0), iron)


static func _build_chai_tin(st: SurfaceTool) -> void:
	var tin := Color(0.64, 0.66, 0.68)
	var tin_dk := Color(0.46, 0.48, 0.50)
	var blue_lid := Color(0.18, 0.35, 0.59)
	var brass := Color(0.76, 0.58, 0.24)
	var paper := Color(0.74, 0.84, 0.96) # the folded blue-ink note from docs/STORY.md
	# Base rolled bead + ribbed steel tin body.
	_torus(st, 0.088, 0.010, Vector3(0.0, 0.010, 0.0), tin_dk, 14, 6)
	_cyl(st, 0.086, 0.156, Vector3(0.0, 0.084, 0.0), tin, 16)
	_torus(st, 0.088, 0.008, Vector3(0.0, 0.055, 0.0), tin_dk, 14, 6)
	_torus(st, 0.088, 0.008, Vector3(0.0, 0.118, 0.0), tin_dk, 14, 6)
	# Folded blue note peeking from under the slightly tilted lid!
	_box(st, Vector3(0.072, 0.004, 0.052), Vector3(0.068, 0.165, 0.025), paper, Vector3(0.06, 0.28, -0.14))
	# Slightly ajar painted blue lid with rolled skirt + brass knob.
	_cyl(st, 0.094, 0.026, Vector3(0.0, 0.176, -0.006), blue_lid, 16, Vector3(-0.08, 0.0, 0.03))
	_torus(st, 0.092, 0.008, Vector3(0.0, 0.165, -0.006), blue_lid.darkened(0.18), 16, 6, Vector3(-0.08, 0.0, 0.03))
	_cyl(st, 0.018, 0.018, Vector3(0.0, 0.197, -0.008), brass, 10, Vector3(-0.08, 0.0, 0.03))


# ---- Geometry Primitives ----

## Adds a ready-made mesh in one colour. SurfaceTool.append_from() would drop the colour.
static func _add(st: SurfaceTool, mesh: PrimitiveMesh, at: Transform3D, color: Color) -> void:
	var arrays: Array = mesh.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	st.set_color(color)
	for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.set_normal((at.basis * normals[i]).normalized())
		st.add_vertex(at * points[i])


static func _box(st: SurfaceTool, size: Vector3, offset: Vector3, color: Color, rot: Vector3 = Vector3.ZERO) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_add(st, bm, Transform3D(Basis.from_euler(rot), offset), color)


static func _cyl(st: SurfaceTool, radius: float, height: float, offset: Vector3,
		color: Color, sides: int = 12, rot: Vector3 = Vector3.ZERO) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 0
	_add(st, cm, Transform3D(Basis.from_euler(rot), offset), color)


static func _frustum_cyl(st: SurfaceTool, bot_r: float, top_r: float, height: float,
		offset: Vector3, color: Color, sides: int = 16) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = bot_r
	cm.top_radius = top_r
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 0
	_add(st, cm, Transform3D(Basis.IDENTITY, offset), color)


static func _frustum(st: SurfaceTool, bot_xz: Vector2, top_xz: Vector2, height: float,
		offset: Vector3, color: Color) -> void:
	var hy: float = height * 0.5
	var bx: float = bot_xz.x * 0.5
	var bz: float = bot_xz.y * 0.5
	var tx: float = top_xz.x * 0.5
	var tz: float = top_xz.y * 0.5
	var b0: Vector3 = offset + Vector3(-bx, -hy, bz)
	var b1: Vector3 = offset + Vector3(bx, -hy, bz)
	var b2: Vector3 = offset + Vector3(bx, -hy, -bz)
	var b3: Vector3 = offset + Vector3(-bx, -hy, -bz)
	var t0: Vector3 = offset + Vector3(-tx, hy, tz)
	var t1: Vector3 = offset + Vector3(tx, hy, tz)
	var t2: Vector3 = offset + Vector3(tx, hy, -tz)
	var t3: Vector3 = offset + Vector3(-tx, hy, -tz)
	st.set_color(color)
	_quad(st, t0, t1, t2, t3)
	_quad(st, b3, b2, b1, b0)
	_quad(st, b0, b1, t1, t0)
	_quad(st, b1, b2, t2, t1)
	_quad(st, b2, b3, t3, t2)
	_quad(st, b3, b0, t0, t3)


static func _torus(st: SurfaceTool, major_r: float, minor_r: float, offset: Vector3,
		color: Color, major_seg: int = 16, minor_seg: int = 8, rot: Vector3 = Vector3.ZERO) -> void:
	var tm := TorusMesh.new()
	tm.outer_radius = major_r + minor_r
	tm.inner_radius = maxf(major_r - minor_r, 0.002)
	tm.rings = major_seg
	tm.ring_segments = minor_seg
	_add(st, tm, Transform3D(Basis.from_euler(rot), offset), color)


static func _taper_leg(st: SurfaceTool, top_pt: Vector3, bot_pt: Vector3,
		top_r: float, bot_r: float, color: Color) -> void:
	var dir: Vector3 = top_pt - bot_pt
	var len_: float = dir.length()
	if len_ < 0.001:
		return
	var up: Vector3 = dir / len_
	var side: Vector3 = up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var basis := Basis(side, up, side.cross(up))
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = len_
	cm.radial_segments = 8
	cm.rings = 0
	_add(st, cm, Transform3D(basis, (top_pt + bot_pt) * 0.5), color)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# Corners come anticlockwise as seen from outside; Godot draws clockwise ones.
	st.set_normal((b - a).cross(d - a).normalized())
	for corner: Vector3 in [a, c, b, a, d, c]:
		st.add_vertex(corner)
