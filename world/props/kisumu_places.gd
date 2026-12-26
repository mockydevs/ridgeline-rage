class_name KisumuPlaces
extends Node3D
## Builds the two Kisumu story landmarks that stand outside TownYards' generic buildings:
## 1) Njoroge's open-air mechanic yard at mechanic_yard (-58, 6), leaving a clear 6 x 5 m apron.
## 2) Ziwa Moto's daytime front outside BeachClub's gate at lake_club (-764.7, 568.0).
## Everything grounds to map.height_at(), uses solid bodies only where one would bump, and keeps
## draw calls low via one SurfaceTool mesh per material.

const YARD_AT := Vector2(-58.0, 6.0)
const YARD_FACE := Vector2(-45.3, -23.3) ## faces the clock tower roundabout
const YARD_APRON := Rect2(-3.0, -2.5, 6.0, 5.0) ## 6 x 5 m kept completely free in local XZ
const YARD_CLEAR_RADIUS: float = 8.8 ## clears TownYards trees/bushes off the roof and apron
const CLOCK_TOWER_STORY := Vector2(-30.0, -8.0)
const CLOCK_TOWER_MONUMENT := Vector2(-45.3, -23.3)
const CLOCK_TOWER_CLEAR: float = 12.0

const CLUB_DOOR_CLEAR: float = 6.0 ## no bushes within 6 m of the club's front door/gate
const CLUB_TOP_LOCAL := Vector3(0.0, BeachClub.RISE, 12.0) ## head of the ramp outside the gate
const CLUB_GATE_LOCAL := Vector3(0.0, BeachClub.RISE, 11.0)
const CLUB_WALK_HALF_WIDTH: float = 2.6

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
	float dust = noise(loc.xz * 0.9 + 4.1);
	float grit = noise(loc.xz * 9.0 + 1.3);
	float blot1 = smoothstep(1.65, 0.35, length((loc.xz - vec2(-1.45, 4.45)) * vec2(0.85, 1.0)));
	float blot2 = smoothstep(1.65, 0.35, length((loc.xz - vec2(2.15, 4.65)) * vec2(0.9, 0.85)));
	float blot3 = smoothstep(1.1, 0.25, length((loc.xz - vec2(0.95, 6.18)) * vec2(1.0, 1.0)));
	float oil = clamp(blot1 * 0.9 + blot2 * 0.85 + blot3 * 0.75 + smoothstep(0.50, 0.74, noise(loc.xz * 1.4)) * 0.42, 0.0, 1.0);
	vec3 concrete = mix(vec3(0.24, 0.22, 0.19), vec3(0.36, 0.30, 0.23), dust * 0.55 + grit * 0.25);
	vec3 greasy = vec3(0.05, 0.048, 0.046);
	ALBEDO = mix(concrete, greasy, oil * 0.88);
	ROUGHNESS = mix(0.92, 0.30, oil);
	SPECULAR = mix(0.22, 0.58, oil);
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

var yard_root: Node3D
var club_front_root: Node3D
var cleared_plants: int = 0
var solid_boxes: Array[AABB] = [] ## local bounds recorded for testing and inspection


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
	_build_mechanic_yard(yard_root)

	club_front_root = Node3D.new()
	club_front_root.name = "ClubDayFront"
	club_front_root.transform = BeachClub.at()
	add_child(club_front_root)
	_build_club_front(club_front_root, map)


## Removes TownYards plants from the club door (6 m) and yard plots/plants from mechanic_yard.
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
# 1) Njoroge's Mechanic Yard (-58, 6)
# ---------------------------------------------------------------------------

