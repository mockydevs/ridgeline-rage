shader_type spatial;
render_mode cull_disabled;
// Walls of building blocks, some with their plaster still on, posts and shop steps. COLOR: the paint; alpha 0 is wood.

varying vec3 at;
varying vec3 facing;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec2 on = abs(facing.y) > 0.5 ? at.xz : vec2(at.x * -facing.z + at.z * facing.x, at.y);
	float row = floor(on.y / 0.2);
	vec2 block = vec2(on.x / 0.4 + 0.5 * mod(row, 2.0), on.y / 0.2);
	vec2 edge = min(fract(block), 1.0 - fract(block)) * vec2(0.4, 0.2);
	vec2 soft = max(fwidth(on), vec2(0.003));
	float joint = 1.0 - min(smoothstep(0.004, 0.012 + soft.x, edge.x), smoothstep(0.004, 0.012 + soft.y, edge.y));
	joint *= clamp(1.0 - soft.y / 0.05, 0.0, 1.0) * step(abs(facing.y), 0.5);
	vec3 stone = vec3(0.55, 0.52, 0.47) * (0.82 + 0.25 * hash(floor(block)));
	stone = mix(stone, vec3(0.36, 0.34, 0.31), joint);
	float bare = smoothstep(0.52, 0.60, noise(on * 0.55 + 7.0) + 0.2 * noise(on * 4.0) - 0.1);
	vec3 colour = mix(COLOR.rgb * (1.0 - 0.06 * joint * COLOR.a), stone, bare * COLOR.a);
	colour *= 0.80 + 0.26 * noise(on * vec2(1.6, 0.4));
	ALBEDO = colour * colour * (colour * 0.305306 + 0.682171) + colour * 0.012522;
	ROUGHNESS = 0.95;
	SPECULAR = 0.3;
}
