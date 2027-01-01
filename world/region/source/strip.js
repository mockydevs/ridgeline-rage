'use strict';
// A long place along a highway: pieces of the real country at their real size, one behind the other from north to
// south, with the road between them made short. Every piece is turned so that its highway comes in from the
// piece before and leaves for the next. In a link the ground of one piece passes over into that of the other.
// place.strip: { osm: [files], highway: [[lat, lon] of its two ends], pieces: ... }, or, where the pieces are too far
// apart for one file, { towards: [x, z] of the way the road goes, pieces: [{ osm: file, ... }] }; a piece may give its own towards.
// pieces: [{ at: [lat, lon], from, to, lift }];
// at: a place on the highway that is to lie in the middle of the piece; from and to: z in metres on the map;
// aside: metres the piece is moved over, east on the map, where a great bend would leave it at one side;
// rail: false where its railway is not to be followed;
// lift: metres its ground is raised, so that a short link need not fall as far as the long real road does.
// dual: { lanes, gap } of a highway with a carriageway each way: lanes on each side and metres between the two. The
// line of the highway is then the middle between its two real carriageways, and small roads end at it from their own side.
// over: [{ z, half }] where such a highway runs on a bridge over the small roads: its middle, and half its length in metres.
// highway of a piece: the numbers of the roads that are its highway, where those are not trunk roads; then only they are.
// rail: { before, after }, points [x, z] that the railway passes north and south of its real tracks, or false.
const fs = require('fs');
const path = require('path');
const { toCountry } = require('./country.js');
const { lerp, smooth, resample } = require('./util.js');
const rail = require('./rail.js');

const LINK_CLEAR = 20; // m from a link in which its pieces' small ways end
const GAP = 500; // m
const DOUBLE = 45; // m from the highway: its other carriageway, slip roads drawn as highway

const LANE = 3.5, SHOULDER = 1.5; // m, of a highway with a carriageway each way
const halfOf = dual => dual.gap / 2 + dual.lanes * LANE + SHOULDER;

const far = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

// The one line of the highway from end to end, by the shortest way along everything that is highway.
function highway(elements, ends) {
	const nodes = new Map(), key = p => p[0].toFixed(1) + ',' + p[1].toFixed(1);
	const node = p => { const k = key(p); if (!nodes.has(k)) nodes.set(k, { at: p, to: [], cost: Infinity, came: null, done: false }); return nodes.get(k); };
	for (const e of elements) if (e.tags.highway === 'trunk') {
		const line = e.geometry.map(p => toCountry(p.lat, p.lon));
		for (let i = 0; i + 1 < line.length; i++) { const a = node(line[i]), b = node(line[i + 1]), d = far(line[i], line[i + 1]); a.to.push([b, d]); b.to.push([a, d]); }
	}
	// Where the road goes on outside every file its loose ends are joined, over a short gap only.
	const loose = [...nodes.values()].filter(n => n.to.length === 1);
	for (const n of loose) for (const m of loose) if (n !== m && far(n.at, m.at) < GAP) n.to.push([m, far(n.at, m.at) * 4]);
	const all = [...nodes.values()], near = p => all.reduce((a, b) => far(a.at, p) < far(b.at, p) ? a : b);
	let from, goal;
	if (ends.towards) {
		// From the place in the middle to the last of the road each way.
		const [x, z] = ends.towards, along = n => n.at[0] * x + n.at[1] * z, start = near(toCountry(ends.at[0], ends.at[1])), reached = new Set([start]);
		for (const n of reached) for (const [m] of n.to) reached.add(m);
		from = [...reached].reduce((a, b) => along(a) < along(b) ? a : b);
		goal = [...reached].reduce((a, b) => along(a) > along(b) ? a : b);
	} else [from, goal] = ends.map(p => near(toCountry(p[0], p[1])));
	from.cost = 0;
	const open = new Set([from]);
	while (open.size) {
		let n = null;
		for (const o of open) if (!n || o.cost < n.cost) n = o;
		if (n === goal) break;
		open.delete(n); n.done = true;
		for (const [m, d] of n.to) if (!m.done && n.cost + d < m.cost) { m.cost = n.cost + d; m.came = n; open.add(m); }
	}
	if (goal.cost === Infinity) throw new Error('the highway has a gap');
	const line = [];
	for (let n = goal; n; n = n.came) line.unshift(n.at);
	return resample(line, 10);
}

