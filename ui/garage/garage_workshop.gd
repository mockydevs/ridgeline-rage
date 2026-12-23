class_name GarageWorkshop
extends Node3D
## A jua kali roadside workshop built from simple shapes: iron sheet walls, a stained concrete
## floor, a bench with tools, tyres, a jerrycan and the late sun coming in at the doorway.

const WALL_HEIGHT: float = 3.3
const BACK: float = -3.1
const SIDE: float = 4.6
const DOOR_LEFT: float = 0.85
const DOOR_RIGHT: float = 2.55
const DOOR_HEIGHT: float = 2.35

const FLOOR_SHADER: String = """
shader_type spatial;
varying vec2 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.7) * 0.3 + noise(p * 7.3) * 0.15; }
float stain(vec2 centre, float radius) {
	float edge = length(at - centre) / radius + (fbm(at * 6.0) - 0.5) * 0.9;
	return 1.0 - smoothstep(0.6, 1.0, edge);
}
void fragment() {
	float n = fbm(at * 1.3);
	vec3 col = mix(vec3(0.12, 0.115, 0.105), vec3(0.22, 0.205, 0.185), n);
	col *= 0.9 + noise(at * 60.0) * 0.2;
	float oil = max(max(stain(vec2(0.15, 0.2), 0.42), stain(vec2(-0.55, -0.35), 0.2)),
			max(stain(vec2(1.6, -1.4), 0.3), stain(vec2(-2.1, 0.9), 0.5)));
	oil = max(oil, stain(vec2(0.7, 1.1), 0.16) * 0.8);
	// Red dust walked in from the road, thickest near the door.
	float dust = smoothstep(0.62, 0.85, fbm(at * 2.1 + 9.0)) * 0.4 + (1.0 - smoothstep(0.4, 2.2, length(at - vec2(1.7, -2.9))));
	col = mix(col, vec3(0.3, 0.12, 0.055), clamp(dust, 0.0, 0.65));
	col = mix(col, vec3(0.022, 0.018, 0.014), oil * 0.88);
	float crack = 1.0 - smoothstep(0.0, 0.012, abs(fbm(at * 0.8 + 3.0) - 0.5));
	col *= 1.0 - crack * 0.18;
	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.16, oil);
	SPECULAR = 0.4;
}
"""

const IRON_SHADER: String = """
shader_type spatial;
render_mode cull_disabled;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	vec2 p = vec2(at.x + at.z, at.y);
	float sheet = floor(p.x / 0.76);
	float tone = hash(vec2(sheet, 2.0));
	vec3 zinc = mix(vec3(0.2, 0.21, 0.22), vec3(0.34, 0.35, 0.36), tone);
	float rust = noise(p * vec2(5.0, 1.4) + sheet * 7.0) * 0.6 + noise(p * vec2(23.0, 9.0)) * 0.4;
	rust = smoothstep(0.52, 0.75, rust + (0.7 - p.y) * 0.22 + (tone - 0.6) * 0.3);
	float seam = 1.0 - smoothstep(0.004, 0.012, abs(fract(p.x / 0.76) - 0.5) * 0.76);
	ALBEDO = mix(zinc, vec3(0.22, 0.085, 0.035), rust) * (1.0 - seam * 0.45);
	METALLIC = mix(0.65, 0.05, rust);
	ROUGHNESS = mix(0.45, 0.9, rust);
}
"""

var _materials: Dictionary[String, StandardMaterial3D] = {}
var _stand: Node3D


func _ready() -> void:
	_environment()
	_lights()
	_shell()
	_outside()
	_bench()
	_clutter()


