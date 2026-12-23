// The distant valley and ridges: bush on the slopes, dry open ground on the flats, bare rock on the
// steepest faces, broken up by noise. The haze does the rest.
shader_type spatial;

uniform sampler2D canopy : source_color, filter_linear_mipmap, repeat_enable;

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float broad = noise(at.xz / 700.0) * 0.65 + noise(at.xz / 190.0) * 0.35;
	float fine = noise(at.xz / 57.0) * 0.6 + noise(at.xz / 17.0) * 0.4;
	float steep = 1.0 - normalize(facing).y;
	vec3 grass = vec3(0.50, 0.41, 0.25);
	vec3 soil = vec3(0.45, 0.32, 0.20);
	vec3 rock = vec3(0.52, 0.39, 0.28);
	vec3 ground = pow(mix(grass, soil, smoothstep(0.45, 0.7, broad)), vec3(2.2));
	// Bush: thick on slopes, patchy on the flats, thinnest on the floor of the valley.
	float cover = 0.12 + smoothstep(0.004, 0.035, steep) * 0.85 + (broad - 0.5) * 1.1 + (fine - 0.5) * 0.7;
	cover -= (1.0 - smoothstep(130.0, 230.0, at.y)) * 0.45;
	// The escarpment carries on as thick bush beyond the edge of the square.
	float outside = max(abs(at.x), abs(at.z)) - 2048.0;
	cover += 0.55 * (1.0 - smoothstep(200.0, 2200.0, outside)) * smoothstep(150.0, 230.0, at.y);
	vec3 bush = texture(canopy, at.xz / 260.0).rgb * (0.75 + 0.6 * noise(at.xz / 310.0));
	vec3 colour = mix(ground * (0.8 + 0.4 * fine), bush, clamp(cover, 0.0, 1.0));
	colour = mix(colour, pow(rock, vec3(2.2)), smoothstep(0.24, 0.36, steep + (fine - 0.5) * 0.14));
	ALBEDO = colour;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
