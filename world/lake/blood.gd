class_name Blood
extends MeshInstance3D
## Blood in the water: red drops thrown up, and a stain that spreads on the surface and thins out.

const LASTS: float = 14.0 ## s
const SHADER: String = "
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
instance uniform float age = 0.0;
instance uniform float seed = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 at = (UV - 0.5) * 2.0;
	vec2 drift = at * 2.6 + seed * 17.0 + age * 0.7;
	float curls = noise(drift) * 0.55 + noise(drift * 2.3 + 4.0) * 0.3 + noise(drift * 5.1) * 0.15;
	float body = smoothstep(0.95, 0.15, length(at) + (curls - 0.5) * 1.1) * smoothstep(1.0, 0.6, length(at));
	ALBEDO = mix(vec3(0.16, 0.004, 0.004), vec3(0.09, 0.012, 0.010), age);
	ALPHA = body * (0.45 + 0.55 * curls) * smoothstep(0.0, 0.03, age) * (1.0 - smoothstep(0.35, 1.0, age)) * 0.92;
}"

static var _look: ShaderMaterial
static var _sheet: PlaneMesh
static var _drop: QuadMesh

var _age: float = 0.0
var _wide: float = 1.0


## big: 1 for a bite.
static func spill(parent: Node, at: Vector3, big: float = 1.0) -> void:
	if not Wound.shown:
		return
	if _look == null:
		_look = ShaderMaterial.new()
		_look.shader = Shader.new()
		_look.shader.code = SHADER
		_look.render_priority = 2
		_sheet = PlaneMesh.new()
		_sheet.size = Vector2(2.0, 2.0)
		_sheet.material = _look
	var stain := Blood.new()
	stain.mesh = _sheet
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stain._wide = 1.7 * big
	parent.add_child(stain)
	stain.global_position = Vector3(at.x, 0.07 + randf() * 0.015, at.z)
	stain.rotation.y = randf() * TAU
	stain.set_instance_shader_parameter(&"seed", randf())
	stain._process(0.0)
	throw_up(parent, at, big)


## Only the drops.
static func throw_up(parent: Node, at: Vector3, big: float = 1.0) -> void:
	if not Wound.shown:
		return
	var drops := Splash.new(int(110 * big), 0.03, 4.4 * sqrt(big))
	if _drop == null:
		_drop = QuadMesh.new()
		var look := (drops.draw_pass_1.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		look.emission_enabled = false
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.albedo_color = Color(0.30, 0.004, 0.004)
		_drop.material = look
	drops.draw_pass_1 = _drop
	drops.one_shot = true
	drops.explosiveness = 0.9
	parent.add_child(drops)
	drops.global_position = Vector3(at.x, maxf(at.y, 0.1), at.z)
	drops.emitting = true
	drops.finished.connect(drops.queue_free)


func _process(delta: float) -> void:
	_age += delta
	if _age > LASTS:
		queue_free()
		return
	scale = Vector3.ONE * _wide * (0.35 + 0.9 * sqrt(_age / LASTS) * 1.6)
	set_instance_shader_parameter(&"age", _age / LASTS)
