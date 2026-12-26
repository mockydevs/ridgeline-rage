shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Papyrus: UV.y is the height in the clump, 0 at the water and 1 at the top.

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = sin(TIME * 0.9 + at.x * 0.11 + at.z * 0.07) + 0.4 * sin(TIME * 2.3 + at.x * 0.7 + VERTEX.x * 3.0);
	VERTEX.xz += vec2(0.07, 0.045) * gust * UV.y * UV.y;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = COLOR.rgb * 0.5;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