## Rebuilds the box stand under the given bike so its top meets the frame.
func fit_stand(parent: Node3D, bike: BikeVisual, lift: float) -> void:
	if is_instance_valid(_stand):
		_stand.get_parent().remove_child(_stand)
		_stand.free()
	_stand = Node3D.new()
	parent.add_child(_stand)
	var low: float = INF
	var chassis: MeshInstance3D = bike.get_node_or_null(^"Chassis")
	if chassis != null and chassis.mesh != null:
		for surface: int in chassis.mesh.get_surface_count():
			var points: PackedVector3Array = chassis.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for point: Vector3 in points:
				if absf(point.x) < 0.09 and absf(point.z) < 0.22:
					low = minf(low, point.y)
	var top: float = lift + clampf(low if low < INF else 0.3, 0.14, 0.55)
	var steel: Material = _mat(Color(0.55, 0.07, 0.04), 0.5, 0.45)
	var dark: Material = _mat(Color(0.06, 0.06, 0.065), 0.6, 0.5)
	_box(Vector3(0.3, 0.025, 0.36), Vector3(0, top - 0.0125, 0), dark, _stand)
	for x: float in [-0.12, 0.12]:
		for z: float in [-0.14, 0.14]:
			_box(Vector3(0.035, top - 0.05, 0.035), Vector3(x, (top - 0.025) * 0.5, z), steel, _stand)
		_box(Vector3(0.045, 0.035, 0.4), Vector3(x, 0.018, 0), steel, _stand)
		_box(Vector3(0.025, 0.025, 0.28), Vector3(x, top * 0.45, 0), steel, _stand)


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1.0, 0.66, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.58, 0.6)
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.ssao_enabled = true
	env.ssao_radius = 0.35
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.2
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var probe := ReflectionProbe.new()
	probe.size = Vector3(SIDE * 2.0, 5.0, 10.0)
	probe.position = Vector3(0, 1.2, 0.6)
	probe.origin_offset = Vector3(0, -0.4, -0.6)
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(probe)


func _lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.68, 0.36)
	sun.light_energy = 1.7
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 18.0
	add_child(sun)
	sun.basis = Basis.looking_at(Vector3(-0.38, -0.5, 0.78).normalized())
	_spot(Vector3(-2.2, 3.0, 2.6), Color(1.0, 0.89, 0.75), 7.0, 42.0, true)
	_spot(Vector3(2.9, 1.9, 1.7), Color(0.68, 0.79, 1.0), 2.4, 45.0, false)
	_spot(Vector3(1.7, 2.6, -2.2), Color(1.0, 0.62, 0.3), 5.0, 38.0, false)
	var bulb := OmniLight3D.new()
	bulb.light_color = Color(1.0, 0.78, 0.48)
	bulb.light_energy = 0.9
	bulb.omni_range = 3.0
	bulb.position = Vector3(-1.05, 2.45, -2.3)
	add_child(bulb)
	_ball(0.045, bulb.position, _glow(Color(1.0, 0.82, 0.5), 4.0))
	_box(Vector3(0.008, 0.95, 0.008), bulb.position + Vector3(0, 0.52, 0), _mat(Color.BLACK, 0.0, 0.6))
	# A clear roof sheet: out of view, but the paint and chrome catch it.
	_box(Vector3(0.8, 0.02, 3.0), Vector3(-1.0, 3.8, 1.0), _glow(Color(0.95, 0.93, 0.88), 2.2))


func _spot(at: Vector3, colour: Color, energy: float, angle: float, shadows: bool) -> void:
	var light := SpotLight3D.new()
	light.light_color = colour
	light.light_energy = energy
	light.spot_range = 9.0
	light.spot_angle = angle
	light.spot_attenuation = 0.8
	light.spot_angle_attenuation = 1.4
	light.shadow_enabled = shadows
	light.shadow_blur = 2.5
	light.light_size = 0.15 if shadows else 0.0
	add_child(light)
	light.position = at
	light.basis = Basis.looking_at(Vector3(0, 0.5, 0) - at)


func _shell() -> void:
	var floor_material: ShaderMaterial = _shader(FLOOR_SHADER)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(SIDE * 2.0, 10.0)
	_mesh(floor_mesh, floor_material, Vector3(0, 0, BACK + 5.0))
	var iron: ShaderMaterial = _shader(IRON_SHADER)
	_sheet(Vector3(-SIDE, 0, BACK), Vector3(DOOR_LEFT, 0, BACK), 0.0, WALL_HEIGHT, iron)
	_sheet(Vector3(DOOR_RIGHT, 0, BACK), Vector3(SIDE, 0, BACK), 0.0, WALL_HEIGHT, iron)
	_sheet(Vector3(DOOR_LEFT, 0, BACK), Vector3(DOOR_RIGHT, 0, BACK), DOOR_HEIGHT, WALL_HEIGHT, iron)
	_sheet(Vector3(-SIDE, 0, 6.0), Vector3(-SIDE, 0, BACK), 0.0, WALL_HEIGHT, iron)
	_sheet(Vector3(SIDE, 0, BACK), Vector3(SIDE, 0, 6.0), 0.0, WALL_HEIGHT, iron)
	var wood: Material = _mat(Color(0.2, 0.11, 0.055), 0.0, 0.8)
	for x: float in [-SIDE + 0.1, -2.6, DOOR_LEFT, DOOR_RIGHT, SIDE - 0.1]:
		_box(Vector3(0.11, WALL_HEIGHT, 0.09), Vector3(x, WALL_HEIGHT * 0.5, BACK + 0.06), wood)
	_box(Vector3(SIDE * 2.0, 0.09, 0.07), Vector3(0, WALL_HEIGHT - 0.3, BACK + 0.08), wood)
	_box(Vector3(DOOR_RIGHT - DOOR_LEFT, 0.1, 0.12), Vector3((DOOR_LEFT + DOOR_RIGHT) * 0.5, DOOR_HEIGHT, BACK + 0.06), wood)
	# The door itself, swung in against the wall.
	_sheet(Vector3(DOOR_RIGHT + 0.05, 0, BACK + 0.12), Vector3(DOOR_RIGHT + 1.35, 0, BACK + 0.55), 0.05, DOOR_HEIGHT - 0.05,
			_mat(Color(0.05, 0.19, 0.22), 0.4, 0.55))


