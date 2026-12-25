class_name BodaStage
extends RefCounted
## One boda boda stage: its model (assets/stages, made by the code in source/ there), what can be run
## into and, when it is dark, its lamps. The front faces +Z, the floor is at 0.

const DIR: String = "res://assets/stages"
const MID: float = 35.0 ## m: beyond it the middle mesh
const FAR: float = 110.0 ## m: beyond it the far one
const GONE: float = 700.0
const LAMPS_TO: float = 90.0 ## m: beyond it the real lamps are out
const WARM := Color(1.0, 0.77, 0.50)

## The atlas, shared by every stage; the colour of one is painted where the atlas's mask says.
## UV2.x is the tile that UV repeats over, or -1 where UV points straight into the atlas.
const SHADER: String = """
shader_type spatial;

uniform sampler2D colour_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 stage_colour : source_color;
uniform float glow = 0.0;

varying float height;
varying vec3 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	height = VERTEX.y;
	at = VERTEX;
}

void fragment() {
	vec2 st = UV;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	if (UV2.x > -0.5) {
		float tile = floor(UV2.x + 0.5);
		vec2 cell = vec2(mod(tile, 8.0), floor(tile / 8.0)) * 256.0;
		st = (cell + vec2(2.0) + fract(UV) * 252.0) / 2048.0;
		dx *= 252.0 / 2048.0;
		dy *= 252.0 / 2048.0;
	}
	vec4 c = textureGrad(colour_tex, st, dx, dy);
	vec3 orm = textureGrad(orm_tex, st, dx, dy).rgb;
	vec3 albedo = c.rgb * mix(vec3(1.0), stage_colour, orm.r) * COLOR.rgb;
	// Murram dust, thickest at the feet of things, in ragged drifts.
	float low = 1.0 - smoothstep(0.02, 0.55, height);
	float drift = noise(at.xz * 3.0 + at.y * 2.0) * 0.6 + noise(at.xz * 17.0 + at.y * 13.0) * 0.4;
	float dust = clamp(low * low * (drift * 1.3 - 0.15), 0.0, 1.0) * 0.42;
	ALBEDO = mix(albedo, vec3(0.27, 0.13, 0.07), dust);
	ROUGHNESS = mix(orm.g, 0.95, dust);
	METALLIC = orm.b * (1.0 - dust);
	NORMAL_MAP = textureGrad(normal_tex, st, dx, dy).rgb;
	EMISSION = albedo * vec3(1.0, 0.88, 0.70) * glow;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""

## The Arch's roof: clear sheet tinted bronze, about a third, dusty in drifts, never milky.
const GLASS: String = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform float glow = 0.0;

varying vec3 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	// Dust lies where the roof is nearly flat, and in the streaks the rain leaves down the sides.
	float drift = noise(at.xz * 2.3) * 0.6 + noise(at.xz * 11.0) * 0.4;
	float streak = noise(vec2(at.x * 19.0, at.z * 1.3));
	float dust = clamp((drift - 0.45) * 1.4 + (streak - 0.6) * 0.8, 0.0, 1.0);
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = mix(vec3(0.13, 0.075, 0.035), vec3(0.45, 0.32, 0.20), dust);
	ROUGHNESS = mix(0.07, 0.7, dust);
	SPECULAR = 0.6;
	ALPHA = clamp(0.32 + dust * 0.2 + edge * 0.3, 0.0, 0.8);
}
"""


## A third of the sun is stopped by the tinted roof: a sheet seen only by the shadows, full of fine holes.
const SHADE: String = """
shader_type spatial;
render_mode cull_disabled;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	if (fract(sin(dot(floor(at.xz * 70.0), vec2(12.9898, 78.233))) * 43758.5453) > 0.35) {
		discard;
	}
}
"""


static var _materials: Dictionary = {} # [colour, glow] -> material
static var _info: Dictionary = {}
static var _shader: Shader
static var _glass: ShaderMaterial
static var _shade: ShaderMaterial


## stages.json: what the build made.
static func info() -> Dictionary:
	if _info.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("stages.json")))
		if parsed is Dictionary:
			_info = parsed
		else:
			push_error("BodaStage: failed to parse stages.json")
	return _info


