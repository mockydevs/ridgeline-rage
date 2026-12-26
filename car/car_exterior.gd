class_name CarExterior
extends RefCounted
## Close-up finishes for the player's Duara models. No changes to traffic or shared GLBs.
const CloseWheel = preload("res://car/close_wheel.gd")
const DIR := "res://assets/vehicles/surfaces/"
const DARK := Color(0.014, 0.017, 0.022)
const GAPS_DARK_TO := 15.0 ## m
const SATIN := Color(0.36, 0.40, 0.44)
const BRIGHT := Color(0.73, 0.76, 0.78)


static func attach(view: CarView, car: Car) -> void:
	if car.spec.model not in [&"saloon_new", &"pickup_new"]:
		return
	var pickup := car.spec.model == &"pickup_new"
	var body := view.find_child("Body", true, false) as MeshInstance3D
	# The imported surfaces are alphabetical. Preserve CarView's live light slots.
	var path := "res://assets/vehicles/hero/%s.glb" % ("pickup" if pickup else "saloon")
	var scene := (load(path) as PackedScene).instantiate()
	var replacement := (scene.find_child("Body", true, false) as MeshInstance3D).mesh
	var leaf := scene.find_child("Door_FR", true, false) as MeshInstance3D
	if leaf != null:
		leaf.get_parent().remove_child(leaf)
	# The saloon's lamps sit in pockets, under clear covers of their own.
	var covers := scene.find_child("Covers", true, false) as MeshInstance3D
	var cover_mesh: Mesh = covers.mesh if covers != null else null
	var gaps: Array[Mesh] = []
	for label: String in ["Gaps", "Gaps_Door"]:
		var found := scene.find_child(label, true, false) as MeshInstance3D
		gaps.append(found.mesh if found != null else null)
	# The far levels of detail of a reshaped body, so that it does not change shape at a distance.
	for label: String in ["Body_LOD1", "Body_LOD2"]:
		var far := scene.find_child(label, true, false) as MeshInstance3D
		if far != null:
			_swap(view.find_child(label, true, false) as MeshInstance3D, far.mesh)
	scene.free()
	_swap(body, replacement)
	for lamp: MeshInstance3D in view._reverse:
		var side := signf(lamp.position.x)
		lamp.position = Vector3(side * 0.67, 0.904, 2.724) if pickup else Vector3(side * 0.47, 0.948, 2.351)
		lamp.scale = Vector3(0.68, 0.35, 0.8)
		lamp.rotation.y = side * (0.0 if pickup else 0.12)
	var cover := SurfaceTool.new()
	cover.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in body.mesh.get_surface_count():
		var mat := body.get_active_material(i) as StandardMaterial3D
		if mat == null:
			continue
		match body.mesh.surface_get_material(i).resource_name:
			"paint":
				var coat := mat.duplicate() as StandardMaterial3D
				coat.clearcoat_enabled = true
				coat.clearcoat = 0.82
				coat.clearcoat_roughness = 0.135
				coat.roughness = 0.54
				coat.metallic = 0.31
				body.set_surface_override_material(i, coat)
			"trim":
				_grille(body, i, pickup)
			"light_front", "light_brake":
				if pickup:
					_shell(cover, body.mesh.surface_get_arrays(i))
	if leaf != null:
		var painted: Material
		for i in body.mesh.get_surface_count():
			if body.mesh.surface_get_material(i).resource_name == "paint":
				painted = body.get_surface_override_material(i)
		view.take_door(leaf, painted)
	if gaps[0] != null:
		_gaps(body, gaps[0], Vector3.ZERO, car.spec.paint)
	if gaps[1] != null and leaf != null:
		_gaps(leaf, gaps[1], -leaf.position, car.spec.paint)
	var lens := StandardMaterial3D.new()
	lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lens.albedo_color = Color(0.48, 0.67, 0.78, 0.12)
	lens.roughness = 0.075
	lens.metallic_specular = 0.92
	lens.clearcoat_enabled = true
	if cover_mesh != null:
		var glazed := MeshInstance3D.new()
		glazed.name = "Optics"
		glazed.mesh = cover_mesh
		glazed.material_override = lens
		glazed.visibility_range_end = CarView.LOD_NEAR
		glazed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(glazed)
	else:
		_mount(body, cover, lens, "Optics")
	var alloy := StandardMaterial3D.new()
	alloy.vertex_color_use_as_albedo = true
	alloy.roughness = 0.26
	alloy.metallic = 0.74
	for wheel in view.wheels:
		CloseWheel.fit(wheel as MeshInstance3D, pickup)
		_rim(wheel, pickup, alloy)
	_plate(body, pickup, alloy)


