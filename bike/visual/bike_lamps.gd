class_name BikeLamps
extends RefCounted
## The lamps of a bike as things: where each one sits, the small parts built for it and the shader
## that lights it. Which lamps are lit is BikeLights' business, told through two instance uniforms,
## so one material per kind of lamp serves every bike. Unlit, the same surfaces read as chrome,
## red, amber and white glass.

enum Circuit { REFLECTOR, EMITTER, TAIL, INDICATOR, PLATE, DASH, PLATE_LIGHT }

const ROLES: Dictionary[StringName, Circuit] = {&"lamp_reflector": Circuit.REFLECTOR, &"lamp_bulb": Circuit.EMITTER,
	&"lamp_tail": Circuit.TAIL, &"lamp_indicator": Circuit.INDICATOR, &"lamp_plate": Circuit.PLATE,
	&"lamp_dash": Circuit.DASH, &"lamp_plate_light": Circuit.PLATE_LIGHT}

## lamps_a: low beam, high beam, tail, brake. lamps_b: left, right, instruments, unused.
const SHADER: String = """
shader_type spatial;
render_mode cull_back;

uniform int circuit = 0;
uniform bool led = false;
uniform float tail_power;
uniform float brake_power;
uniform vec3 beam_color : source_color;
instance uniform vec4 lamps_a : instance_index(1) = vec4(0.0);
instance uniform vec4 lamps_b : instance_index(2) = vec4(0.0);

varying vec3 rest;

void vertex() {
	rest = CUSTOM0.xyz;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// LED lamps show their emitters as rows of dots, bulbs as a fluted lens with a hot middle.
	float cells = 1.0;
	float pixel = length(fwidth(rest));
	float near = clamp(1.6 - pixel / 0.004, 0.0, 1.0);
	if (led) {
		vec2 cell = fract(rest.xy / 0.011) - 0.5;
		cells = mix(1.0, 0.45 + 1.1 * smoothstep(0.46, 0.18, length(cell)), near);
	} else {
		cells = mix(1.0, 0.75 + 0.45 * step(0.5, fract(length(rest.xy) * 190.0)), near);
	}
	if (circuit == 0) {
		// Upright flutes pressed into the glass: each bends what it mirrors and what shines out, so
		// the lens reads as a lens with the lamp off as well.
		float rib = fract(rest.x * 60.0) - 0.5;
		vec3 side = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
		NORMAL = normalize(NORMAL + side * rib * 0.7 * near);
		float flute = mix(1.0, 0.55 + 0.9 * smoothstep(0.5, 0.15, abs(rib)), near);
		ALBEDO = vec3(0.86, 0.87, 0.9) * mix(1.0, 0.6 + 0.4 * smoothstep(0.5, 0.2, abs(rib)), near);
		METALLIC = 1.0;
		ROUGHNESS = 0.09;
		EMISSION = beam_color * (lamps_a.x * 1.3 + lamps_a.y * 3.2) * flute * (0.35 + 0.65 * pow(facing, 3.0));
	} else if (circuit == 1) {
		ALBEDO = led ? vec3(0.75, 0.62, 0.18) : vec3(0.55, 0.56, 0.6);
		METALLIC = 0.4;
		ROUGHNESS = 0.15;
		EMISSION = beam_color * (lamps_a.x * 7.0 + lamps_a.y * 12.0);
	} else if (circuit == 2) {
		ALBEDO = vec3(0.2, 0.003, 0.004) * mix(1.0, 0.7 + 0.4 * cells, 0.8);
		METALLIC = 0.15;
		ROUGHNESS = 0.08;
		CLEARCOAT = 1.0;
		CLEARCOAT_ROUGHNESS = 0.05;
		float power = lamps_a.z * tail_power + lamps_a.w * brake_power;
		// A brake lamp at full burns towards orange in its brightest spots.
		EMISSION = vec3(1.0, 0.012 + lamps_a.w * 0.03 * pow(facing, 4.0), 0.006) * power * cells * (0.6 + 0.4 * facing);
	} else if (circuit == 3) {
		float on = abs(rest.x) < 0.06 ? 0.0 : rest.x < 0.0 ? lamps_b.x : lamps_b.y;
		ALBEDO = vec3(0.62, 0.22, 0.006) * (0.75 + 0.3 * cells);
		METALLIC = 0.2;
		ROUGHNESS = 0.1;
		CLEARCOAT = 1.0;
		EMISSION = vec3(1.0, 0.36, 0.004) * on * 3.4 * cells * (0.55 + 0.45 * facing);
	} else if (circuit == 4) {
		ALBEDO = vec3(0.8, 0.8, 0.76);
		ROUGHNESS = 0.4;
		EMISSION = vec3(0.9, 0.88, 0.8) * lamps_a.z * 0.2;
	} else if (circuit == 5) {
		ALBEDO = vec3(0.015, 0.02, 0.022);
		ROUGHNESS = 0.08;
		vec3 glow = led ? vec3(0.2, 0.75, 0.7) : vec3(0.9, 0.55, 0.2);
		float digits = mix(0.6, step(0.45, fract(rest.x * 130.0)) * step(0.35, fract(rest.z * 170.0 + rest.y * 90.0)) + 0.25, near);
		EMISSION = glow * lamps_b.z * digits * 0.9 + vec3(0.03, 0.12, 1.0) * lamps_a.y * step(0.012, abs(rest.x)) * step(rest.x, 0.0) * 2.0;
	} else {
		ALBEDO = vec3(0.7, 0.72, 0.75);
		ROUGHNESS = 0.1;
		EMISSION = vec3(0.95, 0.97, 1.0) * lamps_a.z * 2.5;
	}
}
"""

