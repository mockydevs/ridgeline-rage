shader_type spatial;
// The concrete of a pier: cast in fields with joints between them, each a little different, with stains,
// worn edges and the wet that boats bring up.

uniform vec2 along = vec2(1.0, 0.0);
uniform vec3 colour : source_color = vec3(0.45, 0.43, 0.39);
varying vec3 at;
varying vec3 up;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float clouds(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 7.3) * 0.3 + noise(p * 4.3 + 3.1) * 0.2;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}

void fragment() {
	vec2 p = up.y > 0.5 ? vec2(dot(at.xz, along), dot(at.xz, vec2(-along.y, along.x))) : vec2(at.x + at.z, at.y * 1.7);
	float wide = max(fwidth(p.x), fwidth(p.y));
	vec2 field = p / vec2(5.0, 3.6);
	vec2 edge = (0.5 - abs(fract(field) - 0.5)) * vec2(5.0, 3.6);
	float gap = min(edge.x, edge.y);
	float joint = 1.0 - smoothstep(0.010, 0.022 + wide, gap);
	joint *= clamp(0.05 / max(wide, 0.001), 0.0, 1.0);
	float tone = 0.90 + 0.16 * hash(floor(field));
	float big = clouds(p * 0.35);
	float fine = noise(p * 38.0) * (1.0 - smoothstep(0.01, 0.05, wide));
	float grit = noise(p * 9.0);
	vec3 c = colour * tone * (0.82 + 0.34 * big) * (0.95 + 0.06 * grit + 0.07 * (fine - 0.5));
	// Oil and fish water, darker, in patches.
	float stain = smoothstep(0.60, 0.78, clouds(p * 0.9 + 31.0));
	c = mix(c, c * vec3(0.62, 0.60, 0.56), stain * 0.75);
	// Dust that has blown into the joints.
	c = mix(c, vec3(0.47, 0.39, 0.29), (1.0 - smoothstep(0.0, 0.35, gap)) * 0.22 * big);
	c = mix(c, c * 0.38, joint);
	if (up.y < 0.5) {
		c = mix(vec3(0.10, 0.12, 0.08), c, smoothstep(0.05, 0.55, at.y + big * 0.3)); // weed at the water
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.94, 0.62, stain);
	SPECULAR = 0.35;
}
