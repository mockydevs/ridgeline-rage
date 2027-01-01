shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_opaque;
// Falling water: white strands that run down faster the further they have fallen, and tear into mist.
// UV: metres across and down. COLOR: red how far down it is, green the sheet, 0 behind and 1 in front,
// blue how near the edge.

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	// A drop that has fallen so far has fallen for so long: lines of equal noise stretch as the water speeds up.
	float since = sqrt(max(UV.y, 0.0) * 0.204) * 3.0 - TIME * 3.0 + COLOR.g * 17.0;
	float strand = noise(vec2(UV.x * 1.7 + COLOR.g * 9.0, since * 0.5)) * 0.55 + noise(vec2(UV.x * 5.0, since * 1.6)) * 0.45;
	float clot = noise(vec2(UV.x * 0.6 + 3.0, since * 1.1));
	float torn = mix(0.12, 0.5, COLOR.r) + 0.14 * COLOR.g + 0.4 * smoothstep(0.55, 1.05, COLOR.b);
	float body = smoothstep(torn - 0.16, torn + 0.2, strand * 0.75 + clot * 0.35);
	ALBEDO = mix(vec3(0.66, 0.73, 0.75), vec3(0.93, 0.95, 0.96), body * (0.6 + 0.4 * strand));
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	BACKLIGHT = vec3(0.25);
	ALPHA = body * mix(0.95, 0.75, COLOR.g);
}
