shader_type spatial;
// A great mountain far beyond the land that is drawn: lit by the sun, its foot lost in the haze, its snow above it.
render_mode unshaded, fog_disabled, cull_back, shadows_disabled, ambient_light_disabled;

uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 haze : source_color = vec3(0.7);
uniform vec3 sun_way = vec3(0.6, -0.6, -0.5); // where the light goes
uniform vec3 sun_colour = vec3(1.0);
uniform vec2 clear_air = vec2(1400.0, 5200.0); // m above the sea: nothing to be seen of it, and seen best
uniform vec2 thickest = vec2(0.99, 0.42); // how much haze lies before it there

varying vec3 high; // east, height above the sea and south of its summit
varying vec3 up;

void vertex() {
	high = vec3(UV.x, UV2.x, UV.y);
	up = NORMAL;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = POSITION.w * (1e-6); // behind all that is drawn, however far away it is
}

void fragment() {
	float broad = texture(noise_texture, high.xz / 9000.0).r - 0.5;
	float fine = texture(noise_texture, high.xz / 2300.0).r - 0.5;
	float round_it = atan(high.z, high.x);
	float streaks = texture(noise_texture, vec2(round_it * 2.5, length(high.xz) / 16000.0)).r - 0.5;
	float h = high.y + 500.0 * broad + 260.0 * fine;
	vec3 colour = mix(vec3(0.20, 0.19, 0.10), vec3(0.035, 0.06, 0.03), smoothstep(1700.0, 2100.0, h)); // plains, forest
	colour = mix(colour, vec3(0.13, 0.13, 0.075), smoothstep(2800.0, 3200.0, h)); // moorland
	colour = mix(colour, vec3(0.19, 0.155, 0.13) * (1.0 + 0.9 * streaks), smoothstep(3900.0, 4400.0, h)); // bare stone
	float steep = 1.0 - normalize(up).y;
	float snow = smoothstep(5050.0, 5500.0, high.y + 1500.0 * streaks + 500.0 * fine) * smoothstep(0.55, 0.3, steep);
	colour = mix(colour, vec3(0.86, 0.9, 0.96), snow);
	float lit = max(dot(normalize(up), -normalize(sun_way)), 0.0);
	colour *= sun_colour * lit * 1.25 + vec3(0.30, 0.38, 0.52);
	float air = mix(thickest.x, thickest.y, smoothstep(clear_air.x, clear_air.y, high.y));
	ALBEDO = mix(colour, haze, air);
}
