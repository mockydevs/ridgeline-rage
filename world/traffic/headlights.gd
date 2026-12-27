class_name Headlights
extends Node3D
## The headlights of a vehicle on the road as others see them: a glare at each lamp, strongest for
## who looks into it, and by night, close by, the light they throw on the road.

const BEAM_TO: float = 75.0 ## m from the eye within which the road is lit; further off the glare must do
const GLARE_TO: float = 700.0 ## m
const COLOUR := Color(1.0, 0.93, 0.78)
const HIGHEST: float = 1.5 ## m: what sits above is a marker lamp on the roof
const ENERGY: float = 11.0
const FLASH: float = 1.6 ## added to the glare by the full beam
const BY_DAY: float = 0.22 ## of the glare, for those who drive with their lamps on
const SHADER: String = "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec3 colour : source_color = vec3(1.0);
uniform float power = 1.0;
instance uniform float flash = 0.0;
varying float strength;
void vertex() {
	vec3 lamp = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 ahead = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
	float far = length(lamp);
	vec3 to_eye = -lamp / far;
	float facing = max(dot(to_eye, ahead), 0.0);
	strength = (power + flash) * smoothstep(0.1, 1.0, facing) * (0.35 + 0.65 * pow(facing, 12.0));
	// Never smaller on the screen than a lamp in the dark looks.
	float size = max(0.8, far * 0.016);
	vec3 at = lamp + to_eye * min(0.3, far * 0.2) + vec3((UV - 0.5) * 2.0 * size, 0.0);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
}
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float edge = 1.0 - smoothstep(0.7, 1.0, r);
	ALBEDO = colour * strength * edge * (5.0 * exp(-r * r * 60.0) + 0.55 * exp(-r * r * 9.0));
}
"

static var _meshes: Dictionary = {} ## of the lamps' places -> glare
static var _materials: Dictionary = {} ## by day or night -> material

var beam: SpotLight3D
var glare: MeshInstance3D

var _flashing: bool = false


## lamps: the middle of each, in the vehicle's own space.
func build(lamps: PackedVector3Array) -> void:
	name = "Headlights"
	glare = MeshInstance3D.new()
	glare.mesh = _glare(lamps)
	var dark: bool = TimeOfDay.is_dark()
	glare.material_override = _material(dark)
	glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glare.extra_cull_margin = 6.0
	glare.visibility_range_end = GLARE_TO
	add_child(glare)
	if not dark:
		return
	var middle := Vector3.ZERO
	for at: Vector3 in lamps:
		middle += at / lamps.size()
	beam = SpotLight3D.new()
	beam.position = middle + Vector3(0.0, 0.1, -0.3)
	beam.rotation.x = -0.07
	beam.light_color = COLOUR
	beam.light_energy = ENERGY
	beam.light_specular = 0.2
	beam.spot_range = 34.0
	beam.spot_angle = 34.0
	beam.spot_attenuation = 1.0
	beam.shadow_enabled = false
	beam.distance_fade_enabled = true
	beam.distance_fade_begin = BEAM_TO - 20.0
	beam.distance_fade_length = 20.0
	add_child(beam)


## Full beam for a moment.
func flash(on: bool) -> void:
	if on == _flashing:
		return
	_flashing = on
	glare.set_instance_shader_parameter(&"flash", FLASH if on else 0.0)
	if beam != null:
		beam.light_energy = ENERGY * (2.5 if on else 1.0)


## Whether the lamps are up at this moment of a double flash that has so many seconds left.
static func flash_up(left: float) -> bool:
	return left > 0.0 and fmod(left, 0.35) > 0.15


## Where the lamps of a model are: the middle of what is called light_front on either side.
static func lamps_of(mesh: Mesh) -> PackedVector3Array:
	var boxes: Dictionary = {}
	for i: int in mesh.get_surface_count():
		var material: Material = mesh.surface_get_material(i)
		if material == null or material.resource_name != "light_front":
			continue
		for p: Vector3 in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			if p.z > 0.0 or p.y > HIGHEST:
				continue
			var side: int = 1 if p.x > 0.0 else -1
			boxes[side] = (boxes[side] as AABB).expand(p) if boxes.has(side) else AABB(p, Vector3.ZERO)
	var at := PackedVector3Array()
	for side: int in boxes:
		at.append((boxes[side] as AABB).get_center())
	return at


static func _material(dark: bool) -> ShaderMaterial:
	if not _materials.has(dark):
		var made := ShaderMaterial.new()
		made.shader = Shader.new()
		made.shader.code = SHADER
		made.set_shader_parameter(&"colour", COLOUR)
		made.set_shader_parameter(&"power", 1.0 if dark else BY_DAY)
		_materials[dark] = made
	return _materials[dark]


static func _glare(lamps: PackedVector3Array) -> Mesh:
	if not _meshes.has(lamps):
		var into := SurfaceTool.new()
		into.begin(Mesh.PRIMITIVE_TRIANGLES)
		for lamp: Vector3 in lamps:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				into.set_uv(corner)
				into.add_vertex(lamp)
		_meshes[lamps] = into.commit()
	return _meshes[lamps]
