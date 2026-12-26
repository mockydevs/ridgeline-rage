class_name TimeOfDay
extends RefCounted
## Day, dusk or night over a map. Day is the map as built (a late afternoon); the others repaint its
## sky, turn its sun into a low one or a moon and close the light down.
##
## Anything that switches lamps on by the hour asks is_dark().

const DAY: StringName = &"day"
const DUSK: StringName = &"dusk"
const NIGHT: StringName = &"night"
const TITLES: Dictionary[StringName, String] = {DAY: "Day", DUSK: "Dusk", NIGHT: "Night"}

static var current: StringName = DAY

const NIGHT_SKY: String = """
shader_type sky;

uniform vec3 moon_toward = vec3(-0.6, 0.55, 0.3);
// The map's own cloud panorama, if it has one. Black, and so no cloud at all, if it has none.
uniform sampler2D cover : source_color, hint_default_black, filter_linear, repeat_enable;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(vec3(0.016, 0.026, 0.05), vec3(0.002, 0.004, 0.014), pow(up, 0.45));
	// Below the horizon the haze carries on and darkens slowly: no line where the land ends.
	col = mix(col, vec3(0.009, 0.012, 0.02), smoothstep(0.0, -0.3, EYEDIR.y));
	// The Milky Way, a faint ragged band.
	float band = exp(-pow(dot(EYEDIR, normalize(vec3(0.5, 0.35, -0.8))) * 4.5, 2.0));
	col += vec3(0.006, 0.007, 0.011) * band * (0.5 + hash(floor(EYEDIR * 60.0)) * 0.7) * up;
	vec4 cloud = texture(cover, SKY_COORDS);
	float thick = cloud.a * dot(cloud.rgb, vec3(0.299, 0.587, 0.114));
	if (!AT_CUBEMAP_PASS && EYEDIR.y > 0.0) {
		// Each star is a ball wholly inside its own cell, so the sky cuts it in a small round dot
		// wherever it looks, fixed to the sky and soft enough not to sparkle as the view turns.
		vec3 p = EYEDIR * 170.0;
		vec3 cell = floor(p);
		float h = hash(cell);
		if (h > 0.975 - band * 0.015) {
			vec3 middle = cell + 0.32 + 0.36 * vec3(hash(cell + 1.0), hash(cell + 2.0), hash(cell + 3.0));
			float dot_ = smoothstep(0.3, 0.08, length(p - middle));
			float bright = 0.05 + 0.75 * pow(hash(cell + 5.0), 5.0);
			// Cloud dims a star but never quite puts it out.
			col += mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.9, 0.75), hash(cell + 4.0)) * bright * dot_
				* smoothstep(0.0, 0.12, EYEDIR.y) * (1.0 - 0.7 * clamp(thick, 0.0, 1.0));
		}
		float moon = acos(clamp(dot(EYEDIR, normalize(moon_toward)), -1.0, 1.0));
		col += vec3(0.8, 0.84, 0.9) * smoothstep(0.0135, 0.0115, moon) * (0.75 + 0.25 * hash(floor(EYEDIR * 420.0)));
		col += vec3(0.02, 0.026, 0.04) * exp(-moon * 16.0);
	}
	// Nearly black cloud, its thin parts catching a little moonlight, more so near the moon.
	float near_moon = exp(-acos(clamp(dot(EYEDIR, normalize(moon_toward)), -1.0, 1.0)) * 2.5);
	float edge = thick * (1.0 - thick);
	col = mix(col, vec3(0.004, 0.006, 0.011), clamp(thick, 0.0, 1.0) * 0.6 * step(0.0, EYEDIR.y))
		+ vec3(0.012, 0.017, 0.03) * edge * (0.5 + 2.0 * near_moon) * smoothstep(-0.02, 0.1, EYEDIR.y);
	COLOR = col;
}
"""


## Whether headlamps are wanted.
static func is_dark() -> bool:
	return current != DAY


static func known(id: StringName) -> bool:
	return TITLES.has(id)


const DAY_META: StringName = &"_tod_day"


