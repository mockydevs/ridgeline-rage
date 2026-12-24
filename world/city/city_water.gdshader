shader_type spatial;
// The lake: silty green-brown near the shore, bluer further out, with two small trains of ripples.

uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

// Boats, inside which there is no water: x, z and the way the bow points; half beam and length.
uniform vec4 boats[12];
uniform int boat_count = 0;
uniform vec2 boat_size = vec2(0.8, 7.4);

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
	ALBEDO = mix(vec3(0.075, 0.085, 0.055), vec3(0.045, 0.085, 0.095), smoothstep(30.0, 600.0, away));
	ROUGHNESS = mix(0.12, 0.3, smoothstep(50.0, 800.0, away));
	SPECULAR = 0.5;
}
