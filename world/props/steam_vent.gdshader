shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Steam out of the ground: soft billows that rise, widen, lean with the wind and thin out.
varying flat float apart;

float at(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float soft(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(at(i), at(i + vec2(1, 0)), f.x), mix(at(i + vec2(0, 1)), at(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	// Turned to the viewer round the upright axis only; the size is in the scale.
	vec3 here = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 to = CAMERA_POSITION_WORLD - here;
	to = normalize(vec3(to.x, 0.0, to.z) + vec3(0.0, 0.0, 1e-4));
	mat4 turned = mat4(vec4(cross(vec3(0, 1, 0), to) * size, 0.0), vec4(0, size, 0, 0), vec4(to * size, 0.0), vec4(here, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * turned;
	apart = fract(dot(here, vec3(0.17, 0.0, 0.23))) * 40.0;
}

void fragment() {
	float up = 1.0 - UV.y;
	float wide = mix(0.035, 0.3, pow(up, 0.8));
	// The column wavers more the higher it gets, and all of it leans the way the wind blows.
	float sway = (soft(vec2(up * 2.2 - TIME * 0.16, apart)) - 0.5) * 0.42 * up + (soft(vec2(TIME * 0.05, apart + 3.0)) - 0.5) * 0.3 * up * up;
	float across = (UV.x - 0.5 - sway) / wide;
	vec2 p = vec2(across * 1.1, up * 6.0);
	float billow = soft(p + vec2(apart, -TIME * 0.6)) * 0.5 + soft(p * 2.1 + vec2(apart + 9.0, -TIME * 0.9)) * 0.32
			+ soft(p * 4.7 + vec2(apart + 21.0, -TIME * 1.2)) * 0.18;
	// Close and white at the mouth, torn to wisps higher up.
	float torn = mix(0.05, 0.5, smoothstep(0.0, 0.85, up));
	float shape = exp(-across * across * 1.8) * smoothstep(0.0, 0.03, up) * pow(1.0 - up, 1.5)
			* smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	ALBEDO = vec3(0.92);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALPHA = smoothstep(torn, torn + 0.45, billow) * shape * 0.85;
}
