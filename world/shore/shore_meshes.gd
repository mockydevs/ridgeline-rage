class_name ShoreMeshes
extends RefCounted
## The birds, hippos and papyrus of a shore, built in code. They look towards -Z and stand on y = 0;
## the parts are marked for shore_life.gdshader. Sizes are those of the real animals.

const BODY: int = 0
const NECK: int = 1
const LEG: int = 2
const WING: int = 3

const PINK := Color(0.93, 0.55, 0.57)
const PALE := Color(0.96, 0.72, 0.72)
const CRIMSON := Color(0.8, 0.16, 0.22)
const DARK := Color(0.035, 0.032, 0.035)
const WHITE := Color(0.88, 0.86, 0.82)
const YELLOW := Color(0.86, 0.6, 0.14)
const CLOSE_CLUMPS: float = 20.0 ## m up to which papyrus is drawn in full
const FAR_CLUMPS: float = 55.0 ## m from which papyrus is a few broad blades
const PAPYRUS_GREENS: Array[Color] = [Color(0, 0, 0, 0), Color(0.08, 0.04, -0.1, 0), Color(-0.1, -0.02, -0.08, 0), Color(0.14, 0.06, -0.18, 0), Color(-0.04, 0.05, -0.06, 0)] ## more or less than its own colour; no dust

## neck: where it leaves the body; leg: the hip; down and out: how it bends, see the shader.
const KINDS: Dictionary = {
	&"flamingo": {"neck": Vector3(0, 0.62, -0.17), "leg": Vector3(0, 0.55, 0.02), "down": 2.55, "out": 1.35, "straight": 0.55, "beat": 15.0, "speed": 13.0},
	&"pelican": {"neck": Vector3(0, 0.3, -0.36), "leg": Vector3(0, 0.12, 0.1), "down": 0.5, "out": 0.15, "beat": 7.0, "speed": 12.0},
	&"cormorant": {"neck": Vector3(0, 0.36, -0.1), "leg": Vector3(0, 0.12, 0.02), "down": 0.3, "out": 1.2, "straight": 0.33, "beat": 19.0, "speed": 14.0, "drying": 1.0},
	&"fish_eagle": {"neck": Vector3(0, 0.46, -0.1), "leg": Vector3(0, 0.14, 0.02), "down": 0.25, "out": 0.9, "beat": 9.0, "speed": 11.0},
	&"egret": {"neck": Vector3(0, 0.42, -0.13), "leg": Vector3(0, 0.34, 0.02), "down": 1.9, "out": 0.5, "beat": 12.0, "speed": 9.0},
}

static var _made: Dictionary = {}


static func bird(kind: StringName) -> Mesh:
	if not _made.has(kind):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			&"flamingo": _flamingo(st)
			&"pelican": _pelican(st)
			&"cormorant": _cormorant(st)
			&"fish_eagle": _fish_eagle(st)
			_: _egret(st)
		_made[kind] = _finished(st, _material(KINDS[kind]))
	return _made[kind]


