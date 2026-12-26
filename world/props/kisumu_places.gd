class_name KisumuPlaces
extends Node3D
## Builds the two Kisumu story landmarks that stand outside TownYards' generic buildings:
## 1) Njoroge's open-air mechanic yard at mechanic_yard (-58, 6), leaving a clear 6 x 5 m apron.
## 2) Ziwa Moto's daytime front outside BeachClub's gate at lake_club (-764.7, 568.0).
## Everything grounds to map.height_at(), suppresses grass via TownGrass.add_exclusion(), uses
## CityMap.sheet_material() ribbed corrugated iron for the workshop roof/walls, and stays well under
## the 14 draw-call budget for the yard.

const YARD_AT := Vector2(-58.0, 6.0)
const YARD_FACE := Vector2(-45.3, -23.3) ## faces the clock tower roundabout
const YARD_APRON := Rect2(-3.0, -2.5, 6.0, 5.0) ## 6 x 5 m kept completely free in local XZ
const YARD_GRASS_EXCLUSION := Rect2(-4.4, 2.0, 10.7, 5.8) ## slab plus 0.3 m margin
const YARD_CLEAR_RADIUS: float = 8.8
const CLOCK_TOWER_STORY := Vector2(-30.0, -8.0)
const CLOCK_TOWER_MONUMENT := Vector2(-45.3, -23.3)
const CLOCK_TOWER_CLEAR: float = 12.0

const CLUB_DOOR_CLEAR: float = 6.0
const CLUB_GATE_LOCAL := Vector3(0.0, BeachClub.RISE, 11.0)

const OIL_FLOOR_SHADER: String = "
shader_type spatial;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
varying vec3 loc;
void vertex() { loc = VERTEX; }
void fragment() {
	float dust = noise(loc.xz * 1.1 + 4.1);
	float grit = noise(loc.xz * 11.0 + 1.3);
	float b1 = smoothstep(1.35, 0.25, length((loc.xz - vec2(-1.45, 4.45)) * vec2(0.85, 1.0)));
	float b2 = smoothstep(1.25, 0.22, length((loc.xz - vec2(2.15, 4.65)) * vec2(0.95, 0.85)));
	float b3 = smoothstep(0.95, 0.18, length((loc.xz - vec2(0.95, 6.05)) * vec2(1.0, 1.0)));
	float b4 = smoothstep(0.65, 0.12, length((loc.xz - vec2(-0.35, 3.65)) * vec2(1.2, 0.8)));
	float blot = clamp(b1 + b2 + b3 * 0.9 + b4 * 0.85, 0.0, 1.0);
	float streaks = smoothstep(0.42, 0.72, noise(loc.xz * 1.9 + 7.2)) * 0.52;
	float oil = clamp(blot * 0.95 + streaks * (0.45 + 0.55 * blot), 0.0, 1.0);
	vec3 concrete = mix(vec3(0.24, 0.21, 0.18), vec3(0.39, 0.31, 0.23), dust * 0.55 + grit * 0.25);
	vec3 dark_oil = vec3(0.032, 0.028, 0.025);
	ALBEDO = mix(concrete, dark_oil, smoothstep(0.20, 0.68, oil));
	ROUGHNESS = mix(0.93, 0.46, smoothstep(0.32, 0.80, oil));
	SPECULAR = mix(0.22, 0.36, smoothstep(0.32, 0.80, oil));
}"

const SWEPT_PATH_SHADER: String = "
shader_type spatial;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
varying vec3 loc;
void vertex() { loc = VERTEX; }
void fragment() {
	float edge = smoothstep(2.8, 1.9, abs(loc.x));
	float sweep = 0.5 + 0.5 * sin(loc.z * 11.0 + noise(loc.xz * 2.1) * 2.5);
	float grit = noise(loc.xz * 8.0);
	vec3 murram = mix(vec3(0.49, 0.36, 0.24), vec3(0.59, 0.46, 0.33), sweep * 0.4 + grit * 0.35);
	ALBEDO = murram;
	ROUGHNESS = 0.94;
	ALPHA = edge;
}"

