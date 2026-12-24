class_name BikeLights
extends Node
## One bike's lamps at work. It reads the bike's RiderInput, so player, rivals and replays light up
## alike: tail lamp and low beam whenever the engine runs, the brake lamp with either brake,
## indicators that blink and cancel themselves, hazards after a fall. It drives the lamp materials of
## the bike's meshes, the glare in them and the light the lamps throw.
##
## A child of a BikeVisual that hangs on a Bike; the visual makes it.

const BLINK_PERIOD: float = 60.0 / 85.0 ## s
const BULB_WARM_S: float = 0.09 ## a filament takes this long to light or die
const BRAKE_ON: float = 0.05 ## of lever or pedal travel
const FLASH_SECONDS: float = 0.35
const CANCEL_LEANED: float = 0.24 ## rad into the turn that counts as having taken it
const CANCEL_UPRIGHT: float = 0.09 ## rad at which it is over
const CANCEL_TURNED: float = 0.8 ## rad of heading changed that counts too, for slow flat turns
const HAZARD_OVER_SPEED: float = 3.0 ## m/s: riding on again
const HARD_CRASH: float = 6.0 ## m/s of speed change that shakes a lamp
const FLICKER_SECONDS: float = 2.6
const REAL_LIGHT_RIVALS: int = 2 ## only the nearest of the other bikes throw light
## The light's range is where Godot fades it to nothing, well past where it still shows.
const LOW_RANGE: float = 115.0
const HIGH_RANGE: float = 320.0
const LOW_ENERGY: float = 80.0
const HIGH_ENERGY: float = 220.0
const BEAM_ANGLE: float = 55.0
## The render layer of the player's bike and rider. The headlamp casts no shadow of anything on it:
## its own mudguard and wheel would cut hard shapes out of the beam.
const OWN_LAYER: int = 1 << 18
## How strong the glare of the tail lamp is, and what the brake adds to it.
const TAIL_GLARE: float = 0.05
const BRAKE_GLARE: float = 0.85

var visual: BikeVisual
var bike: Bike
var is_player: bool = false

# What the lamps are doing, 0 dark to 1 full.
var low_level: float = 1.0
var high_level: float = 0.0
var tail_level: float = 1.0
var brake_level: float = 0.0
var left_level: float = 0.0
var right_level: float = 0.0

var high_beam: bool = false ## latched
var indicator: int = 0 ## -1 left, +1 right
var hazards: bool = false
var blinks: int = 0 ## times the indicators have come on

var spot: SpotLight3D ## the headlamp's light
var brake_glow: OmniLight3D ## the player's only

var _auto_hazards: bool = false
var _was_crashed: bool = false
var _clock: float = 0.0
var _lit: bool = false
var _flash_left: float = 0.0
var _flicker_left: float = 0.0
var _flicker_head: bool = false
var _leaned: bool = false
var _heading: float = 0.0
var _rank_allows: bool = true
var _led: bool = true
var _glares: Dictionary[StringName, MeshInstance3D] = {}
var _sent_a := Vector4(-1, -1, -1, -1)
var _sent_b := Vector4(-1, -1, -1, -1)
var _click: AudioStreamPlayer
var _tick_sound: AudioStreamWAV
var _tock_sound: AudioStreamWAV

static var _all: Array[BikeLights] = []
static var _ranked_frame: int = -1
static var _beams: Dictionary[bool, ImageTexture] = {}
static var _glare_shader: Shader
static var _glare_materials: Dictionary[String, ShaderMaterial] = {}

const GLARE_SHADER: String = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform vec3 tint : source_color;
uniform float size = 0.2;
uniform float focus = 1.0;
instance uniform float strength = 0.0;

varying float amount;

