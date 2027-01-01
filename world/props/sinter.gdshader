shader_type spatial;
// The crust that a hot spring lays down: white and wet at the mouth, stained ochre and green where the water runs off,
// cracked and grainy, breaking up into the soil at its edge (COLOR.a: how whole it is).
uniform sampler2D grain : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 at;

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - cell);
	vec4 v = fract(sin(vec4(0.0, 1.0, 57.0, 58.0) + mod(cell.x, 57.0) + mod(cell.y, 91.0) * 57.0) * 43758.5453);
	return mix(mix(v.x, v.y, f.x), mix(v.z, v.w, f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fine = texture(grain, at.xz * 0.9).g;
	float rough = texture(grain, at.xz * 0.23).g;
	float broad = noise(at.xz * 0.7) * 0.6 + noise(at.xz * 2.3) * 0.4;
	if (COLOR.a + (broad - 0.5) * 0.7 + (fine - 0.4) * 0.5 < 0.5) {
		discard;
	}
	vec3 crust = COLOR.rgb * (0.42 + 0.75 * fine) * mix(0.72, 1.05, rough);
	float stain = smoothstep(0.45, 0.75, broad) * (1.0 - smoothstep(0.75, 0.95, COLOR.b));
	crust = mix(crust, vec3(0.42, 0.24, 0.09) * (0.5 + fine), stain * 0.55);
	// Cracks where it has dried.
	float crack = smoothstep(0.05, 0.0, abs(noise(at.xz * 1.9 + 20.0) - 0.5)) * 0.16;
	ALBEDO = crust * (1.0 - crack);
	ROUGHNESS = mix(0.35, 0.92, smoothstep(0.9, 0.6, COLOR.b) * 0.6 + 0.4 * fine);
	SPECULAR = 0.3;
}