## Compact 5x7 pixel font for authentic uneven hand-painted signage (zero external assets).
const FONT_5X7: Dictionary = {
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"G": ["01111", "10000", "10000", "10111", "10001", "10001", "01110"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
	"J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"&": ["01100", "10010", "01100", "01010", "10001", "10010", "01101"],
	".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
	"-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
	" ": ["00000", "00000", "00000", "00000", "00000", "00000", "00000"],
}

var yard_root: Node3D
var club_front_root: Node3D
var cleared_plants: int = 0
var solid_boxes: Array[AABB] = []


static func put_on(map: CityMap, yards: TownYards) -> KisumuPlaces:
	if map == null or map.id != &"kisumu":
		return null
	var existing: Node = map.get_node_or_null(^"KisumuPlaces")
	if existing is KisumuPlaces:
		return existing as KisumuPlaces
	var node := KisumuPlaces.new()
	node.name = "KisumuPlaces"
	map.add_child(node)
	node._build(map, yards)
	return node


static func yard_transform(map: CityMap) -> Transform3D:
	var origin := Vector3(YARD_AT.x, map.height_at(Vector3(YARD_AT.x, 0.0, YARD_AT.y)), YARD_AT.y)
	var look_dir := Vector3(YARD_FACE.x - YARD_AT.x, 0.0, YARD_FACE.y - YARD_AT.y).normalized()
	return Transform3D(Basis.looking_at(look_dir, Vector3.UP), origin)


static func club_door_world() -> Vector3:
	return BeachClub.at() * CLUB_GATE_LOCAL


func _build(map: CityMap, yards: TownYards) -> void:
	_clear_town_plants(yards)
	yard_root = Node3D.new()
	yard_root.name = "MechanicYard"
	yard_root.transform = yard_transform(map)
	add_child(yard_root)
	# Suppress TownGrass tufts over the whole workshop concrete slab plus 0.3 m margin.
	var grass: TownGrass = map.get_node_or_null(^"Grass") as TownGrass
	if grass != null:
		grass.add_exclusion(yard_root.transform, YARD_GRASS_EXCLUSION)
	_build_mechanic_yard(yard_root)

	club_front_root = Node3D.new()
	club_front_root.name = "ClubDayFront"
	club_front_root.transform = BeachClub.at()
	add_child(club_front_root)
	_build_club_front(club_front_root, map)


func _clear_town_plants(yards: TownYards) -> void:
	if yards == null:
		return
	var lots: TownLots = yards.get_node_or_null(^"Lots") as TownLots
	if lots != null:
		cleared_plants += lots.clear_near(YARD_AT, 11.0)
	if yards.plants == null:
		return
	var door_pos: Vector3 = club_door_world()
	var club_at_story := Vector3(-764.7, 0.0, 568.0)
	var yard_center := Vector3(YARD_AT.x, 0.0, YARD_AT.y)
	var kinds: Array[StringName] = []
	for k: StringName in TownYards.OPEN:
		if not kinds.has(k):
			kinds.append(k)
	for k: StringName in TownYards.SHADE:
		if not kinds.has(k):
			kinds.append(k)
	for k: StringName in [&"bush_croton", &"bush_searsia", &"grevillea", &"tree_round_a", &"tree_round_b", &"tree_lone"]:
		if not kinds.has(k):
			kinds.append(k)
	var touched: bool = false
	for kind: StringName in kinds:
		var list: Array[Transform3D] = yards.plants.instances(kind)
		if list.is_empty():
			continue
		var kept: Array[Transform3D] = []
		var is_bush: bool = String(kind).begins_with("bush_")
		for xf: Transform3D in list:
			var p := Vector2(xf.origin.x, xf.origin.z)
			var near_club_door: bool = p.distance_to(Vector2(door_pos.x, door_pos.z)) < CLUB_DOOR_CLEAR \
					or p.distance_to(Vector2(club_at_story.x, club_at_story.z)) < CLUB_DOOR_CLEAR
			var near_yard: bool = p.distance_to(Vector2(yard_center.x, yard_center.z)) < YARD_CLEAR_RADIUS
			if (is_bush and near_club_door) or near_yard:
				cleared_plants += 1
				continue
			kept.append(xf)
		if kept.size() != list.size():
			yards.plants.set_instances(kind, kept)
			touched = true
	if touched:
		yards.plants.build_cards()


# ---------------------------------------------------------------------------
# 1) Njoroge's Mechanic Yard (-58, 6) — 11 draw calls total (budget <= 14)
# ---------------------------------------------------------------------------

func _build_mechanic_yard(root: Node3D) -> void:
	var tools: Dictionary = {}
	var sheet_mat: StandardMaterial3D = CityMap.sheet_material()
	var mat_metal: StandardMaterial3D = _mat(Color(0.16, 0.17, 0.19), 0.40, 0.82)
	var mat_wood: StandardMaterial3D = _mat(Color(0.38, 0.24, 0.13), 0.88)
	var mat_rubber: StandardMaterial3D = _mat(Color(0.055, 0.055, 0.06), 0.90)
	var mat_props := StandardMaterial3D.new() ## vertex-coloured clutter: jerrycans, rags, sack, vice, bolts
	mat_props.vertex_color_use_as_albedo = true
	mat_props.vertex_color_is_srgb = true
	mat_props.roughness = 0.72
	mat_props.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mat_net: StandardMaterial3D = _mat(Color(0.09, 0.29, 0.13, 0.76), 0.95)
	mat_net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_net.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mat_slab := ShaderMaterial.new()
	mat_slab.shader = _shader(OIL_FLOOR_SHADER)

	# Oil-dark concrete floor slab raised to +0.08 m so ground stays well below.
	_add_box(tools, Vector3(0.0, -0.37, 4.9), Vector3(8.0, 0.90, 5.0), mat_slab)
	_add_box(tools, Vector3(4.9, -0.39, 4.9), Vector3(2.2, 0.86, 4.6), mat_slab)

	# Four outer steel poles plus front lintel beam and concrete footings.
	var roof_front_y: float = 2.85
	var roof_back_y: float = 2.38
	var roof_tilt: float = atan2(roof_front_y - roof_back_y, 5.4)
	for px: float in [-3.65, 3.65]:
		_add_cyl(tools, Vector3(px, -0.8, 2.75), Vector3(px, roof_front_y - 0.06, 2.75), 0.055, mat_metal)
		_add_col_box(tools, Vector3(px, 0.14, 2.75), Vector3(0.24, 0.22, 0.24), mat_props, Color(0.55, 0.52, 0.47))
		_stop(root, Vector3(px, 1.0, 2.75), Vector3(0.18, 2.0, 0.18))
		_add_cyl(tools, Vector3(px, -0.8, 7.05), Vector3(px, roof_back_y - 0.04, 7.05), 0.055, mat_metal)
		_add_col_box(tools, Vector3(px, 0.14, 7.05), Vector3(0.24, 0.22, 0.24), mat_props, Color(0.55, 0.52, 0.47))
		_stop(root, Vector3(px, 1.0, 7.05), Vector3(0.18, 2.0, 0.18))
	_add_box(tools, Vector3(0.0, roof_front_y - 0.12, 2.75), Vector3(7.4, 0.10, 0.08), mat_metal)
	# Side-bay poles for the green shade net.
	for pz: float in [2.75, 6.85]:
		_add_cyl(tools, Vector3(5.85, -0.8, pz), Vector3(5.85, 2.25, pz), 0.04, mat_metal)
		_stop(root, Vector3(5.85, 1.0, pz), Vector3(0.14, 2.0, 0.14))

	# Wooden purlins supporting the corrugated roof.
	for rz: float in [2.75, 4.9, 7.05]:
		var ry: float = lerpf(roof_front_y - 0.05, roof_back_y - 0.05, (rz - 2.75) / 4.3)
		_add_box(tools, Vector3(0.0, ry, rz), Vector3(8.1, 0.08, 0.08), mat_wood)

	# Corrugated iron (mabati) roof using CityMap.sheet_material(): real 3D ribs visible inside & out,
	# two sheets of different age (one shiny newer zinc, one heavily rusted older), one bent corner.
	var slope_xf := Transform3D(Basis(Vector3.RIGHT, roof_tilt), Vector3(0.0, 2.66, 4.82))
	var sheet_count: int = 9
	var total_w: float = 8.46
	var sheet_w: float = total_w / sheet_count
	var sheet_colours: Array[Color] = [
		Color(0.56, 0.42, 0.34), Color(0.51, 0.49, 0.46), Color(0.70, 0.72, 0.73), # idx 2 = newer bright zinc
		Color(0.52, 0.41, 0.33), Color(0.54, 0.48, 0.43), Color(0.46, 0.28, 0.19), # idx 5 = older heavy rust
		Color(0.53, 0.46, 0.40), Color(0.56, 0.45, 0.36), Color(0.49, 0.38, 0.30), # idx 8 = bent front corner
	]
	for si: int in sheet_count:
		var x0: float = -total_w * 0.5 + si * sheet_w
		var bend: float = 0.19 if si == sheet_count - 1 else 0.0
		_add_corrugated_sheet(tools, sheet_mat, slope_xf, x0, sheet_w + 0.03, 5.58, 0.035, 7, sheet_colours[si], bend)

	# Corrugated iron back windbreak wall and left rail wall (same sheet_material, ribs vertical).
	var back_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.78, 7.12))
	for si: int in 8:
		var bx0: float = -3.8 + si * 0.96
		var col := Color(0.48, 0.32, 0.24) if si % 3 == 0 else Color(0.54, 0.48, 0.43)
		if si == 2:
			col = Color(0.68, 0.70, 0.71) # newer replacement wall sheet
		_add_corrugated_sheet(tools, sheet_mat, back_xf, bx0, 0.98, 1.48, 0.028, 6, col, 0.0)
	_add_box(tools, Vector3(0.0, 1.54, 7.12), Vector3(7.7, 0.06, 0.09), mat_wood)
	_stop(root, Vector3(0.0, 0.9, 7.12), Vector3(7.7, 1.8, 0.18))
	var left_xf := Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(-3.72, 0.76, 4.9))
	_add_corrugated_sheet(tools, sheet_mat, left_xf, -2.15, 4.3, 1.32, 0.028, 22, Color(0.54, 0.49, 0.44), 0.0)
	_stop(root, Vector3(-3.72, 0.9, 4.9), Vector3(0.18, 1.8, 4.3))

	# Green shade net over the side bay (+x).
	_add_box(tools, Vector3(4.78, 2.28, 4.8), Vector3(2.35, 0.02, 4.35), mat_net, Basis(Vector3.BACK, 0.12))

	# Hand-painted wooden signboard with uneven hand-lettered font + painted motorbike (1 draw call!).
	_add_box(tools, Vector3(0.0, roof_front_y + 0.50, 2.52), Vector3(4.0, 0.84, 0.06), mat_wood)
	var sign_quad := QuadMesh.new()
	sign_quad.size = Vector2(3.86, 0.74)
	var sign_mi := MeshInstance3D.new()
	sign_mi.mesh = sign_quad
	sign_mi.material_override = _hand_painted_yard_sign()
	sign_mi.position = Vector3(0.0, roof_front_y + 0.50, 2.485)
	sign_mi.rotation.y = PI
	root.add_child(sign_mi)

	# Calendar (no real brand) + painted spanner shadowboard on inside back wall (1 draw call!).
	var wall_quad := QuadMesh.new()
	wall_quad.size = Vector2(1.45, 0.72)
	var wall_mi := MeshInstance3D.new()
	wall_mi.mesh = wall_quad
	wall_mi.material_override = _wall_board_material()
	wall_mi.position = Vector3(-1.85, 1.18, 7.06)
	wall_mi.rotation.y = PI
	root.add_child(wall_mi)

	# Workbench along the back-left with blue vice, tin of bolts, tool tray, rags, radio.
	_add_box(tools, Vector3(-1.85, 0.86, 6.45), Vector3(2.8, 0.07, 0.78), mat_wood)
	_add_box(tools, Vector3(-1.85, 0.34, 6.45), Vector3(2.6, 0.04, 0.64), mat_wood)
	for lx: float in [-3.12, -0.58]:
		for lz: float in [6.12, 6.78]:
			_add_box(tools, Vector3(lx, 0.43, lz), Vector3(0.07, 0.86, 0.07), mat_metal)
	_stop(root, Vector3(-1.85, 0.46, 6.45), Vector3(2.82, 0.92, 0.80))
	# Blue bench vice.
	_add_col_box(tools, Vector3(-0.72, 0.95, 6.18), Vector3(0.18, 0.12, 0.24), mat_props, Color(0.10, 0.32, 0.60))
	_add_box(tools, Vector3(-0.72, 1.04, 6.12), Vector3(0.15, 0.10, 0.06), mat_metal)
	_add_cyl(tools, Vector3(-0.84, 0.96, 6.08), Vector3(-0.60, 0.96, 6.08), 0.012, mat_metal)
	# Tin overflowing with bolts on the workbench.
	_add_col_cyl(tools, Vector3(-1.15, 0.895, 6.26), Vector3(-1.15, 1.015, 6.26), 0.075, mat_props, Color(0.68, 0.66, 0.62), 10)
	for bi: int in 6:
		var ang: float = bi * TAU / 6.0
		_add_cyl(tools, Vector3(-1.15 + cos(ang) * 0.032, 1.01, 6.26 + sin(ang) * 0.032),
				Vector3(-1.15 + cos(ang) * 0.035, 1.045, 6.26 + sin(ang) * 0.035), 0.009, mat_metal, 6)
	# Yellow tool tray + portable radio with antenna.
	_add_col_box(tools, Vector3(-1.60, 0.92, 6.36), Vector3(0.42, 0.05, 0.22), mat_props, Color(0.90, 0.66, 0.08))
	_add_box(tools, Vector3(-2.65, 1.00, 6.50), Vector3(0.32, 0.20, 0.12), mat_metal)
	_add_col_box(tools, Vector3(-2.57, 1.00, 6.435), Vector3(0.12, 0.13, 0.015), mat_props, Color(0.65, 0.64, 0.60))
	_add_col_box(tools, Vector3(-2.74, 1.03, 6.435), Vector3(0.09, 0.045, 0.015), mat_props, Color(0.92, 0.68, 0.10))
	_add_cyl(tools, Vector3(-2.52, 1.10, 6.52), Vector3(-2.46, 1.48, 6.52), 0.004, mat_metal)
	# Real spanners hanging directly in front of their painted shadow outlines on the wall (wall_mi rotated PI).
	for sp: int in 3:
		var sx: float = -1.96 - sp * 0.16
		var sh: float = 0.25 + sp * 0.055
		_add_box(tools, Vector3(sx, 1.24 - sh * 0.4, 7.03), Vector3(0.024, sh, 0.012), mat_metal)
		_add_box(tools, Vector3(sx, 1.25, 7.03), Vector3(0.058, 0.042, 0.014), mat_metal)
	# Hanging drive chain looped over a nail on the right half of the back wall.
	_add_cyl(tools, Vector3(0.25, 1.32, 7.08), Vector3(0.25, 1.32, 6.96), 0.012, mat_metal)
	for cl: int in 9:
		var a: float = cl * PI / 8.0
		var lx: float = 0.25 + cos(a) * 0.08
		var ly: float = 1.30 - absf(sin(a)) * 0.44
		_add_box(tools, Vector3(lx, ly, 7.01), Vector3(0.026, 0.055, 0.022), mat_metal)

	# Engine block sitting on a slatted wooden crate + sack of husks/sawdust for soaking oil.
	_add_box(tools, Vector3(0.95, 0.35, 6.18), Vector3(0.68, 0.54, 0.62), mat_wood)
	for cx_off: float in [-0.33, 0.33]:
		for cz_off: float in [-0.30, 0.30]:
			_add_box(tools, Vector3(0.95 + cx_off, 0.35, 6.18 + cz_off), Vector3(0.06, 0.56, 0.06), mat_metal)
	for slat_y: float in [0.19, 0.35, 0.51]:
		_add_box(tools, Vector3(0.95, slat_y, 5.865), Vector3(0.68, 0.03, 0.02), mat_metal)
	_stop(root, Vector3(0.95, 0.46, 6.18), Vector3(0.70, 0.80, 0.64))
	_add_col_box(tools, Vector3(0.95, 0.75, 6.18), Vector3(0.36, 0.26, 0.30), mat_props, Color(0.56, 0.55, 0.53))
	for fin: int in 5:
		_add_box(tools, Vector3(0.95, 0.82 + fin * 0.042, 6.18), Vector3(0.28, 0.018, 0.26), mat_metal)
	_add_cyl(tools, Vector3(0.74, 0.77, 6.18), Vector3(1.16, 0.77, 6.18), 0.09, mat_metal)
	_add_cyl(tools, Vector3(0.95, 0.90, 6.03), Vector3(0.95, 0.72, 5.85), 0.032, mat_wood)
	# Slumped burlap sack of husks for oil spills right beside the crate.
	_add_col_cyl(tools, Vector3(1.58, 0.08, 6.26), Vector3(1.62, 0.66, 6.28), 0.24, mat_props, Color(0.62, 0.50, 0.32), 10)
	_add_col_cyl(tools, Vector3(1.62, 0.66, 6.28), Vector3(1.60, 0.76, 6.26), 0.10, mat_props, Color(0.52, 0.41, 0.26), 8)
	# Oily crumpled rags on the floor & bench edge.
	for rag: Array in [
		[Vector3(-0.88, 0.095, 4.15), Vector3(0.30, 0.025, 0.22), Color(0.45, 0.14, 0.12), 0.4],
		[Vector3(1.42, 0.095, 4.95), Vector3(0.26, 0.022, 0.20), Color(0.26, 0.25, 0.24), -0.6],
		[Vector3(-2.15, 0.905, 6.22), Vector3(0.24, 0.02, 0.18), Color(0.38, 0.36, 0.31), 0.2],
	]:
		_add_col_box(tools, rag[0], rag[1], mat_props, rag[2], Basis(Vector3.UP, rag[3]))

	# Jerrycans with handles beside the workbench.
	for jc: Array in [
		[Vector3(-3.28, 0.29, 5.75), Color(0.90, 0.67, 0.08), 0.25],
		[Vector3(-2.92, 0.29, 5.65), Color(0.86, 0.63, 0.06), -0.4],
		[Vector3(-3.26, 0.29, 5.32), Color(0.10, 0.32, 0.58), 0.1],
	]:
		var jb := Basis(Vector3.UP, jc[2])
		_add_col_box(tools, jc[0], Vector3(0.22, 0.42, 0.32), mat_props, jc[1], jb)
		_add_cyl(tools, jc[0] + jb * Vector3(0.0, 0.21, -0.07), jc[0] + jb * Vector3(0.0, 0.27, -0.07), 0.035, mat_metal)
		_add_col_box(tools, jc[0] + jb * Vector3(0.0, 0.24, 0.06), Vector3(0.045, 0.045, 0.14), mat_props, jc[1], jb)

	# Tyres stacked near front-right pole and two hung along the left wall rail.
	for ti: int in 4:
		_add_tyre(tools, Vector3(3.05, 0.18 + ti * 0.20, 3.35), 0.29, 0.10, Vector3.UP, mat_rubber)
	_stop(root, Vector3(3.05, 0.48, 3.35), Vector3(0.68, 0.84, 0.68))
	_add_tyre(tools, Vector3(-3.55, 1.44, 4.15), 0.29, 0.095, Vector3.RIGHT, mat_rubber)
	_add_tyre(tools, Vector3(-3.55, 1.44, 4.95), 0.29, 0.095, Vector3.RIGHT, mat_rubber)

	# Customer waiting bench tucked outside the 6 x 5 m clear apron (x <= -3.0).
	_add_box(tools, Vector3(-3.65, 0.44, 1.65), Vector3(0.42, 0.055, 1.65), mat_wood)
	for bz: float in [1.05, 2.25]:
		_add_box(tools, Vector3(-3.65, 0.22, bz), Vector3(0.38, 0.44, 0.07), mat_metal)
	_stop(root, Vector3(-3.65, 0.25, 1.65), Vector3(0.45, 0.50, 1.68))

	for mat: Material in tools:
		var st: SurfaceTool = tools[mat]
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		root.add_child(mi)

	# Two real Blender bodas in pieces + leaning bodywork cover (auto-seated onto y = 0.08 m slab).
	_add_boda_pieces(root, 0, [
		["bike_a_0", Transform3D(Basis(Vector3.UP, 0.28), Vector3(-1.45, 0.09, 4.45)), false],
		["stand_0", Transform3D(Basis(Vector3.UP, 0.28), Vector3(-1.45, 0.09, 4.45)), false],
		["seat_a_0", Transform3D(Basis(Vector3.BACK, 1.35) * Basis(Vector3.UP, 0.1), Vector3(-2.6, 0.09, 5.95)), true],
		["front_a_0", Transform3D(Basis(Vector3.RIGHT, 1.48) * Basis(Vector3.UP, 0.5), Vector3(-0.35, 0.09, 4.85)), true],
		["wheelf_a_0", Transform3D(Basis(Vector3.BACK, 0.25) * Basis(Vector3.UP, 1.35), Vector3(-0.18, 0.09, 3.35)), true],
		["cover_a_0", Transform3D(Basis(Vector3.RIGHT, -0.22) * Basis(Vector3.UP, 0.08), Vector3(2.85, 0.09, 6.72)), true],
	])
	_stop(root, Vector3(-1.45, 0.62, 4.45), Vector3(0.75, 1.1, 1.75))

	_add_boda_pieces(root, 1, [
		["bike_b_0", Transform3D(Basis(Vector3.UP, -0.45), Vector3(2.15, 0.09, 4.65)), false],
		["stand_0", Transform3D(Basis(Vector3.UP, -0.45), Vector3(2.15, 0.09, 4.65)), false],
		["front_b_0", Transform3D(Basis(Vector3.UP, -0.45), Vector3(2.15, 0.09, 4.65)), false],
		["wheelr_b_0", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(4.55, 0.09, 4.95)), true],
	])
	_stop(root, Vector3(2.15, 0.62, 4.65), Vector3(0.75, 1.1, 1.75))


