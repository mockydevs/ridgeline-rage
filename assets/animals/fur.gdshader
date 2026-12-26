shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// One shell of short fur over an animal's near level (animal_model.gd stacks them with next_pass).
// Vertex colour, from assemble.py: r the hair's length here, b and a the way it lies, against the
// vertex's own tangent space. CUSTOM0: the vertex's place at rest, so the strands stay put on the skin;
// CUSTOM1: the way of the hair at rest, along which each strand is drawn out.

uniform sampler2D coat_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler3D noise_map : filter_linear, repeat_enable;  // 32 random values a side
uniform float shell = 0.5;  // how far out this shell lies, 0 root to 1 tip
uniform float fur_length = 0.012;  // metres, where the colour says 1
uniform float cell = 0.001;  // metres between strands
uniform float lie = 0.8;  // how much of its length a hair lies along the skin at its tip
uniform float droop = 0.12;  // how far gravity pulls the tips
uniform vec2 fade = vec2(5.0, 9.0);  // metres: this shell thins from, is gone at

varying vec3 rest;
varying float hair;
varying float thick;
varying vec3 run;

void vertex() {
	rest = CUSTOM0.xyz;
	run = CUSTOM1.xyz;
	float away = length(NODE_POSITION_VIEW);
	float left = 1.0 - smoothstep(5.0, 9.0, away);  // the whole coat gets shorter
	thick = 1.0 - smoothstep(fade.x, fade.y, away);
	hair = COLOR.r;
	vec3 lies = TANGENT * (COLOR.b * 2.0 - 1.0) + BINORMAL * (COLOR.a * 2.0 - 1.0);
	vec3 down = normalize(vec3(0.0, -1.0, 0.0) * mat3(MODEL_MATRIX));
	float reach = COLOR.r * fur_length * mix(0.6, 1.0, left);
	VERTEX += NORMAL * (reach * shell * (0.85 - 0.3 * shell)) + (lies * lie + down * droop) * (reach * shell * shell);
	// nothing to draw, in the distance or in a shadow map: all to one point
	if (thick <= 0.001 || IN_SHADOW_PASS) {
		VERTEX = vec3(0.0);
	}
}

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// smooth noise, one step to the texture's cell
float soft_noise(vec3 at) {
	vec3 i = floor(at);
	vec3 f = fract(at);
	return texture(noise_map, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 32.0).r;
}

void fragment() {
	if (hair < 0.03) {
		discard;
	}
	// tufts about a finger's width: longer and lighter here, shorter and darker there
	float clump = soft_noise(rest / 0.013);
	float patchy = soft_noise(rest / 0.045);
	// strands never much finer than a pixel, or they crawl: coarser ones take over, patch by patch
	vec3 dx = dFdx(rest);
	vec3 dy = dFdy(rest);
	float level = max(0.0, log2(max(length(dx), length(dy)) * 1.4 / cell));
	float size = cell * exp2(floor(level + soft_noise(rest / 0.006)));
	vec3 face = normalize(cross(dx, dy));
	vec3 g = rest / size;
	vec3 id = floor(g);
	vec3 r = hash3(id);
	vec3 off = g - (id + 0.5 + (hash3(id + 17.0) - 0.5) * 0.5);
	off -= face * dot(off, face);
	// a hair is longer than it is wide: count less of the way along it
	vec3 along = normalize(run - face * dot(run, face));
	off -= along * dot(off, along) * 0.55;
	float tall = mix(0.55, 1.0, r.x) * mix(0.78, 1.18, clump);
	float t = shell / tall;
	if (t > 1.0 || length(off) > 0.56 * (1.0 - 0.60 * t) * sqrt(thick)) {
		discard;
	}
	vec3 base = texture(coat_map, UV).rgb;
	// where strands are too fine to be told apart, only their average shows: no grain in the distance
	float fine = 1.0 - smoothstep(0.3, 1.8, level);
	float tone = mix(0.82, 1.17, t) * (0.90 + 0.20 * r.y) * (0.95 + 0.07 * clump + 0.03 * patchy);
	ALBEDO = base * mix(1.0, tone, 0.2 + 0.8 * fine);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = 0.82;
	SPECULAR = 0.12;
	AO = mix(1.0, mix(0.72, 1.0, shell), fine);
	AO_LIGHT_AFFECT = 0.25;
	// short hair against the light glows a little at the outline
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO *= 1.0 + 0.30 * edge * t;
	BACKLIGHT = base * (0.04 + 0.38 * edge);
}
