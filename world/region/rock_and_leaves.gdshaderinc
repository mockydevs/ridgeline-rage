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

// High on a mountain the grass gives way to scree, and the scree to snow where it is not too steep for it to lie.
// scree, snow: from and to which height; up: the upright part of the ground's normal.
vec3 alpine_colour(vec3 under, vec3 at, float up, vec2 scree, vec2 snow, vec3 stone, sampler2D noise_map) {
	float wide = texture(noise_map, at.xz * 0.0031).r - 0.5;
	float thin = texture(noise_map, at.xz * 0.019 + 0.4).r - 0.5;
	float close = texture(noise_map, at.xz * 0.11).r;
	vec3 gravel = stone * (0.72 + 0.9 * (thin + 0.5) * (0.5 + close * 0.5)) * mix(vec3(1.0), vec3(1.12, 0.97, 0.82), clamp(wide * 2.0 + 0.5, 0.0, 1.0));
	under = mix(under, gravel, smoothstep(scree.x, scree.y, at.y + 260.0 * wide + 110.0 * thin));
	float white = smoothstep(snow.x, snow.y, at.y + 300.0 * wide + 190.0 * thin) * smoothstep(0.62, 0.8, up + 0.15 * thin);
	return mix(under, vec3(0.80, 0.85, 0.92) * (0.88 + 0.12 * close), white);
}

// The white sand of a coral beach, up to some height over the sea and dark where the waves have just been.
// An island of sand: whatever is bare there, and not green, is as pale as the beach.
vec3 sandy_colour(vec3 seen, vec3 at, sampler2D noise_map) {
	float wide = texture(noise_map, at.xz * 0.013).r - 0.5;
	float close = texture(noise_map, at.xz * 0.23).r;
	float bare = smoothstep(0.0, 0.22, (seen.r - seen.g) / max(seen.r, 0.01));
	return mix(seen, vec3(0.53, 0.465, 0.365) * (0.84 + 0.2 * close + 0.3 * wide), bare * 0.88);
}

vec3 beach_colour(vec3 under, vec3 at, float sea, sampler2D noise_map) {
	float wide = texture(noise_map, at.xz * 0.013).r - 0.5;
	float close = texture(noise_map, at.xz * 0.23).r;
	vec3 sand = vec3(0.60, 0.53, 0.415) * (0.86 + 0.16 * close + 0.25 * wide);
	sand *= mix(0.62, 1.0, smoothstep(sea + 0.15, sea + 0.6, at.y + 0.5 * wide));
	return mix(sand, under, smoothstep(sea + 2.5, sea + 3.5, at.y + 0.9 * wide));
}

// Bush of dry country is grey-green from afar as it is close by.
vec3 olive_leaves(vec3 green, float share) {
	return mix(green, dot(green, vec3(0.3, 0.6, 0.1)) * vec3(1.18, 1.2, 0.74), share);
}