// The middle between the carriageway that a line follows and the one the other way.
function middleOf(line, elements) {
	const pieces = elements.filter(e => e.tags.highway === 'trunk' && e.tags.oneway === 'yes').flatMap(e => {
		const l = e.geometry.map(p => toCountry(p.lat, p.lon));
		return l.slice(1).map((b, i) => { const a = l[i], d = far(a, b) || 1e-9; return { a, b, d, x: (b[0] - a[0]) / d, z: (b[1] - a[1]) / d }; });
	});
	const to = (p, s) => { const t = Math.max(0, Math.min(s.d, (p[0] - s.a[0]) * s.x + (p[1] - s.a[1]) * s.z)); return [s.a[0] + s.x * t - p[0], s.a[1] + s.z * t - p[1]]; };
	const ways = line.map((p, i) => { const a = line[Math.max(0, i - 2)], b = line[Math.min(line.length - 1, i + 2)], d = far(a, b); return [(b[0] - a[0]) / d, (b[1] - a[1]) / d]; });
	const off = line.map((p, i) => {
		const [x, z] = ways[i];
		let own = null, least = 2, best = null, nearest = 32;
		const about = pieces.filter(s => Math.abs(s.a[0] - p[0]) < s.d + 40 && Math.abs(s.a[1] - p[1]) < s.d + 40);
		for (const s of about) { const d = Math.hypot(...to(p, s)), dot = s.x * x + s.z * z; if (Math.abs(dot) > 0.9 && d < least) { least = d; own = Math.sign(dot); } }
		if (!own) return NaN;
		for (const s of about) { const v = to(p, s), d = Math.hypot(...v); if ((s.x * x + s.z * z) * own < -0.9 && d > 6 && d < nearest) { nearest = d; best = v[0] * -z + v[1] * x; } }
		return best === null ? NaN : best / 2;
	});
	const known = off.map((d, i) => i).filter(i => !Number.isNaN(off[i]));
	if (known.length * 2 < off.length) throw new Error('the highway has no second carriageway');
	const full = off.map((d, i) => { if (!Number.isNaN(d)) return d; const k = known.reduce((a, b) => Math.abs(b - i) < Math.abs(a - i) ? b : a); return off[k]; });
	const soft = full.map((d, i) => { let s = 0, n = 0; for (let k = Math.max(0, i - 12); k <= Math.min(full.length - 1, i + 12); k++) { s += full[k]; n++; } return s / n; });
	return resample(line.map((p, i) => [p[0] - ways[i][1] * soft[i], p[1] + ways[i][0] * soft[i]]), 10);
}

// How each piece lies: its real middle, its turn, and the stretch of the highway on it.
function lay(strip, lines) {
	return strip.pieces.map((piece, n) => {
		const line = lines[n];
		const at = toCountry(piece.at[0], piece.at[1]), long = piece.to - piece.from, mid = (piece.from + piece.to) / 2;
		const i = line.reduce((best, p, k) => far(p, at) < far(line[best], at) ? k : best, 0);
		// As far each way along the road as it takes to be half the piece away.
		let a = i, b = i;
		while (a > 0 && far(line[a], line[i]) < long / 2) a--;
		while (b < line.length - 1 && far(line[b], line[i]) < long / 2) b++;
		const dx = line[b][0] - line[a][0], dz = line[b][1] - line[a][1], l = Math.hypot(dx, dz);
		const aside = piece.aside || 0;
		return { ...piece, cos: dz / l, sin: dx / l, x: (line[a][0] + line[b][0]) / 2 + aside * dz / l, z: (line[a][1] + line[b][1]) / 2 - aside * dx / l, mid, i };
	});
}
const toReal = (f, x, z) => [f.x + x * f.cos + (z - f.mid) * f.sin, f.z - x * f.sin + (z - f.mid) * f.cos];
const toMap = (f, p) => { const x = p[0] - f.x, z = p[1] - f.z; return [x * f.cos - z * f.sin, x * f.sin + z * f.cos + f.mid]; };

