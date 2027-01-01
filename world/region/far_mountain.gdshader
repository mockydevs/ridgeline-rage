shader_type spatial;
// A great mountain far beyond the land that is drawn: lit by the sun, its foot lost in the haze, its snow above it.
render_mode unshaded, fog_disabled, cull_back, shadows_disabled, ambient_light_disabled;

uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform sampler2D relief : filter_linear, repeat_disable; // m above the sea
uniform vec3 haze : source_color = vec3(0.7);
uniform vec3 sun_way = vec3(0.6, -0.6, -0.5); // where the light goes
uniform vec3 sun_colour = vec3(1.0);
uniform vec2 clear_air = vec2(1100.0, 4000.0); // m above the sea: nothing to be seen of it, and seen best
uniform vec2 thickest = vec2(0.99, 0.42); // how much haze lies before it there

varying flat vec2 corner; // of the triangle, as high.xz
varying vec3 high; // east, height above the sea and south of its summit

void vertex() {
	high = vec3(UV.x, UV2.x, UV.y);
	corner = UV;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = POSITION.w * 8e-7 + 0.009; // behind all that is drawn, however far, and its own slopes one before the other
}

vec3 upright(vec2 spot) {
	const float SIDE = 68100.0; // m across the relief, CELL * ACROSS of far_mountain.gd
	vec2 at = (spot + SIDE * 0.5) / SIDE;
	float one = 1.0 / 681.0;
	float west = textureLod(relief, at - vec2(one, 0.0), 0.0).r;
	float east = textureLod(relief, at + vec2(one, 0.0), 0.0).r;
	float north = textureLod(relief, at - vec2(0.0, one), 0.0).r;
	float south = textureLod(relief, at + vec2(0.0, one), 0.0).r;
	return normalize(vec3(west - east, 200.0, north - south));
}

void fragment() {
	// At the edge of a slope seen edge-on the card reaches kilometres past the triangle: no further than its surroundings.
	vec2 at = clamp(high.xz, corner - 900.0, corner + 900.0);
	vec3 up = upright(at);
	float tall = textureLod(relief, at / 68100.0 + 0.5, 0.0).r;
	float broad = textureLod(noise_texture, at / 9000.0, 1.0).r - 0.5;
	float fine = textureLod(noise_texture, at / 2300.0, 1.0).r - 0.5;
	float round_it = atan(at.y, at.x);
	float streaks = textureLod(noise_texture, vec2(round_it * 2.5, length(at) / 16000.0), 1.0).r - 0.5;
	float h = tall + 500.0 * broad + 260.0 * fine;
	vec3 colour = mix(vec3(0.20, 0.19, 0.10), vec3(0.035, 0.06, 0.03), smoothstep(1700.0, 2100.0, h)); // plains, forest
	colour = mix(colour, vec3(0.13, 0.13, 0.075), smoothstep(2800.0, 3200.0, h)); // moorland
	colour = mix(colour, vec3(0.19, 0.155, 0.13) * (1.0 + 0.9 * streaks), smoothstep(3900.0, 4400.0, h)); // bare stone
	float steep = 1.0 - up.y;
	float snow = smoothstep(4850.0, 5350.0, tall + 1500.0 * streaks + 500.0 * fine) * smoothstep(0.55, 0.3, steep);
	colour = mix(colour, vec3(0.86, 0.9, 0.96), snow);
	float lit = max(dot(up, -normalize(sun_way)), 0.0);
	colour *= sun_colour * lit * 1.25 + vec3(0.30, 0.38, 0.52);
	float air = mix(thickest.x, thickest.y, smoothstep(clear_air.x, clear_air.y, tall));
	ALBEDO = mix(colour, haze, air);
}
