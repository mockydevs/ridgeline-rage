// The country beyond a place: bush on the slopes, open ground on the flats, bare rock on the steepest
// faces, broken up by noise. The haze does the rest. Colours and the amount of bush are the place's own.
shader_type spatial;

uniform sampler2D canopy : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 canopy_tint = vec3(1.0);
uniform vec2 half_size = vec2(2048.0);
uniform vec3 grass : source_color;
uniform vec3 soil : source_color;
uniform vec3 rock : source_color;
uniform vec2 bush = vec2(0.1, 0.5); // on the flats, and added on the slopes
// The bush cover of the place, to carry on from its edge.
uniform sampler2D cover_map : repeat_disable, filter_linear;

uniform sampler2D noise_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 low_grass : source_color = vec3(0.5); // of the ground below these heights, where a place reaches from wet highland to dry valley
uniform vec2 low_heights = vec2(-9001.0, -9000.0);
uniform float olive = 0.0;
uniform float walls = 0.0; // whether the place has rock faces of its own colours
uniform vec3 wall_rock : source_color = vec3(0.4);
uniform vec3 wall_rust : source_color = vec3(0.4);
uniform vec4 alpine = vec4(9000.0, 9001.0, 9000.0, 9001.0); // from and to which height scree, and snow
uniform vec3 scree_stone : source_color = vec3(0.4);
uniform float beach = -9000.0; // height of the sea, where there is one with a beach

#include "res://world/region/rock_and_leaves.gdshaderinc"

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
		vec2 q = clamp(p + offset * 70.0, 8.0 - half_size, half_size - 8.0);
		total += texture(cover_map, (q + half_size + 0.5) / (2.0 * half_size)).r;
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
	vec3 ground = mix(mix(low_grass, grass, smoothstep(low_heights.x, low_heights.y, at.y + 60.0 * (broad - 0.5))), soil, smoothstep(0.45, 0.7, broad));
	float cover = bush.x + smoothstep(0.004, 0.035, steep) * bush.y + (broad - 0.5) * 1.1 * (bush.x + bush.y) + (fine - 0.5) * 0.7;
	vec3 leaves = texture(canopy, at.xz / 210.0).rgb * canopy_tint * (0.85 + 0.7 * noise(at.xz / 310.0));
	leaves = olive_leaves(leaves, olive);
	cover = clamp(cover, 0.0, 1.0);
	// Over the first few hundred metres the colours of the square give way to those of the distance.
	float away = max(length(max(abs(at.xz) - half_size, vec2(0.0))), 0.0) + (broad - 0.5) * 500.0;
	float near = 1.0 - smoothstep(0.0, 900.0, away);
	if (near > 0.0) {
		vec2 warp = (vec2(noise(at.xz / 140.0), noise(at.xz / 140.0 + 37.0)) - 0.5) * 420.0;
		cover = mix(cover, smoothstep(0.12, 0.6, edge_cover(at.xz + warp) + (fine - 0.5) * 0.7), near);
	}
	vec3 colour = mix(ground * (0.8 + 0.4 * fine), leaves, cover);
	vec3 bare = walls > 0.0 ? wall_colour(at, wall_rock, wall_rust, noise_texture) : rock;
	colour = mix(colour, bare, smoothstep(0.24, 0.36, steep + (fine - 0.5) * 0.14));
	if (alpine.x < 8999.0) {
		colour = alpine_colour(colour, at, 1.0 - steep, alpine.xy, alpine.zw, scree_stone, noise_texture);
	}
	if (beach > -8999.0) {
		colour = beach_colour(colour, at, beach, noise_texture);
	}
	ALBEDO = colour;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
