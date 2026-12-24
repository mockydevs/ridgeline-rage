'use strict';
// Makes the data of a city centre from OpenStreetMap and SRTM: land, streets, pavements, footprints.
// node world/city/source/bake_city.js <city> <folder with the .hgt and .json files> [picture.png]
// Heights: U.S. Geological Survey SRTM. Streets, buildings, water: © OpenStreetMap contributors.
// No name of anything leaves this file: only shapes, kinds and numbers do.
const fs = require('fs');
const path = require('path');
const { toCountry } = require('../../region/source/country.js');
const { open } = require('../../region/source/geo.js');
const { clamp, smooth, hash } = require('../../region/source/util.js');
const zlib = require('zlib');
const png = require('../../region/source/png.js');

const [, , city, GEO, picture] = process.argv;
const HOME = path.join(__dirname, '../../cities', city);
const place = JSON.parse(fs.readFileSync(path.join(HOME, 'city.json'), 'utf8'));
const [cx, cz] = toCountry(place.centre[0], place.centre[1]).map(Math.round);
const HALF = place.size / 2, LAND = place.land / 2;
const r2 = v => Math.round(v * 100) / 100;

// Carriageway and pavement in metres, by the kind of road; `one` is for one side of a divided street.
const WIDTHS = {
	trunk: { two: 11, one: 7, walk: 2.5 }, primary: { two: 10, one: 7, walk: 2.5 },
	secondary: { two: 10, one: 6.6, walk: 3 }, tertiary: { two: 8, one: 6, walk: 2.4 },
	residential: { two: 7, one: 5, walk: 2 }, unclassified: { two: 6.5, one: 5, walk: 1.8 },
	living_street: { two: 5, one: 4, walk: 1.2 }, service: { two: 4, one: 3.5, walk: 0 },
};
const ON_FOOT = { pedestrian: 5, footway: 2, path: 1.6, steps: 2 };

const elements = JSON.parse(fs.readFileSync(path.join(GEO, place.osm), 'utf8')).elements.filter(e => e.type === 'way' && e.tags && e.geometry);
const local = e => e.geometry.filter(Boolean).map(p => { const c = toCountry(p.lat, p.lon); return [c[0] - cx, c[1] - cz]; });
const inside = (p, by) => Math.abs(p[0]) <= by && Math.abs(p[1]) <= by;
const area = l => { let s = 0; for (let i = 0; i < l.length; i++) { const a = l[i], b = l[(i + 1) % l.length]; s += a[0] * b[1] - b[0] * a[1]; } return s / 2; };
const middle = l => { const a = area(l) || 1e-9; let x = 0, z = 0; for (let i = 0; i < l.length; i++) { const p = l[i], q = l[(i + 1) % l.length], c = p[0] * q[1] - q[0] * p[1]; x += (p[0] + q[0]) * c; z += (p[1] + q[1]) * c; } return [x / 6 / a, z / 6 / a]; };
const contains = (l, p) => { let on = false; for (let i = 0, j = l.length - 1; i < l.length; j = i++) if ((l[i][1] > p[1]) !== (l[j][1] > p[1]) && p[0] < (l[j][0] - l[i][0]) * (p[1] - l[i][1]) / (l[j][1] - l[i][1]) + l[i][0]) on = !on; return on; };
const toSegment = (p, a, b) => { const dx = b[0] - a[0], dz = b[1] - a[1], t = clamp(((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz || 1e-9), 0, 1); return Math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dz); };
// Closed ring: no doubled end, no point nearer than 0.3 m to the last or on a straight line, clockwise from above.
function ring(l) {
	let out = l.filter((p, i) => i === 0 || Math.hypot(p[0] - l[i - 1][0], p[1] - l[i - 1][1]) > 0.3);
	while (out.length > 3 && Math.hypot(out[0][0] - out[out.length - 1][0], out[0][1] - out[out.length - 1][1]) < 0.3) out.pop();
	out = out.filter((p, i) => { const a = out[(i + out.length - 1) % out.length], b = out[(i + 1) % out.length]; return toSegment(p, a, b) > 0.08; });
	return area(out) < 0 ? out.reverse() : out;
}