## Call once a map is in the tree. Restores saved daylight when switching back from dusk or night.
static func apply(map: Node, id: StringName) -> void:
	current = id if known(id) else DAY
	if map == null:
		return
	if current == DAY:
		if map.has_meta(DAY_META):
			_restore_day(map)
		return
	var world := map.find_child("Sky", false, false) as WorldEnvironment
	var sun := map.find_child("Sun", false, false) as DirectionalLight3D
	if world == null or sun == null:
		return
	var disc := map.find_child("SunDisc", false, false) as DirectionalLight3D
	var env: Environment = world.environment
	if env == null or env.sky == null:
		return
	if not map.has_meta(DAY_META):
		_save_day(map, env, sun, disc)
	if map is CityMap:
		(map as CityMap).light_windows(0.34 if current == DUSK else 0.52)
	if current == DUSK:
		_restore_env_and_sun(map.get_meta(DAY_META), env, sun, disc)
		_dusk(env, sun, disc)
		if map is CityMap:
			_gold(env, sun, disc)
	else:
		_night(env, sun, disc)
		if map is CityMap:
			# A town has its lamps: between them it may be darker than open country.
			env.ambient_light_energy = 0.2
			env.ambient_light_color = Color(0.36, 0.40, 0.56)
			sun.light_energy = 0.14
			_near_shadows(sun)


static func _save_day(map: Node, env: Environment, sun: DirectionalLight3D, disc: DirectionalLight3D) -> void:
	var sky_mat: Material = env.sky.sky_material.duplicate() if env.sky.sky_material != null else null
	var snap: Dictionary = {
		&"sky_mat": sky_mat,
		&"ambient_light_source": env.ambient_light_source,
		&"ambient_light_color": env.ambient_light_color,
		&"ambient_light_energy": env.ambient_light_energy,
		&"fog_light_color": env.fog_light_color,
		&"fog_depth_begin": env.fog_depth_begin,
		&"fog_depth_end": env.fog_depth_end,
		&"fog_density": env.fog_density,
		&"fog_sun_scatter": env.fog_sun_scatter,
		&"sun_basis": sun.basis,
		&"sun_color": sun.light_color,
		&"sun_energy": sun.light_energy,
		&"sun_shadow_mode": sun.directional_shadow_mode,
		&"sun_shadow_dist": sun.directional_shadow_max_distance,
		&"has_disc": disc != null,
	}
	if disc != null:
		snap[&"disc_visible"] = disc.visible
		snap[&"disc_basis"] = disc.basis
		snap[&"disc_color"] = disc.light_color
		snap[&"disc_energy"] = disc.light_energy
	map.set_meta(DAY_META, snap)
	# Work on a copy so authored sky resources stay untouched across reloads.
	if sky_mat != null:
		env.sky.sky_material = sky_mat.duplicate()


static func _restore_env_and_sun(snap: Dictionary, env: Environment, sun: DirectionalLight3D, disc: DirectionalLight3D) -> void:
	var sky_mat: Material = snap.get(&"sky_mat")
	if sky_mat != null:
		env.sky.sky_material = sky_mat.duplicate()
	env.ambient_light_source = snap[&"ambient_light_source"]
	env.ambient_light_color = snap[&"ambient_light_color"]
	env.ambient_light_energy = snap[&"ambient_light_energy"]
	env.fog_light_color = snap[&"fog_light_color"]
	env.fog_depth_begin = snap[&"fog_depth_begin"]
	env.fog_depth_end = snap[&"fog_depth_end"]
	env.fog_density = snap[&"fog_density"]
	env.fog_sun_scatter = snap[&"fog_sun_scatter"]
	sun.basis = snap[&"sun_basis"]
	sun.light_color = snap[&"sun_color"]
	sun.light_energy = snap[&"sun_energy"]
	sun.directional_shadow_mode = snap[&"sun_shadow_mode"]
	sun.directional_shadow_max_distance = snap[&"sun_shadow_dist"]
	if disc != null and bool(snap.get(&"has_disc", false)):
		disc.visible = snap[&"disc_visible"]
		disc.basis = snap[&"disc_basis"]
		disc.light_color = snap[&"disc_color"]
		disc.light_energy = snap[&"disc_energy"]


