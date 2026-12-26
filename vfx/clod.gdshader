shader_type spatial;
render_mode cull_back;
// Crumbs of soil, grit, mud and snow thrown by the tyres. Colour alpha carries how dry they are.

uniform sampler2D lumps : filter_linear_mipmap, repeat_enable;

varying flat float wet;
varying flat float seed;
varying vec3 local;

void vertex() {
	wet = 1.0 - COLOR.a;
	seed = INSTANCE_CUSTOM.y;
	local = VERTEX;
	// Nothing right in front of the lens: a crumb there would look like a boulder.
	VERTEX *= smoothstep(1.5, 2.2, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
}

void fragment() {
	float a = texture(lumps, local.xy * 0.9 + vec2(seed, seed * 3.7)).r;
	float b = texture(lumps, local.yz * 0.9 + vec2(seed * 5.1, seed)).r;
	float c = texture(lumps, local.zx * 2.1 + vec2(seed * 2.3)).r;
	// Rough, broken faces rather than flat facets.
	NORMAL = normalize(NORMAL + (vec3(a, b, c) - 0.5) * 1.6);
	vec3 tint = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = tint * (0.55 + seed * 0.45 + c * 0.5);
	ROUGHNESS = mix(0.95, 0.38, wet);
	SPECULAR = 0.15 + wet * 0.25;
}