# ---------------------------------------------------------------------------
# 2) Ziwa Moto Club Daytime Front (outside BeachClub's gate, never inside)
# ---------------------------------------------------------------------------

func _build_club_front(root: Node3D, map: CityMap) -> void:
	var tools: Dictionary = {}
	var mat_wood: StandardMaterial3D = _mat(Color(0.36, 0.22, 0.12), 0.85)
	var mat_dark: StandardMaterial3D = _mat(Color(0.11, 0.10, 0.10), 0.55, 0.5)
	var mat_canvas_a: StandardMaterial3D = _mat(Color(0.84, 0.30, 0.10), 0.90)
	var mat_canvas_b: StandardMaterial3D = _mat(Color(0.92, 0.86, 0.72), 0.90)
	var mat_crate_r: StandardMaterial3D = _mat(Color(0.68, 0.12, 0.09), 0.55)
	var mat_crate_y: StandardMaterial3D = _mat(Color(0.88, 0.68, 0.10), 0.55)
	var mat_bottle: StandardMaterial3D = _mat(Color(0.10, 0.28, 0.09), 0.12)
	var mat_lamp: StandardMaterial3D = _mat(Color(1.0, 0.84, 0.52), 0.20)
	mat_lamp.emission_enabled = true
	mat_lamp.emission = Color(1.0, 0.74, 0.36)
	mat_lamp.emission_energy_multiplier = 1.6

	var xf_inv: Transform3D = root.transform.affine_inverse()
	var local_ground: Callable = func(lx: float, lz: float) -> float:
		var wp: Vector3 = root.transform * Vector3(lx, 0.0, lz)
		return (xf_inv * Vector3(wp.x, map.height_at(wp), wp.z)).y

	# Swept sandy path joining the concrete ramp lip (z = 13.0) straight to the service street (z = 20.6).
	var path_st := SurfaceTool.new()
	path_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 10
	for i: int in segs:
		var z0: float = lerpf(13.0, 20.6, float(i) / segs)
		var z1: float = lerpf(13.0, 20.6, float(i + 1) / segs)
		var y0: float = maxf(local_ground.call(0.0, z0), BeachClub.RISE - 0.02) if z0 < 14.4 else local_ground.call(0.0, z0)
		var y1: float = maxf(local_ground.call(0.0, z1), BeachClub.RISE - 0.02) if z1 < 14.4 else local_ground.call(0.0, z1)
		y0 += 0.05
		y1 += 0.05
		var a := Vector3(-2.9, y0, z0)
		var b := Vector3(2.9, y0, z0)
		var c := Vector3(2.9, y1, z1)
		var d := Vector3(-2.9, y1, z1)
		for v: Vector3 in [a, b, c, a, c, d]:
			path_st.set_normal(Vector3.UP)
			path_st.add_vertex(v)
	var path_mat := ShaderMaterial.new()
	path_mat.shader = _shader(SWEPT_PATH_SHADER)
	var path_mi := MeshInstance3D.new()
	path_mi.mesh = path_st.commit()
	path_mi.material_override = path_mat
	root.add_child(path_mi)

	# Timber entry arch frame & daytime lit welcome lantern.
	var door_y: float = BeachClub.RISE
	for side: float in [-1.0, 1.0]:
		_add_box(tools, Vector3(side * 3.82, door_y + 1.55, 11.45), Vector3(0.18, 3.1, 0.18), mat_wood)
	_add_box(tools, Vector3(0.0, door_y + 2.95, 11.45), Vector3(7.9, 0.18, 0.22), mat_wood)
	_add_box(tools, Vector3(4.42, door_y + 2.45, 11.68), Vector3(0.10, 0.10, 0.50), mat_dark)
	_add_cyl(tools, Vector3(4.42, door_y + 2.15, 11.90), Vector3(4.42, door_y + 2.40, 11.90), 0.13, mat_lamp, 10)

	# Menu board: half as many words, twice the size, bold and readable from across the street.
	var mx: float = 3.55
	var mz: float = 14.1
	var my: float = local_ground.call(mx, mz)
	var m_basis := Basis(Vector3.UP, -0.35)
	_add_box(tools, Vector3(mx, my + 0.56, mz), Vector3(0.98, 1.12, 0.08), mat_wood, m_basis)
	_add_board_face(root, Vector3(mx, my + 0.57, mz) + m_basis * Vector3(0.0, 0.0, 0.044), -0.35, Vector2(0.90, 1.00),
			"ZIWA MOTO", "TILAPIA\nCHAI\nLIVE 6 PM",
			Color(0.09, 0.12, 0.11), Color(0.96, 0.92, 0.78), Color(0.96, 0.55, 0.18), 28)
	_stop(root, Vector3(mx, my + 0.56, mz), Vector3(1.00, 1.14, 0.45))

	# Poster: half as many words, twice the size, crisp inside border.
	_add_board_face(root, Vector3(-4.4, door_y + 1.85, 11.465), 0.0, Vector2(0.76, 0.92),
			"6 PM LIVE", "DRUMS",
			Color(0.86, 0.34, 0.12), Color(0.98, 0.95, 0.84), Color(0.10, 0.18, 0.24), 26)

	# Two daytime patio tables with umbrellas and legged chairs on both sides of the gate.
	for i: int in 2:
		# Between the palms at the wall: cars arrive along the road, whose edge is at z = 14.8.
		var tx: float = -9.8 if i == 0 else 9.8
		var tz: float = 13.1
		var ty: float = local_ground.call(tx, tz)
		_add_cyl(tools, Vector3(tx, ty - 0.15, tz), Vector3(tx, ty + 0.74, tz), 0.045, mat_dark)
		_add_cyl(tools, Vector3(tx, ty + 0.72, tz), Vector3(tx, ty + 0.76, tz), 0.62, mat_wood, 14)
		_add_cyl(tools, Vector3(tx, ty + 0.74, tz), Vector3(tx, ty + 2.55, tz), 0.032, mat_wood)
		var umb := CylinderMesh.new()
		umb.top_radius = 0.06
		umb.bottom_radius = 1.45
		umb.height = 0.55
		umb.radial_segments = 10
		_add_mesh(tools, umb, Transform3D(Basis.IDENTITY, Vector3(tx, ty + 2.48, tz)), mat_canvas_a if i == 0 else mat_canvas_b)
		for cs: float in [-0.92, 0.92]:
			var cx_ch: float = tx + cs
			var back_x: float = cs * 1.18
			_add_box(tools, Vector3(cx_ch, ty + 0.44, tz), Vector3(0.42, 0.05, 0.42), mat_wood)
			_add_box(tools, Vector3(tx + back_x, ty + 0.68, tz), Vector3(0.05, 0.44, 0.42), mat_wood)
			for lx: float in [-0.17, 0.17]:
				for lz: float in [-0.17, 0.17]:
					_add_box(tools, Vector3(cx_ch + lx, ty + 0.21, tz + lz), Vector3(0.045, 0.44, 0.045), mat_dark)
		_stop(root, Vector3(tx, ty + 0.45, tz), Vector3(1.3, 0.9, 1.3))

	# Crates of empty bottles stacked beside the left gate pillar, top crate recessed.
	var cx: float = -5.6
	var cz: float = 12.6
	var cy: float = local_ground.call(cx, cz)
	for stack: int in 3:
		var cm: Material = mat_crate_r if stack % 2 == 0 else mat_crate_y
		var base := Vector3(cx, cy + 0.14 + stack * 0.28, cz)
		_add_box(tools, base, Vector3(0.44, 0.28, 0.34), cm)
		if stack == 2:
			_add_box(tools, base + Vector3(0.0, 0.142, 0.0), Vector3(0.38, 0.015, 0.28), mat_dark)
			for bx: float in [-0.13, 0.0, 0.13]:
				for bz: float in [-0.08, 0.08]:
					_add_cyl(tools, base + Vector3(bx, 0.13, bz), base + Vector3(bx, 0.25, bz), 0.025, mat_bottle, 6)
	_stop(root, Vector3(cx, cy + 0.42, cz), Vector3(0.50, 0.85, 0.40))

	# Bouncer's stool beside the right gate pillar.
	var sx: float = 4.65
	var sz: float = 12.8
	var sy: float = local_ground.call(sx, sz)
	_add_cyl(tools, Vector3(sx, sy + 0.56, sz), Vector3(sx, sy + 0.61, sz), 0.20, mat_wood, 12)
	for leg: int in 4:
		var ang: float = leg * PI * 0.5 + 0.4
		_add_cyl(tools, Vector3(sx + cos(ang) * 0.16, sy - 0.10, sz + sin(ang) * 0.16),
				Vector3(sx + cos(ang) * 0.11, sy + 0.56, sz + sin(ang) * 0.11), 0.022, mat_dark, 6)
	_stop(root, Vector3(sx, sy + 0.32, sz), Vector3(0.42, 0.64, 0.42))

	for mat: Material in tools:
		var st: SurfaceTool = tools[mat]
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		root.add_child(mi)