static func _restore_day(map: Node) -> void:
	if map is CityMap:
		(map as CityMap).light_windows(0.0)
	var world := map.find_child("Sky", false, false) as WorldEnvironment
	var sun := map.find_child("Sun", false, false) as DirectionalLight3D
	if world == null or sun == null or world.environment == null or world.environment.sky == null:
		return
	var disc := map.find_child("SunDisc", false, false) as DirectionalLight3D
	_restore_env_and_sun(map.get_meta(DAY_META), world.environment, sun, disc)


static func _dusk(env: Environment, sun: DirectionalLight3D, disc: DirectionalLight3D) -> void:
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	if sky == null:
		return
	sky.sky_top_color = Color(0.09, 0.13, 0.30)
	sky.sky_horizon_color = Color(0.78, 0.40, 0.24)
	sky.sky_curve = 0.16
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.ground_curve = 0.25
	sky.ground_bottom_color = Color(0.09, 0.07, 0.07)
	sky.sun_angle_max = 3.5
	sky.sun_curve = 0.05
	# Any cloud the map hangs in this sky goes warm and dim with the evening.
	sky.sky_cover_modulate = Color(0.62, 0.34, 0.24)
	env.ambient_light_energy = 0.62
	env.ambient_light_color = Color(0.62, 0.40, 0.27) # what the ground gives back of the low sun
	env.fog_light_color = Color(0.56, 0.31, 0.24)
	env.fog_depth_begin = 250.0
	env.fog_depth_end = 5000.0
	sun.basis = Basis.looking_at(Vector3(0.95, -0.11, -0.3).normalized())
	sun.light_color = Color(1.0, 0.48, 0.22)
	sun.light_energy = 0.75
	if disc != null:
		disc.basis = sun.basis
		disc.light_color = Color(1.0, 0.42, 0.15)
		disc.light_energy = 3.0


## The last hour of sun in a town: gold rather than red, with haze that glows towards it.
static func _gold(env: Environment, sun: DirectionalLight3D, disc: DirectionalLight3D) -> void:
	var sky := env.sky.sky_material as ProceduralSkyMaterial
	if sky == null:
		return
	sky.sky_top_color = Color(0.17, 0.25, 0.44)
	sky.sky_horizon_color = Color(0.95, 0.60, 0.33)
	sky.ground_horizon_color = sky.sky_horizon_color
	sky.sun_angle_max = 24.0
	sky.sun_curve = 0.12
	sky.sky_cover_modulate = Color(0.80, 0.52, 0.36)
	env.ambient_light_energy = 0.8
	env.fog_light_color = Color(0.86, 0.55, 0.33)
	env.fog_sun_scatter = 0.35
	env.fog_depth_begin = 40.0
	env.fog_depth_end = 2600.0
	sun.light_color = Color(1.0, 0.68, 0.38)
	sun.light_energy = 1.7
	if disc != null:
		disc.light_color = Color(1.0, 0.72, 0.40)
	# So low a sun throws the shadow of the whole town through every split; the haze hides the far ones.
	_near_shadows(sun)


## Half the drawing for shadows; for hours when those far off are not seen.
static func _near_shadows(sun: DirectionalLight3D) -> void:
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 120.0


static func _night(env: Environment, sun: DirectionalLight3D, disc: DirectionalLight3D) -> void:
	var moon_toward := Vector3(-0.62, 0.55, 0.36).normalized()
	var shader := Shader.new()
	shader.code = NIGHT_SKY
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter(&"moon_toward", moon_toward)
	var day := env.sky.sky_material as ProceduralSkyMaterial
	if day != null and day.sky_cover != null:
		material.set_shader_parameter(&"cover", day.sky_cover)
	env.sky.sky_material = material
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.40, 0.66)
	env.ambient_light_energy = 0.34
	# The colour of the sky at the horizon, so far land fades into it.
	env.fog_light_color = Color(0.016, 0.026, 0.05)
	env.fog_depth_begin = 80.0
	env.fog_depth_end = 2200.0
	env.fog_density = 1.0
	env.fog_sun_scatter = 0.0
	sun.basis = Basis.looking_at(-moon_toward)
	sun.light_color = Color(0.55, 0.68, 1.0)
	sun.light_energy = 0.24
	if disc != null:
		disc.visible = false
