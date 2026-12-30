shader_type spatial;
// The wall of a tall building in a city, drawn from nothing but its size: a frame of concrete, bands of windows, upright
// fins, glass from top to bottom, or plaster with windows cut in it. Shops with glass fronts in the ground floor.
// UV: metres along the wall and over the pavement. UV2: length of the wall, height of the building.
// CUSTOM0: height of a storey, which of the five kinds, the building's own number 0..1, and where the wall has shops which
// side of the house it is, from 1 on. CityTowers.shop_at() counts the shops the same way.
// CUSTOM1: how far the pavement lies over the ground floor at both ends of the wall. On a hill every shop has a floor of its own.

uniform float evening = 0.0; // how many of the rooms have a light on, 0 by day
const float GROUND = 4.4;
uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // 4 by 15 boards
uniform sampler2D windows : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // 4 by 3 rooms, one a trade

varying flat vec4 how;
varying flat vec2 rise;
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
	rise = CUSTOM1.xy;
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

	// Bays divide the wall evenly. Two shop bays side by side may be one shop.
	float many = max(floor(wall / 4.2 + 0.3), 1.0);
	float first = clamp(floor(at.x / wall * many), 0.0, many - 1.0);
	int number = int(round(own * 997.0));
	int pair = int(first) / 2;
	bool both = how.w > 0.5 && (number * 7 + pair * 13 + int(how.w) * 5) % 5 < 2 && float(pair * 2 + 1) < many;
	if (both) first = float(pair * 2);
	float broad = (both ? 2.0 : 1.0) * wall / many;
	float ground = max(mix(rise.x, rise.y, first / many), mix(rise.x, rise.y, first / many + broad / wall));
	bool street = at.y < GROUND + ground;
	float storey = street ? GROUND : how.x;
	float level = street ? 0.0 : floor((at.y - GROUND) / storey) + 1.0;
	float up = street ? at.y - ground : mod(at.y - GROUND, storey);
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
	// Where the shops on a hill reach up into a storey its windows begin higher, or there are none.
	float taken = GROUND + ground - (at.y - up);
	bool cut = false;
	if (!street && taken > 0.05) {
		low.y = max(low.y, taken + 0.3);
		cut = min(high.y, storey) - low.y < 0.8;
	}
	bool solid = cut || tall - at.y < 1.1 || (wall < 2.2 && kind != 3);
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
		int shop = pair * 2 + (both ? 0 : int(bay) % 2) + int(how.w) * 23;
		int which = (number * 11 + shop * 7) % 60;
		bool shut = (number * 3 + shop * 17) % 9 == 0;
		float from = at.x - first * wide; // along the shop
		// The room behind the glass, further in than the frames. From the street the wall is measured from right to left.
		vec2 deeper = clamp((back + slope * 0.5 - low) / (high - low), vec2(0.0), vec2(1.0));
		vec2 cell = vec2(float(which % 12 % 4), float(which % 12 / 4));
		vec2 look = (cell + vec2(mix(0.994, 0.006, deeper.x), 1.0 - mix(0.006, 0.994, deeper.y))) / vec2(4.0, 3.0);
		vec2 across = vec2(wide - 0.44, 2.88) * vec2(4.0, 3.0);
		vec3 stock = textureGrad(windows, look, dFdx(UV) / across, dFdy(UV) / across).rgb;
		// By day a window shows more of the sky than of the room.
		glass = stock * mix(0.62, 0.85, evening) + vec3(0.10, 0.14, 0.18) * bright * (1.0 - evening) * 0.55;
		glow += hole * pane * evening * stock * 0.9;
		// The door: a frame, a rail across, a handle, and a light above it.
		float side = (number + shop) % 2 == 0 ? -1.0 : 1.0;
		vec2 leaf = vec2((back.x - side * (wide * 0.5 - 0.22 - 0.55)), back.y);
		float metal = bay == first ? max(box(leaf, vec2(-0.58, 0.0), vec2(0.58, 2.36), soft) - box(leaf, vec2(-0.49, 0.24), vec2(0.49, 2.26), soft), 0.0) : 0.0;
		metal = max(metal, bay == first ? box(leaf, vec2(-side * 0.40 - 0.02, 0.85), vec2(-side * 0.40 + 0.02, 1.35), soft) : 0.0);
		// Frames round the glass, and a low sill under it.
		metal = max(metal, 1.0 - box(back, low + vec2(0.05, 0.10), high - vec2(0.05, 0.05), soft));
		bool dark = (number + shop) % 3 > 0;
		glass = mix(glass, dark ? vec3(0.035, 0.037, 0.04) : vec3(0.52, 0.53, 0.53), metal);
		glow *= 1.0 - metal;
		if (shut) {
			float ribs = 0.8 + 0.2 * sin(back.y * 60.0) * clamp(0.03 / soft.y, 0.0, 1.0);
			glass = mix(vec3(0.20, 0.215, 0.22), vec3(0.10, 0.17, 0.25), float((number + shop) % 2)) * ribs * (0.8 + 0.3 * noise(back * vec2(1.3, 0.6)));
			glow = vec3(0.0);
		}
		// Its name over the whole of it. The letters keep their shape, the ground of the board goes on.
		float board = box(vec2(from, up), vec2(0.1, 3.16), vec2(broad - 0.1, 4.06), soft);
		float letters = min(broad - 0.2, 4.8);
		vec2 on = vec2((broad * 0.5 - from) / letters + 0.5, (up - 3.61) / (letters * 0.1875) + 0.5);
		vec2 tile = vec2(float(which % 4), float(which / 4));
		vec2 size = letters * vec2(4.0, 0.1875 * 15.0);
		vec2 word = (tile + vec2(clamp(on.x, 0.012, 0.988), 1.0 - clamp(on.y, 0.02, 0.97))) / vec2(4.0, 15.0);
		vec3 colour = textureGrad(signs, word, dFdx(UV) / size, dFdy(UV) / size).rgb;
		float rim = board - box(vec2(from, up), vec2(0.14, 3.20), vec2(broad - 0.14, 4.02), soft);
		face = mix(face, colour * (1.0 - 0.35 * rim) * (1.0 - 0.4 * grime), board);
		glow += colour * board * evening * 0.55;
	}
	vec3 reveal = paint * mix(0.42, 0.75, clamp(back.y - low.y, 0.0, 1.0));
	vec3 inside = mix(reveal, glass, pane);
	float lit = (shops ? 0.0 : 1.0) * step(1.0 - evening * 0.55, room) * hole * pane * (1.0 - mullion);
	glow += lit * mix(vec3(1.0, 0.78, 0.48), vec3(0.80, 0.92, 1.0), step(0.5, fract(room * 17.0))) * 0.8;
	ALBEDO = mix(face, inside, hole);
	EMISSION = glow;
	ROUGHNESS = mix(0.88, 0.16, hole * pane);
	METALLIC = 0.25 * hole * pane;
	SPECULAR = 0.5;
}