// Buildings.
const shapes = [];
for (const e of elements) {
	if (!e.tags.building || e.tags.building === 'no') continue;
	const shape = ring(local(e));
	if (shape.length < 3 || area(shape) < 9 || !shape.some(p => inside(p, HALF))) continue;
	shapes.push({ id: e.id, tags: e.tags, shape, size: area(shape), at: middle(shape) });
}
shapes.sort((a, b) => b.size - a.size || a.id - b.id);
const buildings = shapes.filter((b, i) => !shapes.slice(0, i).some(o => contains(o.shape, b.at))); // drawn twice in the map

// Streets.
const streets = [], walks = [];
for (const e of elements) {
	const kind = (e.tags.highway || '').replace('_link', ''), line = local(e);
	if (!line.some(p => inside(p, LAND)) || line.length < 2) continue;
	const w = WIDTHS[kind], one = /^(yes|-1)$/.test(e.tags.oneway) || e.tags.junction === 'roundabout';
	if (w) streets.push({ kind, one, round: e.tags.junction === 'roundabout', back: e.tags.oneway === '-1', width: one ? w.one : w.two, walk: w.walk, line, bridge: !!e.tags.bridge });
	else if (ON_FOOT[kind]) {
		const loop = e.tags.area === 'yes' && Math.hypot(line[0][0] - line[line.length - 1][0], line[0][1] - line[line.length - 1][1]) < 0.5;
		walks.push({ kind, width: ON_FOOT[kind], line: loop ? ring(line) : line, area: loop });
	}
}
// Houses stand where they stand: where a street would run into them it is narrower, pavement first.
let narrowed = 0;
for (const s of streets) {
	let room = Infinity;
	for (const b of buildings) for (let i = 1; i < s.line.length; i++) {
		if (Math.abs(b.at[0] - s.line[i][0]) > 260 || Math.abs(b.at[1] - s.line[i][1]) > 260) continue;
		for (let k = 0; k < b.shape.length; k++) {
			room = Math.min(room, toSegment(b.shape[k], s.line[i - 1], s.line[i]));
			const p = b.shape[k], q = b.shape[(k + 1) % b.shape.length];
			for (const end of [s.line[i - 1], s.line[i]]) room = Math.min(room, toSegment(end, p, q));
		}
	}
	const want = s.width / 2 + s.walk;
	if (room >= want) continue;
	narrowed++;
	s.walk = Math.max(0, Math.min(s.walk, room - s.width / 2));
	if (s.walk < 0.6) s.walk = 0;
	s.width = clamp(2 * (room - s.walk), 3, s.width);
}

const areas = [];
for (const e of elements) {
	const t = e.tags, line = local(e);
	const kind = t.natural === 'water' ? 'water' : /park|garden|pitch|playground/.test(t.leisure) || /grass|recreation_ground|cemetery|forest/.test(t.landuse) || /wood|scrub|grassland/.test(t.natural) ? 'green' : t.amenity === 'parking' || t.landuse === 'railway' ? 'yard' : null;
	if (kind && line.length > 3 && line.some(p => inside(p, LAND)) && Math.hypot(line[0][0] - line[line.length - 1][0], line[0][1] - line[line.length - 1][1]) < 0.5) areas.push({ kind, shape: ring(line).map(p => p.map(r2)) });
}
const lawn = p => areas.some(a => a.kind === 'green' && contains(a.shape, p));