## Panel gaps: dark near to, only a shade darker than the paint from further off, where a line
## thinner than a pixel would break into dashes.
static func _gaps(parent: Node3D, mesh: Mesh, at: Vector3, paint: Color) -> void:
	var shades: Array[Color] = [paint.darkened(0.93), paint.darkened(0.45)]
	for i in 2:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = shades[i]
		mat.roughness = 0.6
		mat.metallic_specular = 0.2
		var strips := MeshInstance3D.new()
		strips.name = ["GapsNear", "GapsFar"][i]
		strips.mesh = mesh
		strips.material_override = mat
		strips.position = at
		strips.visibility_range_begin = 0.0 if i == 0 else GAPS_DARK_TO
		strips.visibility_range_end = GAPS_DARK_TO if i == 0 else CarView.LOD_NEAR
		strips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(strips)


## Another mesh with the same surfaces in the same order, keeping CarView's materials on them.
static func _swap(node: MeshInstance3D, mesh: Mesh) -> void:
	assert(node.mesh.get_surface_count() == mesh.get_surface_count())
	var overrides: Array[Material] = []
	for i in node.mesh.get_surface_count():
		assert(node.mesh.surface_get_material(i).resource_name == mesh.surface_get_material(i).resource_name)
		overrides.append(node.get_surface_override_material(i))
	node.mesh = mesh
	for i in overrides.size():
		node.set_surface_override_material(i, overrides[i])


static func _mount(parent: Node3D, tool: SurfaceTool, material: Material, label: String) -> void:
	var detail := MeshInstance3D.new()
	detail.name = label
	detail.mesh = tool.commit()
	detail.material_override = material
	detail.visibility_range_end = CarView.LOD_NEAR
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(detail)


static func _shell(tool: SurfaceTool, arrays: Array) -> void:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index in arrays[Mesh.ARRAY_INDEX]:
		tool.set_normal(normals[index])
		tool.add_vertex(positions[index] + normals[index] * 0.003)


## Follow the curved gloss intake panel, leaving the original raised slats and plate in front.
static func _grille(body: MeshInstance3D, i: int, pickup: bool) -> void:
	var arrays := body.mesh.surface_get_arrays(i)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	for k in range(0, indices.size(), 3):
		var a := indices[k]
		# Gloss tile in the shared 2048 px road vehicle atlas (source/atlas.py).
		if not Rect2(1248, 1664, 80, 64).has_point(uv[a] * 2048.0):
			continue
		var p := (vertices[a] + vertices[indices[k+1]] + vertices[indices[k+2]]) / 3.0
		var width := 0.41 if p.y > 0.46 else 0.58
		if pickup:
			width = 0.458
			if p.y < 0.68:
				width = 0.49
		if p.z > -2.0 or absf(p.x) > width + 0.005 or p.y > (1.07 if pickup else 0.645):
			continue
		for j in 3:
			var v := vertices[indices[k+j]]
			# The saloon's pockets have walls and floors too: the mesh lies off each along its normal.
			tool.set_uv(Vector2(v.x, -v.y if pickup else -v.y - v.z) * (1.25 if pickup else 1.6))
			if not pickup:
				v += normals[indices[k+j]] * 0.0015
			# Recess the center behind the stamped plate, which follows a flatter curve.
			v.z -= 0.001
			if pickup and absf(v.x) < 0.26 and absf(v.y - 0.80) < 0.10:
				v.z = maxf(v.z, -2.595)
			tool.add_vertex(v)
		count += 1
	if count == 0:
		return
	tool.generate_normals()
	tool.generate_tangents()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(DIR + "grille_albedo.png")
	mat.normal_enabled = true
	mat.normal_texture = load(DIR + "grille_normal.png")
	mat.roughness_texture = load(DIR + "grille_roughness.png")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.metallic = 0.45
	if not pickup:
		mat.albedo_color = Color(0.3, 0.32, 0.35)
		mat.metallic = 0.0
		mat.metallic_specular = 0.12
		mat.roughness_texture = null
		mat.roughness = 0.9
	_mount(body, tool, mat, "Honeycomb")