func _build_mechanic_yard(root: Node3D) -> void:
	var tools: Dictionary = {} ## Material -> SurfaceTool
	var mat_iron: StandardMaterial3D = _mat(Color(0.56, 0.54, 0.50), 0.55, 0.65)
	var mat_rust_iron: StandardMaterial3D = _mat(Color(0.42, 0.30, 0.22), 0.72, 0.35)
	var mat_metal: StandardMaterial3D = _mat(Color(0.14, 0.15, 0.17), 0.42, 0.80)
	var mat_wood: StandardMaterial3D = _mat(Color(0.39, 0.25, 0.14), 0.88)
	var mat_rubber: StandardMaterial3D = _mat(Color(0.06, 0.06, 0.065), 0.90)
	var mat_accent: StandardMaterial3D = _mat(Color(0.90, 0.67, 0.08), 0.48) ## yellow jerrycans & tool tray
	var mat_vice: StandardMaterial3D = _mat(Color(0.10, 0.30, 0.56), 0.45, 0.40) ## painted blue vice & spare can
	var mat_net: StandardMaterial3D = _mat(Color(0.09, 0.29, 0.13, 0.78), 0.95)
	mat_net.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_net.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mat_slab := ShaderMaterial.new()
	mat_slab.shader = _shader(OIL_FLOOR_SHADER)

	# Oil-dark concrete floor slab raised to +0.08 m so ground tufts never poke through.
	_add_box(tools, Vector3(0.0, -0.37, 4.9), Vector3(8.0, 0.90, 5.0), mat_slab)
	_add_box(tools, Vector3(4.9, -0.39, 4.9), Vector3(2.2, 0.86, 4.6), mat_slab)

	# Four outer steel poles plus front lintel beam (leaves the entire front bay open).
	var roof_front_y: float = 2.85
	var roof_back_y: float = 2.38
	var roof_tilt: float = atan2(roof_front_y - roof_back_y, 5.4)
	var posts_x: Array[float] = [-3.65, 3.65]
	for px: float in posts_x:
		_add_cyl(tools, Vector3(px, -0.8, 2.75), Vector3(px, roof_front_y - 0.06, 2.75), 0.055, mat_metal)
		_add_box(tools, Vector3(px, 0.14, 2.75), Vector3(0.24, 0.22, 0.24), mat_iron)
		_stop(root, Vector3(px, 1.0, 2.75), Vector3(0.18, 2.0, 0.18))
		_add_cyl(tools, Vector3(px, -0.8, 7.05), Vector3(px, roof_back_y - 0.04, 7.05), 0.055, mat_metal)
		_add_box(tools, Vector3(px, 0.14, 7.05), Vector3(0.24, 0.22, 0.24), mat_iron)
		_stop(root, Vector3(px, 1.0, 7.05), Vector3(0.18, 2.0, 0.18))
	_add_box(tools, Vector3(0.0, roof_front_y - 0.12, 2.75), Vector3(7.4, 0.10, 0.08), mat_metal)

	# Shade-net side bay poles on +x.
	for pz: float in [2.75, 6.85]:
		_add_cyl(tools, Vector3(5.85, -0.8, pz), Vector3(5.85, 2.25, pz), 0.04, mat_metal)
		_stop(root, Vector3(5.85, 1.0, pz), Vector3(0.14, 2.0, 0.14))

	# Roof purlins and corrugated iron (mabati) monopitch sheet sloping toward +z.
	var slope_basis := Basis(Vector3.RIGHT, roof_tilt)
	for rz: float in [2.75, 4.9, 7.05]:
		var ry: float = lerpf(roof_front_y - 0.05, roof_back_y - 0.05, (rz - 2.75) / 4.3)
		_add_box(tools, Vector3(0.0, ry, rz), Vector3(8.0, 0.08, 0.08), mat_wood)
	_add_box(tools, Vector3(0.0, 2.66, 4.82), Vector3(8.4, 0.04, 5.55), mat_iron, slope_basis)
	for i: int in 26:
		var rx: float = -4.08 + i * 0.326
		var rib_mat: Material = mat_rust_iron if (i % 5 == 1 or i % 7 == 0) else mat_iron
		_add_box(tools, Vector3(rx, 2.69, 4.82), Vector3(0.08, 0.035, 5.56), rib_mat, slope_basis)

	# Green shade net stretched over the side bay (+x).
	_add_box(tools, Vector3(4.78, 2.28, 4.8), Vector3(2.35, 0.02, 4.35), mat_net, Basis(Vector3.BACK, 0.12))

	# Half-height back wall windbreak (leaves top open for breeze) and side rail for hung tyres.
	_add_box(tools, Vector3(0.0, 0.72, 7.12), Vector3(7.5, 1.44, 0.06), mat_rust_iron)
	_add_box(tools, Vector3(0.0, 1.46, 7.12), Vector3(7.6, 0.06, 0.09), mat_wood)
	_stop(root, Vector3(0.0, 0.9, 7.12), Vector3(7.6, 1.8, 0.18))
	_add_box(tools, Vector3(-3.72, 0.82, 4.9), Vector3(0.06, 1.25, 4.2), mat_iron)
	_stop(root, Vector3(-3.72, 0.9, 4.9), Vector3(0.18, 1.8, 4.3))

	# Hand-painted signboard mounted cleanly above the front roof overhang so both lines read.
	_add_box(tools, Vector3(0.0, roof_front_y + 0.48, 2.52), Vector3(3.9, 0.78, 0.06), mat_wood)
	_add_board_face(root, Vector3(0.0, roof_front_y + 0.48, 2.482), PI, Vector2(3.74, 0.66),
			"NJOROGE FUNDI YARD", "BODA REPAIRS  •  SPARES  •  WELDING",
			Color(0.95, 0.90, 0.72), Color(0.07, 0.25, 0.28), Color(0.76, 0.24, 0.10), 40)

	# Workbench along the back-left with blue vice, tool tray, and radio.
	_add_box(tools, Vector3(-1.85, 0.86, 6.45), Vector3(2.8, 0.07, 0.78), mat_wood)
	_add_box(tools, Vector3(-1.85, 0.34, 6.45), Vector3(2.6, 0.04, 0.64), mat_wood)
	for lx: float in [-3.12, -0.58]:
		for lz: float in [6.12, 6.78]:
			_add_box(tools, Vector3(lx, 0.43, lz), Vector3(0.07, 0.86, 0.07), mat_metal)
	_stop(root, Vector3(-1.85, 0.46, 6.45), Vector3(2.82, 0.92, 0.80))
	# Blue bench vice bolted on right corner.
	_add_box(tools, Vector3(-0.72, 0.95, 6.18), Vector3(0.18, 0.12, 0.24), mat_vice)
	_add_box(tools, Vector3(-0.72, 1.04, 6.12), Vector3(0.15, 0.10, 0.06), mat_metal)
	_add_cyl(tools, Vector3(-0.84, 0.96, 6.08), Vector3(-0.60, 0.96, 6.08), 0.012, mat_iron)
	# Portable radio on the shelf.
	_add_box(tools, Vector3(-2.65, 1.00, 6.50), Vector3(0.32, 0.20, 0.12), mat_metal)
	_add_box(tools, Vector3(-2.57, 1.00, 6.435), Vector3(0.12, 0.13, 0.015), mat_iron)
	_add_box(tools, Vector3(-2.74, 1.03, 6.435), Vector3(0.09, 0.045, 0.015), mat_accent)
	_add_cyl(tools, Vector3(-2.52, 1.10, 6.52), Vector3(-2.46, 1.48, 6.52), 0.004, mat_iron)
	# Tool tray.
	_add_box(tools, Vector3(-1.55, 0.92, 6.36), Vector3(0.42, 0.05, 0.22), mat_accent)

	# Engine block sitting on a slatted wooden crate (front-right of left bay).
	_add_box(tools, Vector3(0.95, 0.35, 6.18), Vector3(0.68, 0.54, 0.62), mat_wood)
	for cx_off: float in [-0.33, 0.33]:
		for cz_off: float in [-0.30, 0.30]:
			_add_box(tools, Vector3(0.95 + cx_off, 0.35, 6.18 + cz_off), Vector3(0.06, 0.56, 0.06), mat_metal)
	for slat_y: float in [0.19, 0.35, 0.51]:
		_add_box(tools, Vector3(0.95, slat_y, 5.865), Vector3(0.68, 0.03, 0.02), mat_metal)
	_stop(root, Vector3(0.95, 0.46, 6.18), Vector3(0.70, 0.80, 0.64))
	_add_box(tools, Vector3(0.95, 0.75, 6.18), Vector3(0.36, 0.26, 0.30), mat_iron)
	for fin: int in 5:
		_add_box(tools, Vector3(0.95, 0.82 + fin * 0.042, 6.18), Vector3(0.28, 0.018, 0.26), mat_metal)
	_add_cyl(tools, Vector3(0.74, 0.77, 6.18), Vector3(1.16, 0.77, 6.18), 0.09, mat_metal)
	_add_cyl(tools, Vector3(0.95, 0.90, 6.03), Vector3(0.95, 0.72, 5.85), 0.032, mat_rust_iron)

	# Jerrycans with moulded carry handles beside the workbench.
	for jc: Array in [[Vector3(-3.28, 0.29, 5.75), mat_accent, 0.25], [Vector3(-2.92, 0.29, 5.65), mat_accent, -0.4], [Vector3(-3.26, 0.29, 5.32), mat_vice, 0.1]]:
		var jb := Basis(Vector3.UP, jc[2])
		_add_box(tools, jc[0], Vector3(0.22, 0.42, 0.32), jc[1], jb)
		_add_cyl(tools, jc[0] + jb * Vector3(0.0, 0.21, -0.07), jc[0] + jb * Vector3(0.0, 0.27, -0.07), 0.035, mat_metal)
		_add_box(tools, jc[0] + jb * Vector3(0.0, 0.24, 0.06), Vector3(0.045, 0.045, 0.14), jc[1], jb)

	# Tyres stacked near front-right pole and two hung along the left wall rail.
	for ti: int in 4:
		_add_tyre(tools, Vector3(3.05, 0.18 + ti * 0.20, 3.35), 0.29, 0.10, Vector3.UP, mat_rubber)
	_stop(root, Vector3(3.05, 0.48, 3.35), Vector3(0.68, 0.84, 0.68))
	_add_tyre(tools, Vector3(-3.55, 1.44, 4.15), 0.29, 0.095, Vector3.RIGHT, mat_rubber)
	_add_tyre(tools, Vector3(-3.55, 1.44, 4.95), 0.29, 0.095, Vector3.RIGHT, mat_rubber)

	# Customer waiting bench tucked left of the 6 x 5 m clear apron (x <= -3.0).
	_add_box(tools, Vector3(-3.65, 0.44, 1.65), Vector3(0.42, 0.055, 1.65), mat_wood)
	for bz: float in [1.05, 2.25]:
		_add_box(tools, Vector3(-3.65, 0.22, bz), Vector3(0.38, 0.44, 0.07), mat_metal)
	_stop(root, Vector3(-3.65, 0.25, 1.65), Vector3(0.45, 0.50, 1.68))

	# Commit shared material meshes into one MeshInstance3D per material.
	for mat: Material in tools:
		var st: SurfaceTool = tools[mat]
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		root.add_child(mi)

	# Two real Blender bodas in pieces seated on the +0.08 m concrete slab — 2 draw calls total.
	_add_boda_pieces(root, 0, [
		["bike_a_0", Transform3D(Basis(Vector3.UP, 0.28), Vector3(-1.45, 0.09, 4.45))],
		["stand_0", Transform3D(Basis(Vector3.UP, 0.28), Vector3(-1.45, 0.09, 4.45))],
		["seat_a_0", Transform3D(Basis(Vector3.BACK, 1.35) * Basis(Vector3.UP, 0.1), Vector3(-2.6, 0.22, 5.95))],
		["front_a_0", Transform3D(Basis(Vector3.RIGHT, 1.48) * Basis(Vector3.UP, 0.5), Vector3(-0.35, 0.30, 4.85))],
		["wheelf_a_0", Transform3D(Basis(Vector3.BACK, 0.25) * Basis(Vector3.UP, 1.35), Vector3(-0.18, 0.36, 3.35))],
	])
	_stop(root, Vector3(-1.45, 0.62, 4.45), Vector3(0.75, 1.1, 1.75))

	_add_boda_pieces(root, 1, [
		["bike_b_0", Transform3D(Basis(Vector3.UP, -0.45), Vector3(2.15, 0.09, 4.65))],
		["stand_0", Transform3D(Basis(Vector3.UP, -0.45), Vector3(2.15, 0.09, 4.65))],
		["front_b_0", Transform3D(Basis(Vector3.UP, -0.45), Vector3(2.15, 0.09, 4.65))],
		["wheelr_b_0", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(4.55, 0.22, 4.95))],
	])
	_stop(root, Vector3(2.15, 0.62, 4.65), Vector3(0.75, 1.1, 1.75))