# ---------------------------------------------------------------------------
# Procedural Geometry, Corrugated Iron & Hand-Painted Textures
# ---------------------------------------------------------------------------

## Adds a real 3D corrugated iron sheet with sinusoidal ribs visible from above and below.
static func _add_corrugated_sheet(tools: Dictionary, mat: Material, xf: Transform3D,
		x0: float, width: float, length: float, amp: float, waves: int,
		col: Color, corner_bend: float) -> void:
	var st: SurfaceTool = _tool_for(tools, mat)
	var nx: int = maxi(waves * 4, 8)
	var nz: int = 4
	var z0: float = -length * 0.5
	for iz: int in nz:
		for ix: int in nx:
			var pts: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u: float = float(ix + c.x) / nx
				var v: float = float(iz + c.y) / nz
				var lx: float = x0 + u * width
				var lz: float = z0 + v * length
				var ly: float = sin(u * waves * TAU) * amp
				# Bend the front-right corner upward for a realistic weathered sheet.
				if corner_bend != 0.0:
					ly += corner_bend * smoothstep(0.55, 1.0, u) * smoothstep(0.55, 1.0, 1.0 - v)
				pts.append(xf * Vector3(lx, ly, lz))
			var shade: float = 0.90 + 0.10 * sin((float(ix) / nx) * waves * TAU)
			var vc := Color(col.r * shade, col.g * shade, col.b * shade, 1.0)
			for tri: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(vc)
				st.set_uv(Vector2(float(ix) / nx * waves, float(iz) / nz))
				st.add_vertex(pts[tri])
	st.generate_normals()


