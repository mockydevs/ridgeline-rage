shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, shadows_disabled;
// Boiling water thrown up: streaks that rise fast, break and fall back, in bursts that come and go.

varying float burst;
varying float own;

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - cell);
	vec4 v = fract(sin(vec4(0.0, 1.0, 57.0, 58.0) + mod(cell.x, 57.0) + mod(cell.y, 91.0) * 57.0) * 43758.5453);
	return mix(mix(v.x, v.y, f.x), mix(v.z, v.w, f.x), f.y);
}

void vertex() {
	own = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
	float t = TIME * 1.7 + own * 40.0;
	burst = 0.55 + 0.25 * sin(t) * sin(t * 0.37 + 1.0) + 0.2 * noise(vec2(t * 3.0, own * 50.0));
	VERTEX.y *= burst;
}

void fragment() {
	float up = 1.0 - UV.y;
	float side = UV.x * 2.0 - 1.0;
	// The jet is narrow at its mouth and opens like a bush at the top.
	float wide = mix(0.16, 0.85, pow(up, 0.8));
	float fast = TIME * 3.2;
	float streaks = noise(vec2(side * 9.0 / wide + own * 20.0, up * 3.5 - fast));
	float drops = noise(vec2(side * 26.0, up * 16.0 - fast * 2.6 + own * 9.0));
	float body = smoothstep(wide, wide * 0.25, abs(side) + (streaks - 0.5) * 0.5 * wide);
	float top = 1.0 - smoothstep(0.55, 1.0, up + (streaks - 0.5) * 0.6);
	ALBEDO = vec3(0.90, 0.94, 0.95);
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
	EMISSION = vec3(0.10, 0.11, 0.115) * body;
	ALPHA = clamp(body * top * mix(1.0, smoothstep(0.35, 0.75, drops), smoothstep(0.1, 0.8, up)), 0.0, 1.0) * 0.9;
}