// Which two pieces the ground at z is made of, and how much of the second.
function between(frames, z) {
	for (let n = 0; n < frames.length; n++) {
		if (z <= frames[n].to) return [n, n, 0];
		if (n + 1 < frames.length && z < frames[n + 1].from) return [n, n + 1, smooth(frames[n].to, frames[n + 1].from, z)];
	}
	return [frames.length - 1, frames.length - 1, 0];
}

function elevationOf(frames, real) {
	const one = (f, x, z) => { const [a, b] = toReal(f, x, z); return real(a, b) + (f.lift || 0); };
	return (x, z) => {
		const [a, b, t] = between(frames, z);
		return a === b ? one(frames[a], x, z) : lerp(one(frames[a], x, z), one(frames[b], x, z), t);
	};
}

// The parts of a line that lie between two z.
function cut(points, from, to) {
	const parts = [];
	let part = [];
	points.forEach((p, n) => {
		const q = points[n - 1];
		if (q) for (const limit of [from, to].sort((a, b) => (a - b) * (p[1] - q[1]))) if ((q[1] < limit) !== (p[1] < limit)) {
			const t = (limit - q[1]) / (p[1] - q[1]), c = [q[0] + (p[0] - q[0]) * t, limit];
			part.push(c);
			if (part.length > 1 && !(p[1] >= from && p[1] <= to && !(q[1] >= from && q[1] <= to))) parts.push(part);
			part = [c];
		}
		if (p[1] >= from && p[1] <= to) part.push(p); else part = [];
	});
	if (part.length > 1) parts.push(part);
	return parts;
}

// From the end of one piece's road to the start of the next, swinging a little as roads do.
function link(a, b, swing) {
	const last = a[a.length - 1], before = a[Math.max(0, a.length - 8)], first = b[0], after = b[Math.min(b.length - 1, 7)], l = far(last, first);
	const unit = (p, q) => { const d = far(p, q); return [(q[0] - p[0]) / d, (q[1] - p[1]) / d]; }, u = unit(before, last), v = unit(first, after), out = [];
	for (let s = 10; s < l; s += 10) {
		const t = s / l, h1 = 2 * t ** 3 - 3 * t ** 2 + 1, h2 = t ** 3 - 2 * t ** 2 + t, h3 = 1 - h1, h4 = t ** 3 - t ** 2;
		out.push([h1 * last[0] + h2 * l * u[0] + h3 * first[0] + h4 * l * v[0] + swing * Math.sin(2 * Math.PI * t) * Math.sin(Math.PI * t), h1 * last[1] + h2 * l * u[1] + h3 * first[1] + h4 * l * v[1]]);
	}
	return out;
}