## Paints Njoroge's faded signboard directly onto an ImageTexture: uneven hand-lettered heights + motorbike.
static func _hand_painted_yard_sign() -> StandardMaterial3D:
	var w: int = 512
	var h: int = 104
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4077
	var bg := Color(0.91, 0.84, 0.62)
	var border := Color(0.68, 0.21, 0.10)
	var ink_main := Color(0.08, 0.24, 0.28)
	var ink_sub := Color(0.66, 0.18, 0.09)
	for y: int in h:
		for x: int in w:
			var fade: float = rng.randf_range(-0.04, 0.04) + sin(x * 0.03) * 0.025 + cos(y * 0.12) * 0.02
			var streak: float = -0.09 if (x % 47 < 5 and y < 28) else 0.0
			var c := Color(clampf(bg.r + fade + streak, 0.0, 1.0), clampf(bg.g + fade + streak, 0.0, 1.0), clampf(bg.b + fade + streak * 0.7, 0.0, 1.0))
			if x < 6 or x >= w - 6 or y < 6 or y >= h - 6:
				c = border.darkened(rng.randf_range(0.0, 0.14))
			img.set_pixel(x, y, c)
	_paint_hand_text(img, "NJOROGE FUNDI YARD", 14, 18, 3, ink_main, rng, true)
	_paint_hand_text(img, "BODA & WELDING", 36, 56, 3, ink_sub, rng, true)
	_paint_motorbike(img, 426, 52, ink_sub, Color(0.14, 0.14, 0.15))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.86
	return mat


