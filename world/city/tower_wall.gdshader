shader_type spatial;
// The wall of a tall building in a city, drawn from nothing but its size: a frame of concrete, bands of windows, upright
// fins, glass from top to bottom, or plaster with windows cut in it. Shops with glass fronts in the ground floor.
// UV: metres along the wall and over the pavement. UV2: length of the wall, height of the building.
// CUSTOM0: height of a storey, which of the five kinds, the building's own number 0..1, 1 where the wall has shops.

uniform float evening = 0.0; // how many of the rooms have a light on, 0 by day
const float GROUND = 4.4;

varying flat vec4 how;
varying vec3 place;
varying vec3 facing;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float box(vec2 at, vec2 low, vec2 high, vec2 soft) {
	vec2 cover = clamp((at - low) / soft + 0.5, 0.0, 1.0) * clamp((high - at) / soft + 0.5, 0.0, 1.0);
	return cover.x * cover.y;
}

void vertex() {
	how = CUSTOM0;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 at = UV;
	vec2 soft = max(fwidth(UV), vec2(0.004));
	float wall = UV2.x;
	float tall = UV2.y;
	float own = how.z;
	int kind = int(how.y + 0.5);
	vec3 out_of = normalize(facing);
	vec3 sight = normalize(place - CAMERA_POSITION_WORLD);
	vec2 slope = clamp(vec2(dot(sight, cross(out_of, vec3(0.0, 1.0, 0.0))), sight.y) / max(abs(dot(sight, out_of)), 0.05), vec2(-5.0), vec2(5.0));

	bool street = at.y < GROUND;
	float storey = street ? GROUND : how.x;
	float level = street ? 0.0 : floor((at.y - GROUND) / storey) + 1.0;
	float up = street ? at.y : mod(at.y - GROUND, storey);
	// Bays divide the wall evenly.
	float about = kind == 0 ? 3.6 : kind == 1 ? 1.6 : kind == 2 ? 1.5 : kind == 3 ? 1.4 : 3.0;
	if (street) about = 4.2;
	float bays = max(floor(wall / about + 0.3), 1.0);
	float wide = wall / bays;
	float bay = clamp(floor(at.x / wide), 0.0, bays - 1.0);
	float x = at.x - (bay + 0.5) * wide;

	// The opening in a bay, how deep it is, and what stands before the wall.
	vec2 low = vec2(-wide * 0.5 + 0.35, 0.95);
	vec2 high = vec2(wide * 0.5 - 0.35, storey - 0.55);
	float deep = 0.45;
	if (kind == 1) { low = vec2(-wide * 0.5 - 1.0, 1.0); high = vec2(wide * 0.5 + 1.0, storey - 0.75); deep = 0.3; }
	if (kind == 2) { low = vec2(-wide * 0.5 + 0.2, 0.35); high = vec2(wide * 0.5 - 0.2, storey + 1.0); deep = 0.55; }
	if (kind == 3) { low = vec2(-wide * 0.5 + 0.03, 0.03); high = vec2(wide * 0.5 - 0.03, storey - 0.03); deep = 0.04; }
	if (kind == 4) { low = vec2(-0.8, 0.95); high = vec2(0.8, storey - 0.7); deep = 0.22; }
	bool shops = street && how.w > 0.5;
	if (street) {
		low = shops ? vec2(-wide * 0.5 + 0.22, 0.12) : vec2(-1.0, 1.0);
		high = shops ? vec2(wide * 0.5 - 0.22, 3.0) : vec2(1.0, 3.0);
		deep = 0.5;
	}
	vec2 here = vec2(x, up);
	bool solid = tall - at.y < 1.1 || (wall < 2.2 && kind != 3);
	float hole = solid ? 0.0 : box(here, low, high, soft);
	vec2 back = here + slope * deep;
	float pane = box(back, low, high, soft);

	vec3 paint = COLOR.rgb;
	float streaks = noise(vec2(at.x * 1.7 + own * 91.0, at.y * 0.12));
	float grime = 0.20 * streaks + 0.10 * noise(at * 0.4 + own * 40.0);
	grime += 0.12 * smoothstep(0.35, 0.0, up) * (street ? 0.0 : 1.0);
	vec3 face = paint * (1.0 - grime);
	if (kind == 0 || kind == 1) face *= 1.0 - 0.10 * step(up, 0.95) * step(0.5, hash(vec2(own, 3.0)));
	if (kind == 2) face = mix(face, face * 1.12, step(abs(abs(x) - wide * 0.5), 0.2));
	if (street) face *= 0.88;

	// Glass with frames, blinds in some rooms, the sky in all of it.
	float room = hash(vec2(floor(bay / (kind == 0 || kind == 4 ? 1.0 : 3.0)) + own * 77.0, level + own * 13.0));
	float bars = kind == 0 || kind == 4 ? wide / 3.0 : wide;
	float mullion = 1.0 - smoothstep(0.025, 0.03 + soft.x, abs(fract(back.x / bars + 0.5) - 0.5) * bars);
	float bright = clamp(reflect(sight, out_of).y * 0.8 + 0.35, 0.0, 1.0);
	vec3 tone = mix(vec3(0.02, 0.05, 0.06), mix(vec3(0.02, 0.06, 0.09), vec3(0.09, 0.06, 0.03), step(0.7, hash(vec2(own, 9.0)))), kind == 3 ? 1.0 : 0.4);
	vec3 glass = mix(tone, tone * 2.0 + vec3(0.13, 0.19, 0.25), bright);
	if (room < 0.36 && kind != 3) glass = mix(glass, vec3(0.42, 0.40, 0.34), 0.45 * step(storey * (0.3 + room), up));
	if (room > 0.8) glass *= 0.55;
	glass = mix(glass, vec3(0.30, 0.31, 0.31) * (0.5 + 0.5 * hash(vec2(own, 4.0))), mullion * clamp(0.12 / soft.x, 0.0, 1.0));
	if (kind == 3 && !street) glass = mix(glass, tone * 0.6 + 0.02, step(up, 0.9) * 0.6);
	vec3 glow = vec3(0.0);
	if (shops) {
		// Goods in the window behind the glass, and a painted board above.
		vec2 good = vec2(back.x / 0.35, back.y / 0.55);
		vec2 thing = fract(good) - 0.5;
		float size = 0.2 + 0.25 * hash(floor(good) + own * 9.0);
		vec3 goods = mix(vec3(0.30, 0.27, 0.23), 0.35 + 0.3 * cos(6.28318 * (hash(floor(good) + bay * 7.0 + own * 31.0) + vec3(0.0, 0.33, 0.67))), 0.35);
		goods *= step(max(abs(thing.x), abs(thing.y)), size) * clamp(1.5 - soft.x * 6.0, 0.35, 1.0);
		glass = mix(glass, goods * 0.5 + 0.03, 0.40 * step(0.25, hash(vec2(bay, own))) * step(back.y, 2.3));
		// Every other shop is a roller shutter, or a door that stands open.
		glass = mix(glass, vec3(0.20, 0.215, 0.22) * (0.8 + 0.2 * sin(back.y * 60.0) * clamp(0.03 / soft.y, 0.0, 1.0)), step(0.78, hash(vec2(bay + 3.0, own))));
		float board = box(here, vec2(-wide * 0.5 + 0.1, 3.2), vec2(wide * 0.5 - 0.1, 4.05), soft);
		float which = hash(vec2(floor(bay / 2.0), own * 5.0 + 2.0));
		vec3 colour = which < 0.2 ? vec3(0.45, 0.04, 0.03) : which < 0.4 ? vec3(0.03, 0.12, 0.33) : which < 0.52 ? vec3(0.04, 0.22, 0.08) : which < 0.64 ? vec3(0.60, 0.36, 0.03) : which < 0.8 ? vec3(0.55, 0.54, 0.50) : vec3(0.05, 0.05, 0.055);
		face = mix(face, colour, board * 0.9);
		glow += colour * board * evening * 0.5;
	}
	vec3 reveal = paint * mix(0.42, 0.75, clamp(back.y - low.y, 0.0, 1.0));
	vec3 inside = mix(reveal, glass, pane);
	float lit = step(1.0 - evening * 0.55, room) * hole * pane * (1.0 - mullion);
	glow += lit * mix(vec3(1.0, 0.78, 0.48), vec3(0.80, 0.92, 1.0), step(0.5, fract(room * 17.0))) * 0.8;
	if (shops) glow += hole * pane * evening * vec3(0.9, 0.8, 0.6) * 0.8;
	ALBEDO = mix(face, inside, hole);
	EMISSION = glow;
	ROUGHNESS = mix(0.88, 0.16, hole * pane);
	METALLIC = 0.25 * hole * pane;
	SPECULAR = 0.5;
}
