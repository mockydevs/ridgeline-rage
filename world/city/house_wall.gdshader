shader_type spatial;
render_mode cull_disabled;
// The wall of a house, drawn from nothing but its size: plaster that has seen rain, windows with
// frames and bars, doors, and shops with shutters in the ground floor.
// Openings are as deep as a wall: what lies behind the plaster is found along the line of sight.
// UV: metres along the wall and over the floor inside. UV2: length of the wall, height of the wall;
// a length below 0 is the side with the front door, a height below 0 a round hut.
// COLOR: the paint, and in its alpha a number that is the house's own, over a half for a side with shops.

uniform float storey = 3.1;
uniform float evening = 0.0; // how many of the rooms have a light on, 0 by day

varying flat float own;
varying flat float shop;
varying vec3 place;
varying vec3 facing;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 1 inside a box round `middle`, with an edge as wide as a pixel.
float box(vec2 at, vec2 middle, vec2 size, vec2 soft) {
	vec2 d = abs(at - middle) - size * 0.5;
	vec2 cover = clamp(0.5 - d / soft, 0.0, 1.0);
	return cover.x * cover.y;
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float number = round(COLOR.a * 255.0);
	shop = step(132.5, number);
	own = (number - 133.0 * shop) / 120.0;
}

// Paint or the sides of an opening `deep` metres into the wall; w is 1 where one sees its back.
vec4 niche(vec2 at, vec2 slope, float deep, vec2 middle, vec2 size, vec2 soft, vec3 paint) {
	vec2 back = at + slope * deep;
	float seen = box(back, middle, size, soft);
	float above = step(middle.y + size.y * 0.5, back.y);
	float below = step(back.y, middle.y - size.y * 0.5);
	vec3 side = paint * mix(mix(0.52, 0.26, above), 0.92, below);
	return vec4(side, seen);
}

// The light of a room: most have a warm bulb, some a white tube, a few only the television.
vec3 lamp_of(float which) {
	vec3 lamp = which < 0.62 ? vec3(1.0, 0.60, 0.26) : (which < 0.88 ? vec3(0.78, 0.92, 1.0) : vec3(0.30, 0.45, 1.0) * (0.7 + 0.3 * sin(TIME * (5.0 + which * 7.0)) * sin(TIME * 2.3)));
	return lamp * (0.55 + 0.45 * fract(which * 37.0));
}

