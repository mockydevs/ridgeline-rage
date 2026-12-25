shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.32, 0.31, 0.30, 1.0);
uniform vec4 dust_color : source_color = vec4(0.51, 0.35, 0.24, 1.0);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.84;
uniform float roughness_variation : hint_range(0.0, 0.4) = 0.14;
uniform float noise_scale : hint_range(0.02, 4.0) = 0.35;
uniform float dust : hint_range(0.0, 1.0) = 0.22;
uniform float rain : hint_range(0.0, 1.0) = 0.0;
uniform float metal_amount : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_norm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 uv_w = world_pos.xz * noise_scale;
	float n_broad = value_noise(uv_w * 0.42);
	float n_fine = value_noise(uv_w * 2.15 + 17.3);
	float wear = n_broad * 0.65 + n_fine * 0.35;

	float up = clamp(world_norm.y, 0.0, 1.0);
	float dust_mask = clamp(dust * (0.45 + 0.55 * n_broad) * (0.35 + 0.65 * up), 0.0, 0.85);
	vec3 col = mix(base_color.rgb * (0.88 + 0.22 * wear), dust_color.rgb, dust_mask);

	// Wet rain darkening + puddle sheen variation on upward-facing surfaces.
	float puddle = smoothstep(0.54, 0.78, n_broad) * up * rain;
	float wet_dark = mix(1.0, 0.56, rain * (0.45 + 0.55 * up));
	ALBEDO = col * wet_dark;

	float rough = clamp(base_roughness + (n_fine - 0.5) * 2.0 * roughness_variation, 0.08, 1.0);
	rough = mix(rough, max(0.10, rough * 0.35), puddle);
	rough = mix(rough, rough * 0.68, rain * 0.6);
	ROUGHNESS = rough;
	METALLIC = metal_amount;
	SPECULAR = mix(0.45, 0.72, max(rain * 0.6, puddle));
}
