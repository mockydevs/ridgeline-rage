shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// A wire as one band that always faces the camera. Far off it stays a pixel wide and fades instead, so that it does
// not break into dots. NORMAL: which way it goes; UV: which edge of the band, half its width.

uniform vec3 colour : source_color = vec3(0.055, 0.055, 0.06);
uniform float seen_to = 250.0; // m
varying float share;
varying float edge;

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 side = cross(along, at);
	side /= max(length(side), 0.0001);
	float pixel = max(-at.z, 0.1) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y); // m, half of one there
	float wide = UV.y + pixel * 1.5;
	edge = wide / (pixel * 1.5);
	share = min(1.0, UV.y / (pixel * 0.75)) * (1.0 - smoothstep(seen_to * 0.6, seen_to, length(at)));
	VERTEX = (INV_VIEW_MATRIX * vec4(at + side * wide * UV.x, 1.0)).xyz - MODEL_MATRIX[3].xyz;
}

void fragment() {
	ALBEDO = colour;
	ALPHA = share * clamp((1.0 - abs(UV.x)) * edge, 0.0, 1.0);
}
