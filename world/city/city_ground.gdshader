shader_type spatial;
// The ground of a city: one picture holds how far every point is from the edge of the roads (R), the
// green (G), yards and footpaths (B) and the pavements (A), so edges stay sharp from close by.
// `raised` draws the pavements' slabs with the same picture.

uniform sampler2D fields : filter_linear, repeat_disable;
uniform sampler2D tarmac : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tarmac_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dust : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float land = 1024.0;
uniform float reach = 4.0;
uniform bool raised = false;
uniform vec3 old_lanes = vec3(0.0); // x, z and radius of an old town whose lanes without pavements are laid with blocks
uniform float paved = 0.0; // 1 in the middle of a big city: blocks of concrete wherever there is no lawn

uniform sampler2D open_land : filter_linear, repeat_disable, hint_default_black; // where no house is near: no blocks there

varying vec3 at;

void vertex() {
	at = VERTEX;
}

// Even noise from 0 to 1, a metre to the cell.
float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - cell);
	vec4 v = fract(sin(vec4(0.0, 1.0, 157.0, 158.0) + mod(cell.x, 157.0) + mod(cell.y, 113.0) * 157.0) * 43758.5453);
	return mix(mix(v.x, v.y, f.x), mix(v.z, v.w, f.x), f.y);
}

float inside(float d, float soft) {
	return 1.0 - smoothstep(-soft, soft, d);
}

void fragment() {
	vec4 d = (texture(fields, at.xz / land + 0.5) * 2.0 - 1.0) * reach;
	float broad = texture(gravel, at.xz * 0.011).g;
	float patches = texture(dust, at.xz * 0.07).g;
	float speck = texture(gravel, at.xz * 0.6).g;
	float soft = max(fwidth(at.x) + fwidth(at.z), 0.03);
	vec3 earth = texture(dust, at.xz / 4.0).rgb * mix(0.72, 1.0, patches);
	vec3 colour;
	float rough = 0.95;
	vec3 bump = vec3(0.5, 0.5, 1.0);
	if (raised) {
		// Concrete slabs, 0.6 m, with a line of kerbstones along the road.
		vec2 slab = at.xz / 0.6;
		vec2 joint = abs(fract(slab) - 0.5) * 0.6;
		float gap = smoothstep(0.285, 0.297, max(joint.x, joint.y)) * (1.0 - smoothstep(0.01, 0.06, soft * 0.5));
		float tone = fract(sin(dot(floor(slab), vec2(12.99, 78.23))) * 4375.5);
		colour = vec3(0.36, 0.335, 0.30) * (0.86 + 0.16 * tone + 0.25 * (speck - 0.5));
		colour = mix(colour, vec3(0.13, 0.11, 0.09), gap * 0.7);
		colour = mix(colour, earth, smoothstep(0.35, 0.75, patches * 0.6 + broad * 0.5) * 0.45);
		float stone = inside(d.r - 0.16, soft);
		float cut = step(0.985, fract((at.x + at.z) / 0.9));
		colour = mix(colour, vec3(0.44, 0.43, 0.40) * (0.8 + 0.3 * speck - 0.4 * cut), stone);
		rough = 0.9;
	} else {
		float ragged = (speck - 0.5) * 0.5 + (patches - 0.5) * 0.9;
		colour = earth;
		vec3 grass = texture(litter, at.xz / 3.0).rgb;
		grass = dot(grass, vec3(0.33)) * mix(vec3(0.62, 0.86, 0.26), vec3(1.05, 0.95, 0.42), smoothstep(0.35, 0.7, broad)) * 1.25;
		colour = mix(colour, grass, inside(d.g + ragged, 0.25 + soft) * 0.92);
		// Rain is plentiful here: rough grass wherever nobody walks or drives, worn thin near the streets.
		float worn = smoothstep(0.0, 3.5, min(d.r, min(d.a, d.b)) + ragged);
		float wild = smoothstep(0.30, 0.50, noise(at.xz / 31.0) * 0.5 + noise(at.xz / 9.0) * 0.3 + noise(at.xz / 1.7) * 0.2);
		colour = mix(colour, grass * vec3(0.95, 0.92, 0.85), worn * wild * 0.85);
		colour = mix(colour, texture(gravel, at.xz / 2.6).rgb * vec3(0.92, 0.84, 0.74), inside(d.b + ragged * 0.4, 0.12 + soft) * 0.85);
		// The pavements as they look from where their slabs are no longer drawn.
		colour = mix(colour, vec3(0.36, 0.335, 0.30) * (0.8 + 0.2 * patches), inside(d.a, soft));
		if (paved > 0.0) {
			// Interlocking blocks between the buildings, stained by oil and dust.
			vec2 stone = at.xz / vec2(0.22, 0.11);
			stone.x += 0.5 * mod(floor(stone.y), 2.0);
			vec2 joint = min(fract(stone), 1.0 - fract(stone)) * vec2(0.22, 0.11);
			float gap = (1.0 - smoothstep(0.003, 0.010, min(joint.x, joint.y))) * (1.0 - smoothstep(0.01, 0.05, soft * 0.5));
			float tone = fract(sin(dot(floor(stone), vec2(12.99, 78.23))) * 4375.5);
			vec3 block = mix(vec3(0.27, 0.255, 0.24), vec3(0.30, 0.22, 0.18), step(0.62, noise(at.xz / 53.0 + 7.0)));
			block *= (0.88 + 0.16 * tone * (1.0 - smoothstep(0.02, 0.1, soft))) * mix(0.78, 1.06, patches) * (1.0 - 0.45 * gap);
			block = mix(block, earth, smoothstep(0.62, 0.8, patches * 0.6 + broad * 0.5) * 0.35);
			colour = mix(colour, block, (1.0 - inside(d.g, soft)) * (1.0 - inside(d.a, soft)) * paved
					* (1.0 - smoothstep(0.35, 0.65, texture(open_land, at.xz / land + 0.5).r + ragged * 0.25)));
		}
		// Wet mud by the lake.
		colour *= mix(0.45, 1.0, smoothstep(0.05, 0.7, at.y + ragged * 0.3));
		float road = inside(d.r + ragged * 0.12, 0.03 + soft);
		road *= 1.0 - (1.0 - inside(d.a, soft)) * step(distance(at.xz, old_lanes.xy), old_lanes.z);
		vec3 black = texture(tarmac, at.xz / 3.0).rgb * mix(0.75, 1.12, broad);
		// Old repairs, and dust and grit gathered along the edges.
		black *= mix(1.0, 0.72, smoothstep(0.60, 0.63, texture(dust, at.xz * 0.031 + 0.37).g));
		black = mix(black, earth, smoothstep(-1.3, 0.1, d.r + ragged * 0.8) * (0.55 - 0.4 * paved));
		colour = mix(colour, black, road);
		rough = mix(0.95, 0.82, road);
		bump = mix(bump, texture(tarmac_normal, at.xz / 3.0).rgb, road);
	}
	ALBEDO = colour;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	NORMAL_MAP = bump;
}
