shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform float strength : hint_range(0.0, 1.0) = 0.48;
uniform float softness : hint_range(0.05, 0.5) = 0.28;
uniform float fade_end : hint_range(20.0, 400.0) = 140.0;

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	// Soft rounded-box falloff so stalls, cars, and poles sit naturally on ground.
	float d = max(p.x, p.y);
	float edge = 1.0 - smoothstep(1.0 - softness * 2.0, 1.0, d);
	float radial = 1.0 - smoothstep(0.35, 1.05, length(p));
	float mask = clamp(mix(radial, edge, 0.55), 0.0, 1.0);
	float away = distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz);
	float dist_fade = 1.0 - smoothstep(fade_end * 0.65, fade_end, away);
	float darken = mix(1.0, 1.0 - strength, mask * dist_fade);
	ALBEDO = vec3(darken);
}
