shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
// One segment of a tyre track. The mesh corners are (side, end, side * end), so the instance
// transform alone can shape any trapezium: see TyreMarks.

uniform float now = 0.0;
uniform float lifetime = 60.0;
uniform sampler2D lumps : filter_linear_mipmap, repeat_enable;

varying flat vec4 data; // birth, strength at start and end, wetness
varying vec3 world;
varying float along;
// (along runs 0..1 from the start of the segment to its end.)

void vertex() {
	data = INSTANCE_CUSTOM;
	along = VERTEX.y;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float age = now - data.x;
	float fade = 1.0 - smoothstep(lifetime * 0.6, lifetime, age);
	float across = abs(UV.x * 2.0 - 1.0);
	float grain = texture(lumps, world.xz * 0.9).r;
	float fine = texture(lumps, world.xz * 4.0).r;
	// Ragged edges, and the pattern of the knobs down the middle.
	float edge = 1.0 - smoothstep(0.55, 1.0, across + (grain - 0.5) * 0.6);
	float knobs = step(0.45, fract((world.x + world.z) * 7.0 + step(0.45, across) * 0.5));
	ALPHA = clamp(mix(data.y, data.z, along) * edge * fade * (0.65 + fine * 0.5 + knobs * 0.25), 0.0, 0.92);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (0.8 + fine * 0.4);
	ROUGHNESS = mix(0.95, 0.6, data.w);
	SPECULAR = 0.12 * data.w;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