// What is left of a road once the stretches that lie on the highway itself are taken out: two on the same
// ground would each have their own traffic, driving through one another. What goes off keeps its join.
const SAME_ONE = 7, LEAST = 25, JOINED = 1; // m from the middle of the highway; m of it that count; m at which it meets it
const BACK = 45; // m that a small road is led back at most to meet a highway of two carriageways
function beside(part, main, half) {
	const SAME = half ? half + 2 : SAME_ONE, far_back = half ? Math.ceil(BACK / 3) : Infinity;
	const line = resample(part, 3), off = line.map(p => {
		let least = Infinity;
		for (let i = 0; i + 1 < main.length; i++) {
			const a = main[i], b = main[i + 1];
			if (Math.min(a[0], b[0]) - SAME > p[0] || Math.max(a[0], b[0]) + SAME < p[0] || Math.min(a[1], b[1]) - SAME > p[1] || Math.max(a[1], b[1]) + SAME < p[1]) continue;
			const dx = b[0] - a[0], dz = b[1] - a[1], t = Math.max(0, Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz || 1)));
			least = Math.min(least, far([a[0] + dx * t, a[1] + dz * t], p));
		}
		return least;
	});
	const on = off.map(d => d < SAME);
	for (let i = 0; i < on.length;) { // a road that only crosses or meets it is on it for a few steps
		let k = i;
		while (k < on.length && on[k] === on[i]) k++;
		if (on[i] && (k - i) * 3 < LEAST) on.fill(false, i, k);
		i = k;
	}
	if (!on.includes(true)) return [part];
	const parts = [];
	for (let i = 0; i < on.length;) {
		let k = i;
		while (k < on.length && on[k] === on[i]) k++;
		if (!on[i]) {
			// Back to where it meets the highway, or comes nearest to it, on the stretch taken out beside this one.
			let from = i, to = k - 1;
			for (let j = i - 1; j >= 0 && i - j < far_back && on[j] && off[from] > JOINED; j--) if (off[j] < off[from]) from = j;
			for (let j = k; j < on.length && j - k < far_back && on[j] && off[to] > JOINED; j++) if (off[j] < off[to]) to = j;
			if ((k - i) * 3 >= LEAST) parts.push(line.slice(from, to + 1));
		}
		i = k;
	}
	return parts;
}

const cache = {};
// A small road that ends on a carriageway is led on to the middle: there the lanes are worked out from.
function crossings(part, main) {
	const at = [];
	for (let i = 1; i < part.length; i++) for (let j = 1; j < main.length; j++) {
		const [a, b, c, d] = [part[i - 1], part[i], main[j - 1], main[j]];
		if (Math.min(a[0], b[0]) > Math.max(c[0], d[0]) || Math.max(a[0], b[0]) < Math.min(c[0], d[0]) || Math.min(a[1], b[1]) > Math.max(c[1], d[1]) || Math.max(a[1], b[1]) < Math.min(c[1], d[1])) continue;
		const side = (p, q, r) => (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0]);
		if (side(a, b, c) * side(a, b, d) <= 0 && side(c, d, a) * side(c, d, b) <= 0) at.push(c[1]);
	}
	return at;
}

function toMiddle(part, main, half, raised = () => false) {
	let line = part.slice();
	if ([line[0], line[line.length - 1]].some(end => { const near = main.reduce((a, b) => far(a, end) < far(b, end) ? a : b); return far(near, end) <= half + 2 && raised(near[1]); })) {
		const clear = resample(line, 3).filter(p => main.every(q => far(p, q) > half + 5));
		return clear.length > 5 ? clear : line.slice(0, 1);
	}
	for (const last of [false, true]) {
		const end = last ? line[line.length - 1] : line[0], near = main.reduce((a, b) => far(a, end) < far(b, end) ? a : b), d = far(near, end);
		if (d > half + 2 || d < JOINED) continue;
		if (last) line.push(near); else line.unshift(near);
	}
	return line;
}

function elementsOf(folder, files) {
	const seen = new Map();
	for (const file of files) for (const e of JSON.parse(fs.readFileSync(path.join(folder, file))).elements) if (e.type === 'way' && e.geometry && e.tags) seen.set(e.id, e);
	// A way that leaves the box of its download and comes back has nothing between: two ways here.
	return [...seen.values()].flatMap(e => {
		if (!e.geometry.includes(null)) return [e];
		const parts = [[]];
		for (const p of e.geometry) if (p) parts[parts.length - 1].push(p); else parts.push([]);
		return parts.filter(part => part.length > 1).map(geometry => ({ ...e, geometry }));
	});
}