## A corrugated iron sheet standing between two floor points.
func _sheet(from: Vector3, to: Vector3, bottom: float, top: float, material: Material) -> void:
	var along: Vector3 = to - from
	var length: float = along.length()
	var right: Vector3 = along / length
	var out: Vector3 = right.cross(Vector3.UP)
	var steps: int = ceili(length / 0.0127)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in steps + 1:
		var d: float = length * i / steps
		var phase: float = d * TAU / 0.076
		var point: Vector3 = from + right * d + out * sin(phase) * 0.014
		tool.set_normal((out - right * cos(phase) * 0.014 * TAU / 0.076).normalized())
		tool.add_vertex(point + Vector3.UP * top)
		tool.set_normal((out - right * cos(phase) * 0.014 * TAU / 0.076).normalized())
		tool.add_vertex(point + Vector3.UP * bottom)
	_mesh(tool.commit(), material, Vector3.ZERO)


## What shows through the doorway: the murram road, a far ridge and a thorn tree.
func _outside() -> void:
	var murram: Material = _mat(Color(0.5, 0.18, 0.08), 0.0, 0.95)
	_box(Vector3(30, 0.02, 20), Vector3(3, -0.02, BACK - 10.0), murram)
	var far: Material = _flat(Color(0.5, 0.3, 0.3))
	for hill: Array in [[-3.0, 7.0, 0.9], [4.5, 9.0, 1.3], [11.0, 8.0, 0.8]]:
		var ball: MeshInstance3D = _ball(1.0, Vector3(hill[0], -0.1, BACK - 13.0), far)
		ball.scale = Vector3(hill[1] * 0.6, hill[2], 0.6)
	var bark: Material = _flat(Color(0.14, 0.07, 0.05))
	var leaf: Material = _flat(Color(0.17, 0.19, 0.09))
	var foot := Vector3(3.4, 0, BACK - 5.5)
	_rod(foot, foot + Vector3(-0.15, 1.3, 0), 0.07, bark)
	_rod(foot + Vector3(-0.15, 1.3, 0), foot + Vector3(-0.7, 1.9, 0), 0.045, bark)
	_rod(foot + Vector3(-0.15, 1.3, 0), foot + Vector3(0.45, 1.95, 0), 0.04, bark)
	for crown: Array in [[-0.85, 2.05, 0.9], [0.15, 2.18, 1.1], [0.75, 2.0, 0.65]]:
		var pad: MeshInstance3D = _ball(1.0, foot + Vector3(crown[0], crown[1], 0), leaf)
		pad.scale = Vector3(crown[2], 0.17, 0.6)


