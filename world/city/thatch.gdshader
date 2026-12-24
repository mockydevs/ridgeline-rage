shader_type spatial;
render_mode cull_disabled;
// A roof of grass, laid in rings. UV: round the hut in metres, and metres up the slope from the eave.

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float near = clamp(1.0 - fwidth(UV.x) / 0.05, 0.0, 1.0);
	float ring = fract((UV.y + 0.06 * noise(UV * vec2(5.0, 1.0))) / 0.45);
	float straw = mix(0.5, noise(vec2(UV.x * 60.0, UV.y * 2.5)), near);
	vec3 colour = mix(vec3(0.34, 0.27, 0.18), vec3(0.66, 0.56, 0.38), straw * 0.7 + 0.3 * noise(UV * 0.9));
	colour *= 0.72 + 0.28 * smoothstep(0.0, 0.25, ring);
	ALBEDO = colour * colour * (colour * 0.305306 + 0.682171) + colour * 0.012522;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
