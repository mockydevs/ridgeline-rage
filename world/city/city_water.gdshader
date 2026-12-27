shader_type spatial;
// The lake: silty green-brown near the shore, bluer further out, with two small trains of ripples.

uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// Boats, inside which there is no water: x, z and the way the bow points; half beam and length.
uniform vec4 boats[12];
uniform int boat_count = 0;
uniform vec2 boat_size = vec2(0.8, 7.4);

uniform vec3 close_by = vec3(0.075, 0.085, 0.055); // its colour
uniform vec3 far_off = vec3(0.045, 0.085, 0.095);
uniform float crust = 0.0; // how much of it soda has grown over: pale plates with water between them

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	for (int i = 0; i < boat_count; i++) {
		vec2 to = at.xz - boats[i].xy;
		float along = -dot(to, boats[i].zw) / boat_size.y;
		if (abs(along) < 0.5) {
			float wide = 1.0 - pow(max(-along - 0.05, 0.0) / 0.47, 2.2);
			if (abs(dot(to, vec2(-boats[i].w, boats[i].z))) < boat_size.x * wide * (1.0 - 0.3 * max(along, 0.0))) {
				discard;
			}
		}
	}
	float away = length(at - CAMERA_POSITION_WORLD);
	vec3 a = texture(ripples, at.xz / 9.0 + TIME * vec2(0.018, 0.011)).xyz * 2.0 - 1.0;
	vec3 b = texture(ripples, at.xz / 23.0 - TIME * vec2(0.007, 0.012)).xyz * 2.0 - 1.0;
	vec3 bump = normalize(vec3((a.xy + b.xy) * mix(0.35, 0.12, smoothstep(20.0, 400.0, away)), 1.0));
	NORMAL_MAP = bump * 0.5 + 0.5;
	ALBEDO = mix(close_by, far_off, smoothstep(30.0, 600.0, away));
	ROUGHNESS = mix(0.12, 0.3, smoothstep(50.0, 800.0, away));
	SPECULAR = 0.5;
	if (crust > 0.0) {
		vec3 broad = texture(ripples, at.xz / 310.0).xyz;
		vec3 small = texture(ripples, at.xz / 47.0).xyz;
		float grown = smoothstep(0.62, 0.42, (broad.x + broad.y) * 0.35 + (small.x + small.y) * 0.15 + 0.25 - crust * 0.25);
		ALBEDO = mix(ALBEDO, vec3(0.62, 0.52, 0.48) * (0.85 + 0.3 * small.x), grown);
		ROUGHNESS = mix(ROUGHNESS, 0.85, grown);
		NORMAL_MAP = mix(NORMAL_MAP, mix(vec3(0.5, 0.5, 1.0), small, 0.6), grown);
	}
}
