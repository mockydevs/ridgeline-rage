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
const LANE = 3.5; // m, as RoadNet.LANE
const ON_FOOT = { pedestrian: 5, footway: 2, path: 1.6, steps: 2 };

const everything = JSON.parse(fs.readFileSync(path.join(GEO, place.osm), 'utf8')).elements;
const elements = everything.filter(e => e.type === 'way' && e.tags && e.geometry);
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
// One with a courtyard is a relation of several lines; the outer ones, laid end to end, are its outline.
const outlines = e => {
	const parts = (e.members || []).filter(m => m.role === 'outer' && m.geometry).map(m => m.geometry.filter(Boolean)), same = (p, q) => p.lat === q.lat && p.lon === q.lon, out = [];
	while (parts.length) {
		const line = parts.shift();
		for (let i; !same(line[0], line[line.length - 1]) && (i = parts.findIndex(o => [o[0], o[o.length - 1]].some(p => same(p, line[line.length - 1])))) >= 0;) {
			const [next] = parts.splice(i, 1);
			line.push(...(same(next[0], line[line.length - 1]) ? next : next.reverse()).slice(1));
		}
		out.push({ id: e.id, tags: e.tags, geometry: line });
	}
	return out;
};
const courts = everything.filter(e => e.type === 'relation' && e.tags && e.tags.building).flatMap(outlines);
for (const e of [...elements, ...courts]) {
	if (!e.tags.building || e.tags.building === 'no') continue;
	const shape = ring(local(e));
	if (shape.length < 3 || area(shape) < 9 || !shape.some(p => inside(p, HALF))) continue;
	shapes.push({ id: e.id, tags: e.tags, shape, size: area(shape), at: middle(shape) });
}
shapes.sort((a, b) => b.size - a.size || a.id - b.id);
// An outline without a word about it, drawn round several houses of which one has a name, is a plot and not a house.
const late = new Set(courts.map(e => e.id));
const bare = t => Object.keys(t).every(k => k === 'building' || k === 'layer') && t.building === 'yes';
for (let i = shapes.length - 1; i >= 0; i--) {
	const within = bare(shapes[i].tags) ? shapes.filter((o, j) => j > i && contains(shapes[i].shape, o.at)) : [];
	if (within.length > 1 && within.some(o => o.tags.name)) within.forEach(o => late.add(o.id));
	if (within.length > 1 && within.some(o => o.tags.name)) console.log(`plot ${shapes.splice(i, 1)[0].id} left out, ${within.length} houses stand on it`);
}
// The houses inside an old fort belong to it, see sea_fort.gd.
const fort = place.fort && ring(place.fort.ring);
const buildings = shapes.filter((b, i) => !(fort && (contains(fort, b.at) || b.shape.some(p => contains(fort, p)))) && !shapes.slice(0, i).some(o => contains(o.shape, b.at))); // drawn twice in the map
// The game draws lots house by house: those that were missing at first come last, so that all others keep their verandas.
buildings.sort((a, b) => late.has(a.id) - late.has(b.id));

