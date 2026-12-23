shader_type spatial;
render_mode cull_back;
// Lumps of soil, stones, mud and snow thrown by the tyres. Alpha carries how wet they are.

varying flat float wet;
varying flat float shade;

void vertex() {
	wet = 1.0 - COLOR.a;
	shade = 0.75 + INSTANCE_CUSTOM.y * 0.5;
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * shade;
	ROUGHNESS = mix(0.95, 0.5, wet);
	SPECULAR = 0.15 + wet * 0.2;
}
