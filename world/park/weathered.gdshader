shader_type spatial;
// Concrete, stone, plaster and paint: the vertex colour, mottled, and streaked where rain runs down.
// All from the place in the world, so no two pillars are alike.

uniform float streaks = 0.35;
uniform float grain = 0.18;

varying vec3 place;
varying vec3 facing;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float along = place.x * abs(facing.z) + place.z * abs(facing.x);
	float upright = 1.0 - abs(facing.y);
	float px = max(length(fwidth(place)), 0.001);
	float fine = mix(0.5, noise(vec2(along, place.y + place.x * 0.3) * 9.0), clamp(1.0 - px * 9.0, 0.0, 1.0));
	float blot = noise(vec2(along * 0.45, place.y * 0.6 + place.z * 0.2));
	float run = noise(vec2(along * 2.1, place.y * 0.13)) * noise(vec2(along * 0.7 + 9.0, place.y * 0.05));
	vec3 colour = COLOR.rgb * (1.0 + grain * (blot - 0.5) * 1.4 + grain * (fine - 0.5));
	colour = mix(colour, colour * vec3(0.55, 0.52, 0.47), streaks * smoothstep(0.2, 0.6, run) * upright);
	ALBEDO = colour * colour * (colour * 0.305306 + 0.682171) + colour * 0.012522;
	ROUGHNESS = 0.94;
	SPECULAR = 0.2;
}
