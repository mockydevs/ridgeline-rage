shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, shadows_disabled;
// Hot oil in a round pan with fish in it: amber, clear where it is shallow, alive with bubbles at the fish.
uniform vec4 fish[3]; // x and z, turn, size
uniform float wide = 0.28;
varying vec2 here;

vec2 two(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// Bubbles on a grid of cells: xy the slope of a dome, z whether there is one, w its bright rim.
vec4 bubbles(vec2 p, float size, float speed, float crowd) {
	vec2 cell = floor(p / size), in_it = fract(p / size) - 0.5;
	float beat = TIME * speed + two(cell + 7.0).x;
	vec2 luck = two(cell + floor(beat) * 3.0);
	float life = fract(beat);
	float r = 0.40 * sqrt(life) * (0.45 + 0.55 * luck.x);
	vec2 off = in_it - (luck - 0.5) * 0.3;
	float d = length(off) / r;
	float there = step(luck.y, crowd) * smoothstep(1.0, 0.86, d) * step(life, 0.94);
	return vec4(off / r * there, there, there * smoothstep(0.55, 0.92, d));
}

void vertex() {
	here = VERTEX.xz;
}

void fragment() {
	float r = length(here);
	if (r > wide) discard;
	float near = 1.0;
	for (int n = 0; n < 3; n++) {
		vec2 p = here - fish[n].xy;
		float c = cos(fish[n].z), s = sin(fish[n].z);
		p = vec2(c * p.x - s * p.y, s * p.x + c * p.y) / fish[n].w;
		near = min(near, max(length(p / vec2(0.122, 0.052)) - 1.0, 0.0));
	}
	float boils = exp(-near * 3.2);
	vec4 big = bubbles(here, 0.0135, 1.7, boils * 0.85);
	vec4 small = bubbles(here + 0.31, 0.0062, 2.6, boils * 1.1 + 0.03);
	vec4 b = big.z > 0.5 ? big : small;
	vec2 wave = vec2(sin(here.x * 95.0 + TIME * 2.3 + 2.0 * sin(here.y * 41.0 - TIME)), cos(here.y * 88.0 - TIME * 2.0 + 2.0 * sin(here.x * 47.0 + TIME * 1.3))) * (0.022 + 0.05 * boils);
	vec3 n = normalize(vec3(wave.x + b.x * 0.9, 1.0, wave.y + b.y * 0.9));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	float deep = smoothstep(wide, wide * 0.74, r);
	vec3 amber = mix(vec3(0.50, 0.21, 0.018), vec3(0.23, 0.075, 0.006), deep);
	ALBEDO = mix(amber, vec3(0.74, 0.48, 0.17), b.w * 0.70 + b.z * 0.12);
	ALPHA = clamp(mix(0.12, 0.60, deep) + b.w * 0.30, 0.0, 0.92);
	ROUGHNESS = 0.06;
	SPECULAR = 0.55;
}
