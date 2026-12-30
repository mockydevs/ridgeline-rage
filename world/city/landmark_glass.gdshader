shader_type spatial;
// The windows of the landmarks: UV counts panes across and storeys up, COLOR is the tint of the glass.
uniform float evening = 0.0; // how many of the rooms have a light on, 0 by day

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.31, 289.17))) * 43758.5453);
}

void fragment() {
	vec2 soft = max(fwidth(UV), vec2(0.0001));
	vec2 at = fract(UV);
	vec2 edge = min(at, 1.0 - at);
	float frame = 1.0 - min(smoothstep(0.03, 0.03 + soft.x, edge.x), smoothstep(0.018, 0.018 + soft.y, edge.y));
	frame *= clamp(0.12 / max(soft.x, soft.y), 0.0, 1.0);
	float room = hash(floor(UV));
	vec3 out_of = NORMAL;
	float sky = clamp((INV_VIEW_MATRIX * vec4(reflect(-VIEW, out_of), 0.0)).y * 0.8 + 0.35, 0.0, 1.0);
	vec3 glass = mix(COLOR.rgb, COLOR.rgb * 1.7 + vec3(0.10, 0.145, 0.19), sky) * (0.88 + 0.24 * room);
	float far = clamp(1.0 - max(soft.x, soft.y) * 1.4, 0.0, 1.0);
	float blind = step(room, 0.22) * step(0.35 + room, at.y) * far;
	glass = mix(glass, vec3(0.36, 0.34, 0.29), blind * 0.4);
	ALBEDO = mix(glass, COLOR.rgb * 0.5 + 0.03, frame);
	float lit = step(1.0 - evening * 0.5, hash(floor(UV) + 7.0)) * (1.0 - frame);
	EMISSION = lit * mix(vec3(1.0, 0.78, 0.48), vec3(0.80, 0.92, 1.0), step(0.6, fract(room * 17.0))) * 0.7;
	ROUGHNESS = mix(0.14, 0.6, frame);
	METALLIC = 0.3 * (1.0 - frame);
	SPECULAR = 0.55;
}