// Streets.
const streets = [], walks = [];
for (const e of elements) {
	const kind = (e.tags.highway || '').replace('_link', ''), line = local(e);
	if (!line.some(p => inside(p, LAND)) || line.length < 2) continue;
	const w = WIDTHS[kind], one = /^(yes|-1)$/.test(e.tags.oneway) || e.tags.junction === 'roundabout';
	if (w) {
		const round = e.tags.junction === 'roundabout', lanes = place.core && kind !== 'service' ? +e.tags.lanes || 0 : 0;
		// In a big city a street is as wide as its lanes, where the map counts them.
		const width = Math.max(one ? w.one : w.two, lanes * LANE);
		streets.push({ kind, one, round, back: e.tags.oneway === '-1', width, walk: w.walk, line, bridge: !!e.tags.bridge, abreast: place.core && one && !round ? lanes || Math.floor(width / 3.3) : 0 });
	}
	else if (ON_FOOT[kind]) {
		const loop = e.tags.area === 'yes' && Math.hypot(line[0][0] - line[line.length - 1][0], line[0][1] - line[line.length - 1][1]) < 0.5;
		walks.push({ kind, width: ON_FOOT[kind], line: loop ? ring(line) : line, area: loop });
	}
}
// Streets of our own, where the map has a gap that is none in life: {kind, width, walk, line, causeway: m over the lake where it is built up}.
for (const s of place.added || []) streets.push({ kind: s.kind, one: false, round: false, back: false, width: s.width, walk: s.walk, line: s.line, bridge: false });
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
	s.width = clamp(2 * (room - s.walk), place.narrowest || 3, s.width);
}
// Where a town is drawn so tightly that this leaves only a path, streets keep the width the place
// asks for and the few houses in the way step back.
let moved = 0;
const yards = new Set(courts.map(e => e.id));
if (place.narrowest) for (const b of buildings) {
	const was = b.at;
	// A great building with a courtyard gives way only at the corner that is too near.
	if (yards.has(b.id)) for (const s of streets) for (let i = 1; i < s.line.length; i++) b.shape = b.shape.map(c => {
		const [p, q] = [s.line[i - 1], s.line[i]], dx = q[0] - p[0], dz = q[1] - p[1], t = clamp(((c[0] - p[0]) * dx + (c[1] - p[1]) * dz) / (dx * dx + dz * dz || 1e-9), 0, 1);
		const off = [c[0] - p[0] - t * dx, c[1] - p[1] - t * dz], far = Math.hypot(...off) || 1, want = s.width / 2 + 0.2;
		return far < want ? [c[0] + off[0] / far * (want - far), c[1] + off[1] / far * (want - far)] : c;
	});
	for (let pass = 0; pass < 6; pass++) {
		let deep = 0.02, by = null;
		for (const s of streets) for (let i = 1; i < s.line.length; i++) {
			const [p, q] = [s.line[i - 1], s.line[i]], dx = q[0] - p[0], dz = q[1] - p[1], l = dx * dx + dz * dz || 1e-9;
			for (const c of b.shape) {
				const t = clamp(((c[0] - p[0]) * dx + (c[1] - p[1]) * dz) / l, 0, 1), into = s.width / 2 + 0.15 - Math.hypot(c[0] - p[0] - t * dx, c[1] - p[1] - t * dz);
				if (into <= deep) continue;
				const m = [b.at[0] - p[0] - t * dx, b.at[1] - p[1] - t * dz], len = Math.hypot(...m) || 1;
				deep = into; by = [m[0] / len * into, m[1] / len * into];
			}
		}
		if (!by) break;
		b.shape = b.shape.map(c => [c[0] + by[0], c[1] + by[1]]);
		b.at = [b.at[0] + by[0], b.at[1] + by[1]];
	}
	// Wedged between two lanes in a big city, where no step helps: it is as small as the room there.
	const wedged = () => streets.some(s => s.line.some((q, i) => i > 0 && b.shape.some(c => toSegment(c, s.line[i - 1], q) < s.width / 2 + 0.1)));
	for (let n = 0; place.core && n < 8 && wedged(); n++) b.shape = b.shape.map(c => [b.at[0] + (c[0] - b.at[0]) * 0.88, b.at[1] + (c[1] - b.at[1]) * 0.88]);
	if (b.at !== was) { moved++; b.far = Math.hypot(b.at[0] - was[0], b.at[1] - was[1]); }
}
if (moved) console.log(`${moved} houses moved off the streets, the farthest ${Math.max(...buildings.map(b => b.far || 0)).toFixed(1)} m`);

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
const asMade = b => {
	const t = b.tags, luck = hash(b.id % 100003, 7, place.seed), main = near(b.at, lead) - Math.sqrt(b.size) / 2, any = near(b.at, streets) - Math.sqrt(b.size) / 2;
	let kind = /school|college|university|hospital|church|mosque|temple|place_of_worship|townhall|police|courthouse|library/.test([t.amenity, t.building].join()) ? 'public'
		: t.amenity === 'marketplace' ? 'market' : /warehouse|industrial|shed|hangar/.test(t.building) ? 'godown'
			: /house|residential|detached|hut/.test(t.building) ? 'house' : /apartments|hotel/.test(t.building) || t.tourism === 'hotel' ? 'flats'
				: t.office || t.amenity === 'bank' ? 'office' : null;
	// In grounds of its own, away from the main streets, people live.
	if (!kind && main > 22 && b.size >= 30 && lawn(b.at)) kind = b.size > 260 ? 'flats' : 'house';
	if (!kind) kind = b.size < 30 ? 'kiosk' : main < 22 ? (b.size > 900 && luck > 0.6 ? 'office' : 'shops') : any < 14 ? (b.size > 1600 ? 'godown' : 'shops') : b.size > 700 ? 'godown' : 'house';
	// What was read elsewhere about a building the map says too little of: {at, floors, high: m}.
	const read = (place.known || []).find(k => contains(b.shape, k.at)) || {};
	const tall = read.high || parseFloat(t.height) || 0, said = parseInt(t['building:levels'], 10);
	const known = read.floors || said || (tall > 6 ? Math.max(1, Math.round(tall / 3.5)) : 0);
	const guess = { kiosk: 1, market: 1, godown: 1, house: 1, public: 2, flats: lawn(b.at) ? 2 : 4, office: 3 + Math.floor(luck * 4), shops: main < 22 ? 2 + (luck > 0.55) : 1 + (luck > 0.45) + (luck > 0.88) }[kind]
		// The middle of a big city: "core": { within: m of its centre, floors: the fewest and most of a big block }.
		+ (place.old && /shops|house|flats/.test(kind) && Math.hypot(b.at[0] - place.old[0], b.at[1] - place.old[1]) < place.old[2] ? Math.max(0, 2 - { shops: main < 22 ? 2 : 1, house: 1, flats: 3 }[kind]) + (luck > 0.8 && kind === 'house') : 0)
		+ (place.core && /shops|office|flats/.test(kind) && b.size > 110 && Math.hypot(...b.at) < place.core.within ? Math.floor((b.size > 260 ? 1 : 0.5) * (place.core.floors[0] - 2 + luck * (place.core.floors[1] - place.core.floors[0]))) : 0);
	const high = tall > 6 && Math.abs(tall / known - 3.2) > 0.15 && tall / known > 2.4 && tall / known < 7 ? { high: r2(tall) } : {}, paint = /^#[0-9a-f]{6}$/i.test(t['building:colour'] || '') ? { paint: t['building:colour'].slice(1).toLowerCase() } : {};
	return { shape: b.shape.map(p => p.map(r2)), floors: known > 0 ? known : guess, known: known > 0, ...high, ...paint, kind, seed: Math.floor(hash(b.id % 100003, 3, place.seed) * 65536) };
};
const made = buildings.map(asMade);