# ---------------------------------------------------------------------------
# 2) Ziwa Moto Club Daytime Front (outside BeachClub's gate, never inside)
# ---------------------------------------------------------------------------

func _build_club_front(root: Node3D, map: CityMap) -> void:
	var tools: Dictionary = {}
	var mat_wood: StandardMaterial3D = _mat(Color(0.36, 0.22, 0.12), 0.85)
	var mat_dark: StandardMaterial3D = _mat(Color(0.11, 0.10, 0.10), 0.55, 0.5)
	var mat_canvas_a: StandardMaterial3D = _mat(Color(0.84, 0.30, 0.10), 0.90) ## warm terracotta umbrella
	var mat_canvas_b: StandardMaterial3D = _mat(Color(0.92, 0.86, 0.72), 0.90) ## cream umbrella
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

	# Visible daytime doorway arch accent & welcome lamp beside the right stone gate pillar.
	var door_y: float = BeachClub.RISE
	for side: float in [-1.0, 1.0]:
		_add_box(tools, Vector3(side * 3.82, door_y + 1.55, 11.45), Vector3(0.18, 3.1, 0.18), mat_wood)
	_add_box(tools, Vector3(0.0, door_y + 2.95, 11.45), Vector3(7.9, 0.18, 0.22), mat_wood)
	# Welcome brass lantern beside right pillar, visibly lit even in daylight.
	_add_box(tools, Vector3(4.42, door_y + 2.45, 11.68), Vector3(0.10, 0.10, 0.50), mat_dark)
	_add_cyl(tools, Vector3(4.42, door_y + 2.15, 11.90), Vector3(4.42, door_y + 2.40, 11.90), 0.13, mat_lamp, 10)

	# A-frame chalkboard menu sized so every word fits comfortably inside the painted border.
	var mx: float = 3.55
	var mz: float = 15.1
	var my: float = local_ground.call(mx, mz)
	var m_basis := Basis(Vector3.UP, -0.35)
	_add_box(tools, Vector3(mx, my + 0.56, mz), Vector3(0.98, 1.12, 0.08), mat_wood, m_basis)
	_add_board_face(root, Vector3(mx, my + 0.57, mz) + m_basis * Vector3(0.0, 0.0, 0.044), -0.35, Vector2(0.90, 1.00),
			"ZIWA MOTO\nOPEN DAILY", "TILAPIA • CHIPS • CHAI\nCOLD JUICE • NYAMA\nLIVE BAND AT 6 PM",
			Color(0.09, 0.12, 0.11), Color(0.95, 0.91, 0.76), Color(0.96, 0.55, 0.18), 15)
	_stop(root, Vector3(mx, my + 0.56, mz), Vector3(1.00, 1.14, 0.45))

	# Posters (no real names) on the outer face of the left stone gate pillar, sized inside border.
	_add_board_face(root, Vector3(-4.4, door_y + 1.85, 11.465), 0.0, Vector2(0.72, 0.88),
			"SIX O'CLOCK\nNOTE", "DRUMS & GUITAR\nBY THE LAKE",
			Color(0.86, 0.34, 0.12), Color(0.98, 0.95, 0.84), Color(0.10, 0.18, 0.24), 13)

	# Two daytime patio tables with umbrellas and real legged chairs flanking the swept path.
	for i: int in 2:
		var tx: float = -4.6 if i == 0 else 5.2
		var tz: float = 16.4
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

	# Crates of empty bottles stacked beside the left gate pillar, top crate recessed with dark interior.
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

	# Bouncer's stool beside the right gate pillar, clear of the ramp.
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
# Helpers
# ---------------------------------------------------------------------------