## Light off a tail lamp lens with the lamps on, and what braking adds.
const TAIL_POWER: float = 0.22
const BRAKE_POWER: float = 2.8
const HALOGEN := Color(1.0, 0.8, 0.52)
const LED_WHITE := Color(0.9, 0.95, 1.0)

static var _shader: Shader
static var _materials: Dictionary[int, ShaderMaterial] = {}


## Old styles burn halogen and soft bulbs, modern ones are LED throughout.
static func led(look: BikeLook) -> bool:
	return look.headlight != "round" and look.engine_form not in ["small_air", "trail_air", "big_air", "two_stroke", "twin_retro"]


static func beam_color(look: BikeLook) -> Color:
	return LED_WHITE if led(look) else HALOGEN


static func material(role: StringName, look: BikeLook) -> ShaderMaterial:
	var white: bool = led(look)
	var id: int = ROLES[role] * 2 + int(white)
	if not _materials.has(id):
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter(&"circuit", ROLES[role])
		mat.set_shader_parameter(&"led", white)
		mat.set_shader_parameter(&"tail_power", TAIL_POWER)
		mat.set_shader_parameter(&"brake_power", BRAKE_POWER)
		mat.set_shader_parameter(&"beam_color", LED_WHITE if white else HALOGEN)
		_materials[id] = mat
	return _materials[id]


## Whether a material is a lamp's rather than paint, rubber or metal.
static func is_lamp(mat: Material) -> bool:
	return mat is ShaderMaterial and _shader != null and (mat as ShaderMaterial).shader == _shader


static func faired(look: BikeLook) -> bool:
	return look.headlight == "tower" or look.headlight == "twin"


## Where each lamp is, in bike space at rest: head, tail, plate, dash and the four indicators
## ind_fl, ind_fr, ind_rl and ind_rr.
static func spots(look: BikeLook, at: BikeLayout) -> Dictionary[StringName, Vector3]:
	var out: Dictionary[StringName, Vector3] = {}
	var head_part: String = BikeSculpt.pick(&"headlight", look)
	var y: float = at.head_top_y - 0.075
	var head := Vector3(0, y - 0.02, at.fork_point(y).z - 0.13)
	if look.headlight == "plate":
		if not head_part.is_empty() and BikeSculpt.has_mount(head_part, "number_front"):
			head = BikeSculpt.mount(head_part, "number_front", at) - at.up_axis * 0.074 + at.ahead * 0.006
	elif not head_part.is_empty():
		var bowl: AABB = BikeSculpt.material_box(head_part, "reflector", at)
		if bowl.has_surface():
			head = Vector3(0, bowl.get_center().y, bowl.position.z - (0.02 if look.headlight == "round" else 0.0))
	out[&"head"] = head

	var tail: Vector3 = BikeBodywork.tail_mount(look, at)
	var lens: AABB = _tail_lens(look, at)
	if lens.has_surface():
		tail = Vector3(0, lens.get_center().y, lens.end.z)
	out[&"tail"] = tail
	out[&"plate"] = tail + Vector3(0, -0.085, 0.035)

	for side: float in [-1.0, 1.0]:
		var end: String = "l" if side < 0.0 else "r"
		var front: Vector3 = head + Vector3(side * 0.168, -0.004, 0.066)
		if look.headlight == "plate":
			front = head + Vector3(side * 0.172, 0.004, 0.035)
		elif faired(look):
			front = head + Vector3(side * 0.2, -0.062, 0.105)
		elif look.headlight == "round" and not head_part.is_empty():
			var blinker: AABB = BikeSculpt.material_box(head_part, "amber", at, side)
			if blinker.has_surface():
				front = blinker.get_center()
		out[StringName("ind_f" + end)] = front
		out[StringName("ind_r" + end)] = tail + Vector3(side * 0.118, -0.03, -0.04)

	var dash := Vector3(0, at.clamp_top_y + 0.048, at.fork_point(at.clamp_top_y).z - 0.038)
	if look.headlight == "round" and not head_part.is_empty():
		var dial: AABB = BikeSculpt.material_box(head_part, "matte", at)
		if dial.has_surface():
			dash = dial.get_center() + Vector3(0, 0.0075, 0.0056)
	out[&"dash"] = dash
	return out


