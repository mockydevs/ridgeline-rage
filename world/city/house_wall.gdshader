shader_type spatial;
render_mode cull_disabled;
// The wall of a house, drawn from nothing but its size: plaster that has seen rain, windows with
// frames and bars, doors, and shops with shutters in the ground floor.
// UV: metres along the wall and over the floor inside. UV2: length of the wall, height of the wall.
// COLOR: the paint, and in its alpha a number that is the house's own, over a half for a side with shops.

uniform float storey = 3.1;

varying flat float own;
varying flat float shop;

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
	float number = round(COLOR.a * 255.0);
	shop = step(132.5, number);
	own = (number - 133.0 * shop) / 120.0;
}

void fragment() {
	vec2 at = UV;
	vec2 soft = max(fwidth(UV), vec2(0.004));
	float wall = UV2.x;
	float tall = UV2.y;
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
			vec3 wood = mix(vec3(0.10, 0.20, 0.30), vec3(0.26, 0.12, 0.07), step(0.5, hash(vec2(own, 8.0))));
			if (level < 0.5 && shops) {
				// A shutter in its frame, rolled down or half up.
				float frame = box(in_bay, vec2(0.0, 1.25), vec2(2.3, 2.5), soft);
				float hole = box(in_bay, vec2(0.0, 1.2), vec2(2.1, 2.4), soft);
				float down = what > 0.55 ? 0.0 : 1.9;
				float ribs = 0.80 + 0.20 * sin(in_bay.y * 78.0) * clamp(0.02 / soft.y, 0.0, 1.0);
				vec3 tin = mix(vec3(0.20, 0.32, 0.42), vec3(0.40, 0.14, 0.10), step(0.6, hash(vec2(own, bay)))) * ribs;
				vec3 inside = vec3(0.035, 0.03, 0.028) + vec3(0.10, 0.07, 0.04) * noise(in_bay * vec2(5.0, 7.0) + bay * 9.0) * step(0.6, in_bay.y);
				colour = mix(colour, paint * 0.62, frame);
				colour = mix(colour, in_bay.y > down ? tin : inside, hole);
				rough = mix(rough, 0.6, hole);
			} else if (level < 0.5 && what > 0.70) {
				float frame = box(in_bay, vec2(0.0, 1.08), vec2(1.06, 2.16), soft);
				float door = box(in_bay, vec2(0.0, 1.04), vec2(0.90, 2.06), soft);
				float panel = box(in_bay, vec2(0.0, 1.5), vec2(0.62, 0.8), soft) + box(in_bay, vec2(0.0, 0.52), vec2(0.62, 0.66), soft);
				colour = mix(colour, wood * 0.55, frame);
				colour = mix(colour, wood * (1.0 - 0.22 * panel), door);
				rough = mix(rough, 0.55, door);
			} else if (what > 0.10) {
				vec2 size = vec2(1.25, 1.15);
				vec2 middle = vec2(0.0, 1.62);
				float frame = box(in_bay, middle, size + 0.14, soft);
				float glass = box(in_bay, middle, size, soft);
				float sill = box(in_bay, middle - vec2(0.0, 0.67), vec2(1.55, 0.08), soft);
				float shade = box(in_bay, middle - vec2(0.0, 0.80), vec2(1.5, 0.18), soft + vec2(0.05, 0.12));
				float bars = 0.0;
				for (int n = -2; n <= 2; n++) {
					bars = max(bars, box(in_bay, middle + vec2(float(n) * 0.25, 0.0), vec2(n == 0 ? 0.06 : 0.018, size.y), soft));
				}
				bars = max(bars, box(in_bay, middle + vec2(0.0, 0.2), vec2(size.x, 0.045), soft));
				// Curtains behind, and sky in the panes towards the top.
				float curtain = step(abs(in_bay.x), size.x * 0.5) * step(size.x * (0.16 + 0.3 * what), abs(in_bay.x));
				vec3 cloth = 0.5 + 0.4 * cos(6.28318 * (what * 3.0 + vec3(0.0, 0.3, 0.6)));
				vec3 pane = mix(vec3(0.030, 0.036, 0.042), cloth * 0.22, curtain * 0.8);
				colour *= 1.0 - 0.30 * shade;
				colour = mix(colour, vec3(0.62, 0.60, 0.56) * mix(vec3(1.0), wood * 2.0, step(0.5, own)), frame);
				// The wall is thick: the top of the opening lies in shade.
				pane *= 0.55 + 0.45 * smoothstep(0.0, 0.16, middle.y + size.y * 0.5 - in_bay.y);
				colour = mix(colour, pane, glass);
				colour = mix(colour, vec3(0.16, 0.16, 0.17), bars * glass);
				colour = mix(colour, paint * 0.80, sill);
				rough = mix(rough, 0.12, glass * (1.0 - bars));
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
	SPECULAR = 0.35;
}
