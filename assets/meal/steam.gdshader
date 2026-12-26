shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Steam over hot food: two layers of soft noise that rise, thin out and drift aside.
instance uniform float much = 1.0;
varying float apart;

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
	// Turned to the viewer round the upright axis only.
	vec3 here = MODEL_MATRIX[3].xyz;
	vec3 to = CAMERA_POSITION_WORLD - here;
	to = normalize(vec3(to.x, 0.0, to.z) + vec3(0.0, 0.0, 1e-4));
	mat4 turned = mat4(vec4(cross(vec3(0, 1, 0), to), 0.0), vec4(0, 1, 0, 0), vec4(to, 0.0), vec4(here, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * turned;
	apart = fract(dot(here, vec3(1.7, 0.0, 2.3))) * 40.0;
}

void fragment() {
	float up = 1.0 - UV.y;
	vec2 p = vec2((UV.x - 0.5) * 3.2, up * 2.4);
	p.x += (soft(vec2(up * 2.0 - TIME * 0.35, apart)) - 0.5) * 1.5 * up;
	float wisps = soft(p * vec2(2.2, 1.3) + vec2(apart, -TIME * 0.75)) * 0.6 + soft(p * vec2(5.0, 2.4) + vec2(apart + 9.0, -TIME * 1.25)) * 0.4;
	float shape = smoothstep(0.5, 0.12, abs(UV.x - 0.5)) * smoothstep(0.0, 0.16, up) * pow(1.0 - up, 1.3);
	ALBEDO = vec3(0.86);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
	ALPHA = smoothstep(0.44, 0.86, wisps) * shape * 0.42 * much;
}