// Works out once how everything lies and leaves it with the place, for the other threads.
function framesOf(folder, place) {
	const { strip } = place;
	if (!strip.frames) {
		if (strip.osm) {
			const elements = elementsOf(folder, strip.osm), line = highway(elements, strip.highway);
			cache.elements = strip.pieces.map(() => elements);
			cache.lines = strip.pieces.map(() => line);
		} else {
			cache.elements = strip.pieces.map(piece => {
				const all = elementsOf(folder, [piece.osm]);
				if (!piece.highway) return all;
				const main = ['trunk', 'primary', 'secondary'];
				return all.map(e => !main.includes(e.tags.highway) ? e : { ...e, tags: { ...e.tags, highway: piece.highway.includes(e.tags.ref) ? 'trunk' : 'secondary' } });
			});
			cache.lines = strip.pieces.map((piece, n) => highway(cache.elements[n], { towards: piece.towards || strip.towards, at: piece.at }));
			if (strip.dual) cache.lines = cache.lines.map((line, n) => middleOf(line, cache.elements[n]));
		}
		strip.frames = lay(strip, cache.lines);
	}
	return strip.frames;
}

function waysOf(folder, place) {
	const half = place.strip.dual ? halfOf(place.strip.dual) : 0;
	const bridged = (z, more = 0) => (place.strip.over || []).some(o => Math.abs(z - o.z) < o.half + more);
	const frames = framesOf(folder, place), ways = [], roads = [], tracks = frames.map(() => []);
	frames.forEach((f, n) => {
		const elements = cache.elements[n], line = cache.lines[n];
		const from = n ? f.from : -1e9, to = n + 1 < frames.length ? f.to : 1e9;
		const parts = cut(line.map(p => toMap(f, p)), n ? f.from : f.from - 400, n + 1 < frames.length ? f.to : f.to + 400);
		// Only the stretch that goes through the middle; the road may come near again further on.
		const main = parts.reduce((a, b) => b.length > a.length ? b : a);
		roads.push(main);
		const near = p => main.some(q => Math.abs(q[0] - p[0]) < DOUBLE && Math.abs(q[1] - p[1]) < DOUBLE);
		for (const e of elements) {
			const t = e.tags, way = { road: t.highway, rail: t.railway, water: t.waterway, dry: t.intermittent === 'yes', wide: parseFloat(t.width) || 0, pond: t.natural === 'water', building: !!t.building, surface: t.surface };
			const points = e.geometry.map(p => toMap(f, toCountry(p.lat, p.lon)));
			if (points.every(p => Math.abs(p[0]) > 4000)) continue;
			if (t.railway === 'rail' && t.gauge === rail.GAUGE && !t.service && f.rail !== false) tracks[n].push(points);
			if (way.building || way.pond) { if (points.every(p => p[1] > from + 8 && p[1] < to - 8)) ways.push({ ...way, points }); continue; }
			for (const part of cut(points, from + (n ? LINK_CLEAR : 0), to - (n + 1 < frames.length ? LINK_CLEAR : 0))) {
				// Judged by what lies in this piece: a way may go on far outside it.
				const even = way.road === 'trunk' ? resample(part, 10) : [];
				if (even.filter(near).length * 2 > even.length) continue;
				if (half && way.road && even.length === 0) {
					// What goes under the highway stays whole; what would have joined it up there ends beside it.
					const under = crossings(part, main).filter(z => bridged(z));
					if (under.length) { ways.push({ ...way, points: part }); continue; }
				}
				for (const free of way.road ? beside(part, main, half) : [part]) ways.push({ ...way, road: way.road === 'trunk' ? 'secondary' : way.road, points: half && way.road ? toMiddle(free, main, half, z => bridged(z, 14)) : free });
			}
		}
	});
	const whole = [...roads[0]];
	for (let n = 1; n < roads.length; n++) whole.push(...link(roads[n - 1], roads[n], place.strip.swing || 0), ...roads[n]);
	ways.unshift({ road: 'trunk', points: whole });
	const line = place.strip.rail === false ? [] : rail.alignment(tracks, frames, place.strip.rail);
	if (line.length) ways.push({ railway: true, points: line });
	return ways;
}

module.exports = { halfOf, framesOf, waysOf, elevationOf, toReal, toMap, between };
