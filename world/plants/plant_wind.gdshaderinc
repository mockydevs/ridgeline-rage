// Shared wind, bike pushing and per-instance tint for all plant shaders.
// Vertex colour: r = trunk sway, g = branch sway / blade bend, b = leaf flutter, a = occlusion.
// UV2: x = branch phase, y = how far a bike can push the plant aside.
// INSTANCE_CUSTOM: rgb = tint offset from white, a = dust 0..1.

uniform vec2 wind_direction = vec2(1.0, 0.3);
uniform float wind_strength = 1.0;
uniform vec4 pushers[4]; // xyz = position, w = radius (0 = unused)
uniform vec3 dust_colour : source_color = vec3(0.62, 0.45, 0.30);

varying vec4 plant_tint;
varying float plant_height;

vec3 plant_motion(vec3 local, vec4 weights, vec2 branch, mat4 model, float time) {
	vec3 origin = model[3].xyz;
	vec3 world = (model * vec4(local, 1.0)).xyz;
	vec2 dir = normalize(wind_direction);
	float place = dot(origin.xz, vec2(0.13, 0.17));
	// Gusts drift across the land so neighbouring plants move together but not in step.
	float gust = 0.65 + 0.35 * sin(time * 0.45 - dot(world.xz, dir) * 0.08);
	float force = wind_strength * gust;
	float trunk = weights.r * 0.16 * force * (0.55 + sin(time * 1.1 + place));
	float limb = weights.g * 0.09 * force * (0.5 + sin(time * 2.3 + branch.x + place * 3.0));
	float leaf = weights.b * 0.028 * force * sin(time * 9.0 + dot(local, vec3(7.0, 5.0, 3.0)) + branch.x);
	vec3 offset = vec3(dir.x, 0.0, dir.y) * (trunk + limb);
	offset.y += leaf - limb * 0.25;
	offset.xz += vec2(leaf * 0.6, -leaf * 0.5);
	float soft = branch.y * weights.g;
	if (soft > 0.0) {
		for (int i = 0; i < 4; i++) {
			if (pushers[i].w <= 0.0) {
				continue;
			}
			vec2 away = world.xz - pushers[i].xz;
			float distance_to = length(away);
			if (distance_to < pushers[i].w && abs(world.y - pushers[i].y) < 2.5) {
				float push = (1.0 - distance_to / pushers[i].w) * soft;
				offset.xz += away / max(distance_to, 0.05) * push * 0.9;
				offset.y -= push * 0.45;
			}
		}
	}
	return offset;
}

// Turns a world offset back into the instance's own space (uniform or near-uniform scale).
vec3 plant_to_local(vec3 offset, mat4 model) {
	mat3 basis = mat3(model);
	return vec3(dot(basis[0], offset) / max(dot(basis[0], basis[0]), 0.0001),
			dot(basis[1], offset) / max(dot(basis[1], basis[1]), 0.0001),
			dot(basis[2], offset) / max(dot(basis[2], basis[2]), 0.0001));
}

// Grass that has stood dry for weeks is the colour of straw, not of gold. How far this colour, if it is
// that of dry grass, goes that way; what is green stays green.
float plant_straw(vec3 colour, float bleached) {
	return bleached * smoothstep(-0.02, 0.05, colour.r - colour.g * 0.92);
}

vec3 plant_bleached(vec3 colour, float straw) {
	return mix(colour, dot(colour, vec3(0.3, 0.6, 0.1)) * vec3(0.98, 0.83, 0.42), straw);
}

vec3 plant_colour(vec3 albedo, vec4 tint, float height) {
	vec3 colour = albedo * max(vec3(1.0) + tint.rgb, vec3(0.0));
	float dust = clamp(tint.a, 0.0, 1.0) * clamp(1.0 - height / 1.4, 0.0, 1.0);
	return mix(colour, dust_colour, dust * 0.75);
}
