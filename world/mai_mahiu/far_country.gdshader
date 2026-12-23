// The distant valley and ridges: bush on the slopes, dry open ground on the flats, bare rock on the
// steepest faces, broken up by noise. The haze does the rest.
shader_type spatial;

uniform sampler2D canopy : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 canopy_tint = vec3(1.0);
// The bush cover of the playable square, to carry on from its edge.
uniform sampler2D cover_map : repeat_disable, filter_linear;

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
}

// No sine: at these distances it loses precision and the noise breaks into squares.
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// The square's cover near this point of its edge, smeared so that it does not run out in stripes.
float edge_cover(vec2 p) {
	float total = 0.0;
	for (int i = 0; i < 9; i++) {
		vec2 offset = vec2(float(i % 3), float(i / 3)) - 1.0;
		vec2 q = clamp(p + offset * 70.0, vec2(-2040.0), vec2(2040.0));
		total += texture(cover_map, (q + 2048.5) / 4096.0).r;
	}
	return total / 9.0;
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
	vec3 bush = texture(canopy, at.xz / 210.0).rgb * canopy_tint * (0.85 + 0.7 * noise(at.xz / 310.0));
	cover = clamp(cover, 0.0, 1.0);
	// Over the first few hundred metres the colours of the square give way to those of the distance.
	float away = max(length(max(abs(at.xz) - 2048.0, vec2(0.0))), 0.0) + (broad - 0.5) * 500.0;
	float near = 1.0 - smoothstep(0.0, 900.0, away);
	if (near > 0.0) {
		vec2 warp = (vec2(noise(at.xz / 140.0), noise(at.xz / 140.0 + 37.0)) - 0.5) * 420.0;
		cover = mix(cover, smoothstep(0.12, 0.6, edge_cover(at.xz + warp) + (fine - 0.5) * 0.7), near);
		ground = mix(ground, pow(vec3(0.36, 0.34, 0.17), vec3(2.2)), near);
	}
	vec3 colour = mix(ground * (0.8 + 0.4 * fine), bush, cover);
	colour = mix(colour, pow(rock, vec3(2.2)), smoothstep(0.24, 0.36, steep + (fine - 0.5) * 0.14));
	ALBEDO = colour;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