func _add_boda_pieces(root: Node3D, variant: int, list: Array) -> void:
	var raw: Dictionary = BodaMeshes.parts()
	var merged: Array = [PackedVector3Array(), PackedVector3Array(), PackedFloat32Array(),
			PackedColorArray(), PackedVector2Array(), PackedVector2Array(), PackedInt32Array(), PackedByteArray()]
	for entry: Array in list:
		var part_name: String = entry[0]
		var xf: Transform3D = entry[1]
		for surface: Array in raw.get(part_name, []):
			if surface[0] != "body":
				continue
			var src: Array = surface[1]
			var pts: PackedVector3Array = merged[0]
			var base: int = pts.size()
			pts.append_array(xf * (src[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			merged[0] = pts
			var nrms: PackedVector3Array = merged[1]
			var src_n: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
			for n: Vector3 in src_n:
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


static func _add_cyl(tools: Dictionary, foot: Vector3, top: Vector3, radius: float, mat: Material, sides: int = 8) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius
	cm.height = maxf(foot.distance_to(top), 0.01)
	cm.radial_segments = sides
	var up: Vector3 = (top - foot).normalized()
	var side: Vector3 = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	_add_mesh(tools, cm, Transform3D(Basis(side, up, side.cross(up)), (foot + top) * 0.5), mat)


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


## Places a painted framed board quad with one crisp, unstretched Label3D text block.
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
	label.pixel_size = 0.0038
	label.line_spacing = 6.0
	label.modulate = fg
	label.outline_size = 4
	label.outline_modulate = bg.darkened(0.45)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = pos + basis * Vector3(0.0, 0.0, 0.008)
	label.rotation.y = rot_y
	root.add_child(label)