// The two sides of one street, drawn as two lines with hardly a gap: one road, with a line between them.
const joins = [], lines = [];
const onto = (p, s) => { let best = [Infinity]; for (let i = 1; i < s.line.length; i++) { const a = s.line[i - 1], b = s.line[i], dx = b[0] - a[0], dz = b[1] - a[1], l = Math.hypot(dx, dz) || 1e-9, t = clamp(((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l / l, 0, 1), q = [a[0] + t * dx, a[1] + t * dz], d = Math.hypot(p[0] - q[0], p[1] - q[1]); if (d < best[0]) best = [d, q, [dx / l, dz / l]]; } return best; };
const single = streets.filter(s => s.one && !s.round);
for (const s of single) for (let i = 1; i < s.line.length; i++) {
	const a = s.line[i - 1], b = s.line[i], len = Math.hypot(b[0] - a[0], b[1] - a[1]), way = [(b[0] - a[0]) / len, (b[1] - a[1]) / len];
	for (let at = 0; at < len; at += 1.5) {
		const p = [a[0] + way[0] * at, a[1] + way[1] * at];
		for (const o of single) {
			if (o === s) continue;
			const [d, q, along] = onto(p, o);
			if (d < 2 || d > (s.width + o.width) / 2 + 1.5 || along[0] * way[0] + along[1] * way[1] > -0.9) continue;
			joins.push([p, q]);
			const m = [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2];
			if (streets.indexOf(s) < streets.indexOf(o) && streets.every(x => x === s || x === o || (x.one && !x.round && onto(m, x)[0] < 6) || onto(m, x)[0] > x.width / 2 + 1.5)) lines.push([r2(m[0]), r2(m[1]), r2(way[0]), r2(way[1])]);
		}
	}
}

// What a building is, from its tags where they say it, else from its size and where it stands.
const lead = streets.filter(s => /trunk|primary|secondary/.test(s.kind));
const near = (p, list) => list.reduce((m, s) => { for (let i = 1; i < s.line.length; i++) m = Math.min(m, toSegment(p, s.line[i - 1], s.line[i])); return m; }, Infinity);
const made = buildings.map(b => {
	const t = b.tags, luck = hash(b.id % 100003, 7, place.seed), main = near(b.at, lead) - Math.sqrt(b.size) / 2, any = near(b.at, streets) - Math.sqrt(b.size) / 2;
	let kind = /school|college|university|hospital|church|mosque|temple|place_of_worship|townhall|police|courthouse|library/.test([t.amenity, t.building].join()) ? 'public'
		: t.amenity === 'marketplace' ? 'market' : /warehouse|industrial|shed|hangar/.test(t.building) ? 'godown'
			: /house|residential|detached|hut/.test(t.building) ? 'house' : /apartments|hotel/.test(t.building) || t.tourism === 'hotel' ? 'flats'
				: t.office || t.amenity === 'bank' ? 'office' : null;
	// In grounds of its own, away from the main streets, people live.
	if (!kind && main > 22 && b.size >= 30 && lawn(b.at)) kind = b.size > 260 ? 'flats' : 'house';
	if (!kind) kind = b.size < 30 ? 'kiosk' : main < 22 ? (b.size > 900 && luck > 0.6 ? 'office' : 'shops') : any < 14 ? (b.size > 1600 ? 'godown' : 'shops') : b.size > 700 ? 'godown' : 'house';
	const known = parseInt(t['building:levels'], 10);
	const guess = { kiosk: 1, market: 1, godown: 1, house: 1, public: 2, flats: lawn(b.at) ? 2 : 4, office: 3 + Math.floor(luck * 4), shops: main < 22 ? 2 + (luck > 0.55) : 1 + (luck > 0.45) + (luck > 0.88) }[kind];
	return { shape: b.shape.map(p => p.map(r2)), floors: known > 0 ? known : guess, known: known > 0, kind, seed: Math.floor(hash(b.id % 100003, 3, place.seed) * 65536) };
});

const rails = elements.filter(e => /^(rail|narrow_gauge|disused)$/.test(e.tags.railway || '')).map(local).filter(l => l.some(p => inside(p, LAND)));

// Land. The survey saw roofs and trees too: the lowest post around counts, then all is smoothed.
const geo = open(GEO, place, true), STEP = 8, n = place.land / STEP + 1, raw = [];
const REACH = 5, m = n + 2 * REACH * 4, off = -LAND - REACH * 4 * STEP;
for (let z = 0; z < m; z++) for (let x = 0; x < m; x++) raw.push(geo.elevation(off + x * STEP, off + z * STEP));
const pass = (src, fn) => { let a = src; for (const [dx, dz] of [[1, 0], [0, 1]]) a = a.map((_, i) => { const x = i % m, z = (i / m) | 0, v = []; for (let k = -REACH * 2; k <= REACH * 2; k++) v.push([a[clamp(z + dz * k, 0, m - 1) * m + clamp(x + dx * k, 0, m - 1)], k]); return fn(v); }); return a; };
const low = pass(raw, v => { const s = v.filter(p => Math.abs(p[1]) <= REACH).map(p => p[0]).sort((a, b) => a - b); return s[2]; });
const soft = pass(low, v => { let s = 0, w = 0; for (const [h, k] of v) { const g = Math.exp(-k * k / 40); s += h * g; w += g; } return s / w; });
const heights = [];
for (let z = 0; z < n; z++) for (let x = 0; x < n; x++) heights.push(r2(soft[(z + REACH * 4) * m + x + REACH * 4]));
let steep = 0;
for (let i = 0; i < heights.length; i++) { if (i % n < n - 1) steep = Math.max(steep, Math.abs(heights[i + 1] - heights[i]) / STEP); if (i + n < heights.length) steep = Math.max(steep, Math.abs(heights[i + n] - heights[i]) / STEP); }

const OUT = path.join(HOME, 'map_data');
fs.mkdirSync(OUT, { recursive: true });

// Signed distances in metres, below zero inside, on a square grid of points over the whole land.
const FAR = 4;
function field(count, step, first, draw) {
	const out = new Float32Array(count * count).fill(FAR);
	const each = (l, by, fn) => {
		const at = v => (v - first) / step;
		const x0 = Math.max(0, Math.floor(at(Math.min(...l.map(p => p[0])) - by))), x1 = Math.min(count - 1, Math.ceil(at(Math.max(...l.map(p => p[0])) + by)));
		const z0 = Math.max(0, Math.floor(at(Math.min(...l.map(p => p[1])) - by))), z1 = Math.min(count - 1, Math.ceil(at(Math.max(...l.map(p => p[1])) + by)));
		for (let z = z0; z <= z1; z++) for (let x = x0; x <= x1; x++) { const d = fn([first + x * step, first + z * step]), i = z * count + x; if (d < out[i]) out[i] = d; }
	};
	draw({
		band: (l, half) => { for (let i = 1; i < l.length; i++) each([l[i - 1], l[i]], half + FAR, p => toSegment(p, l[i - 1], l[i]) - half); },
		fill: l => each(l, FAR, p => { let d = Infinity; for (let i = 0; i < l.length; i++) d = Math.min(d, toSegment(p, l[i], l[(i + 1) % l.length])); return contains(l, p) ? -d : d; }),
	});
	return out;
}
const DRAW = {
	road: f => { streets.forEach(s => f.band(s.line, s.width / 2)); joins.forEach(j => f.band(j, 2)); },
	green: f => areas.forEach(a => a.kind === 'green' && f.fill(a.shape)),
	yard: f => { areas.forEach(a => a.kind === 'yard' && f.fill(a.shape)); walks.forEach(w => w.area ? f.fill(w.line) : f.band(w.line, w.width / 2)); },
	// The island of a roundabout is raised like the pavements.
	walk: f => streets.forEach(s => { if (s.walk) f.band(s.line, s.width / 2 + s.walk); if (s.round) f.fill(ring(s.line)); }),
};
const FINE = 0.5, wide = place.land / FINE, cells = Buffer.alloc(wide * wide * 4);
Object.values(DRAW).forEach((draw, c) => field(wide, FINE, -LAND + FINE / 2, draw).forEach((d, i) => { cells[i * 4 + c] = clamp(Math.round((d / FAR + 1) * 127.5), 0, 255); }));
fs.writeFileSync(path.join(OUT, 'fields.bin'), png.encode(wide, wide, cells, 4));

// Pavements as slabs: triangles seen from above, and the kerb as segments with the slab on their right.
// Sorted into tiles of 128 m. Each point is two 16-bit numbers, in 1/60 m.
const side = place.land + 1, road1 = field(side, 1, -LAND, DRAW.road), walk1 = field(side, 1, -LAND, DRAW.walk);
const slab = walk1.map((w, i) => Math.max(w, -road1[i])), CHUNK = 128, across = place.land / CHUNK;
const tiles = Array.from({ length: across * across }, () => ({ faces: [], kerbs: [] }));
for (let z = 0; z < place.land; z++) for (let x = 0; x < place.land; x++) {
	const corners = [[x, z], [x + 1, z], [x + 1, z + 1], [x, z + 1]], v = corners.map(c => slab[c[1] * side + c[0]]);
	if (v.every(d => d >= 0)) continue;
	const poly = [], tile = tiles[Math.floor(z / CHUNK) * across + Math.floor(x / CHUNK)];
	for (let k = 0; k < 4; k++) {
		const a = corners[k], b = corners[(k + 1) % 4], da = v[k], db = v[(k + 1) % 4];
		if (da < 0) poly.push([a[0], a[1], 0]);
		if (da < 0 !== db < 0) { const t = da / (da - db); poly.push([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, da < 0 ? 1 : 2]); }
	}
	for (let k = 1; k < poly.length - 1; k++) if (area([poly[0], poly[k], poly[k + 1]]) > 1e-4) tile.faces.push(poly[0], poly[k], poly[k + 1]);
	poly.forEach((p, k) => { const q = poly[(k + 1) % poly.length]; if (p[2] === 1 && q[2] === 2 && Math.hypot(p[0] - q[0], p[1] - q[1]) > 0.02) tile.kerbs.push(p, q); });
}
const words = new Int16Array(tiles.flatMap(t => [...t.faces, ...t.kerbs]).flatMap(p => [Math.round((p[0] - LAND) * 60), Math.round((p[1] - LAND) * 60)]));
fs.writeFileSync(path.join(OUT, 'pavements.bin'), zlib.deflateSync(Buffer.from(words.buffer), { level: 9 }));

// The broken white middle line of streets with two ways, not across junctions: x, z and direction.
const dashes = lines.filter(d => inside(d, LAND - 2));
for (const s of streets) {
	if (s.one || s.width < 6.4 || !/trunk|primary|secondary|tertiary|residential/.test(s.kind)) continue;
	let done = 0, next = 3;
	for (let i = 1; i < s.line.length; i++) {
		const a = s.line[i - 1], b = s.line[i], len = Math.hypot(b[0] - a[0], b[1] - a[1]);
		for (; next < done + len; next += 7) {
			const t = (next - done) / len, p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
			if (inside(p, LAND - 2) && streets.every(o => o === s || near(p, [o]) > o.width / 2 + 1.5)) dashes.push([r2(p[0]), r2(p[1]), r2((b[0] - a[0]) / len), r2((b[1] - a[1]) / len)]);
		}
		done += len;
	}
}
const rounded = l => l.map(p => p.map(r2));
fs.writeFileSync(path.join(OUT, 'city_map.json'), JSON.stringify({
	size: place.size, land: place.land, offset: [cx, cz], step: STEP, columns: n, heights,
	streets: streets.map(s => ({ kind: s.kind, one: s.one, round: s.round, bridge: s.bridge, width: r2(s.width), walk: r2(s.walk), line: rounded(s.back ? [...s.line].reverse() : s.line) })),
	walks: walks.map(w => ({ ...w, line: rounded(w.line) })), rails: rails.map(rounded), areas, buildings: made, dashes,
	fields: { size: wide, step: FINE, far: FAR }, pavements: { tile: CHUNK, scale: 60, bytes: words.byteLength, tiles: tiles.map(t => [t.faces.length, t.kerbs.length]) },
}) + '\n');
const count = (l, k) => JSON.stringify(l.reduce((o, x) => (o[x[k]] = (o[x[k]] || 0) + 1, o), {}));
console.log(`${city}: ${(fs.statSync(path.join(OUT, 'city_map.json')).size / 1e6).toFixed(2)} MB; land ${Math.min(...heights)} to ${Math.max(...heights)} m, steepest ${(steep * 100).toFixed(1)}%`);
console.log(`${made.length} buildings ${count(made, 'kind')}, floors ${count(made, 'floors')}, ${made.filter(b => b.known).length} known; ${shapes.length - buildings.length} drawn twice`);
console.log(`fields ${(fs.statSync(path.join(OUT, 'fields.bin')).size / 1e6).toFixed(2)} MB, pavements ${(fs.statSync(path.join(OUT, 'pavements.bin')).size / 1e6).toFixed(2)} MB with ${tiles.reduce((s, t) => s + t.faces.length / 3, 0)} triangles, ${dashes.length} dashes`);
console.log(`${streets.length} streets ${count(streets, 'kind')}, ${narrowed} narrowed; ${walks.length} walks, ${rails.length} rails, ${areas.length} areas`);

if (picture) {
	const S = 1400, k = S / place.size, img = Buffer.alloc(S * S * 3);
	const far = l => l.every(p => !inside(p, HALF + 20));
	const paint = (test, box, c) => { const [x0, z0, x1, z1] = box.map(v => Math.round((v + HALF) * k)); for (let z = Math.max(0, z0); z < Math.min(S, z1 + 1); z++) for (let x = Math.max(0, x0); x < Math.min(S, x1 + 1); x++) if (test([(x + 0.5) / k - HALF, (z + 0.5) / k - HALF])) c.forEach((v, i) => img[(z * S + x) * 3 + i] = v); };
	const box = (l, by) => [Math.min(...l.map(p => p[0])) - by, Math.min(...l.map(p => p[1])) - by, Math.max(...l.map(p => p[0])) + by, Math.max(...l.map(p => p[1])) + by];
	const fill = (l, c) => far(l) || paint(p => contains(l, p), box(l, 0), c);
	const band = (l, half, c) => { for (let i = 1; i < l.length; i++) if (!far([l[i - 1], l[i]])) paint(p => toSegment(p, l[i - 1], l[i]) <= half, box([l[i - 1], l[i]], half), c); };
	paint(() => true, [-HALF, -HALF, HALF, HALF], [205, 190, 165]);
	for (const a of areas) fill(a.shape, { water: [130, 175, 205], green: [165, 190, 130], yard: [185, 180, 172] }[a.kind]);
	for (const s of streets) if (s.walk) band(s.line, s.width / 2 + s.walk, [222, 216, 205]);
	for (const w of walks) w.area ? fill(w.line, [222, 216, 205]) : band(w.line, w.width / 2, [222, 216, 205]);
	for (const s of streets) band(s.line, s.width / 2, [88, 90, 96]);
	for (const l of rails) band(l, 0.8, [60, 50, 45]);
	const tone = { shops: [205, 120, 80], office: [110, 130, 175], public: [170, 110, 150], market: [215, 170, 60], godown: [140, 120, 105], house: [180, 150, 120], flats: [120, 150, 130], kiosk: [90, 160, 90] };
	for (const b of made) fill(b.shape, tone[b.kind].map(c => clamp(c * (0.8 + 0.09 * b.floors), 0, 255)));
	fs.mkdirSync(path.dirname(picture), { recursive: true });
	fs.writeFileSync(picture, png.encode(S, S, img, 3));
}
