shader_type spatial;
// Old plaster over coral stone. UV: metres along the wall, metres below its top. COLOR: the plaster's own colour.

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
	float wide = max(fwidth(UV.x), fwidth(UV.y));
	float fine = clamp(1.0 - wide * 3.0, 0.0, 1.0);
	float broad = noise(UV * 0.16) * 0.6 + noise(UV * 0.45 + 7.0) * 0.4;
	float rough = noise(UV * 1.7 + 3.0) * 0.6 + noise(UV * 4.3) * 0.4;
	float grain = mix(0.5, noise(UV * 13.0) * 0.6 + noise(UV * 31.0) * 0.4, fine);
	vec3 plaster = COLOR.rgb * (0.80 + 0.36 * broad) * (0.92 + 0.16 * grain);
	plaster = mix(plaster, plaster * vec3(1.10, 0.93, 0.86), smoothstep(0.45, 0.75, noise(UV * 0.31 + 19.0)));
	// Where the plaster has come off, the coral stone shows.
	float bare = smoothstep(0.60, 0.68, broad * 0.62 + rough * 0.38 + 0.05 * grain);
	vec3 coral = vec3(0.235, 0.205, 0.165) * (0.62 + 0.9 * grain) * (0.8 + 0.4 * rough);
	vec3 seen = mix(plaster, coral, bare * 0.85);
	// Rain has washed black down from the top, further in some places than in others.
	float runs = noise(vec2(UV.x * 0.9, UV.y * 0.10)) * 0.55 + noise(vec2(UV.x * 3.1, UV.y * 0.16)) * 0.45;
	float black = 1.0 - smoothstep(0.2, 0.9 + 4.2 * runs * runs, UV.y);
	seen = mix(seen, vec3(0.050, 0.044, 0.038) * (0.7 + 0.8 * grain), black * 0.86);
	ALBEDO = seen;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