// Roads on piers over the streets: each a line with its width, and at each end whether it comes down to the ground there.
const viaducts = elements.filter(e => /^motorway/.test(e.tags.highway || '')).map(e => ({ link: /link/.test(e.tags.highway), up: !!e.tags.bridge, layer: parseInt(e.tags.layer, 10) || 0, line: local(e) })).filter(v => v.line.some(p => inside(p, LAND)))
	.map(v => ({ ...v, width: v.link ? 5 : 9.4, line: v.line.map(p => p.map(r2)) }));

const rails = elements.filter(e => /^(rail|narrow_gauge|disused)$/.test(e.tags.railway || '')).map(local).filter(l => l.some(p => inside(p, LAND)));

// Land. The survey saw roofs and trees too: the lowest post around counts, then all is smoothed.
const geo = open(GEO, place, true), STEP = 8, n = place.land / STEP + 1, raw = [];
const REACH = 5, m = n + 2 * REACH * 4, off = -LAND - REACH * 4 * STEP;
for (let z = 0; z < m; z++) for (let x = 0; x < m; x++) raw.push(geo.elevation(off + x * STEP, off + z * STEP));
const pass = (src, fn) => { let a = src; for (const [dx, dz] of [[1, 0], [0, 1]]) a = a.map((_, i) => { const x = i % m, z = (i / m) | 0, v = []; for (let k = -REACH * 2; k <= REACH * 2; k++) v.push([a[clamp(z + dz * k, 0, m - 1) * m + clamp(x + dx * k, 0, m - 1)], k]); return fn(v); }); return a; };
const low = pass(raw, v => { const s = v.filter(p => Math.abs(p[1]) <= REACH).map(p => p[0]).sort((a, b) => a - b); return s[2]; });
const soft = pass(low, v => { let s = 0, w = 0; for (const [h, k] of v) { const g = Math.exp(-k * k / 40); s += h * g; w += g; } return s / w; });
const heights = [];