## Paints a brand-free wall calendar plus painted spanner shadow outlines behind the real wrenches.
static func _wall_board_material() -> StandardMaterial3D:
	var w: int = 256
	var h: int = 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.56, 0.51, 0.44))
	# Spanner shadow silhouettes on the right side (behind real hanging wrenches).
	var shadow := Color(0.18, 0.16, 0.14)
	for sp: int in 3:
		var cx: int = 148 + sp * 28
		var sh: int = 44 + sp * 10
		img.fill_rect(Rect2i(cx - 5, 22, 10, sh), shadow)
		img.fill_rect(Rect2i(cx - 9, 14, 18, 12), shadow)
	# Brand-free monthly calendar sheet on the left side.
	img.fill_rect(Rect2i(14, 12, 92, 104), Color(0.93, 0.90, 0.82))
	img.fill_rect(Rect2i(14, 12, 92, 22), Color(0.72, 0.22, 0.12))
	for row: int in 5:
		for col: int in 7:
			var gx: int = 20 + col * 12
			var gy: int = 42 + row * 14
			var tone := Color(0.72, 0.22, 0.12) if col == 6 else Color(0.22, 0.22, 0.24)
			img.fill_rect(Rect2i(gx, gy, 7, 8), tone)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.88
	return mat


static func _paint_hand_text(img: Image, text: String, start_x: int, start_y: int, scale: int,
		col: Color, rng: RandomNumberGenerator, uneven: bool) -> void:
	var x: int = start_x
	for ch: String in text:
		var glyph: Array = FONT_5X7.get(ch.to_upper(), FONT_5X7[" "])
		var y_jit: int = rng.randi_range(-2, 2) if uneven else 0
		var h_stretch: int = scale + (1 if uneven and rng.randf() < 0.25 else 0)
		for row: int in 7:
			var bits: String = glyph[row]
			for cx: int in 5:
				if bits[cx] != "1":
					continue
				for py: int in h_stretch:
					for px: int in scale:
						var ix: int = x + cx * scale + px
						var iy: int = start_y + y_jit + row * scale + py
						if ix >= 0 and ix < img.get_width() and iy >= 0 and iy < img.get_height():
							if rng.randf() > 0.06: # subtle weathered brush fleck
								img.set_pixel(ix, iy, col.darkened(rng.randf_range(0.0, 0.10)))
		x += 6 * scale + (rng.randi_range(-1, 2) if uneven else 0)


