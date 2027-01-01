shader_type spatial;
render_mode cull_disabled;
// The country round a city: grass and bare soil in patches, trodden between the houses and greener further out.

uniform vec3 grass : source_color = vec3(0.42, 0.44, 0.25);
uniform vec3 soil : source_color = vec3(0.55, 0.42, 0.30);
uniform float town = 2800.0; // m from the middle up to which people live close together

varying vec3 at;
varying vec3 up;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}

void fragment() {
	float away = length(VERTEX);
	float fine = mix(noise(at.xz / 1.7), 0.5, smoothstep(40.0, 260.0, away));
	float mid = mix(noise(at.xz / 11.0), 0.5, smoothstep(300.0, 1800.0, away));
	float broad = noise(at.xz / 74.0) * 0.6 + noise(at.xz / 260.0) * 0.4;
	float lived = 1.0 - smoothstep(town * 0.6, town * 1.3, max(abs(at.x), abs(at.z)));
	float bare = smoothstep(0.42, 0.72, broad * 0.6 + mid * 0.3 + fine * 0.1 + lived * 0.16);
	vec3 colour = mix(grass * (0.72 + 0.5 * mid), soil * (0.8 + 0.35 * fine), bare * 0.8);
	// Woods and hedges further out, seen as darker patches.
	float wood = smoothstep(0.55, 0.7, noise(at.xz / 43.0) * 0.6 + noise(at.xz / 190.0) * 0.5) * (1.0 - lived * 0.6);
	colour = mix(colour, grass * vec3(0.42, 0.52, 0.4), wood * 0.75);
	ALBEDO = mix(colour, soil * 0.8, smoothstep(0.75, 0.55, up.y));
	ROUGHNESS = 0.97;
	SPECULAR = 0.15;
}
