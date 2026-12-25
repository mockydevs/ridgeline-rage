'use strict';
// Makes world/park/skyline.json: the tall buildings of Nairobi as boxes, and the railway that crosses
// the park. Data from OpenStreetMap contributors, ODbL. No names and no tags are kept.
//   node world/park/source/bake_skyline.js <folder with nairobi.json and nairobi_park.json>
const fs = require('fs');
const path = require('path');
const { toCountry } = require('../../region/source/country.js');

const CENTRE = [-1.35983, 36.84147], HALF = 2048, BEYOND = 3000;
const FLOOR = 3.4, TALL = 30, HIGHEST = 320;
const folder = process.argv[2] || path.join(__dirname, '..', '..', '..', '..', '..', 'RidgelineRage', 'data', 'geo');
const middle = toCountry(...CENTRE).map(Math.round);
const local = p => { const c = toCountry(p.lat, p.lon); return [c[0] - middle[0], c[1] - middle[1]]; };
const read = name => JSON.parse(fs.readFileSync(path.join(folder, name), 'utf8')).elements;
const round1 = v => Math.round(v * 10) / 10;

// How high, from the height tag or else the floors. A height less than the floors could hold is a slip.
function heightOf(tags) {
	const floors = parseFloat(tags['building:levels']) || 0;
	const metres = parseFloat(tags.height) || 0;
	const sound = metres > 0 && metres <= HIGHEST && metres >= floors * 2.4 && !/floor/i.test(tags.height);
	return sound ? metres : Math.min(floors * FLOOR, HIGHEST);
}

function hull(points) {
	const p = points.slice().sort((a, b) => a[0] - b[0] || a[1] - b[1]);
	const cross = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
	const half = list => {
		const out = [];
		for (const q of list) {
			while (out.length > 1 && cross(out[out.length - 2], out[out.length - 1], q) <= 0) out.pop();
			out.push(q);
		}
		out.pop();
		return out;
	};
	return half(p).concat(half(p.slice().reverse()));
}

// The smallest rectangle round a hull: one of its sides lies along a side of the hull.
function rectangle(h) {
	let best = null;
	for (let i = 0; i < h.length; i++) {
		const a = h[i], b = h[(i + 1) % h.length], long = Math.hypot(b[0] - a[0], b[1] - a[1]);
		if (long < 0.01) continue;
		const u = [(b[0] - a[0]) / long, (b[1] - a[1]) / long], v = [-u[1], u[0]];
		let lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
		for (const q of h) {
			const s = [q[0] * u[0] + q[1] * u[1], q[0] * v[0] + q[1] * v[1]];
			for (let k = 0; k < 2; k++) { lo[k] = Math.min(lo[k], s[k]); hi[k] = Math.max(hi[k], s[k]); }
		}
		const w = hi[0] - lo[0], d = hi[1] - lo[1];
		if (!best || w * d < best.width * best.depth) {
			const m = [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2];
			// Turned about +Y, a box's own x axis points along (cos t, 0, -sin t).
			best = { x: m[0] * u[0] + m[1] * v[0], z: m[0] * u[1] + m[1] * v[1], width: w, depth: d, turn: Math.atan2(-u[1], u[0]) };
		}
	}
	return best;
}

function area(h) {
	let s = 0;
	for (let i = 0; i < h.length; i++) { const a = h[i], b = h[(i + 1) % h.length]; s += a[0] * b[1] - b[0] * a[1]; }
	return Math.abs(s) / 2;
}

const boxes = [];
for (const e of read('nairobi.json')) {
	const tags = e.tags || {};
	if (!tags.building) continue;
	const height = heightOf(tags);
	const points = (e.geometry || []).filter(Boolean).map(local);
	if (height < TALL || points.length < 3) continue;
	const h = hull(points);
	const r = h.length > 2 && rectangle(h);
	if (!r || r.width < 6 || r.depth < 6) continue;
	const box = { x: Math.round(r.x), z: Math.round(r.z), width: round1(r.width), depth: round1(r.depth), turn: Math.round(r.turn * 1000) / 1000, height: round1(height), tone: Math.abs(Math.round(r.x) * 7 + Math.round(r.z) * 13) % 4 };
	const fill = area(h) / (r.width * r.depth);
	if (h.length >= 10 && fill > 0.72 && fill < 0.83 && Math.abs(r.width - r.depth) < 0.12 * Math.max(r.width, r.depth)) box.round = true;
	boxes.push(box);
}
boxes.sort((a, b) => a.z - b.z || a.x - b.x);