static func _paint_motorbike(img: Image, cx: int, cy: int, tank_col: Color, dark_col: Color) -> void:
	# Two hand-painted wheels.
	for wx: int in [cx - 30, cx + 30]:
		for dy: int in range(-17, 18):
			for dx: int in range(-17, 18):
				var r: float = sqrt(dx * dx + dy * dy)
				if r >= 11.0 and r <= 17.0:
					img.set_pixel(wx + dx, cy + 12 + dy, dark_col)
	# Frame, handlebars, seat, and red fuel tank.
	img.fill_rect(Rect2i(cx - 28, cy + 2, 56, 6), dark_col)
	img.fill_rect(Rect2i(cx - 8, cy - 10, 26, 12), tank_col)
	img.fill_rect(Rect2i(cx - 28, cy - 6, 22, 6), dark_col)
	img.fill_rect(Rect2i(cx + 16, cy - 22, 5, 34), dark_col)
	img.fill_rect(Rect2i(cx + 12, cy - 24, 16, 4), dark_col)


func _add_boda_pieces(root: Node3D, variant: int, list: Array) -> void:
	var raw: Dictionary = BodaMeshes.parts()
	var merged: Array = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(),
			PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array(), PackedByteArray()]
	for entry: Array in list:
		var part_name: String = entry[0]
		var xf: Transform3D = entry[1]
		var seat_on_floor: bool = entry.size() > 2 and bool(entry[2])
		if seat_on_floor:
			var min_y: float = INF
			for surface: Array in raw.get(part_name, []):
				if surface[0] != "body":
					continue
				for v: Vector3 in xf * ((surface[1] as Array)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
					min_y = minf(min_y, v.y)
			if is_finite(min_y):
				xf.origin.y += 0.08 - min_y
		for surface: Array in raw.get(part_name, []):
			if surface[0] != "body":
				continue
			var src: Array = surface[1]
			var pts: PackedVector3Array = merged[0]
			var base: int = pts.size()
			pts.append_array(xf * (src[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			merged[0] = pts
			var nrms: PackedVector3Array = merged[1]
			for n: Vector3 in src[Mesh.ARRAY_NORMAL]:
				nrms.append((xf.basis * n).normalized())
			merged[1] = nrms
			var tans: PackedFloat32Array = merged[2]
			var src_t: PackedFloat32Array = src[Mesh.ARRAY_TANGENT]
			for i: int in range(0, src_t.size(), 4):
				var tv: Vector3 = (xf.basis * Vector3(src_t[i], src_t[i + 1], src_t[i + 2])).normalized()
				tans.append_array([tv.x, tv.y, tv.z, src_t[i + 3]])
			merged[2] = tans
			var col: PackedColorArray = merged[3]
			col.append_array(src[Mesh.ARRAY_COLOR])
			merged[3] = col
			var uv1: PackedVector2Array = merged[4]
			uv1.append_array(src[Mesh.ARRAY_TEX_UV])
			merged[4] = uv1
			var uv2: PackedVector2Array = merged[5]
			uv2.append_array(src[Mesh.ARRAY_TEX_UV2])
			merged[5] = uv2
			var idx: PackedInt32Array = merged[6]
			for v: int in src[Mesh.ARRAY_INDEX]:
				idx.append(v + base)
			merged[6] = idx
			var cust: PackedByteArray = merged[7]
			cust.append_array(src[Mesh.ARRAY_CUSTOM0])
			merged[7] = cust
	if (merged[0] as PackedVector3Array).is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	var slots: Array[int] = [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX, Mesh.ARRAY_CUSTOM0]
	for i: int in slots.size():
		arrays[slots[i]] = merged[i]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.surface_set_material(0, BodaMeshes.material(variant))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	root.add_child(mi)


static func _add_board_face(root: Node3D, pos: Vector3, rot_y: float, size: Vector2,
		title: String, subtitle: String, bg: Color, fg: Color, accent: Color,
		font_px: int) -> void:
	var img := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	img.fill(bg)
	for y: int in 128:
		for x: int in 256:
			if x < 6 or x >= 250 or y < 6 or y >= 122:
				img.set_pixel(x, y, accent)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.72
	var quad := QuadMesh.new()
	quad.size = size
	var board := MeshInstance3D.new()
	board.mesh = quad
	board.material_override = mat
	board.position = pos
	board.rotation.y = rot_y
	root.add_child(board)
	var basis := Basis(Vector3.UP, rot_y)
	var label := Label3D.new()
	label.text = title + "\n" + subtitle
	label.font_size = font_px
	label.pixel_size = 0.0044
	label.line_spacing = 8.0
	label.modulate = fg
	label.outline_size = 5
	label.outline_modulate = bg.darkened(0.45)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = pos + basis * Vector3(0.0, 0.0, 0.008)
	label.rotation.y = rot_y
	root.add_child(label)


func _stop(root: Node3D, local_center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = local_center
	root.add_child(body)
	var world_center: Vector3 = root.transform * local_center
	solid_boxes.append(AABB(world_center - size * 0.5, size))


static func _tool_for(tools: Dictionary, mat: Material) -> SurfaceTool:
	if not tools.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[mat] = st
	return tools[mat]


static func _add_mesh(tools: Dictionary, mesh: Mesh, xf: Transform3D, mat: Material) -> void:
	_tool_for(tools, mat).append_from(mesh, 0, xf)


static func _add_box(tools: Dictionary, at: Vector3, size: Vector3, mat: Material, basis: Basis = Basis.IDENTITY) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_add_mesh(tools, bm, Transform3D(basis, at), mat)


static func _add_col_box(tools: Dictionary, at: Vector3, size: Vector3, mat: Material, col: Color, basis: Basis = Basis.IDENTITY) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var st: SurfaceTool = _tool_for(tools, mat)
	st.set_color(col)
	var arr: Array = bm.surface_get_arrays(0)
	var cols := PackedColorArray()
	cols.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	cols.fill(col)
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	st.append_from(m, 0, Transform3D(basis, at))


static func _add_cyl(tools: Dictionary, foot: Vector3, top: Vector3, radius: float, mat: Material, sides: int = 8) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius
	cm.height = maxf(foot.distance_to(top), 0.01)
	cm.radial_segments = sides
	var up: Vector3 = (top - foot).normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	_add_mesh(tools, cm, Transform3D(Basis(side, up, side.cross(up)), (foot + top) * 0.5), mat)


static func _add_col_cyl(tools: Dictionary, foot: Vector3, top: Vector3, radius: float, mat: Material, col: Color, sides: int = 8) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius
	cm.height = maxf(foot.distance_to(top), 0.01)
	cm.radial_segments = sides
	var up: Vector3 = (top - foot).normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	var arr: Array = cm.surface_get_arrays(0)
	var cols := PackedColorArray()
	cols.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	cols.fill(col)
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_tool_for(tools, mat).append_from(m, 0, Transform3D(Basis(side, up, side.cross(up)), (foot + top) * 0.5))


static func _add_tyre(tools: Dictionary, center: Vector3, major: float, minor: float, axis: Vector3, mat: Material) -> void:
	var tm := TorusMesh.new()
	tm.outer_radius = major + minor
	tm.inner_radius = maxf(major - minor, 0.04)
	tm.rings = 14
	tm.ring_segments = 8
	var up: Vector3 = axis.normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	_add_mesh(tools, tm, Transform3D(Basis(side, up, side.cross(up)), center), mat)


static func _mat(color: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _shader(code: String) -> Shader:
	var sh := Shader.new()
	sh.code = code
	return sh
