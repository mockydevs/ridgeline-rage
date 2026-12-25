// The clear covers over the headlamps.
shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, shadows_disabled;

instance uniform vec4 lamps = vec4(0.0);

void fragment() {
	float glow = clamp(lamps.x, 0.0, 2.0);
	ALBEDO = vec3(0.75, 0.82, 0.88);
	ALPHA = 0.14 + 0.16 * glow;
	METALLIC = 0.3;
	ROUGHNESS = 0.03;
	SPECULAR = 0.8;
	EMISSION = vec3(1.0, 0.92, 0.76) * glow * 0.6;
}
