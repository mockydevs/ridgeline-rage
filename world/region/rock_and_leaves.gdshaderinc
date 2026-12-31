// What the ground close by, its far squares and the country beyond share: faces of bare rock and the bush seen from afar.

vec3 wall_colour(vec3 at, vec3 stone_a, vec3 stone_b, sampler2D noise_map) {
	float streak = texture(noise_map, at.xz * 0.0052).r;
	float thin = texture(noise_map, at.xz * 0.021 + 0.31).r;
	float patches = texture(noise_map, vec2((at.x + at.z) * 0.0006, at.y * 0.0019)).r;
	vec3 stone = mix(stone_a, stone_b, smoothstep(0.44, 0.62, 0.5 * streak + 0.5 * patches));
	stone *= 0.75 + 0.5 * thin;
	stone *= mix(1.0, 0.45, smoothstep(0.52, 0.7, texture(noise_map, at.xz * 0.0117 + 0.7).r));
	return mix(stone, vec3(0.42, 0.33, 0.28), 0.5 * smoothstep(0.7, 0.8, patches) * smoothstep(0.5, 0.7, thin));
}

// Bush of dry country is grey-green from afar as it is close by.
vec3 olive_leaves(vec3 green, float share) {
	return mix(green, dot(green, vec3(0.3, 0.6, 0.1)) * vec3(1.18, 1.2, 0.74), share);
}