// The lake: everything the shore cuts off from a point known to be water. Its level is zero.
const shore = [];
if (place.lake) for (const e of everything) {
	if (e.type !== 'relation' || !e.tags || e.tags.natural !== 'water' || !e.members) continue;
	for (const m of e.members) {
		let last = null;
		for (const g of m.geometry || []) {
			const c = g && toCountry(g.lat, g.lon), q = c && [c[0] - cx, c[1] - cz];
			if (q && last && [q, last].some(v => inside(v, LAND + 300))) shore.push([last, q]);
			last = q;
		}
	}
}
const CELL = 4, REST = LAND + 40, cellsWide = 2 * REST / CELL, wet = new Uint8Array(cellsWide * cellsWide); // 1 shore, 2 lake
const cellOf = q => { const x = Math.floor((q[0] + REST) / CELL), z = Math.floor((q[1] + REST) / CELL); return x < 0 || z < 0 || x >= cellsWide || z >= cellsWide ? -1 : z * cellsWide + x; };
for (const [a, b] of shore) for (let k = 0, steps = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1])); k <= steps; k++) { const c = cellOf([a[0] + (b[0] - a[0]) * k / (steps || 1), a[1] + (b[1] - a[1]) * k / (steps || 1)]); if (c >= 0) wet[c] = 1; }
if (place.lake) for (const todo = (Array.isArray(place.lake[0]) ? place.lake : [place.lake]).map(cellOf); todo.length;) {
	const c = todo.pop();
	if (wet[c]) continue;
	wet[c] = 2;
	const x = c % cellsWide;
	if (x > 0) todo.push(c - 1);
	if (x < cellsWide - 1) todo.push(c + 1);
	if (c >= cellsWide) todo.push(c - cellsWide);
	if (c < cellsWide * (cellsWide - 1)) todo.push(c + cellsWide);
}
// Metres to the shore, below zero in the lake.
function fromShore(q) {
	let best = Infinity, at = null;
	for (const [a, b] of shore) {
		if (Math.min(a[0], b[0]) - best > q[0] || Math.max(a[0], b[0]) + best < q[0] || Math.min(a[1], b[1]) - best > q[1] || Math.max(a[1], b[1]) + best < q[1]) continue;
		const d = toSegment(q, a, b);
		if (d < best) { best = d; const dx = b[0] - a[0], dz = b[1] - a[1], t = clamp(((q[0] - a[0]) * dx + (q[1] - a[1]) * dz) / (dx * dx + dz * dz || 1e-9), 0, 1); at = [a[0] + t * dx, a[1] + t * dz]; }
	}
	if (!at) return Infinity;
	let c = wet[cellOf(q)];
	for (let out = 6; c === 1 && out <= 30; out += 6) c = wet[cellOf([q[0] + (q[0] - at[0]) / (best || 1) * out, q[1] + (q[1] - at[1]) / (best || 1) * out])] || 0;
	return c === 2 ? -best : best;
}
for (let z = 0; z < n; z++) for (let x = 0; x < n; x++) {
	const h = soft[(z + REACH * 4) * m + x + REACH * 4], d = shore.length ? fromShore([x * STEP - LAND, z * STEP - LAND]) : Infinity;
	heights.push(r2(d < 0 ? Math.max(-3.5, d * 0.2) : Math.min(shore.length ? Math.max(h, 1) : h, d * 0.25)));
}
// Where nobody has drawn the houses of a city yet, ordinary ones of our own stand along its streets, wall to wall in
// short rows: "fill": [{ around: [x, z, radius] or nothing for everywhere, wide: [m], deep: [m], row: houses in a row,
// gap: m between rows, back: m behind the pavement, homes: the part of them away from main streets that are no shops,
// behind: rows of homes behind those on the street, with lanes of `lane` m between }], the first that fits a place counts. "open": [x, z, radius] stays bare.
let filled = 0;
if (place.fill) {
	const PLOT = 40, plots = new Map(), key = (x, z) => Math.floor(x / PLOT) * 4096 + Math.floor(z / PLOT);
	const cellsOf = (l, by) => { const xs = l.map(p => p[0]), zs = l.map(p => p[1]), out = []; for (let x = Math.floor((Math.min(...xs) - by) / PLOT); x <= (Math.max(...xs) + by) / PLOT; x++) for (let z = Math.floor((Math.min(...zs) - by) / PLOT); z <= (Math.max(...zs) + by) / PLOT; z++) out.push(key(x * PLOT, z * PLOT)); return out; };
	const put = (l, by, what) => cellsOf(l, by).forEach(k => plots.has(k) ? plots.get(k).push(what) : plots.set(k, [what]));
	const cross = (a, b, c, d) => { const o = (p, q, r) => Math.sign((q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])); return o(a, b, c) !== o(a, b, d) && o(c, d, a) !== o(c, d, b); };
	const edges = l => l.map((q, i) => [q, l[(i + 1) % l.length]]);
	// Metres between two outlines, 0 where they lie over one another.
	const apart = (a, b) => contains(a, b[0]) || contains(b, a[0]) || edges(a).some(e => edges(b).some(f => cross(...e, ...f))) ? 0
		: Math.min(...a.flatMap(p => edges(b).map(f => toSegment(p, ...f))), ...b.flatMap(p => edges(a).map(e => toSegment(p, ...e))));
	for (const b of buildings) put(b.shape, 4, { shape: b.shape, room: 1.5 });
	for (const a of areas) put(a.shape, 4, { shape: a.shape, room: 1 });
	if (fort) put(fort, 14, { shape: fort, room: 13 });
	const ways = [...streets.map(s => [s.line, s.width / 2 + s.walk + 0.4]), ...walks.filter(w => !w.area).map(w => [w.line, w.width / 2 + 0.5]), ...rails.map(l => [l, 9])];
	for (const [line, room] of ways) for (let i = 1; i < line.length; i++) put([line[i - 1], line[i]], room, { shape: [line[i - 1], line[i]], room });
	for (const w of walks) if (w.area) put(w.line, 2, { shape: w.line, room: 1 });
	const fits = l => l.every(p => inside(p, HALF) && !(shore.length && fromShore(p) < 14)) && !(place.open || []).some(([x, z, r]) => l.some(p => Math.hypot(p[0] - x, p[1] - z) < r))
		&& cellsOf(l, 0).every(k => (plots.get(k) || []).every(o => o.of !== undefined && o.of === l.of || apart(l, o.shape) >= o.room));
	for (let depth = 0; depth <= Math.max(...place.fill.map(f => f.behind || 0)); depth++) streets.forEach((s, number) => {
		if (s.round || s.bridge || s.kind === 'service') return;
		for (const side of [1, -1]) for (let i = 1, along = 0; i < s.line.length; i++) {
			const [a, b] = [s.line[i - 1], s.line[i]], long = Math.hypot(b[0] - a[0], b[1] - a[1]), u = [(b[0] - a[0]) / long, (b[1] - a[1]) / long], v = [-u[1] * side, u[0] * side];
			let row = 0;
			for (let at = 1; at < long - 5;) {
				const luck = k => hash(number * 131 + i * 17 + Math.round(at * 10) + depth * 7919, k + side, place.seed);
				const from = [a[0] + u[0] * at, a[1] + u[1] * at], rule = place.fill.find(f => !f.around || Math.hypot(from[0] - f.around[0], from[1] - f.around[1]) < f.around[2]);
				if (!rule || depth > (rule.behind || 0)) { at += 8; continue; }
				const wide = Math.min(rule.wide[0] + luck(1) * (rule.wide[1] - rule.wide[0]), long - at - 0.5), deep = rule.deep[0] + luck(2) * (rule.deep[1] - rule.deep[0]), front = s.width / 2 + s.walk + rule.back + depth * (rule.deep[1] + (rule.lane || 0));
				const spot = (x, d) => [from[0] + u[0] * x + v[0] * (front + d), from[1] + u[1] * x + v[1] * (front + d)];
				let shape = null;
				for (const part of [1, 0.75, 0.55]) {
					const l = ring([spot(0, 0), spot(wide, 0), spot(wide, deep * part), spot(0, deep * part)]);
					l.of = `${number}/${side}/${i}/${depth}`;
					if (wide >= rule.wide[0] * 0.8 && l.length === 4 && fits(l)) { shape = l; break; }
				}
				if (!shape) { at += 3; row = 0; continue; }
				put(shape, 4, { shape: [...shape], room: depth ? rule.lane * 0.8 : 1.5, of: shape.of });
				made.push(asMade({ id: 90000000 + filled * 7, tags: depth || rule.homes && !lead.includes(s) && luck(3) < rule.homes ? { building: 'house' } : {}, shape: [...shape], size: area(shape), at: middle(shape) }));
				filled++;
				row++;
				at += wide + 0.02;
				if (row >= rule.row) { at += rule.gap; row = 0; }
			}
		}
	});
	console.log(`${filled} houses of our own where the map has none`);
}
// Berths: [x, z, radius] in which the lake is deep enough for a boat, also under the pier.
for (const [x, z, r] of place.dredged || []) for (let i = 0; i < heights.length; i++) {
	const d = Math.hypot((i % n) * STEP - LAND - x, Math.floor(i / n) * STEP - LAND - z);
	if (d < r + 8) heights[i] = Math.min(heights[i], r2(-1.9 + Math.max(0, d - r) * 0.2));
}
// Causeways: earth under a street through shallow water, level until it meets land that is higher.
for (const s of place.added || []) if (s.causeway) for (let i = 0; i < heights.length; i++) {
	const q = [(i % n) * STEP - LAND, Math.floor(i / n) * STEP - LAND];
	let away = Infinity;
	for (let k = 1; k < s.line.length; k++) away = Math.min(away, toSegment(q, s.line[k - 1], s.line[k]));
	const beyond = (q[0] - s.line[0][0]) * (s.line[1][0] - s.line[0][0]) + (q[1] - s.line[0][1]) * (s.line[1][1] - s.line[0][1]) < 0;
	if (away < 30 && !beyond) heights[i] = Math.max(heights[i], r2(s.causeway - 0.5 * Math.max(0, away - s.width / 2 - s.walk - 1.5)));
}
// Ground made level for something built on it: a strip {from, to, width, high: [m at its two ends], bank: slope beside it}.
for (const s of place.level || []) for (let i = 0; i < heights.length; i++) {
	const q = [(i % n) * STEP - LAND, Math.floor(i / n) * STEP - LAND];
	const long = Math.hypot(s.to[0] - s.from[0], s.to[1] - s.from[1]), ux = (s.to[0] - s.from[0]) / long, uz = (s.to[1] - s.from[1]) / long;
	const along = (q[0] - s.from[0]) * ux + (q[1] - s.from[1]) * uz, aside = Math.abs((q[1] - s.from[1]) * ux - (q[0] - s.from[0]) * uz);
	const off = Math.hypot(Math.max(0, -along, along - long), Math.max(0, aside - s.width / 2));
	if (off > 40) continue;
	const high = s.high[0] + (s.high[1] - s.high[0]) * clamp(along / long, 0, 1);
	heights[i] = r2(clamp(heights[i], high - s.bank * off, high + s.bank * off));
}
// The court of a fort is level, the ground by the sea outside its lower walls too, and a dry moat runs before those towards the town.
if (fort) for (let i = 0; i < heights.length; i++) {
	const q = [(i % n) * STEP - LAND, Math.floor(i / n) * STEP - LAND], f = place.fort, sea = q[0] > f.shore;
	const off = Math.min(...fort.map((p, k) => toSegment(q, p, fort[(k + 1) % fort.length])));
	if (contains(fort, q)) heights[i] = sea ? f.court - 5 : f.court;
	else if (Math.hypot(q[0] - f.gate[0], q[1] - f.gate[1]) < 13) heights[i] = f.court;
	else if (!sea && off < 26) heights[i] = r2(Math.min(heights[i], f.court - f.moat + Math.max(0, off - 9) * 0.55));
}
// Bridges over water: a deck high enough for a boat, and the land raised to meet it at both ends.
const CLEAR = 3.8, RISE = 0.045, LAP = 10; // m over the lake, slope of the ramps, m the deck lies on the land
const decks = [];
{
	const ground = q => { const u = clamp((q[0] + LAND) / STEP, 0, n - 1.001), v = clamp((q[1] + LAND) / STEP, 0, n - 1.001), i = Math.floor(u), j = Math.floor(v), k = j * n + i; return (heights[k] * (1 - u + i) + heights[k + 1] * (u - i)) * (1 - v + j) + (heights[k + n] * (1 - u + i) + heights[k + n + 1] * (u - i)) * (v - j); };
	const parts = streets.filter(s => s.bridge && s.line.every(p => inside(p, LAND))).map(s => ({ line: [...s.line], width: s.width, walk: s.walk }));
	const same = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]) < 0.1, end = p => p.line[p.line.length - 1];
	for (let i = 0; i < parts.length; i++) for (let k = 0; k < parts.length; k++) {
		const a = parts[i], b = parts[k];
		if (i === k || !(same(end(a), b.line[0]) || same(end(a), end(b)) || same(a.line[0], b.line[0]) || same(a.line[0], end(b)))) continue;
		if (same(a.line[0], b.line[0]) || same(a.line[0], end(b))) a.line.reverse();
		if (!same(end(a), b.line[0])) b.line.reverse();
		a.line.push(...b.line.slice(1));
		parts.splice(k, 1); i = -1; break;
	}
	for (const part of parts) {
		const at = [];
		for (let i = 1; i < part.line.length; i++) {
			const a = part.line[i - 1], b = part.line[i], pieces = Math.max(1, Math.round(Math.hypot(b[0] - a[0], b[1] - a[1]) / 2));
			for (let k = i === 1 ? 0 : 1; k <= pieces; k++) at.push([a[0] + (b[0] - a[0]) * k / pieces, a[1] + (b[1] - a[1]) * k / pieces]);
		}
		const own = at.map(ground), wetAt = own.map((h, i) => h < 0.6 ? i : -1).filter(i => i >= 0);
		if (!wetAt.length) continue;
		const along = [0];
		for (let i = 1; i < at.length; i++) along.push(along[i - 1] + Math.hypot(at[i][0] - at[i - 1][0], at[i][1] - at[i - 1][1]));
		const from = along[wetAt[0]], to = along[wetAt[wetAt.length - 1]], off = i => Math.max(0, from - along[i], along[i] - to);
		let y = own.map((h, i) => Math.max(h, CLEAR - RISE * off(i)));
		for (let pass = 0; pass < 12; pass++) y = y.map((h, i) => i === 0 || i === y.length - 1 ? h : (y[i - 1] + 2 * h + y[i + 1]) / 4);
		const half = part.width / 2 + part.walk + 6;
		for (let i = 0; i < heights.length; i++) {
			const q = [(i % n) * STEP - LAND, Math.floor(i / n) * STEP - LAND];
			let best = Infinity, k = 0;
			at.forEach((p, j) => { const d = Math.hypot(p[0] - q[0], p[1] - q[1]); if (d < best) { best = d; k = j; } });
			if (best > 40) continue;
			const out = off(k) > 0 ? 0 : Math.min(along[k] - from, to - along[k]) + 2;
			const raised = y[k] - 0.6 * Math.max(0, best - half) - 0.9 * out;
			if (raised > heights[i] && y[k] > own[k] + 0.05) heights[i] = r2(raised);
		}
		const deck = at.map((p, i) => [r2(p[0]), r2(p[1]), r2(y[i])]).filter((_, i) => off(i) <= LAP && (i % 2 === 0));
		decks.push({ width: r2(part.width), walk: r2(part.walk), line: deck });
	}
}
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
		band: (l, half) => {
			for (let i = 1; i < l.length; i++) {
				const a = l[i - 1], b = l[i], pieces = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 16) || 1, at = t => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
				for (let k = 0; k < pieces; k++) { const c = at(k / pieces), d = at((k + 1) / pieces); each([c, d], half + FAR, p => toSegment(p, c, d) - half); }
			}
		},
		fill: l => each(l, FAR, p => { let d = Infinity; for (let i = 0; i < l.length; i++) d = Math.min(d, toSegment(p, l[i], l[(i + 1) % l.length])); return contains(l, p) ? -d : d; }),
	});
	return out;
}
const DRAW = {
	road: f => { streets.forEach(s => f.band(s.line, s.width / 2)); joins.forEach(j => f.band(j, 2)); },
	green: f => areas.forEach(a => a.kind === 'green' && f.fill(a.shape)),
	yard: f => { areas.forEach(a => a.kind === 'yard' && f.fill(a.shape)); walks.forEach(w => w.area ? f.fill(w.line) : f.band(w.line, w.width / 2)); rails.forEach(l => f.band(l, 1.6)); },
	// The island of a roundabout is raised like the pavements.
	walk: f => streets.forEach(s => { if (s.walk) f.band(s.line, s.width / 2 + s.walk); if (s.round) f.fill(ring(s.line)); }),
};
const FINE = place.fine || 0.5, wide = place.land / FINE, cells = Buffer.alloc(wide * wide * 4);
Object.values(DRAW).forEach((draw, c) => field(wide, FINE, -LAND + FINE / 2, draw).forEach((d, i) => { cells[i * 4 + c] = clamp(Math.round((d / FAR + 1) * 127.5), 0, 255); }));
fs.writeFileSync(path.join(OUT, 'fields.bin'), png.encode(wide, wide, cells, 4));