static func _material(rules: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shore/shore_life.gdshader")
	material.set_shader_parameter(&"neck_at", rules["neck"])
	material.set_shader_parameter(&"leg_at", rules["leg"])
	material.set_shader_parameter(&"neck_down", rules["down"])
	material.set_shader_parameter(&"neck_out", rules["out"])
	material.set_shader_parameter(&"straight", rules.get("straight", 0.0))
	material.set_shader_parameter(&"drying", rules.get("drying", 0.0))
	return material


static func _finished(st: SurfaceTool, material: Material) -> Mesh:
	st.index()
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	mesh.surface_set_material(0, material)
	return mesh


## A round body along some points. rows: [centre, half width, half height, colour, colour below or null].
static func _loft(st: SurfaceTool, part: int, rows: Array, sides: int = 8) -> void:
	var rings: Array = []
	for n: int in rows.size():
		var row: Array = rows[n]
		var ahead: Vector3 = (rows[mini(n + 1, rows.size() - 1)][0] - rows[maxi(n - 1, 0)][0]).normalized()
		var side := Vector3.RIGHT
		var up: Vector3 = side.cross(ahead).normalized() # both lie in the bird's middle plane
		var ring: Array = []
		for k: int in sides:
			var angle: float = TAU * k / sides
			var below: bool = sin(angle) * up.y < -0.3
			ring.append([row[0] + side * cos(angle) * float(row[1]) + up * sin(angle) * float(row[2]),
					row[4] if below and row.size() > 4 else row[3]])
		rings.append(ring)
	var last: float = rows.size() - 1.0
	for n: int in rows.size() - 1:
		for k: int in sides:
			var m: int = (k + 1) % sides
			for corner: Array in [[n, k], [n + 1, k], [n + 1, m], [n, k], [n + 1, m], [n, m]]:
				var point: Array = rings[corner[0]][corner[1]]
				st.set_color((point[1] as Color).srgb_to_linear())
				st.set_uv(Vector2(part, corner[0] / last))
				st.set_uv2(Vector2(rows[corner[0]][0].y, rows[corner[0]][0].z))
				st.add_vertex(point[0])


## Both wings, spread. rows from shoulder to tip: [x, z of the front edge, z of the back edge, y]; the back part is `edge`.
static func _wings(st: SurfaceTool, rows: Array, front: Color, edge: Color, share: float = 0.5) -> void:
	for side: float in [-1.0, 1.0]:
		for n: int in rows.size() - 1:
			for band: int in 2:
				var corners: Array = []
				for pick: Array in [[n, band], [n + 1, band], [n + 1, band + 1], [n, band + 1]]:
					var row: Array = rows[pick[0]]
					var z: float = lerpf(row[1], row[2], [0.0, share, 1.0][pick[1]])
					corners.append([Vector3(side * row[0], row[3], z), pick[0] / (rows.size() - 1.0)])
				for k: int in ([0, 1, 2, 0, 2, 3] if side > 0.0 else [0, 2, 1, 0, 3, 2]):
					st.set_color((edge if band == 1 or n >= rows.size() - 2 else front).srgb_to_linear())
					st.set_uv(Vector2(WING, corners[k][1]))
					st.set_uv2(Vector2.ZERO)
					st.add_vertex(corners[k][0])


static func _legs(st: SurfaceTool, apart: float, from: float, back: float, thick: float, colour: Color, foot: float) -> void:
	for x: float in [-apart, apart]:
		_loft(st, LEG, [[Vector3(x, from, back), thick * 2.0, thick * 2.0, colour], [Vector3(x, from * 0.52, back + 0.025), thick, thick, colour],
				[Vector3(x, from * 0.48, back + 0.025), thick * 1.5, thick * 1.5, colour], [Vector3(x, 0.015, back), thick, thick, colour]], 5)
		_loft(st, LEG, [[Vector3(x, 0.012, back + 0.02), 0.01, 0.008, colour], [Vector3(x, 0.01, back - foot), foot * 0.55, 0.006, colour], [Vector3(x, 0.008, back - foot * 1.15), 0.004, 0.004, colour]], 5)


## A lesser flamingo, 0.9 m tall.
static func _flamingo(st: SurfaceTool) -> void:
	_loft(st, BODY, [[Vector3(0, 0.6, -0.2), 0.012, 0.012, PALE], [Vector3(0, 0.61, -0.16), 0.055, 0.06, PALE], [Vector3(0, 0.6, -0.08), 0.092, 0.095, PALE],
			[Vector3(0, 0.595, 0.03), 0.1, 0.098, PINK, PALE], [Vector3(0, 0.585, 0.13), 0.078, 0.075, PINK, PALE], [Vector3(0, 0.56, 0.22), 0.04, 0.036, CRIMSON, PINK],
			[Vector3(0, 0.54, 0.29), 0.012, 0.01, DARK]], 10)
	_loft(st, NECK, [[Vector3(0, 0.6, -0.13), 0.04, 0.045, PALE], [Vector3(0, 0.63, -0.21), 0.024, 0.026, PALE], [Vector3(0, 0.7, -0.255), 0.018, 0.019, PALE],
			[Vector3(0, 0.79, -0.235), 0.016, 0.017, PALE], [Vector3(0, 0.88, -0.19), 0.015, 0.016, PALE], [Vector3(0, 0.96, -0.185), 0.015, 0.016, PALE],
			[Vector3(0, 1.005, -0.215), 0.02, 0.022, PALE], [Vector3(0, 1.0, -0.255), 0.022, 0.027, PALE], [Vector3(0, 0.975, -0.29), 0.014, 0.018, CRIMSON],
			[Vector3(0, 0.945, -0.315), 0.012, 0.016, Color(0.35, 0.05, 0.08)], [Vector3(0, 0.905, -0.318), 0.009, 0.01, DARK], [Vector3(0, 0.888, -0.31), 0.003, 0.003, DARK]], 7)
	_legs(st, 0.03, 0.54, 0.02, 0.008, Color(0.86, 0.32, 0.36), 0.06)
	_wings(st, [[0.05, -0.1, 0.12, 0.63], [0.22, -0.13, 0.12, 0.65], [0.4, -0.08, 0.13, 0.64], [0.52, 0.0, 0.12, 0.63]], CRIMSON, DARK, 0.45)


## A great white pelican, afloat: y = 0 is the water.
static func _pelican(st: SurfaceTool) -> void:
	var grey := Color(0.24, 0.23, 0.23)
	_loft(st, BODY, [[Vector3(0, 0.14, -0.45), 0.02, 0.02, WHITE], [Vector3(0, 0.12, -0.37), 0.13, 0.13, WHITE], [Vector3(0, 0.12, -0.15), 0.2, 0.19, WHITE],
			[Vector3(0, 0.13, 0.15), 0.2, 0.18, WHITE], [Vector3(0, 0.16, 0.38), 0.13, 0.11, WHITE, WHITE], [Vector3(0, 0.19, 0.56), 0.06, 0.03, grey, WHITE], [Vector3(0, 0.2, 0.66), 0.03, 0.01, grey]], 10)
	_loft(st, NECK, [[Vector3(0, 0.2, -0.33), 0.07, 0.08, WHITE], [Vector3(0, 0.34, -0.43), 0.045, 0.05, WHITE], [Vector3(0, 0.48, -0.4), 0.036, 0.04, WHITE],
			[Vector3(0, 0.6, -0.35), 0.034, 0.038, WHITE], [Vector3(0, 0.68, -0.37), 0.045, 0.05, WHITE], [Vector3(0, 0.67, -0.44), 0.043, 0.05, Color(0.9, 0.7, 0.6)],
			[Vector3(0, 0.61, -0.52), 0.028, 0.045, YELLOW, YELLOW], [Vector3(0, 0.5, -0.64), 0.028, 0.045, Color(0.45, 0.5, 0.62), YELLOW], [Vector3(0, 0.38, -0.76), 0.018, 0.016, Color(0.45, 0.5, 0.62), YELLOW],
			[Vector3(0, 0.35, -0.785), 0.005, 0.005, CRIMSON]], 8)
	_wings(st, [[0.12, -0.25, 0.25, 0.24], [0.5, -0.32, 0.18, 0.28], [0.95, -0.22, 0.2, 0.27], [1.4, 0.0, 0.2, 0.25]], WHITE, DARK, 0.5)


static func _cormorant(st: SurfaceTool) -> void:
	var coat := Color(0.05, 0.055, 0.05)
	_loft(st, BODY, [[Vector3(0, 0.4, -0.13), 0.02, 0.02, WHITE], [Vector3(0, 0.34, -0.1), 0.07, 0.07, coat, WHITE], [Vector3(0, 0.25, -0.02), 0.085, 0.085, coat],
			[Vector3(0, 0.15, 0.08), 0.06, 0.06, coat], [Vector3(0, 0.06, 0.17), 0.05, 0.015, coat], [Vector3(0, -0.04, 0.24), 0.04, 0.006, coat]])
	_loft(st, NECK, [[Vector3(0, 0.36, -0.09), 0.045, 0.05, WHITE], [Vector3(0, 0.46, -0.14), 0.026, 0.028, WHITE], [Vector3(0, 0.56, -0.11), 0.022, 0.023, coat],
			[Vector3(0, 0.62, -0.12), 0.028, 0.028, coat], [Vector3(0, 0.63, -0.17), 0.02, 0.02, coat], [Vector3(0, 0.625, -0.24), 0.008, 0.008, YELLOW], [Vector3(0, 0.61, -0.26), 0.003, 0.003, DARK]], 7)
	_legs(st, 0.03, 0.12, 0.02, 0.01, DARK, 0.06)
	_wings(st, [[0.05, -0.1, 0.12, 0.34], [0.25, -0.14, 0.14, 0.42], [0.42, -0.05, 0.17, 0.4], [0.58, 0.05, 0.15, 0.32]], coat, Color(0.03, 0.03, 0.03))


## An African fish eagle: white head and breast, chestnut belly, black wings.
static func _fish_eagle(st: SurfaceTool) -> void:
	var chestnut := Color(0.33, 0.13, 0.06)
	_loft(st, BODY, [[Vector3(0, 0.52, -0.1), 0.03, 0.03, WHITE], [Vector3(0, 0.44, -0.08), 0.09, 0.09, DARK, WHITE], [Vector3(0, 0.32, -0.01), 0.115, 0.115, DARK, chestnut],
			[Vector3(0, 0.2, 0.06), 0.085, 0.085, DARK, chestnut], [Vector3(0, 0.1, 0.13), 0.05, 0.03, DARK, WHITE], [Vector3(0, 0.02, 0.19), 0.055, 0.008, WHITE]])
	_loft(st, NECK, [[Vector3(0, 0.46, -0.08), 0.075, 0.08, WHITE], [Vector3(0, 0.54, -0.1), 0.055, 0.058, WHITE], [Vector3(0, 0.61, -0.12), 0.05, 0.052, WHITE], [Vector3(0, 0.635, -0.16), 0.036, 0.036, WHITE],
			[Vector3(0, 0.62, -0.195), 0.018, 0.022, YELLOW], [Vector3(0, 0.6, -0.225), 0.012, 0.016, DARK], [Vector3(0, 0.575, -0.23), 0.003, 0.004, DARK]])
	_legs(st, 0.045, 0.16, 0.02, 0.016, YELLOW, 0.06)
	_wings(st, [[0.08, -0.14, 0.16, 0.44], [0.45, -0.2, 0.2, 0.48], [0.8, -0.12, 0.22, 0.47], [1.05, 0.0, 0.18, 0.45]], Color(0.2, 0.09, 0.05), DARK)


static func _egret(st: SurfaceTool) -> void:
	_loft(st, BODY, [[Vector3(0, 0.41, -0.16), 0.01, 0.01, WHITE], [Vector3(0, 0.41, -0.11), 0.05, 0.055, WHITE], [Vector3(0, 0.39, 0.0), 0.07, 0.07, WHITE], [Vector3(0, 0.36, 0.12), 0.045, 0.04, WHITE], [Vector3(0, 0.32, 0.22), 0.015, 0.01, WHITE]])
	_loft(st, NECK, [[Vector3(0, 0.41, -0.1), 0.03, 0.034, WHITE], [Vector3(0, 0.5, -0.18), 0.017, 0.018, WHITE], [Vector3(0, 0.6, -0.13), 0.014, 0.015, WHITE], [Vector3(0, 0.7, -0.14), 0.014, 0.015, WHITE],
			[Vector3(0, 0.735, -0.17), 0.022, 0.022, WHITE], [Vector3(0, 0.725, -0.22), 0.01, 0.011, YELLOW], [Vector3(0, 0.705, -0.3), 0.003, 0.003, YELLOW]], 7)
	_legs(st, 0.025, 0.36, 0.02, 0.007, DARK, 0.05)
	_wings(st, [[0.04, -0.09, 0.1, 0.42], [0.22, -0.13, 0.1, 0.44], [0.38, -0.05, 0.12, 0.43], [0.48, 0.03, 0.1, 0.42]], WHITE, WHITE)


## What shows of a hippo in the water: the back, and the head with ears, eyes and nostrils. y = 0 is the water.
static func hippo() -> Mesh:
	if _made.has(&"hippo"):
		return _made[&"hippo"]
	var hide := Color(0.2, 0.155, 0.15)
	var pink := Color(0.42, 0.25, 0.22)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_loft(st, BODY, [[Vector3(0, -0.55, -0.75), 0.1, 0.1, hide], [Vector3(0, -0.42, -0.6), 0.42, 0.5, hide, pink], [Vector3(0, -0.36, -0.1), 0.6, 0.62, hide, pink], [Vector3(0, -0.36, 0.6), 0.68, 0.66, hide, pink],
			[Vector3(0, -0.38, 1.2), 0.62, 0.62, hide, pink], [Vector3(0, -0.5, 1.65), 0.4, 0.42, hide], [Vector3(0, -0.6, 1.85), 0.1, 0.1, hide]], 16)
	_loft(st, BODY, [[Vector3(0, -0.22, -0.5), 0.3, 0.32, hide, pink], [Vector3(0, -0.1, -0.85), 0.27, 0.3, hide, pink], [Vector3(0, -0.08, -1.08), 0.22, 0.24, hide, pink], [Vector3(0, -0.12, -1.32), 0.2, 0.2, hide, pink],
			[Vector3(0, -0.12, -1.55), 0.27, 0.23, hide, pink], [Vector3(0, -0.14, -1.72), 0.24, 0.19, hide, pink], [Vector3(0, -0.18, -1.8), 0.08, 0.08, pink]], 14)
	for x: float in [-1.0, 1.0]:
		_loft(st, BODY, [[Vector3(x * 0.2, 0.1, -0.84), 0.035, 0.03, hide], [Vector3(x * 0.235, 0.2, -0.85), 0.055, 0.03, pink], [Vector3(x * 0.25, 0.26, -0.86), 0.01, 0.01, hide]], 7)
		_loft(st, BODY, [[Vector3(x * 0.15, 0.1, -0.98), 0.02, 0.02, hide], [Vector3(x * 0.155, 0.13, -1.03), 0.055, 0.055, hide], [Vector3(x * 0.16, 0.12, -1.1), 0.02, 0.02, DARK]], 7)
		_loft(st, BODY, [[Vector3(x * 0.12, 0.04, -1.5), 0.03, 0.03, hide], [Vector3(x * 0.125, 0.09, -1.57), 0.055, 0.04, hide], [Vector3(x * 0.13, 0.06, -1.65), 0.02, 0.02, DARK]], 7)
	var material: ShaderMaterial = _material({"neck": Vector3.ZERO, "leg": Vector3.ZERO, "down": 0.0, "out": 0.0})
	material.set_shader_parameter(&"gloss", 0.28)
	material.set_shader_parameter(&"dive", 0.55)
	_made[&"hippo"] = _finished(st, material)
	return _made[&"hippo"]


## Clumps of papyrus at these places, below one parent: the plant of the swamps close by, its lighter shape further off and
## a few broad blades beyond FAR_CLUMPS, up to "far" metres.
static func stand_papyrus(below: Node3D, places: Array[Transform3D], far: float, called: String) -> void:
	var plant: Array[Mesh] = PlantLibrary.scene_info(&"papyrus")["meshes"]
	for tier: Array in [["", plant[0], 0.0, CLOSE_CLUMPS], ["Mid", plant[1], CLOSE_CLUMPS, FAR_CLUMPS], ["Far", _far_papyrus(), FAR_CLUMPS, far]]:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = tier[1]
		multi.instance_count = places.size()
		for n: int in places.size():
			multi.set_instance_transform(n, places[n])
			multi.set_instance_custom_data(n, PAPYRUS_GREENS[n % PAPYRUS_GREENS.size()])
		var shown := MultiMeshInstance3D.new()
		shown.name = "Papyrus%s_%s" % [tier[0], called]
		shown.multimesh = multi
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shown.visibility_range_begin = tier[2]
		shown.visibility_range_end = tier[3]
		below.add_child(shown)


## A clump of papyrus seen from far off: five stems, each with a mop of drooping blades.
static func _far_papyrus() -> Mesh:
	const NAME: StringName = &"papyrus_far"
	if _made.has(NAME):
		return _made[NAME]
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n: int in 5:
		var turn: float = rng.randf() * TAU
		var out := Vector3(cos(turn), 0, sin(turn))
		var foot: Vector3 = out * rng.randf_range(0.05, 0.5)
		var tall: float = rng.randf_range(1.5, 2.7)
		var top: Vector3 = foot + out * rng.randf_range(0.1, 0.5) + Vector3.UP * tall
		var green := Color(0.36, 0.5, 0.2).lerp(Color(0.46, 0.54, 0.25), rng.randf() * 0.6)
		var across: Vector3 = out.cross(Vector3.UP) * 0.045
		_blade(st, [foot - across, foot + across, top + across * 0.6, top - across * 0.6], green * 0.7, green, 0.0, tall / 2.7)
		var threads: int = 5
		for k: int in threads:
			var angle: float = TAU * (k + rng.randf() * 0.7) / threads
			var way := Vector3(cos(angle), 0, sin(angle))
			var long: float = rng.randf_range(0.2, 0.34)
			var wide: Vector3 = way.cross(Vector3.UP) * 0.07
			var middle: Vector3 = top + way * long * 0.6 + Vector3.UP * long * rng.randf_range(0.35, 0.75)
			var tip: Vector3 = top + way * long * 1.15 + Vector3.UP * long * rng.randf_range(-0.35, 0.3)
			var light := Color(0.5, 0.64, 0.3).lerp(Color(0.58, 0.66, 0.34), rng.randf() * 0.5)
			_blade(st, [top - wide * 0.4, top + wide * 0.4, middle + wide, middle - wide], green, light, tall / 2.7, 1.0)
			_blade(st, [middle - wide, middle + wide, tip + wide * 0.2, tip - wide * 0.2], light, light, 1.0, 1.0)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var material := ShaderMaterial.new()
	material.shader = load("res://world/shore/papyrus.gdshader")
	mesh.surface_set_material(0, material)
	_made[NAME] = mesh
	return mesh


static func _blade(st: SurfaceTool, corners: Array, low: Color, high: Color, from: float, to: float) -> void:
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color((low if k < 2 else high).srgb_to_linear())
		st.set_uv(Vector2(0, from if k < 2 else to))
		st.add_vertex(corners[k])
