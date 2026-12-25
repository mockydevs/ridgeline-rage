class_name RideWeather
extends Node3D
## The weather over one map: WeatherCycle decides it, and this shows it. Cloud dims the sun, mist closes the
## distance in, and a shower falls round the camera and is heard. Add it once the map and its time of day
## stand; on leaving it puts the light back as it was.

const DROPS: int = 5200
const BOX: Vector3 = Vector3(15.0, 0.5, 15.0) ## m, half the cloud the drops start from
const ABOVE: float = 8.0
const FALL: float = 13.0 ## m/s
const LEAST_RAIN: float = 0.12 ## less than this is only damp air
const CLEAR_CLOUD: float = 0.12
const SUN_LOST: float = 0.88 ## of the sun behind full cloud
const SKY_LOST: float = 0.45
const OF_AIR: Array[StringName] = [&"fog_enabled", &"fog_density", &"fog_sky_affect", &"fog_light_color", &"fog_light_energy",
	&"fog_depth_begin", &"fog_depth_end", &"background_energy_multiplier", &"ambient_light_energy"]
const MIST_BEGIN: float = 25.0 ## m, for maps whose haze goes by distance
const MIST_END: float = 2600.0
const MIST_FOG: float = 0.0045 ## fog density in full mist

var cycle: WeatherCycle

var indoors: bool = false: ## under a roof nothing falls, and it drums above
	set(value):
		indoors = value
		cycle.under_roof = float(value)

var _air: Environment
var _sun: DirectionalLight3D
var _was: Dictionary = {} ## of the air, without weather
var _sun_was: float = 0.0
var _rain: GPUParticles3D
var _look: StandardMaterial3D
var _eye_was: Vector3 = Vector3.INF
var _shown: Vector3 = Vector3.INF


## region: one of WeatherCycle.PROFILES. number: the luck of it.
func _init(map: Node, region: StringName, number: int = 1) -> void:
	name = "Weather"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cycle = WeatherCycle.new(region, number)
	add_child(cycle)
	cycle.weather_audio = WeatherAudio.new()
	add_child(cycle.weather_audio)
	var worlds: Array[Node] = map.find_children("*", "WorldEnvironment", true, false)
	if not worlds.is_empty():
		_air = (worlds[0] as WorldEnvironment).environment
	for light: DirectionalLight3D in map.find_children("*", "DirectionalLight3D", true, false):
		if _sun == null or light.light_energy > _sun.light_energy:
			_sun = light


func _enter_tree() -> void:
	take_up()


func _exit_tree() -> void:
	SurfaceWeather.set_rain(0.0)
	let_go()


## Learns the light as it is without weather. Before anything else changes that light, let_go(), and
## afterwards take_up() again.
func take_up() -> void:
	_was.clear()
	if _air != null:
		for what: StringName in OF_AIR:
			_was[what] = _air.get(what)
	if _sun != null:
		_sun_was = _sun.light_energy
	_shown = Vector3.INF


func let_go() -> void:
	for what: StringName in _was:
		_air.set(what, _was[what])
	if _sun != null:
		_sun.light_energy = _sun_was


func _process(delta: float) -> void:
	var now := Vector3(cycle.cloud, cycle.mist, cycle.rain)
	# A change nobody could see is not worth touching the light for.
	if now.distance_to(_shown) > 0.004:
		_shown = now
		_paint()
	_follow(delta)


func _paint() -> void:
	var cloud: float = clampf((cycle.cloud - CLEAR_CLOUD) / (1.0 - CLEAR_CLOUD), 0.0, 1.0)
	var mist: float = clampf(cycle.mist - 0.04, 0.0, 1.0)
	if _sun != null:
		_sun.light_energy = _sun_was * (1.0 - SUN_LOST * cloud)
	if _air == null:
		return
	var dim: float = 1.0 - SKY_LOST * cloud
	_air.background_energy_multiplier = float(_was[&"background_energy_multiplier"]) * dim
	_air.ambient_light_energy = float(_was[&"ambient_light_energy"]) * (1.0 - 0.2 * cloud)
	var fogged: bool = _was[&"fog_enabled"]
	_air.fog_enabled = fogged or mist > 0.01
	# Grey cloud is drawn as fog over the whole sky.
	var grey: float = maxf(smoothstep(0.35, 0.95, cloud) * 0.9, mist * 0.6)
	_air.fog_sky_affect = lerpf(float(_was[&"fog_sky_affect"]) if fogged else 0.0, 1.0, grey)
	var own: Color = _was[&"fog_light_color"]
	var level: float = own.get_luminance()
	_air.fog_light_color = own.lerp(Color(level, level * 1.01, level * 1.03), maxf(cloud, mist))
	_air.fog_light_energy = float(_was[&"fog_light_energy"]) * dim
	if _air.fog_mode == Environment.FOG_MODE_DEPTH:
		var near: float = pow(mist, 0.5)
		_air.fog_depth_begin = float(_was[&"fog_depth_begin"]) * pow(MIST_BEGIN / float(_was[&"fog_depth_begin"]), near)
		_air.fog_depth_end = float(_was[&"fog_depth_end"]) * pow(MIST_END / float(_was[&"fog_depth_end"]), near)
	else:
		_air.fog_density = (float(_was[&"fog_density"]) if fogged else 0.0) + MIST_FOG * mist


## The shower goes with the eye, and starts ahead of one that moves fast.
func _follow(delta: float) -> void:
	var falling: bool = cycle.rain > LEAST_RAIN and not indoors
	if _rain == null:
		if not falling:
			return
		_make_rain()
	_rain.emitting = falling
	var eye: Camera3D = get_viewport().get_camera_3d()
	if eye == null or not falling:
		_eye_was = Vector3.INF
		return
	var at: Vector3 = eye.global_position
	var speed := Vector3.ZERO
	if _eye_was != Vector3.INF and delta > 0.0:
		speed = ((at - _eye_was) / delta).limit_length(60.0)
	_eye_was = at
	_rain.global_position = at + Vector3.UP * ABOVE + speed.slide(Vector3.UP) * 0.55
	_rain.amount_ratio = clampf(cycle.rain, 0.0, 1.0)
	_look.albedo_color.a = 0.30 if not TimeOfDay.is_dark() else 0.09


func _make_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = DROPS
	_rain.lifetime = 1.0
	_rain.preprocess = 0.5
	_rain.local_coords = false
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_rain.visibility_aabb = AABB(Vector3(-40.0, -30.0, -40.0), Vector3(80.0, 40.0, 80.0))
	var way := ParticleProcessMaterial.new()
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = BOX
	way.direction = Vector3(0.08, -1.0, 0.03)
	way.spread = 1.5
	way.initial_velocity_min = FALL * 0.85
	way.initial_velocity_max = FALL * 1.15
	way.gravity = Vector3.ZERO
	_rain.process_material = way
	var drop := QuadMesh.new()
	drop.size = Vector2(0.011, 0.42)
	_look = StandardMaterial3D.new()
	_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_look.albedo_color = Color(0.80, 0.85, 0.90, 0.30)
	_look.disable_receive_shadows = true
	# No streak right before the eye.
	_look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_look.distance_fade_min_distance = 1.2
	_look.distance_fade_max_distance = 3.5
	drop.material = _look
	_rain.draw_pass_1 = drop
	add_child(_rain)