// The line across the park: from its long viaduct, on along whichever track runs straightest.
const tracks = read('nairobi_park.json')
	.filter(e => e.tags && e.tags.railway === 'rail' && !e.tags.service && e.geometry)
	.map(e => ({ tags: e.tags, points: e.geometry.filter(Boolean).map(local) }))
	.filter(t => t.points.length > 1);
const inside = p => Math.abs(p[0]) <= HALF && Math.abs(p[1]) <= HALF;
const along = (a, b) => { const l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; return [(b[0] - a[0]) / l, (b[1] - a[1]) / l]; };
function samples(points) {
	const out = [];
	for (let i = 1; i < points.length; i++) for (let t = 0; t <= 1; t += 0.02) out.push([points[i - 1][0] + (points[i][0] - points[i - 1][0]) * t, points[i - 1][1] + (points[i][1] - points[i - 1][1]) * t]);
	return out;
}
const first = tracks.find(t => t.tags.bridge && samples(t.points).some(inside));
if (!first) throw new Error('no railway bridge crosses the map');
const used = new Set([first]);
let line = first.points.slice();
for (let end = 0; end < 2; end++) {
	for (let far = 0; far < 9000;) {
		const tip = line[line.length - 1], way = along(line[line.length - 2], tip);
		let next = null, straight = 0.7;
		for (const t of tracks) {
			if (used.has(t)) continue;
			for (const p of [t.points, t.points.slice().reverse()]) {
				if (Math.hypot(p[0][0] - tip[0], p[0][1] - tip[1]) > 3) continue;
				const d = along(p[0], p[1]), dot = d[0] * way[0] + d[1] * way[1];
				if (dot > straight) { straight = dot; next = { t, p }; }
			}
		}
		if (!next) break;
		used.add(next.t);
		for (const p of next.p.slice(1)) { far += Math.hypot(p[0] - line[line.length - 1][0], p[1] - line[line.length - 1][1]); line.push(p); }
	}
	line.reverse();
}
// Cut to BEYOND metres of track before it enters the map and after it leaves it.
const run = [0];
for (let i = 1; i < line.length; i++) run.push(run[i - 1] + Math.hypot(line[i][0] - line[i - 1][0], line[i][1] - line[i - 1][1]));
let enters = Infinity, leaves = -Infinity;
for (let s = 0; s <= run[run.length - 1]; s += 5) if (inside(at(s))) { enters = Math.min(enters, s); leaves = Math.max(leaves, s); }
function at(s) {
	let i = 1;
	while (i < line.length - 1 && run[i] < s) i++;
	const t = Math.max(0, Math.min(1, (s - run[i - 1]) / (run[i] - run[i - 1] || 1)));
	return [line[i - 1][0] + (line[i][0] - line[i - 1][0]) * t, line[i - 1][1] + (line[i][1] - line[i - 1][1]) * t];
}
const from = Math.max(0, enters - BEYOND), to = Math.min(run[run.length - 1], leaves + BEYOND);
const rail = [at(from), ...line.filter((p, i) => run[i] > from + 1 && run[i] < to - 1), at(to)].map(p => [round1(p[0]), round1(p[1])]);

const text = '{\n"credit": "Data from OpenStreetMap contributors, ODbL. Heights: height tags, else floors x 3.4 m.",\n"boxes": [\n'
	+ boxes.map(b => JSON.stringify(b)).join(',\n') + '\n],\n"rail": ' + JSON.stringify(rail) + '\n}\n';
fs.writeFileSync(path.join(__dirname, '..', 'skyline.json'), text);
const heights = boxes.map(b => b.height).sort((a, b) => a - b);
console.log(`${boxes.length} buildings (${boxes.filter(b => b.round).length} round), ${heights[0]} to ${heights[heights.length - 1]} m, median ${heights[heights.length >> 1]}; ${Buffer.byteLength(text)} bytes`);
console.log(`x ${Math.min(...boxes.map(b => b.x))}..${Math.max(...boxes.map(b => b.x))} z ${Math.min(...boxes.map(b => b.z))}..${Math.max(...boxes.map(b => b.z))}`);
console.log(`rail ${rail.length} points, ${Math.round(to - from)} m, of it on the map ${Math.round(leaves - enters)} m: ${JSON.stringify(rail)}`);