func _bench() -> void:
	var first: int = get_child_count()
	var wood: Material = _mat(Color(0.3, 0.16, 0.07), 0.0, 0.7)
	var steel: Material = _mat(Color(0.45, 0.46, 0.48), 0.9, 0.35)
	var iron: Material = _mat(Color(0.08, 0.08, 0.085), 0.6, 0.55)
	var z: float = BACK + 0.45
	for plank: int in 3:
		_box(Vector3(2.0, 0.07, 0.2), Vector3(-1.75, 0.86, z - 0.21 + plank * 0.21), wood)
	for x: float in [-2.68, -0.82]:
		for dz: float in [-0.24, 0.24]:
			_box(Vector3(0.08, 0.83, 0.08), Vector3(x, 0.415, z + dz), wood)
	_box(Vector3(1.85, 0.04, 0.5), Vector3(-1.75, 0.3, z), wood)
	# Vice.
	_box(Vector3(0.13, 0.1, 0.16), Vector3(-1.05, 0.945, z + 0.2), iron)
	for dz: float in [0.16, 0.27]:
		_box(Vector3(0.17, 0.09, 0.035), Vector3(-1.05, 1.04, z + dz), iron)
	_rod(Vector3(-1.16, 0.99, z + 0.31), Vector3(-0.94, 0.99, z + 0.31), 0.008, steel)
	# Tins, an oil bottle and a parts tray.
	for tin: Array in [[-2.55, 0.07, Color(0.6, 0.12, 0.08)], [-2.38, 0.06, Color(0.75, 0.55, 0.1)], [-2.2, 0.05, Color(0.1, 0.3, 0.35)]]:
		_cylinder(tin[1], tin[1] * 2.2, Vector3(tin[0], 0.895 + tin[1] * 1.1, z - 0.15), _mat(tin[2], 0.55, 0.45))
	_box(Vector3(0.34, 0.035, 0.24), Vector3(-1.65, 0.915, z + 0.1), steel)
	for i: int in 5:
		_cylinder(0.022, 0.03, Vector3(-1.76 + i * 0.055, 0.945, z + 0.08 + (i % 2) * 0.05), iron)
	_cylinder(0.22, 0.34, Vector3(-2.25, 0.49, z), _mat(Color(0.1, 0.12, 0.13), 0.6, 0.6))
	# Tool board.
	_box(Vector3(1.9, 0.82, 0.035), Vector3(-1.75, 1.6, BACK + 0.1), _mat(Color(0.34, 0.24, 0.13), 0.0, 0.85))
	var face: float = BACK + 0.135
	for i: int in 7:
		var length: float = 0.42 - i * 0.035
		var x: float = -2.56 + i * 0.12
		_rod(Vector3(x, 1.88, face), Vector3(x, 1.88 - length, face), 0.012, steel)
		for y: float in [1.9, 1.86 - length]:
			_torus(0.014, 0.034, Vector3(x, y, face), Vector3(PI * 0.5, 0, 0), steel)
	# Hammer, screwdrivers and a hacksaw.
	_rod(Vector3(-1.6, 1.82, face), Vector3(-1.6, 1.44, face), 0.017, wood)
	_box(Vector3(0.17, 0.055, 0.05), Vector3(-1.6, 1.84, face + 0.01), iron)
	for i: int in 3:
		var x: float = -1.38 + i * 0.09
		_rod(Vector3(x, 1.62, face), Vector3(x, 1.82, face), 0.008, steel)
		_rod(Vector3(x, 1.5, face), Vector3(x, 1.63, face), 0.022, _mat([Color(0.7, 0.1, 0.05), Color(0.8, 0.6, 0.05), Color(0.05, 0.3, 0.6)][i], 0.1, 0.35))
	_box(Vector3(0.5, 0.015, 0.02), Vector3(-1.02, 1.55, face), steel)
	_box(Vector3(0.55, 0.035, 0.025), Vector3(-1.02, 1.72, face), iron)
	for x: float in [-1.28, -0.77]:
		_box(Vector3(0.03, 0.2, 0.025), Vector3(x, 1.63, face), iron)
	# Painted sign: "motorcycle mechanic".
	_box(Vector3(1.75, 0.3, 0.035), Vector3(-1.75, 2.14, BACK + 0.11), _mat(Color(0.05, 0.22, 0.2), 0.1, 0.6))
	var sign_text := Label3D.new()
	sign_text.text = "FUNDI WA PIKIPIKI"
	sign_text.font_size = 72
	sign_text.pixel_size = 0.0023
	sign_text.modulate = Color(0.95, 0.86, 0.6)
	sign_text.outline_size = 0
	sign_text.shaded = true
	sign_text.position = Vector3(-1.75, 2.14, BACK + 0.132)
	add_child(sign_text)
	# The whole corner sits a little inwards so the side panel does not hide it.
	for i: int in range(first, get_child_count()):
		(get_child(i) as Node3D).position.x += 0.42