// Pavements as slabs: triangles seen from above, and the kerb as segments with the slab on their right.
// Sorted into tiles of 128 m. Each point is two 16-bit numbers, in 1 / SCALE m.
const side = place.land + 1, road1 = field(side, 1, -LAND, DRAW.road), walk1 = field(side, 1, -LAND, DRAW.walk);
const slab = walk1.map((w, i) => Math.max(w, -road1[i])), CHUNK = 128, across = place.land / CHUNK;
// What of a shape lies where value `which` of its corners is below zero; a corner is [x, z, over the outer edge, over the road's,
// whether the side that begins there is a kerb]. The two edges of a pavement are cut one after the other: together they bend
// in its middle, and one narrower than a square of the grid would fall through it.
const cut = (shape, which) => shape.flatMap((a, k) => {
	const b = shape[(k + 1) % shape.length], t = a[which] / (a[which] - b[which]);
	const on = kerb => [...[0, 1, 2, 3].map(c => a[c] + (b[c] - a[c]) * t), kerb];
	if (a[which] < 0) return b[which] < 0 ? [a] : [a, on(true)];
	return b[which] < 0 ? [on(a[4])] : [];
});
const tiles = Array.from({ length: across * across }, () => ({ faces: [], kerbs: [] }));
for (let z = 0; z < place.land; z++) for (let x = 0; x < place.land; x++) {
	const corners = [[x, z], [x + 1, z], [x + 1, z + 1], [x, z + 1]], v = corners.map(c => slab[c[1] * side + c[0]]);
	const whole = X => [[X, z], [X + 1, z], [X + 1, z + 1], [X, z + 1]].every(c => slab[c[1] * side + c[0]] < 0);
	if (v.every(d => d < 0)) {
		// Whole squares in a row, within one cell of the land, become one.
		if (x % STEP && whole(x - 1)) continue;
		let end = x + 1;
		while (end % STEP && whole(end)) end++;
		const t = tiles[Math.floor(z / CHUNK) * across + Math.floor(x / CHUNK)];
		t.faces.push([x, z], [end, z], [end, z + 1], [x, z], [end, z + 1], [x, z + 1]);
		continue;
	}
	const poly = cut(cut(corners.map(c => [...c, walk1[c[1] * side + c[0]], -road1[c[1] * side + c[0]], false]), 2), 3);
	const tile = tiles[Math.floor(z / CHUNK) * across + Math.floor(x / CHUNK)];
	for (let k = 1; k < poly.length - 1; k++) if (area([poly[0], poly[k], poly[k + 1]]) > 1e-4) tile.faces.push(poly[0], poly[k], poly[k + 1]);
	poly.forEach((p, k) => { const q = poly[(k + 1) % poly.length]; if (p[4] && Math.hypot(p[0] - q[0], p[1] - q[1]) > 0.02) tile.kerbs.push(p, q); });
}
const SCALE = Math.floor(32000 / LAND);
const words = new Int16Array(tiles.flatMap(t => [...t.faces, ...t.kerbs]).flatMap(p => [Math.round((p[0] - LAND) * SCALE), Math.round((p[1] - LAND) * SCALE)]));
fs.writeFileSync(path.join(OUT, 'pavements.bin'), zlib.deflateSync(Buffer.from(words.buffer), { level: 9 }));

