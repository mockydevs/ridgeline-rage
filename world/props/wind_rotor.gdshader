shader_type spatial;
// Turns the rotors of the wind farm about their hubs, each at its own pace.
render_mode cull_disabled;

const float HUB = 49.0;
const float BEFORE = 3.4;

void vertex() {
	float own = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
	float angle = own * 6.2832 + TIME * mix(1.5, 2.1, own); // 14 to 20 turns a minute
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	VERTEX.xy = turn * VERTEX.xy;
	NORMAL.xy = turn * NORMAL.xy;
	VERTEX += vec3(0.0, HUB, -BEFORE);
}

void fragment() {
	ALBEDO = vec3(0.86, 0.87, 0.87);
	ROUGHNESS = 0.45;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