void fragment() {
	vec3 glow = vec3(0.0);
	vec2 at = UV;
	vec2 soft = max(fwidth(UV), vec2(0.004));
	float wall = abs(UV2.x);
	float tall = abs(UV2.y);
	bool front = UV2.x < 0.0;
	bool hut = UV2.y < 0.0;
	// How far along and up one looks for each metre into the wall.
	vec3 out_of = normalize(facing);
	vec3 sight = normalize(place - CAMERA_POSITION_WORLD);
	vec2 slope = clamp(vec2(dot(sight, cross(out_of, vec3(0.0, 1.0, 0.0))), sight.y) / max(abs(dot(sight, out_of)), 0.05), vec2(-6.0), vec2(6.0));
	vec3 paint = COLOR.rgb;
	// Rain runs down from the top, and mud splashes up from the ground.
	float streaks = noise(vec2(at.x * 2.3 + own * 91.0, at.y * 0.22));
	float dirt = 0.16 * streaks * smoothstep(tall - 3.5, tall, at.y) + 0.10 * noise(at * 0.7 + own * 40.0);
	float splash = (1.0 - smoothstep(0.0, 0.9 + 0.5 * noise(vec2(at.x * 1.7, own * 9.0)), at.y)) * 0.45;
	vec3 colour = paint * (1.0 - dirt);
	colour = mix(colour, vec3(0.30, 0.17, 0.10), splash);
	if (at.y < 0.0) {
		// The foundation: blocks of stone.
		float row = floor(at.y / 0.2);
		vec2 block = vec2(at.x / 0.4 + 0.5 * mod(row, 2.0), at.y / 0.2);
		vec2 edge = min(fract(block), 1.0 - fract(block)) * vec2(0.4, 0.2);
		float joint = 1.0 - min(smoothstep(0.004, 0.014 + soft.x, edge.x), smoothstep(0.004, 0.014 + soft.y, edge.y));
		joint *= clamp(1.0 - soft.y / 0.05, 0.0, 1.0);
		colour = mix(vec3(0.50, 0.46, 0.41) * (0.8 + 0.25 * hash(floor(block))), vec3(0.32, 0.29, 0.26), joint);
	}
	// Many houses have a darker band of oil paint at the foot.
	if (hash(vec2(own, 5.0)) > 0.55 && at.y >= 0.0) {
		colour = mix(colour, paint * vec3(0.62, 0.54, 0.54), clamp((0.95 - at.y) / soft.y, 0.0, 1.0) * 0.85);
	}
	float rough = 0.93;
	float level = floor(at.y / storey);
	float bays = max(floor((wall - 0.8) / 2.9), 0.0);
	if (at.y > 0.0 && bays > 0.0 && at.y < tall - 0.3) {
		float wide = (wall - 0.8) / bays;
		float bay = floor((at.x - 0.4) / wide);
		vec2 in_bay = vec2(at.x - 0.4 - (bay + 0.5) * wide, at.y - level * storey);
		if (bay >= 0.0 && bay < bays && (level + 1.0) * storey <= tall + 0.5) {
			float what = hash(vec2(bay + own * 77.0, level + 3.0));
			bool shops = shop > 0.5;
			float entry = floor(hash(vec2(own, 11.0)) * bays * 0.999);
			bool door_here = level < 0.5 && front && bay == entry;
			bool window_here = hut ? (what > 0.45 && what < 0.8) : what > 0.10;
			vec3 wood = mix(vec3(0.10, 0.20, 0.30), vec3(0.26, 0.12, 0.07), step(0.5, hash(vec2(own, 8.0))));
			if (level < 0.5 && shops) {
				// A shutter in its frame, rolled down or half up, and the shop behind it.
				vec2 middle = vec2(0.0, 1.2);
				vec2 size = vec2(2.1, 2.4);
				float frame = box(in_bay, vec2(0.0, 1.25), vec2(2.3, 2.5), soft);
				float hole = box(in_bay, middle, size, soft);
				float down = what > 0.55 ? 0.0 : 1.9;
				vec4 tin_at = niche(in_bay, slope, 0.12, middle, size, soft, paint);
				vec2 on_tin = in_bay + slope * 0.12;
				float ribs = 0.80 + 0.20 * sin(on_tin.y * 78.0) * clamp(0.02 / soft.y, 0.0, 1.0);
				vec3 tin = mix(vec3(0.20, 0.32, 0.42), vec3(0.40, 0.14, 0.10), step(0.6, hash(vec2(own, bay)))) * ribs;
				// Shelves on the back wall of the shop, with goods in rows.
				vec4 room = niche(in_bay, slope, 1.6, vec2(0.0, 1.35), vec2(2.7, 2.7), soft * 2.0, vec3(0.26, 0.23, 0.19));
				vec2 shelf = in_bay + slope * 1.6;
				vec2 good = vec2(shelf.x / 0.16, shelf.y / 0.42);
				float tall_good = 0.35 + 0.45 * hash(floor(good) + own * 50.0);
				vec3 goods = mix(vec3(0.62, 0.55, 0.45), 0.5 + 0.4 * cos(6.28318 * (hash(floor(good) + bay * 7.0) + vec3(0.0, 0.33, 0.67))), 0.45);
				float there = step(fract(good.y), tall_good) * step(0.10, fract(good.x)) * step(0.4, shelf.y) * step(shelf.y, 2.1);
				vec3 inside = mix(room.rgb * 0.5, mix(vec3(0.11, 0.09, 0.07), goods * 0.48, there * clamp(0.10 / soft.x, 0.0, 1.0)), room.w);
				vec3 behind = on_tin.y > down ? tin : inside;
				colour = mix(colour, paint * 0.62, frame);
				colour = mix(colour, mix(on_tin.y > down ? tin_at.rgb : inside, behind, tin_at.w), hole);
				rough = mix(rough, on_tin.y > down ? 0.6 : 0.95, hole);
				// An open shop is lit: its shelves, and a little of the wall round the door.
				if (evening > 0.0 && down > 0.0) {
					vec3 lamp = lamp_of(hash(vec2(own * 53.0, bay)) * 0.88);
					float bulb = exp(-1.2 * length(shelf - vec2(0.0, 2.1)));
					glow += lamp * (hole * step(on_tin.y, down) * (inside * (1.6 + 4.0 * bulb) + 0.10 * bulb) + (1.0 - hole) * 0.10 * exp(-1.6 * abs(in_bay.y - 1.3)));
				}
			} else if (door_here) {
				vec2 middle = vec2(0.0, 1.04);
				vec2 size = vec2(0.92, 2.06);
				float frame = box(in_bay, vec2(0.0, 1.08), vec2(1.08, 2.18), soft);
				float hole = box(in_bay, middle, size, soft);
				vec4 leaf = niche(in_bay, slope, 0.13, middle, size, soft, wood * 0.8);
				vec2 on = in_bay + slope * 0.13;
				float panel = box(on, vec2(0.0, 1.5), vec2(0.62, 0.8), soft) + box(on, vec2(0.0, 0.52), vec2(0.62, 0.66), soft);
				float rim = panel - box(on, vec2(0.0, 1.5), vec2(0.54, 0.72), soft) - box(on, vec2(0.0, 0.52), vec2(0.54, 0.58), soft);
				float boards = hut ? 0.25 * step(0.92, fract(on.x / 0.15)) : 0.16 * panel + 0.22 * rim;
				float handle = box(on, vec2(0.36, 1.02), vec2(0.035, 0.13), soft);
				vec3 face = mix(wood * (1.0 - boards), vec3(0.55, 0.52, 0.45), handle);
				float step_up = box(in_bay, vec2(0.0, 0.0), vec2(1.3, 0.10), soft);
				colour = mix(colour, wood * 0.55, frame);
				colour = mix(colour, mix(leaf.rgb, face, leaf.w), hole);
				colour = mix(colour, vec3(0.45, 0.43, 0.40), step_up);
				rough = mix(rough, 0.55, hole);
			} else if (window_here) {
				vec2 size = hut ? vec2(0.62, 0.62) : vec2(1.25, 1.15);
				vec2 middle = vec2(0.0, hut ? 1.45 : 1.62);
				float frame = box(in_bay, middle, size + 0.14, soft);
				float glass = box(in_bay, middle, size, soft);
				float sill = box(in_bay, middle - vec2(0.0, size.y * 0.5 + 0.095), vec2(size.x + 0.3, 0.08), soft);
				float shade = box(in_bay, middle - vec2(0.0, size.y * 0.5 + 0.225), vec2(size.x + 0.25, 0.18), soft + vec2(0.05, 0.12));
				// Bars 4 cm in, panes 14 cm in, curtains and the room behind them.
				vec2 on_bars = in_bay + slope * 0.04;
				vec2 on_pane = in_bay + slope * 0.14;
				vec2 on_cloth = in_bay + slope * 0.24;
				vec4 reveal = niche(in_bay, slope, 0.14, middle, size, soft, paint);
				float bars = 0.0;
				for (int n = -2; n <= 2; n++) {
					bars = max(bars, box(on_bars, middle + vec2(float(n) * size.x * 0.2, 0.0), vec2(0.018, size.y + 0.4), soft));
				}
				bars = max(bars, box(on_bars, middle + vec2(0.0, 0.2 * size.y), vec2(size.x + 0.4, 0.022), soft));
				float sash = max(box(on_pane, middle, vec2(0.055, size.y), soft), box(on_pane, middle, size, soft) - box(on_pane, middle, size - 0.09, soft));
				// Curtains behind, and sky in the panes towards the top.
				float curtain = step(size.x * (0.16 + 0.3 * what), abs(on_cloth.x));
				float folds = 0.75 + 0.25 * sin(on_cloth.x * 62.0 + own * 9.0) * clamp(0.03 / soft.x, 0.0, 1.0);
				vec3 cloth = 0.5 + 0.4 * cos(6.28318 * (what * 3.0 + vec3(0.0, 0.3, 0.6)));
				vec3 pane = mix(vec3(0.030, 0.036, 0.042), cloth * 0.34 * folds, curtain * 0.9);
				colour *= 1.0 - 0.30 * shade;
				colour = mix(colour, vec3(0.62, 0.60, 0.56) * mix(vec3(1.0), wood * 2.0, step(0.5, own)), frame);
				// The wall is thick: the top of the opening lies in shade.
				pane *= 0.50 + 0.50 * smoothstep(0.0, 0.22, middle.y + size.y * 0.5 - on_pane.y);
				pane = mix(pane, mix(vec3(0.62, 0.60, 0.56), wood * 1.4, step(0.5, own)) * 0.75, sash);
				colour = mix(colour, mix(reveal.rgb, pane, reveal.w), glass);
				colour = mix(colour, vec3(0.13, 0.13, 0.14), bars * glass);
				colour = mix(colour, paint * 0.80, sill);
				float clear = glass * reveal.w * (1.0 - bars) * (1.0 - sash);
				rough = mix(rough, 0.12, clear);
				float awake = hash(vec2(bay * 3.0 + own * 131.0, level * 7.0 + 1.0));
				if (awake < evening) {
					float bulb = exp(-1.8 * length(on_cloth - middle - vec2(0.0, 0.35)));
					vec3 through = mix(vec3(1.0), (cloth * 0.75 + 0.1) * folds, curtain);
					glow += lamp_of(hash(vec2(awake * 91.0, own))) * through * clear * (0.35 + 0.95 * bulb);
				}
			}
		}
	}
	// The edge of the next floor's slab.
	float slab = abs(at.y - round(at.y / storey) * storey);
	if (at.y > storey * 0.5 && tall > storey * 1.6) {
		colour *= 1.0 - 0.18 * clamp((0.07 - slab) / soft.y, 0.0, 1.0);
	}
	ALBEDO = colour * colour * (colour * 0.305306 + 0.682171) + colour * 0.012522;
	ROUGHNESS = rough;
	EMISSION = glow;
	SPECULAR = 0.35;
}