static func build(kind: StringName, paint: Color, frame: Transform3D, height: Callable = Callable()) -> Node3D:
	var stage := Node3D.new()
	stage.name = "Stage"
	stage.transform = frame
	var made: Dictionary = info()["kinds"][String(kind)]
	var dark: bool = TimeOfDay.is_dark()
	var model := (load(DIR.path_join("%s.glb" % kind)) as PackedScene).instantiate() as Node3D
	model.name = "Model"
	stage.add_child(model)
	var stands: Array[Transform3D] = []
	for at: Array in made["anchors"]:
		stands.append(_stand(frame, Vector2(at[0], at[1]), height))
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var bits: PackedStringArray = mesh.name.split("_")
		if bits.size() > 1:
			mesh.transform = stands[bits[1].to_int()]
		var far: bool = bits[0] == "Far"
		var mid: bool = bits[0] == "Mid"
		mesh.visibility_range_begin = FAR if far else (MID if mid else 0.0)
		mesh.visibility_range_end = GONE if far else (FAR if mid else MID)
		if far:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for surface: int in mesh.mesh.get_surface_count():
			var was: String = mesh.mesh.surface_get_material(surface).resource_name
			var glow: float = 0.0
			if was == "lit" and dark:
				glow = 2.2 if TimeOfDay.current == TimeOfDay.NIGHT else 1.3
			mesh.set_surface_override_material(surface, _clear() if was == "glass" else _material(paint, glow))
	_roof_shade(stage, model)
	var body := StaticBody3D.new()
	body.name = "Solid"
	for part: Array in made["boxes"]:
		var at := Vector3(part[0], part[1], part[2])
		var place := Transform3D(Basis.IDENTITY, at)
		var anchor: int = part[6]
		if anchor >= 0:
			var foot := Vector3(made["anchors"][anchor][0], 0.0, made["anchors"][anchor][1])
			place = stands[anchor] * Transform3D(Basis.IDENTITY, at - foot)
		_shape(body, place, Vector3(part[3], part[4], part[5]))
	for part: Array in made["tubes"]:
		var a := Vector3(part[0], part[1], part[2])
		var b := Vector3(part[3], part[4], part[5])
		var up: Vector3 = (b - a).normalized()
		var side: Vector3 = up.cross(Vector3.BACK).normalized()
		_shape(body, Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5),
				Vector3(part[6] * 2.0, a.distance_to(b), part[6] * 2.0))
	stage.add_child(body)
	if dark:
		var night: bool = TimeOfDay.current == TimeOfDay.NIGHT
		# Two off the front beam light the bays, the riders and the road's shoulder; no shadows, so cheap.
		var front: Array = made["front_lights"]
		for n: int in front.size():
			_lamp(stage, "FrontLight%d" % n, _vector(front[n]), 8.5, 3.2 if night else 1.8)
		_lamp(stage, "PostLight", stands[0] * (_vector(made["lamp"]) - Vector3(made["anchors"][0][0], 0.0, made["anchors"][0][1])), 9.0, 7.0 if night else 3.0)
	return stage


## Where something standing out on the plot goes, in the stage's frame: upright, its foot on the
## paving however the land lies there.
static func _stand(frame: Transform3D, at: Vector2, height: Callable) -> Transform3D:
	var foot := Vector3(at.x, 0.0, at.y)
	if not height.is_valid():
		return Transform3D(Basis.IDENTITY, foot)
	var world: Vector3 = frame * foot
	world.y = float(height.call(world)) + BodaStages.PAVE_LIFT
	var ahead := Vector3(frame.basis.z.x, 0.0, frame.basis.z.z).normalized()
	var upright := Basis(Vector3.UP.cross(ahead), Vector3.UP, ahead)
	return frame.affine_inverse() * Transform3D(upright, world)


static func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


static func _shape(body: StaticBody3D, frame: Transform3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = frame
	body.add_child(shape)


static func _lamp(stage: Node3D, label: String, at: Vector3, reach: float, energy: float) -> void:
	var light := OmniLight3D.new()
	light.name = label
	light.position = at
	light.light_color = WARM
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = LAMPS_TO - 15.0
	light.distance_fade_length = 15.0
	stage.add_child(light)


static func _material(colour: Color, glow: float) -> ShaderMaterial:
	var key: Array = [colour, glow]
	if not _materials.has(key):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var made := ShaderMaterial.new()
		made.shader = _shader
		for map: String in ["colour", "normal", "orm"]:
			made.set_shader_parameter("%s_tex" % map, load(DIR.path_join("atlas_%s.png" % map)))
		made.set_shader_parameter(&"stage_colour", colour)
		made.set_shader_parameter(&"glow", glow)
		_materials[key] = made
	return _materials[key]


static func _clear() -> ShaderMaterial:
	if _glass == null:
		var shader := Shader.new()
		shader.code = GLASS
		_glass = ShaderMaterial.new()
		_glass.shader = shader
		_glass.set_shader_parameter(&"glow", 0.0)
	return _glass


## The shade of a clear roof, cast near by from the middle mesh's few faces.
static func _roof_shade(stage: Node3D, model: Node3D) -> void:
	var mid := model.find_child("Mid", true, false) as MeshInstance3D
	for surface: int in mid.mesh.get_surface_count():
		if mid.mesh.surface_get_material(surface).resource_name != "glass":
			continue
		if _shade == null:
			var shader := Shader.new()
			shader.code = SHADE
			_shade = ShaderMaterial.new()
			_shade.shader = shader
		var sheet := ArrayMesh.new()
		sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mid.mesh.surface_get_arrays(surface))
		sheet.surface_set_material(0, _shade)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = sheet
		many.instance_count = 1
		many.set_instance_transform(0, Transform3D.IDENTITY)
		var shade := MultiMeshInstance3D.new()
		shade.name = "RoofShade"
		shade.multimesh = many
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shade.visibility_range_end = MID
		stage.add_child(shade)