void vertex() {
	vec3 centre = MODELVIEW_MATRIX[3].xyz;
	float far = max(length(centre), 0.001);
	vec3 faces = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
	amount = strength * pow(max(dot(faces, -centre / far), 0.0), focus);
	float wide = max(size * (0.35 + 0.65 * min(amount, 1.0)), far * 0.011 * min(amount * 3.0, 1.0));
	// Drawn a little in front of the lamp so its own bike does not cut it; walls and hills still do.
	vec3 at = centre * (max(far - 0.3, far * 0.6) / far);
	at.xy += VERTEX.xy * wide * (amount > 0.004 ? 1.0 : 0.0);
	POSITION = PROJECTION_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float shape = exp(-r * r * 22.0) * 2.2 + pow(max(1.0 - r, 0.0), 2.4) * 0.4;
	ALBEDO = tint * shape * amount;
	ALPHA = 1.0;
}
"""


func _ready() -> void:
	bike = visual.get_parent() as Bike
	_rank_allows = is_player
	process_physics_priority = 10 ## after whoever fills in the input
	_led = BikeLamps.led(visual.look())
	if not bike.crashed.is_connected(_on_crashed):
		bike.crashed.connect(_on_crashed)
	if is_player:
		_click = AudioStreamPlayer.new()
		_click.volume_db = -22.0
		add_child(_click)
		_tick_sound = _relay_click(3100.0)
		_tock_sound = _relay_click(2300.0)
	rebuild()


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)


## Glare and lights hang on the bike's parts, so they are made again whenever it is built.
func rebuild() -> void:
	if not is_node_ready() and bike == null:
		return
	var look: BikeLook = visual.look()
	_led = BikeLamps.led(look)
	_glares.clear()
	spot = null
	brake_glow = null
	var spots: Dictionary[StringName, Vector3] = visual.lamp_spots()
	var front: StringName = &"chassis" if BikeLamps.faired(look) else &"steering"
	var white: Color = BikeLamps.beam_color(look)
	_add_glare(&"head", front, spots[&"head"], false, white, 0.45, 5.0)
	_add_glare(&"tail", &"chassis", spots[&"tail"] + Vector3(0, 0, 0.01), true, Color(1.0, 0.03, 0.02), 0.48, 1.0)
	var amber := Color(1.0, 0.42, 0.02)
	for id: StringName in [&"ind_fl", &"ind_fr"]:
		_add_glare(id, front, spots[id], false, amber, 0.26, 1.5)
	for id: StringName in [&"ind_rl", &"ind_rr"]:
		_add_glare(id, &"chassis", spots[id], true, amber, 0.26, 1.5)

	spot = SpotLight3D.new()
	spot.name = "Headlamp"
	spot.light_color = white
	spot.spot_attenuation = 0.75
	spot.light_specular = 0.35
	spot.distance_fade_enabled = not is_player
	spot.distance_fade_begin = 90.0
	spot.distance_fade_length = 30.0
	spot.visible = false
	_hang(spot, front, spots[&"head"] + Vector3(0, 0, -0.05), Basis.IDENTITY)
	if is_player:
		brake_glow = OmniLight3D.new()
		brake_glow.name = "BrakeGlow"
		brake_glow.light_color = Color(1.0, 0.04, 0.02)
		brake_glow.omni_range = 2.2
		brake_glow.omni_attenuation = 1.3
		brake_glow.light_specular = 0.2
		brake_glow.visible = false
		_hang(brake_glow, &"chassis", spots[&"tail"] + Vector3(0, -0.02, 0.16), Basis.IDENTITY)
		spot.shadow_enabled = true
		spot.shadow_bias = 0.08
		spot.shadow_blur = 2.0
		spot.shadow_caster_mask = 0xFFFFF & ~OWN_LAYER
		_take_layer.call_deferred()
	_sent_a = Vector4(-1, -1, -1, -1)
	_apply()


## Puts everything that is drawn of this bike and its rider on their own layer, the "DepthOnly"
## meshes that cast the bike's shadows included: the sun still sees them, the headlamp does not.
func _take_layer() -> void:
	for node: Node in bike.find_children("*", "GeometryInstance3D", true, false):
		if not node.name.begins_with("Glare_"):
			(node as GeometryInstance3D).layers = OWN_LAYER


## Puts a node on one of the bike's parts at a place given in bike space at rest.
func _hang(node: Node3D, part: StringName, at: Vector3, turned: Basis) -> void:
	var holder: MeshInstance3D = visual.part_node(part)
	node.transform = visual.part_rest(part).affine_inverse() * Transform3D(turned, at)
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	holder.add_child(node)


func _add_glare(id: StringName, part: StringName, at: Vector3, backwards: bool, tint: Color, size: float,
		focus: float) -> void:
	if _glare_shader == null:
		_glare_shader = Shader.new()
		_glare_shader.code = GLARE_SHADER
	var key: String = "%s %.2f %.1f" % [tint.to_html(), size, focus]
	if not _glare_materials.has(key):
		var mat := ShaderMaterial.new()
		mat.shader = _glare_shader
		mat.set_shader_parameter(&"tint", tint)
		mat.set_shader_parameter(&"size", size)
		mat.set_shader_parameter(&"focus", focus)
		mat.render_priority = 2
		_glare_materials[key] = mat
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var node := MeshInstance3D.new()
	node.name = "Glare_" + id
	node.mesh = quad
	node.material_override = _glare_materials[key]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.extra_cull_margin = 2.0
	node.visible = false
	_hang(node, part, at, Basis(Vector3.UP, PI) if backwards else Basis.IDENTITY)
	_glares[id] = node


func _physics_process(delta: float) -> void:
	if bike == null:
		return
	step(delta, bike.input)
	if _ranked_frame != Engine.get_physics_frames() and Engine.get_physics_frames() % 20 == 0:
		_ranked_frame = Engine.get_physics_frames()
		_rank(bike.get_viewport())


## One step of the lamps' behaviour.
func step(delta: float, input: RiderInput) -> void:
	var crashed: bool = bike.is_crashed
	if crashed and not _was_crashed:
		hazards = true
		_auto_hazards = true
		indicator = 0
		_clock = 0.0
	_was_crashed = crashed
	if _auto_hazards and not crashed and bike.linear_velocity.length() > HAZARD_OVER_SPEED:
		_auto_hazards = false
		hazards = false
	var braking: bool = false
	if input != null:
		braking = not crashed and (input.front_brake > BRAKE_ON or input.rear_brake > BRAKE_ON)
		if input.high_beam:
			high_beam = not high_beam
		if input.flash:
			_flash_left = FLASH_SECONDS
		if input.hazards:
			hazards = not hazards
			_auto_hazards = false
			indicator = 0
			_clock = 0.0
		if input.indicator != 0:
			_press(input.indicator)
	_self_cancel()

	_clock += delta
	var active: bool = hazards or indicator != 0
	var lit: bool = active and fmod(_clock, BLINK_PERIOD) < BLINK_PERIOD * 0.5
	if lit != _lit:
		_lit = lit
		if lit:
			blinks += 1
		if is_player and active:
			_play_click(lit)
	var fade: float = 1.0 if _led else delta / BULB_WARM_S
	left_level = move_toward(left_level, 1.0 if lit and (hazards or indicator < 0) else 0.0, fade)
	right_level = move_toward(right_level, 1.0 if lit and (hazards or indicator > 0) else 0.0, fade)
	brake_level = move_toward(brake_level, 1.0 if braking else 0.0, 1.0 if _led else delta / 0.05)

	_flash_left = maxf(_flash_left - delta, 0.0)
	low_level = 1.0
	high_level = 1.0 if high_beam or _flash_left > 0.0 else 0.0
	tail_level = 1.0
	if _flicker_left > 0.0:
		_flicker_left -= delta
		# A loose contact: looks only, the lamps' logic is untouched.
		var shake: float = 0.15 if sin(_flicker_left * 71.0) + sin(_flicker_left * 23.0) > 0.4 else 1.0
		if _flicker_head:
			low_level *= shake
			high_level *= shake
		else:
			tail_level *= shake
	_apply()


func _press(side: int) -> void:
	if hazards:
		hazards = false
		_auto_hazards = false
	elif indicator == side:
		indicator = 0
		return
	indicator = side
	_clock = 0.0
	_leaned = false
	_heading = _compass()


func _self_cancel() -> void:
	if indicator == 0 or hazards or bike.linear_velocity.length() < 2.0:
		return
	var right: Vector3 = bike.global_basis.x
	var lean: float = atan2(-right.y, bike.global_basis.y.y) * indicator
	if lean > CANCEL_LEANED:
		_leaned = true
	var turned: float = angle_difference(_heading, _compass()) * indicator
	var straight: bool = lean < CANCEL_UPRIGHT and absf(bike.angular_velocity.y) < 0.2
	if (_leaned and straight) or (turned > CANCEL_TURNED and straight):
		indicator = 0


## Heading of the nose, clockwise from -Z seen from above.
func _compass() -> float:
	var nose: Vector3 = -bike.global_basis.z
	return atan2(nose.x, -nose.z)


func _on_crashed(speed_change: float) -> void:
	if speed_change < HARD_CRASH:
		return
	_flicker_left = FLICKER_SECONDS
	_flicker_head = int(speed_change * 10.0) % 2 == 0


func _apply() -> void:
	var a := Vector4(low_level, high_level, tail_level, brake_level)
	var b := Vector4(left_level, right_level, 1.0, 0.0)
	if a != _sent_a or b != _sent_b:
		_sent_a = a
		_sent_b = b
		for id: StringName in [&"chassis", &"steering"]:
			var part: MeshInstance3D = visual.part_node(id)
			if part != null:
				part.set_instance_shader_parameter(&"lamps_a", a)
				part.set_instance_shader_parameter(&"lamps_b", b)
	var dark: bool = TimeOfDay.is_dark()
	var night: float = 1.0 if TimeOfDay.current == TimeOfDay.NIGHT else 0.65 if dark else 0.12
	_glare(&"head", (low_level * 0.45 + high_level * 0.9) * night)
	_glare(&"tail", (tail_level * TAIL_GLARE + brake_level * BRAKE_GLARE) * night)
	_glare(&"ind_fl", left_level * maxf(night, 0.3))
	_glare(&"ind_rl", left_level * maxf(night, 0.3))
	_glare(&"ind_fr", right_level * maxf(night, 0.3))
	_glare(&"ind_rr", right_level * maxf(night, 0.3))
	if spot != null:
		_beam(dark)
	if brake_glow != null:
		# The tail lamp is to be seen, not to see by: only the brake lamp reaches the ground.
		brake_glow.visible = dark and brake_level > 0.02
		brake_glow.light_energy = 0.07 * brake_level * night


func _glare(id: StringName, strength: float) -> void:
	var node: MeshInstance3D = _glares.get(id)
	if node == null:
		return
	node.visible = strength > 0.01
	if node.visible:
		node.set_instance_shader_parameter(&"strength", strength)


## Low beam is wide, short and cut off flat at the top; high beam reaches far and narrow.
func _beam(dark: bool) -> void:
	var high: bool = high_level > 0.5
	spot.visible = dark and _rank_allows and maxf(low_level, high_level) > 0.0
	spot.spot_range = HIGH_RANGE if high else LOW_RANGE
	# There is still daylight about at dusk, against which a headlamp shows far less.
	var full: float = 1.0 if TimeOfDay.current == TimeOfDay.NIGHT else 0.35
	spot.light_energy = (high_level * HIGH_ENERGY if high else low_level * LOW_ENERGY) * full * (1.0 if _led else 0.85)
	if is_player:
		spot.spot_angle = BEAM_ANGLE
		spot.spot_angle_attenuation = 0.05
		spot.light_projector = beam_texture(high)
	else:
		# No projector without shadows: a plain cone, pointed a little down for the low beam.
		spot.spot_angle = 20.0 if high else 34.0
		spot.spot_angle_attenuation = 1.4
		spot.light_energy *= 0.6


## The headlamp's pattern over the cone, as a lamp of the kind measures: angles in degrees from
## straight ahead. Low beam has its flat cut-off just below the horizon, kicked up to the left for
## riding on the left, and puts less near the wheel than far out so the ground is lit evenly.
static func beam_texture(high: bool) -> ImageTexture:
	if _beams.has(high):
		return _beams[high]
	const SIZE: int = 256
	var reach: float = tan(deg_to_rad(BEAM_ANGLE))
	var image: Image = Image.create_empty(SIZE, SIZE, true, Image.FORMAT_RGB8)
	for j: int in SIZE:
		var pitch: float = rad_to_deg(atan((1.0 - (j + 0.5) / SIZE * 2.0) * reach))
		for i: int in SIZE:
			var yaw: float = rad_to_deg(atan(((i + 0.5) / SIZE * 2.0 - 1.0) * reach))
			# Fades into the dark close to the wheel and at the rim, so the cone has no edge.
			var out: float = rad_to_deg(atan(reach * Vector2((i + 0.5) / SIZE * 2.0 - 1.0, 1.0 - (j + 0.5) / SIZE * 2.0).length()))
			var v: float = beam_strength(high, yaw, pitch) * smoothstep(BEAM_ANGLE, BEAM_ANGLE - 14.0, out) \
				* lerpf(0.12, 1.0, smoothstep(-46.0, -12.0, pitch))
			# The projector is read as a colour, so store it the way colours are stored.
			image.set_pixel(i, j, Color(v, v, v).linear_to_srgb())
	image.generate_mipmaps()
	_beams[high] = ImageTexture.create_from_image(image)
	return _beams[high]


## 0..1 towards yaw (right positive) and pitch (up positive), degrees.
static func beam_strength(high: bool, yaw: float, pitch: float) -> float:
	# Falls off towards the ground close by, which the inverse square would otherwise burn out.
	var below: float = maxf(-pitch, 0.0)
	var ground: float = clampf(pow(2.2 / maxf(below, 0.001), 0.7), 0.13, 1.0)
	# A little light thrown down and wide, so the ground by the front wheel is not black.
	var spill: float = (0.022 if high else 0.045) * exp(-pow(yaw / 40.0, 2.0)) * smoothstep(-4.0, -16.0, pitch)
	if high:
		var hot: float = exp(-pow(yaw / 8.0, 2.0) - pow((pitch + 0.5) / 3.6, 2.0))
		var flood: float = 0.34 * exp(-pow(absf(yaw) / 24.0, 2.0)) * ground * smoothstep(12.0, 0.0, pitch)
		return clampf(hot + flood + spill, 0.0, 1.0)
	var cut: float = -0.9 + clampf(-yaw - 1.0, 0.0, 6.0) * 0.22
	var under: float = smoothstep(cut + 0.6, cut - 1.2, pitch)
	var wide: float = exp(-pow(absf(yaw) / 28.0, 2.0))
	var middle: float = 0.72 + 0.28 * exp(-pow((yaw + 2.0) / 9.0, 2.0))
	return clampf(under * wide * middle * ground + spill + 0.012 * wide * smoothstep(12.0, 0.0, pitch), 0.0, 1.0)


## Gives the real light to the player and to the nearest of the rest.
static func _rank(view: Viewport) -> void:
	var camera: Camera3D = view.get_camera_3d() if view != null else null
	var eye: Vector3 = camera.global_position if camera != null else Vector3.ZERO
	if camera == null:
		for lights: BikeLights in _all:
			if lights.is_player:
				eye = lights.bike.global_position
	var others: Array[BikeLights] = []
	for lights: BikeLights in _all:
		if lights.is_player:
			lights._rank_allows = true
			lights._take_layer() # picks up whatever the rider or the garage added since
		elif lights.visual.is_visible_in_tree():
			others.append(lights)
		else:
			lights._rank_allows = false
	others.sort_custom(func(a: BikeLights, b: BikeLights) -> bool:
		return a.bike.global_position.distance_squared_to(eye) < b.bike.global_position.distance_squared_to(eye))
	for i: int in others.size():
		others[i]._rank_allows = i < REAL_LIGHT_RIVALS
		if others[i].spot != null:
			others[i]._beam(TimeOfDay.is_dark())


func _play_click(on: bool) -> void:
	_click.stream = _tick_sound if on else _tock_sound
	_click.play()


## The snap of a flasher relay, made here: a few milliseconds of ringing that dies at once.
static func _relay_click(pitch: float) -> AudioStreamWAV:
	const RATE: int = 22050
	var data := PackedByteArray()
	data.resize(int(RATE * 0.014) * 2)
	for i: int in data.size() / 2:
		var t: float = float(i) / RATE
		var v: float = (sin(TAU * pitch * t) * 0.7 + sin(TAU * pitch * 2.37 * t) * 0.3) * exp(-t * 520.0)
		data.encode_s16(i * 2, int(v * 26000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
