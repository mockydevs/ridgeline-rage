class_name SurfaceWeather
extends RefCounted
## Lightweight grounding (contact AO) and surface-weathering helpers for the RTX 3050 budget.
## Drives live rain/dust uniforms across registered ShaderMaterials without per-frame allocations.

const CONTACT_SHADER := preload("res://world/materials/contact_ao.gdshader")
const WEATHER_SHADER := preload("res://world/materials/surface_weather.gdshader")

static var _rain: float = 0.0
static var _dust: float = 0.22
static var _materials: Array[ShaderMaterial] = []


## Builds a weathered PBR material for tarmac, concrete, rusted iron, or murram earth.
static func make_material(base_color: Color, roughness: float = 0.84, metallic: float = 0.0,
		dust_color: Color = Color(0.51, 0.35, 0.24), noise_scale: float = 0.35) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = WEATHER_SHADER
	mat.set_shader_parameter(&"base_color", base_color)
	mat.set_shader_parameter(&"dust_color", dust_color)
	mat.set_shader_parameter(&"base_roughness", clampf(roughness, 0.05, 1.0))
	mat.set_shader_parameter(&"metal_amount", clampf(metallic, 0.0, 1.0))
	mat.set_shader_parameter(&"noise_scale", maxf(noise_scale, 0.02))
	mat.set_shader_parameter(&"rain", _rain)
	mat.set_shader_parameter(&"dust", _dust)
	_materials.append(mat)
	return mat


static func register_material(mat: ShaderMaterial) -> void:
	if mat != null and not _materials.has(mat):
		mat.set_shader_parameter(&"rain", _rain)
		mat.set_shader_parameter(&"dust", _dust)
		_materials.append(mat)


static func clear_registered() -> void:
	_materials.clear()


static func set_rain(amount: float) -> void:
	_rain = clampf(amount, 0.0, 1.0)
	_broadcast(&"rain", _rain)


static func set_dust(amount: float) -> void:
	_dust = clampf(amount, 0.0, 1.0)
	_broadcast(&"dust", _dust)


static func current_rain() -> float:
	return _rain


static func current_dust() -> float:
	return _dust


static func _broadcast(param: StringName, value: float) -> void:
	var keep: Array[ShaderMaterial] = []
	for mat: ShaderMaterial in _materials:
		if is_instance_valid(mat):
			mat.set_shader_parameter(param, value)
			keep.append(mat)
	_materials = keep


## Shared soft contact-AO material for grounding props, stalls, poles, and vehicles.
static func contact_material(strength: float = 0.48, fade_end: float = 140.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CONTACT_SHADER
	mat.set_shader_parameter(&"strength", clampf(strength, 0.0, 1.0))
	mat.set_shader_parameter(&"fade_end", maxf(fade_end, 20.0))
	return mat


## One flat grounding quad lying slightly above the ground surface to avoid z-fighting.
static func contact_quad(size: Vector2, strength: float = 0.48, y_offset: float = 0.025) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(maxf(size.x, 0.1), maxf(size.y, 0.1))
	plane.material = contact_material(strength)
	var node := MeshInstance3D.new()
	node.name = "ContactAO"
	node.mesh = plane
	node.position = Vector3(0.0, y_offset, 0.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Batches many contact-AO footprints into a single draw call (each Transform3D scales X/Z size).
static func contact_multimesh(footprints: Array[Transform3D], strength: float = 0.46,
		fade_end: float = 140.0) -> MultiMeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = contact_material(strength, fade_end)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = footprints.size()
	for i: int in footprints.size():
		mm.set_instance_transform(i, footprints[i])
	var node := MultiMeshInstance3D.new()
	node.name = "ContactAOBatch"
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = fade_end + 10.0
	return node
