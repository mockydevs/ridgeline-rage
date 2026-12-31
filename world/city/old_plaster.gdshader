shader_type spatial;
// Painted plaster by the sea: COLOR is its paint, worn and stained by rain. Wood and stone trim wear the same way.

varying vec3 place;
varying vec3 out_of;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_of = mat3(MODEL_MATRIX) * NORMAL;
}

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
	vec3 n = normalize(out_of);
	bool level = abs(n.y) > 0.3;
	vec2 at = level ? place.xz : vec2(dot(place.xz, normalize(vec2(-n.z, n.x))), place.y);
	float wide = max(fwidth(at.x), fwidth(at.y));
	float broad = noise(at * 0.35) * 0.6 + noise(at * 1.1 + 5.0) * 0.4;
	float grain = mix(0.5, noise(at * 17.0), clamp(1.0 - wide * 6.0, 0.0, 1.0));
	vec3 seen = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * (0.80 + 0.28 * broad) * (0.94 + 0.12 * grain);
	if (level) {
		// Rust runs across sheets, dust lies on flat roofs.
		seen *= 0.82 + 0.36 * noise(at * vec2(0.8, 0.8) + 11.0);
	} else {
		float runs = noise(vec2(at.x * 1.7, at.y * 0.22)) * 0.6 + noise(vec2(at.x * 5.0, at.y * 0.35)) * 0.4;
		seen = mix(seen, seen * vec3(0.46, 0.42, 0.38), smoothstep(0.56, 0.86, runs) * 0.75);
	}
	ALBEDO = seen;
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