## The lens a sculpted tail already has, or an empty box.
static func _tail_lens(look: BikeLook, at: BikeLayout) -> AABB:
	var part: String = BikeSculpt.pick(&"tail", look)
	return AABB() if part.is_empty() else BikeSculpt.material_box(part, "tail_lamp", at)


## Lamp parts that turn with the bars.
static func steering(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var spot: Dictionary[StringName, Vector3] = spots(look, at)
	if look.headlight == "plate":
		_slit(kit, spot[&"head"], at)
	if not faired(look) and look.headlight != "round":
		for side: float in [-1.0, 1.0]:
			var lamp: Vector3 = spot[&"ind_fl" if side < 0.0 else &"ind_fr"]
			_indicator(kit, look, lamp, side, at.fork_point(lamp.y - 0.01) + Vector3(side * 0.102, 0, 0), true)
	_dash(kit, look, spot[&"dash"])


## Lamp parts fixed to the frame.
static func chassis(kit: MeshKit, look: BikeLook, at: BikeLayout) -> void:
	var spot: Dictionary[StringName, Vector3] = spots(look, at)
	if faired(look):
		for side: float in [-1.0, 1.0]:
			var lamp: Vector3 = spot[&"ind_fl" if side < 0.0 else &"ind_fr"]
			_indicator(kit, look, lamp, side, lamp + Vector3(-side * 0.08, 0.0, 0.03), true)
	var tail: Vector3 = spot[&"tail"]
	if not _tail_lens(look, at).has_surface():
		_tail_unit(kit, look, tail)
	elif kit.detail > 1:
		# The sculpted lens is left out this far off, and a brake lamp must still be seen.
		kit.box(BikeMaterials.role(&"lamp_tail"), tail + Vector3(0, 0, -0.012), Vector3(0.076, 0.03, 0.024))
	for side: float in [-1.0, 1.0]:
		var lamp: Vector3 = spot[&"ind_rl" if side < 0.0 else &"ind_rr"]
		_indicator(kit, look, lamp, side, Vector3(side * 0.028, lamp.y + 0.004, lamp.z - 0.004), false)
	_plate(kit, look, tail, spot[&"plate"])


## A slim LED headlamp set into a number plate: a black surround, two projector cups with their
## emitters and a strip between.
static func _slit(kit: MeshKit, head: Vector3, at: BikeLayout) -> void:
	var lean := Basis(Vector3.RIGHT, at.rake)
	var dark: Material = BikeMaterials.matte()
	if kit.detail > 1:
		kit.box(BikeMaterials.role(&"lamp_reflector"), head, Vector3(0.1, 0.022, 0.016), lean)
		return
	kit.box(dark, head - at.ahead * 0.008, Vector3(0.122, 0.034, 0.018), lean, 0.008)
	for side: float in [-1.0, 1.0]:
		var c: Vector3 = head + Vector3(side * 0.033, 0, 0)
		kit.revolve(BikeMaterials.chrome(), c, at.ahead, PackedVector2Array([Vector2(-0.004, 0.012), Vector2(0.006, 0.0145),
			Vector2(0.007, 0.0125), Vector2(0.0, 0.011)]), 18)
		kit.revolve(BikeMaterials.role(&"lamp_reflector"), c, at.ahead, PackedVector2Array([Vector2(-0.004, 0.0), Vector2(0.0, 0.011),
			Vector2(0.002, 0.0112), Vector2(0.003, 0.0)]), 18)
		kit.disc(BikeMaterials.role(&"lamp_bulb"), c + at.ahead * 0.004, at.ahead, 0.0048, 0.003, 10)
	kit.box(BikeMaterials.role(&"lamp_bulb"), head + at.ahead * 0.002, Vector3(0.022, 0.0042, 0.003), lean, 0.001)


## One indicator on its stalk. Modern ones are slim LED blades, old ones round bulbs in a shell.
static func _indicator(kit: MeshKit, look: BikeLook, lamp: Vector3, side: float, root: Vector3, front: bool) -> void:
	var amber: Material = BikeMaterials.role(&"lamp_indicator")
	var dark: Material = BikeMaterials.matte()
	var out := Vector3(side, 0, 0)
	if kit.detail > 1:
		kit.box(amber, lamp, Vector3(0.05, 0.022, 0.022))
		return
	kit.rod(dark, root, lamp - out * 0.022, 0.0065, 5)
	var ahead := Vector3(0, 0, -1 if front else 1)
	if led(look):
		kit.box(dark, lamp - ahead * 0.004, Vector3(0.062, 0.02, 0.018), Basis(Vector3.UP, side * (-0.16 if front else 0.16)), 0.006 if front else 0.0)
		kit.box(amber, lamp + ahead * 0.0065, Vector3(0.05, 0.012, 0.009), Basis(Vector3.UP, side * (-0.16 if front else 0.16)), 0.0)
	else:
		var shell: Material = BikeMaterials.chrome() if look.headlight == "round" else dark
		kit.revolve(shell, lamp, ahead, PackedVector2Array([Vector2(-0.03, 0.0), Vector2(-0.022, 0.012), Vector2(-0.006, 0.019),
			Vector2(0.008, 0.0195)]), 16)
		kit.revolve(amber, lamp, ahead, PackedVector2Array([Vector2(0.006, 0.018), Vector2(0.016, 0.0155), Vector2(0.023, 0.009),
			Vector2(0.025, 0.0)]), 16)


## A stop and tail lamp for a tail that has none sculpted: housing, reflector rim and red lens.
static func _tail_unit(kit: MeshKit, look: BikeLook, tail: Vector3) -> void:
	var red: Material = BikeMaterials.role(&"lamp_tail")
	if kit.detail > 1:
		kit.box(red, tail, Vector3(0.076, 0.03, 0.024))
		return
	var slim: bool = led(look)
	var wide: float = 0.082 if slim else 0.07
	var tall: float = 0.026 if slim else 0.04
	kit.box(BikeMaterials.matte(), tail + Vector3(0, 0, -0.016), Vector3(wide + 0.012, tall + 0.012, 0.026), Basis.IDENTITY, 0.008)
	kit.box(BikeMaterials.chrome(), tail + Vector3(0, 0, -0.003), Vector3(wide + 0.003, tall + 0.003, 0.004), Basis.IDENTITY, 0.0)
	kit.box(red, tail + Vector3(0, 0, 0.003), Vector3(wide, tall, 0.012), Basis.IDENTITY, tall * 0.3)


## The number plate under the tail with its own small lamp above it.
static func _plate(kit: MeshKit, look: BikeLook, tail: Vector3, plate: Vector3) -> void:
	var small: bool = look.headlight == "plate"
	var basis := Basis(Vector3.RIGHT, -0.22)
	var size := Vector3(0.094, 0.066, 0.005) if small else Vector3(0.11, 0.088, 0.006)
	if kit.detail > 1:
		kit.box(BikeMaterials.role(&"lamp_plate"), plate, size, basis, 0.0)
		return
	kit.box(BikeMaterials.matte(), plate - basis.z * 0.008, size + Vector3(0.016, 0.016, 0.003), basis, 0.0)
	kit.box(BikeMaterials.role(&"lamp_plate"), plate, size, basis, 0.0)
	# Lettering without a country or a name: two dark bars.
	for row: float in [0.2, -0.18]:
		kit.box(BikeMaterials.matte(), plate + basis * Vector3(0, row * size.y, 0.0034), Vector3(size.x * 0.7, size.y * 0.2, 0.001), basis, 0.0)
	var lamp: Vector3 = plate + basis * Vector3(0, size.y * 0.5 + 0.012, 0.004)
	kit.box(BikeMaterials.matte(), lamp + Vector3(0, 0.002, -0.004), Vector3(0.04, 0.012, 0.016), basis, 0.0)
	kit.box(BikeMaterials.role(&"lamp_plate_light"), lamp + Vector3(0, -0.0048, 0.001), Vector3(0.026, 0.004, 0.008), basis, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.rod(BikeMaterials.matte(), tail + Vector3(side * 0.03, -0.01, -0.03), plate + Vector3(side * 0.035, size.y * 0.4, -0.012), 0.008, 5)


## The instrument pod: a small screen over the top clamp, or a glowing face on the round dial.
static func _dash(kit: MeshKit, look: BikeLook, dash: Vector3) -> void:
	if kit.detail > 1:
		return
	var glass: Material = BikeMaterials.role(&"lamp_dash")
	var up := Vector3(0, 0.8, 0.6)
	if look.headlight == "round":
		kit.disc(glass, dash, up, 0.026, 0.0015, 24)
		return
	var tilt := Basis(Vector3.RIGHT, 0.65)
	kit.box(BikeMaterials.matte(), dash, Vector3(0.096, 0.022, 0.062), tilt, 0.0)
	kit.box(glass, dash + tilt.y * 0.0115, Vector3(0.078, 0.003, 0.046), tilt, 0.0)
	kit.rod(BikeMaterials.dark_metal(), dash - tilt.y * 0.008, dash + Vector3(0, -0.045, -0.005), 0.009, 6)
