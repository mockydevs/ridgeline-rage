shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// A river, brown with the soil of the hills: smooth ripples that run down it, and broken white water where it falls.
// UV: metres from its middle and along it. COLOR: red how steep it is, green how deep, alpha where it dries up.

uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 shallows : source_color = vec3(0.40, 0.31, 0.19);
uniform vec3 deeps : source_color = vec3(0.15, 0.15, 0.095);

void fragment() {
	float away = length(VERTEX);
	float speed = mix(0.4, 1.6, COLOR.r);
	vec3 a = texture(ripples, vec2(UV.x / 4.0, (UV.y - TIME * speed) / 9.0)).xyz * 2.0 - 1.0;
	vec3 b = texture(ripples, vec2(UV.x / 9.0 + 0.3, (UV.y - TIME * speed * 0.6) / 21.0)).xyz * 2.0 - 1.0;
	vec2 slant = (a.xy + b.xy) * mix(0.22 + 0.6 * COLOR.r, 0.06, smoothstep(10.0, 160.0, away));
	NORMAL_MAP = normalize(vec3(slant, 1.0)) * 0.5 + 0.5;
	float deep = smoothstep(0.0, 1.0, COLOR.g);
	ALBEDO = mix(shallows, deeps, deep);
	float foam = smoothstep(0.35, 0.8, COLOR.r * 0.8 + 0.9 * a.x + 0.5 * b.y) * smoothstep(0.15, 0.5, COLOR.r);
	ALBEDO = mix(ALBEDO, vec3(0.74, 0.72, 0.66), foam * 0.8);
	ROUGHNESS = mix(mix(0.05, 0.2, smoothstep(50.0, 700.0, away)), 0.7, foam);
	SPECULAR = 0.5;
	// At the edge one sees the bed through it.
	ALPHA = smoothstep(0.0, 1.0, COLOR.a) * max(mix(0.25, 0.97, smoothstep(0.0, 0.55, COLOR.g)), foam);
}
