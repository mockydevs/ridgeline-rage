shader_type spatial;
// The open sea off a coral coast, by how far each spot is from the beach: small waves that run up the sand, a
// turquoise lagoon with darker sea grass in it, the reef where the swell breaks white, and the deep beyond.

uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D from_shore : filter_linear, repeat_disable; // m from the water's edge, below 0 on land
uniform float across = 8192.0; // m that picture covers, the place in its middle
uniform float reef = 800.0; // m off the beach
uniform vec3 sand = vec3(0.50, 0.45, 0.35);
uniform vec3 shallow = vec3(0.16, 0.44, 0.41);
uniform vec3 lagoon = vec3(0.028, 0.27, 0.29);
uniform vec3 deep = vec3(0.006, 0.05, 0.115);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float away = length(at - CAMERA_POSITION_WORLD);
	float shore = texture(from_shore, at.xz / across + 0.5).r;
	vec3 a = texture(ripples, at.xz / 9.0 + TIME * vec2(0.018, 0.011)).xyz * 2.0 - 1.0;
	vec3 b = texture(ripples, at.xz / 23.0 - TIME * vec2(0.007, 0.012)).xyz * 2.0 - 1.0;
	vec3 swell = texture(ripples, at.xz / 140.0 - TIME * vec2(0.012, 0.004)).xyz * 2.0 - 1.0;
	float patches = dot(texture(ripples, at.xz / 530.0).xy, vec2(0.5));
	float clumps = dot(texture(ripples, at.xz / 97.0 + 0.3).xy, vec2(0.5));
	float lace = dot(texture(ripples, at.xz / 5.3 + b.xy * 0.03).xy, vec2(0.5)) * 0.6 + dot(texture(ripples, at.xz / 1.9).xy, vec2(0.5)) * 0.4;

	vec3 colour = mix(sand, shallow, smoothstep(0.0, 16.0, shore));
	colour = mix(colour, lagoon, smoothstep(20.0, 330.0, shore + (patches - 0.5) * 260.0));
	float grass = smoothstep(0.5, 0.62, patches * 0.6 + clumps * 0.4) * smoothstep(50.0, 160.0, shore) * (1.0 - smoothstep(reef * 0.85, reef, shore));
	colour = mix(colour, vec3(0.012, 0.11, 0.105), grass * 0.7);
	float bar = shore - reef + (patches - 0.5) * 220.0;
	colour = mix(colour, vec3(0.07, 0.2, 0.17), exp(-bar * bar / 9000.0) * 0.6);
	colour = mix(colour, deep, smoothstep(40.0, 420.0, bar));

	// Waves run towards the beach; the closer they come the more of them is foam.
	float run = fract(shore / 19.0 + TIME * 0.13 + (clumps - 0.5) * 1.6);
	float crest = smoothstep(0.0, 0.05, run) * (1.0 - smoothstep(0.05, 0.5, run));
	float foam = crest * smoothstep(46.0, 6.0, shore) * smoothstep(0.62, 0.38, lace + 0.12 * run);
	foam = max(foam, smoothstep(2.6, 0.4, shore + 1.3 * sin(TIME * 0.8 + clumps * 20.0)) * smoothstep(0.66, 0.4, lace));
	// The swell breaks along the reef.
	float roll = fract(shore / 62.0 + TIME * 0.055 + (patches - 0.5) * 2.5);
	float breaker = smoothstep(0.0, 0.08, roll) * (1.0 - smoothstep(0.08, 0.6, roll));
	foam = max(foam, breaker * smoothstep(75.0, 15.0, abs(bar)) * smoothstep(0.64, 0.42, lace * 0.45 + clumps * 0.55));
	foam = clamp(foam, 0.0, 1.0);

	vec2 lean = (a.xy + b.xy) * mix(0.3, 0.1, smoothstep(20.0, 400.0, away));
	lean += swell.xy * 0.25 * smoothstep(-60.0, 200.0, bar);
	NORMAL_MAP = normalize(vec3(lean * smoothstep(-2.0, 14.0, shore), 1.0)) * 0.5 + 0.5;
	ALBEDO = mix(colour, vec3(0.86, 0.9, 0.9), foam * 0.92);
	ROUGHNESS = mix(mix(0.12, 0.34, smoothstep(50.0, 1200.0, away)), 0.9, foam);
	SPECULAR = mix(0.5, 0.1, foam);
}
