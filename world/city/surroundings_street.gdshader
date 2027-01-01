shader_type spatial;
render_mode cull_disabled;
// Streets seen from afar. They lie on ground that is drawn more coarsely, so each is moved a little towards the eye.

void vertex() {
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float away = length(seen);
	seen *= 1.0 - min(0.5, (1.2 + away * 0.012) / max(away, 1.0));
	POSITION = PROJECTION_MATRIX * vec4(seen, 1.0);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