// Zebra crossings on the main streets, on every arm of a junction: x, z, direction of the street, width.
const crossings = [], corner = q => q.map(v => v.toFixed(1)).join();
const meets = {};
for (const s of streets) if (s.kind !== 'service') for (const q of s.line) (meets[corner(q)] = meets[corner(q)] || new Set()).add(s);
for (const s of lead) {
	if (s.round || s.bridge) continue;
	s.line.forEach((q, i) => {
		const others = [...meets[corner(q)]].filter(o => o !== s && !(o.kind === s.kind && [0, o.line.length - 1].includes(o.line.findIndex(v => corner(v) === corner(q))) && (i === 0 || i === s.line.length - 1) && meets[corner(q)].size === 2));
		if (!others.length) return;
		const away = Math.max(...others.map(o => o.width / 2 + o.walk)) + 2.5;
		for (const way of [-1, 1]) {
			let left = away;
			for (let k = i; s.line[k + way]; k += way) {
				const a = s.line[k], b = s.line[k + way], len = Math.hypot(b[0] - a[0], b[1] - a[1]);
				if (left > len) { left -= len; continue; }
				const u = [(b[0] - a[0]) / len, (b[1] - a[1]) / len], c = [a[0] + u[0] * left, a[1] + u[1] * left];
				const twin = o => s.one && o.one && !o.round && onto(c, o)[0] < 10 && Math.abs(onto(c, o)[2][0] * u[0] + onto(c, o)[2][1] * u[1]) > 0.9;
				if (inside(c, LAND - 5) && s.walk > 0 && len - left + 0.1 > 0 && crossings.every(o => Math.hypot(o[0] - c[0], o[1] - c[1]) > (Math.abs(o[2] * u[0] + o[3] * u[1]) > 0.9 && Math.abs((o[0] - c[0]) * u[0] + (o[1] - c[1]) * u[1]) < 3 ? 3 : 14))
					&& streets.every(o => o === s || twin(o) || near(c, [o]) > o.width / 2 + 2)) crossings.push([r2(c[0]), r2(c[1]), r2(u[0]), r2(u[1]), r2(s.width)]);
				break;
			}
		}
	});
}
const zebra = q => crossings.some(c => Math.hypot(c[0] - q[0], c[1] - q[1]) < 6 && Math.abs((q[0] - c[0]) * c[2] + (q[1] - c[1]) * c[3]) < 2.8);
// Lanes beside one another stay as many as there is room for once the houses have had theirs.
for (const s of streets) s.abreast = s.abreast > 1 ? Math.min(s.abreast, Math.floor((s.width + 0.5) / LANE)) : 0;
const piers = place.piers || elements.filter(e => e.tags.man_made === 'pier').map(local).filter(l => l.length > 3 && l.some(q => inside(q, LAND)) && Math.hypot(l[0][0] - l[l.length - 1][0], l[0][1] - l[l.length - 1][1]) < 0.5).map(l => ring(l).map(q => q.map(r2)));