func _clutter() -> void:
	var rubber: Material = _mat(Color(0.022, 0.022, 0.024), 0.0, 0.85)
	var rim: Material = _mat(Color(0.5, 0.5, 0.52), 0.85, 0.4)
	for i: int in 3:
		var at := Vector3(-3.05 + (i % 2) * 0.05, 0.08 + i * 0.15, -1.55)
		_torus(0.2, 0.33, at, Vector3.ZERO, rubber)
	_torus(0.21, 0.34, Vector3(0.25, 0.33, BACK + 0.2), Vector3(PI * 0.5 - 0.18, 0, 0), rubber)
	_torus(0.19, 0.215, Vector3(0.25, 0.33, BACK + 0.2), Vector3(PI * 0.5 - 0.18, 0, 0), rim)
	# Spare tyres hung high on the wall.
	for x: float in [-3.75, 3.6]:
		_torus(0.2, 0.32, Vector3(x, 1.95, BACK + 0.18), Vector3(PI * 0.5, 0, 0), rubber)
	_jerrycan(Vector3(1.05, 0, BACK + 0.75), -0.35, Color(0.85, 0.55, 0.04))
	_jerrycan(Vector3(-3.6, 0, -0.5), 0.9, Color(0.6, 0.07, 0.05))
	# Water drum and a crate by the door.
	var drum: Material = _mat(Color(0.05, 0.16, 0.34), 0.45, 0.45)
	_cylinder(0.29, 0.82, Vector3(3.15, 0.41, -1.9), drum)
	for y: float in [0.27, 0.56, 0.815]:
		_torus(0.28, 0.305, Vector3(3.15, y, -1.9), Vector3.ZERO, drum)
	var wood: Material = _mat(Color(0.34, 0.2, 0.09), 0.0, 0.8)
	for y: float in [0.06, 0.2, 0.34]:
		_box(Vector3(0.55, 0.1, 0.4), Vector3(2.55, y, -2.5), wood)
	# A rag and a spanner left on the floor.
	_box(Vector3(0.24, 0.02, 0.18), Vector3(-0.95, 0.012, 0.55), _mat(Color(0.45, 0.08, 0.06), 0.0, 0.95)).rotation.y = 0.5
	_rod(Vector3(0.85, 0.014, 0.75), Vector3(1.08, 0.014, 0.62), 0.011, rim)


func _jerrycan(at: Vector3, turn: float, colour: Color) -> void:
	var can := Node3D.new()
	can.position = at
	can.rotation.y = turn
	add_child(can)
	var paint: Material = _mat(colour, 0.25, 0.4)
	_box(Vector3(0.34, 0.38, 0.17), Vector3(0, 0.19, 0), paint, can)
	_box(Vector3(0.18, 0.04, 0.05), Vector3(-0.04, 0.455, 0), paint, can)
	for x: float in [-0.11, 0.035]:
		_box(Vector3(0.035, 0.07, 0.05), Vector3(x, 0.41, 0), paint, can)
	_box(Vector3(0.07, 0.06, 0.07), Vector3(0.11, 0.41, 0), _mat(Color(0.05, 0.05, 0.05), 0.2, 0.5), can)
	for z: float in [-0.087, 0.087]:
		for tilt: float in [0.72, -0.72]:
			_box(Vector3(0.38, 0.028, 0.008), Vector3(0, 0.18, z), paint, can).rotation.z = tilt


# --- shapes ------------------------------------------------------------------------------------

func _mat(colour: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var key: String = "%s %.2f %.2f" % [colour.to_html(), metallic, roughness]
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.metallic = metallic
		material.roughness = roughness
		_materials[key] = material
	return _materials[key]


func _flat(colour: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	var material := _flat(Color.BLACK)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	material.emission_enabled = true
	material.emission = colour
	material.emission_energy_multiplier = energy
	return material


func _shader(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _mesh(mesh: Mesh, material: Material, at: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	(self if parent == null else parent).add_child(node)
	return node


func _box(size: Vector3, at: Vector3, material: Material, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(mesh, material, at, parent)


func _cylinder(radius: float, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 32
	return _mesh(mesh, material, at)


func _rod(from: Vector3, to: Vector3, radius: float, material: Material) -> void:
	var node: MeshInstance3D = _cylinder(radius, from.distance_to(to), (from + to) * 0.5, material)
	node.basis = Basis(Quaternion(Vector3.UP, (to - from).normalized()))


func _ball(radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return _mesh(mesh, material, at)


func _torus(inner: float, outer: float, at: Vector3, turn: Vector3, material: Material) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 40
	mesh.ring_segments = 20
	_mesh(mesh, material, at).rotation = turn