## A turned face between two radii. Local Z points outwards.
static func _ring(tool: SurfaceTool, center: Vector3, inner: float, outer: float, depth: float,
		colour: Color, steps: int = 48) -> void:
	tool.set_color(colour)
	for i in steps:
		var a := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / steps)
		var b := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 1) / steps)
		var u := center + inner * a + Vector3.BACK * depth
		var v := center + inner * b + Vector3.BACK * depth
		var x := center + outer * a
		var y := center + outer * b
		tool.set_normal(((a+b).normalized() * depth + Vector3.BACK * (outer-inner)).normalized())
		for point: Vector3 in [u, y, x]:
			tool.add_vertex(point)
		if inner > 0.0:
			for point: Vector3 in [u, v, y]:
				tool.add_vertex(point)


static func _rim(wheel: Node3D, pickup: bool, alloy: Material) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var face := 0.14 if pickup else 0.115
	var center := Vector3.BACK * (face + 0.009)
	# Rotor faces and cooling perforations rotate with the hub.
	var rotor := center - Vector3.BACK * 0.061
	var radius := 0.199 if pickup else 0.182
	_ring(tool, rotor, 0.048, 0.105, 0.012, Color(0.095, 0.106, 0.12))
	_ring(tool, rotor, 0.105, radius, 0.001, SATIN, 64)
	_ring(tool, rotor, radius, radius + 0.005, 0.0, DARK, 64)
	for i in 18:
		for row in 2:
			var angle := TAU * (i + row * 0.28) / 18.0
			var offset := Vector3.RIGHT.rotated(Vector3.BACK, angle) * (radius - 0.018 - row * 0.029)
			_ring(tool, rotor + offset + Vector3.BACK * 0.002, 0, 0.004, 0.0, DARK, 7)
	var hub := center + Vector3.BACK * 0.008
	_ring(tool, hub, 0, 0.046, 0.004, DARK, 32)
	_ring(tool, hub + Vector3.BACK * 0.005, 0.029, 0.035, 0.002, BRIGHT, 32)
	var bolts := 6 if pickup else 5
	for i in bolts:
		var at := hub + Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / bolts) * 0.063
		_ring(tool, at, 0, 0.014, 0.001, DARK, 12)
		_ring(tool, at + Vector3.BACK * 0.002, 0, 0.009, 0.002, SATIN, 6)
	_mount(wheel, tool, alloy, "MachinedLip")
	(wheel.get_node("MachinedLip") as MeshInstance3D).visibility_range_end = CloseWheel.RANGE
	(wheel.get_node("MachinedLip") as Node3D).rotation.y = signf(wheel.position.x) * PI * 0.5


static func _plate(body: MeshInstance3D, pickup: bool, material: Material) -> void:
	for rear in [true, false]:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			var at := Vector3(0.232 * side, 0.04, 0)
			_ring(tool, at, 0, 0.009, 0.001, DARK, 12)
			_ring(tool, at + Vector3.BACK * 0.001, 0, 0.006, 0.002, SATIN, 6)
		if rear:
			# Twin offset circles are the Duara mark. Both sit above the registration.
			var badge := Vector3(0, 0.115 if pickup else 0.127, 0)
			if not pickup:
				# the saloon's lid stands back above the pocket the plate sits in
				badge.z = -0.013
			_ring(tool, badge, 0, 0.047, 0.003, DARK, 40)
			_ring(tool, badge + Vector3.BACK * 0.004, 0.038, 0.045, 0.003, BRIGHT, 40)
			_ring(tool, badge + Vector3(0.008, 0, 0.005), 0.020, 0.026, 0.002, BRIGHT, 32)
		var label := "RearPlateFixings" if rear else "FrontPlateFixings"
		_mount(body, tool, material, label)
		var fixings := body.get_node(label) as Node3D
		if rear:
			fixings.position = Vector3(0, 0.92, 2.734) if pickup else Vector3(0, 0.758, 2.396)
		else:
			fixings.rotation.y = PI
			fixings.position = Vector3(0, 0.8, -2.601) if pickup else Vector3(0, 0.47, -2.301)