// The broken white middle line of streets with two ways, not across junctions: x, z and direction.
const dashes = lines.filter(d => inside(d, LAND - 2) && !zebra(d));
for (const s of streets) {
	if (s.one || s.width < 6.4 || !/trunk|primary|secondary|tertiary|residential/.test(s.kind)) continue;
	let done = 0, next = 3;
	for (let i = 1; i < s.line.length; i++) {
		const a = s.line[i - 1], b = s.line[i], len = Math.hypot(b[0] - a[0], b[1] - a[1]);
		for (; next < done + len; next += 7) {
			const t = (next - done) / len, p = [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
			if (inside(p, LAND - 2) && !zebra(p) && streets.every(o => o === s || near(p, [o]) > o.width / 2 + 1.5)) dashes.push([r2(p[0]), r2(p[1]), r2((b[0] - a[0]) / len), r2((b[1] - a[1]) / len)]);
		}
		done += len;
	}
}
// And the lines between the lanes of a one-way street.
for (const s of streets) for (let k = 1; k < s.abreast; k++) {
	const off = (k - s.abreast / 2) * LANE;
	let done = 0, next = 3;
	for (let i = 1; i < s.line.length; i++) {
		const a = s.line[i - 1], b = s.line[i], len = Math.hypot(b[0] - a[0], b[1] - a[1]), u = [(b[0] - a[0]) / len, (b[1] - a[1]) / len];
		for (; next < done + len; next += 7) {
			const t = next - done, p = [a[0] + u[0] * t - u[1] * off, a[1] + u[1] * t + u[0] * off];
			if (inside(p, LAND - 2) && !zebra(p) && streets.every(o => o === s || near(p, [o]) > o.width / 2 + 1.5)) dashes.push([r2(p[0]), r2(p[1]), r2(u[0]), r2(u[1])]);
		}
		done += len;
	}
}
const rounded = l => l.map(p => p.map(r2));
fs.writeFileSync(path.join(OUT, 'city_map.json'), JSON.stringify({
	size: place.size, land: place.land, offset: [cx, cz], step: STEP, columns: n, heights,
	streets: streets.map(s => ({ kind: s.kind, one: s.one, round: s.round, bridge: s.bridge, width: r2(s.width), ...(s.abreast ? { abreast: s.abreast } : {}), walk: r2(s.walk), line: rounded(s.back ? [...s.line].reverse() : s.line) })),
	walks: walks.map(w => ({ ...w, line: rounded(w.line) })), rails: rails.map(l => rounded(l.filter((q, i) => [q, l[i - 1], l[i + 1]].some(v => v && inside(v, LAND))))), areas, buildings: made, ...(viaducts.length ? { viaducts } : {}), dashes, crossings, piers, decks,
	fields: { size: wide, step: FINE, far: FAR }, pavements: { tile: CHUNK, scale: SCALE, bytes: words.byteLength, tiles: tiles.map(t => [t.faces.length, t.kerbs.length]) },
}) + '\n');
const count = (l, k) => JSON.stringify(l.reduce((o, x) => (o[x[k]] = (o[x[k]] || 0) + 1, o), {}));
console.log(`${city}: ${(fs.statSync(path.join(OUT, 'city_map.json')).size / 1e6).toFixed(2)} MB; land ${Math.min(...heights)} to ${Math.max(...heights)} m, steepest ${(steep * 100).toFixed(1)}%`);
console.log(`${made.length} buildings ${count(made, 'kind')}, floors ${count(made, 'floors')}, ${made.filter(b => b.known).length} known; ${shapes.length - buildings.length} drawn twice`);
console.log(`fields ${(fs.statSync(path.join(OUT, 'fields.bin')).size / 1e6).toFixed(2)} MB, pavements ${(fs.statSync(path.join(OUT, 'pavements.bin')).size / 1e6).toFixed(2)} MB with ${tiles.reduce((s, t) => s + t.faces.length / 3, 0)} triangles, ${dashes.length} dashes, ${crossings.length} crossings, ${piers.length} piers, ${heights.filter(h => h < 0).length * STEP * STEP / 1e6} km2 of lake`);
console.log(`${streets.length} streets ${count(streets, 'kind')}, ${narrowed} narrowed; ${walks.length} walks, ${rails.length} rails, ${areas.length} areas`);

if (picture) {
	const S = 1400, k = S / place.size, img = Buffer.alloc(S * S * 3);
	const far = l => l.every(p => !inside(p, HALF + 20));
	const paint = (test, box, c) => { const [x0, z0, x1, z1] = box.map(v => Math.round((v + HALF) * k)); for (let z = Math.max(0, z0); z < Math.min(S, z1 + 1); z++) for (let x = Math.max(0, x0); x < Math.min(S, x1 + 1); x++) if (test([(x + 0.5) / k - HALF, (z + 0.5) / k - HALF])) c.forEach((v, i) => img[(z * S + x) * 3 + i] = v); };
	const box = (l, by) => [Math.min(...l.map(p => p[0])) - by, Math.min(...l.map(p => p[1])) - by, Math.max(...l.map(p => p[0])) + by, Math.max(...l.map(p => p[1])) + by];
	const fill = (l, c) => far(l) || paint(p => contains(l, p), box(l, 0), c);
	const band = (l, half, c) => { for (let i = 1; i < l.length; i++) if (!far([l[i - 1], l[i]])) paint(p => toSegment(p, l[i - 1], l[i]) <= half, box([l[i - 1], l[i]], half), c); };
	paint(() => true, [-HALF, -HALF, HALF, HALF], [205, 190, 165]);
	if (shore.length) paint(p => heights[Math.round((p[1] + LAND) / STEP) * n + Math.round((p[0] + LAND) / STEP)] < 0, [-HALF, -HALF, HALF, HALF], [130, 175, 205]);
	for (const l of piers) fill(l, [150, 145, 140]);
	for (const a of areas) fill(a.shape, { water: [130, 175, 205], green: [165, 190, 130], yard: [185, 180, 172] }[a.kind]);
	for (const s of streets) if (s.walk) band(s.line, s.width / 2 + s.walk, [222, 216, 205]);
	for (const w of walks) w.area ? fill(w.line, [222, 216, 205]) : band(w.line, w.width / 2, [222, 216, 205]);
	for (const s of streets) band(s.line, s.width / 2, [88, 90, 96]);
	for (const c of crossings) band([[c[0] - c[2] * 1.5, c[1] - c[3] * 1.5], [c[0] + c[2] * 1.5, c[1] + c[3] * 1.5]], 2.5, [240, 240, 240]);
	for (const l of rails) band(l, 0.8, [60, 50, 45]);
	const tone = { shops: [205, 120, 80], office: [110, 130, 175], public: [170, 110, 150], market: [215, 170, 60], godown: [140, 120, 105], house: [180, 150, 120], flats: [120, 150, 130], kiosk: [90, 160, 90] };
	for (const b of made) fill(b.shape, tone[b.kind].map(c => clamp(c * (0.8 + 0.09 * b.floors), 0, 255)));
	fs.mkdirSync(path.dirname(picture), { recursive: true });
	fs.writeFileSync(picture, png.encode(S, S, img, 3));
}
