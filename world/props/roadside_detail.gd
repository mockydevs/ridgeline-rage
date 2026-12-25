class_name RoadsideDetail
extends Node3D
## Modular, instanced Kenyan roadside micro-detail: overhead catenary power lines, benches,
## plastic kiosk chairs, mileposts, painted culverts, tyre stacks, water tanks, mkokoteni
## handcarts, brown Roadbook signs, and the dented viewpoint chai tin from docs/STORY.md.
## Purely visual and collision-free so towns and roads gain rich silhouette at tiny GPU cost.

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
	&"bench": Vector2(1.9, 0.75),
	&"plastic_chair": Vector2(0.75, 0.75),
	&"milepost": Vector2(0.65, 0.65),
	&"culvert": Vector2(1.25, 0.70),
	&"tyre_stack": Vector2(1.05, 1.05),
	&"water_tank": Vector2(2.3, 2.3),
	&"handcart": Vector2(1.45, 2.45),
	&"roadbook_sign": Vector2(0.70, 0.70),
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
		# Connect each pole to its nearest up to 2 forward neighbours within max_span.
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
			_box(st, Vector3(1.6, 0.06, 0.36), Vector3(0.0, 0.45, 0.0), Color(0.42, 0.28, 0.16))
			_box(st, Vector3(1.6, 0.22, 0.05), Vector3(0.0, 0.72, -0.18), Color(0.38, 0.24, 0.14))
			_box(st, Vector3(0.08, 0.45, 0.32), Vector3(-0.68, 0.225, 0.0), Color(0.26, 0.17, 0.10))
			_box(st, Vector3(0.08, 0.45, 0.32), Vector3(0.68, 0.225, 0.0), Color(0.26, 0.17, 0.10))
		&"plastic_chair":
			_box(st, Vector3(0.44, 0.04, 0.42), Vector3(0.0, 0.44, 0.0), Color(0.18, 0.44, 0.68))
			_box(st, Vector3(0.44, 0.38, 0.04), Vector3(0.0, 0.65, -0.19), Color(0.16, 0.40, 0.64))
			for sx: float in [-0.18, 0.18]:
				for sz: float in [-0.17, 0.17]:
					_box(st, Vector3(0.04, 0.44, 0.04), Vector3(sx, 0.22, sz), Color(0.14, 0.36, 0.58))
		&"milepost":
			_box(st, Vector3(0.22, 0.56, 0.14), Vector3(0.0, 0.28, 0.0), Color(0.78, 0.77, 0.74))
			_box(st, Vector3(0.23, 0.16, 0.15), Vector3(0.0, 0.64, 0.0), Color(0.62, 0.27, 0.17))
		&"culvert":
			_box(st, Vector3(0.95, 0.42, 0.28), Vector3(0.0, 0.21, 0.0), Color(0.80, 0.64, 0.14))
			_box(st, Vector3(0.30, 0.43, 0.29), Vector3(0.0, 0.215, 0.0), Color(0.11, 0.11, 0.12))
		&"tyre_stack":
			for n: int in 3:
				_cyl(st, 0.33, 0.22, Vector3(0.02 * (n - 1), 0.11 + float(n) * 0.21, 0.0), Color(0.12, 0.12, 0.13), 12)
		&"water_tank":
			_cyl(st, 0.92, 2.05, Vector3(0.0, 1.025, 0.0), Color(0.09, 0.11, 0.12), 16)
			_cyl(st, 0.96, 0.08, Vector3(0.0, 0.65, 0.0), Color(0.12, 0.14, 0.15), 16)
			_cyl(st, 0.96, 0.08, Vector3(0.0, 1.35, 0.0), Color(0.12, 0.14, 0.15), 16)
		&"handcart":
			_box(st, Vector3(0.96, 0.12, 1.65), Vector3(0.0, 0.56, 0.0), Color(0.45, 0.31, 0.18))
			_box(st, Vector3(0.07, 0.26, 1.65), Vector3(-0.45, 0.72, 0.0), Color(0.38, 0.25, 0.14))
			_box(st, Vector3(0.07, 0.26, 1.65), Vector3(0.45, 0.72, 0.0), Color(0.38, 0.25, 0.14))
			_box(st, Vector3(0.06, 0.06, 0.75), Vector3(-0.34, 0.56, 1.15), Color(0.34, 0.22, 0.12))
			_box(st, Vector3(0.06, 0.06, 0.75), Vector3(0.34, 0.56, 1.15), Color(0.34, 0.22, 0.12))
			_cyl(st, 0.36, 0.08, Vector3(-0.54, 0.36, 0.0), Color(0.15, 0.15, 0.16), 12, Vector3(0.0, 0.0, PI * 0.5))
			_cyl(st, 0.36, 0.08, Vector3(0.54, 0.36, 0.0), Color(0.15, 0.15, 0.16), 12, Vector3(0.0, 0.0, PI * 0.5))
		&"roadbook_sign":
			_box(st, Vector3(0.08, 1.95, 0.08), Vector3(0.0, 0.975, 0.0), Color(0.30, 0.29, 0.27))
			_box(st, Vector3(0.95, 0.34, 0.05), Vector3(0.18, 1.72, 0.0), Color(0.36, 0.22, 0.12))
			_box(st, Vector3(0.86, 0.06, 0.06), Vector3(0.18, 1.72, 0.0), Color(0.90, 0.85, 0.74))
		&"chai_tin":
			_cyl(st, 0.085, 0.16, Vector3(0.0, 0.08, 0.0), Color(0.62, 0.64, 0.65), 10)
			_cyl(st, 0.092, 0.025, Vector3(0.0, 0.165, 0.0), Color(0.20, 0.36, 0.58), 10)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.78 if kind != &"chai_tin" else 0.42
	mat.metallic = 0.08 if kind != &"chai_tin" else 0.65
	st.set_material(mat)
	st.generate_normals()
	var built: ArrayMesh = st.commit()
	_mesh_cache[kind] = built
	return built


static func _box(st: SurfaceTool, size: Vector3, offset: Vector3, color: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	st.set_color(color)
	st.append_from(bm, 0, Transform3D(Basis.IDENTITY, offset))


static func _cyl(st: SurfaceTool, radius: float, height: float, offset: Vector3,
		color: Color, sides: int = 12, rot: Vector3 = Vector3.ZERO) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 0
	st.set_color(color)
	st.append_from(cm, 0, Transform3D(Basis.from_euler(rot), offset))
