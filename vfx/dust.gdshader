shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// A soft, ragged puff of dust facing the camera, shaded like a small round cloud by the sun.

uniform sampler2D lumps : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

varying flat float age;
varying flat float seed;

void vertex() {
	age = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.y;
	float size = length(MODEL_MATRIX[0].xyz);
	float turn = seed * 6.28 + age * (seed - 0.5) * 1.5;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy;
	vec4 centre = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	// Dust settles flatter than it is wide.
	VERTEX = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * (centre + vec4(corner * size, 0.0, 0.0));
	VERTEX = centre.xyz + vec3(corner * size, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = texture(lumps, UV * 0.55 + vec2(seed, seed * 7.3)).r;
	float b = texture(lumps, UV * 1.4 + vec2(seed * 3.1, age * 0.15)).r;
	float r = length(p) + (a - 0.5) * 0.85 + (b - 0.5) * 0.4;
	float shape = smoothstep(1.0, 0.15, r) * smoothstep(1.0, 0.8, length(p));
	float fade = smoothstep(0.0, 0.012, age) * (1.0 - smoothstep(0.35, 1.0, age));
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	// Soft where it meets the ground, and thinned in front of the camera so it can see.
	float soft = clamp((VERTEX.z - behind.z / behind.w) / 0.35, 0.0, 1.0);
	float near_camera = smoothstep(0.5, 3.2, -VERTEX.z);
	ALPHA = shape * fade * soft * near_camera * COLOR.a * (0.55 + b * 0.8);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (0.72 + a * 0.3);
	ROUGHNESS = 1.0;
	// A round cloud: the side towards the sun is brighter.
	vec3 round_normal = vec3(p.x, -p.y, sqrt(max(1.0 - dot(p, p), 0.0)));
	NORMAL = normalize(round_normal + vec3(0.0, 0.0, 0.3));
}

void light() {
	// Light wraps round and through: fine dust is never black on its shaded side.
	float wrap = max(dot(NORMAL, LIGHT) * 0.55 + 0.45, 0.0);
	float through = pow(max(dot(-VIEW, LIGHT), 0.0), 6.0) * 0.6;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (wrap + through) / PI;
}
