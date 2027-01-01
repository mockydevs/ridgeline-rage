'use strict';
// Roads that neither lead to a highway nor off the place: on the map they hang in the air, because
// somebody has not drawn their join. They stay as tracks, which traffic leaves alone.
const REACH = 3.9; // m between the end of one road and the line of another that count as a join: the traffic's own is 4 (RoadNet.JOIN)
const DRIVEN = ['trunk', 'tertiary', 'unclassified'];

function settle(roads) {
	const cars = roads.filter(r => DRIVEN.includes(r.kind)), box = cars.map(r => [0, 1].map(k => [Math.min(...r.points.map(p => p[k])), Math.max(...r.points.map(p => p[k]))]));
	const joins = (end, n) => {
		if ([0, 1].some(k => end[k] < box[n][k][0] - REACH || end[k] > box[n][k][1] + REACH)) return false;
		return cars[n].points.some((a, i, all) => {
			const b = all[i + 1] || a, dx = b[0] - a[0], dz = b[1] - a[1], t = Math.max(0, Math.min(1, ((end[0] - a[0]) * dx + (end[1] - a[1]) * dz) / (dx * dx + dz * dz || 1)));
			return Math.hypot(a[0] + dx * t - end[0], a[1] + dz * t - end[1]) < REACH;
		});
	};
	const next = cars.map(() => new Set());
	cars.forEach((road, m) => { for (const end of [road.points[0], road.points[road.points.length - 1]]) cars.forEach((_, n) => { if (n !== m && joins(end, n)) { next[m].add(n); next[n].add(m); } }); });
	const open = [...cars.keys()].filter(n => cars[n].kind === 'trunk'), reached = new Set(open);
	while (open.length) for (const n of next[open.pop()]) if (!reached.has(n)) { reached.add(n); open.push(n); }
	let count = 0;
	cars.forEach((road, n) => { if (!reached.has(n)) { road.kind = 'track'; count++; } });
	return count;
}

// A highway needs some length between its last junction and the edge of the place, or the lanes there
// come out wrong. A side road that joins it later than that ends short of it instead.
const LAST = 60, SHORT = 36; // m before the edge; m from the highway
function clearEnds(roads, half) {
	const highways = roads.filter(r => r.kind === 'trunk'), ends = [];
	for (const r of highways) for (const line of [r.points, [...r.points].reverse()]) if (Math.max(...line[0].map(Math.abs)) > half - 5) {
		const part = [line[0]];
		for (let i = 1, s = 0; i < line.length && s < LAST; i++) { s += Math.hypot(line[i][0] - line[i - 1][0], line[i][1] - line[i - 1][1]); part.push(line[i]); }
		ends.push(part);
	}
	const off = p => Math.min(...ends.map(part => Math.min(...part.map(q => Math.hypot(q[0] - p[0], q[1] - p[1])))));
	let count = 0;
	for (let n = roads.length - 1; n >= 0; n--) if (roads[n].kind !== 'trunk') {
		const line = roads[n].points, before = line.length;
		for (const [take, at] of [['shift', () => line[0]], ['pop', () => line[line.length - 1]]]) if (line.length && off(at()) < 8) while (line.length && off(at()) < SHORT) line[take]();
		count += line.length < before ? 1 : 0;
		if (line.length < 4 && line.length < before) roads.splice(n, 1);
	}
	return count;
}

// The two carriageways of a highway without room between them: a side road that ends at one of them has
// to end between both, where it joins both, or those who turn into it only get away from the town.
const BESIDE = 7.4; // m between the carriageways, below twice REACH
function between(roads) {
	const halves = roads.filter(r => r.kind === 'trunk' && r.one && r.points.length > 20);
	const nearest = (r, p) => r.points.reduce((a, q) => { const d = Math.hypot(q[0] - p[0], q[1] - p[1]); return d < a.d ? { d, q } : a; }, { d: Infinity });
	let count = 0;
	for (const road of roads) if (DRIVEN.includes(road.kind) && road.kind !== 'trunk') for (const at of [0, road.points.length - 1]) {
		const p = road.points[at], [a, b] = halves.map(r => nearest(r, p)).filter(n => n.d < BESIDE).sort((m, n) => m.d - n.d);
		if (!a || !b || a.d > REACH || Math.hypot(a.q[0] - b.q[0], a.q[1] - b.q[1]) > BESIDE || b.d < REACH - 0.5) continue;
		road.points[at] = [(a.q[0] + b.q[0]) / 2, (a.q[1] + b.q[1]) / 2].map(v => Math.round(v * 100) / 100);
		count++;
	}
	return count;
}

// Ends of side roads that lie a few steps apart become one crossing: two so close have no room for a
// car between them, and the traffic would find no way through.
const APART = 8, LONG = 25; // m between the ends; m of road that may be bent to it
function gather(roads) {
	const ends = [], far = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
	for (const r of roads) if (DRIVEN.includes(r.kind) && r.kind !== 'trunk' && r.points.length > 3 && far(r.points[0], r.points[r.points.length - 1]) > LONG)
		for (const at of [0, r.points.length - 1]) ends.push({ road: r, at });
	let count = 0;
	ends.forEach((e, n) => {
		const p = e.road.points[e.at], to = ends.slice(0, n).find(o => o.road !== e.road && far(o.road.points[o.at], p) < APART);
		if (!to || far(to.road.points[to.at], p) < 0.05) return;
		e.road.points[e.at] = [...to.road.points[to.at]];
		count++;
	});
	return count;
}

// Takes the dead ends out, and those that become dead ends by it, where they lie further than this from a highway.
function alleys(ways, beyond, counts) {
	const far = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]), cell = 200, key = p => Math.floor(p[0] / cell) + ',' + Math.floor(p[1] / cell), highway = new Map();
	for (const w of ways) if (counts(w) && counts(w).kind === 'trunk') for (const p of w.points) { const k = key(p); if (!highway.has(k)) highway.set(k, []); highway.get(k).push(p); }
	const reach = Math.ceil(beyond / cell), away = p => { for (let i = -reach; i <= reach; i++) for (let j = -reach; j <= reach; j++) for (const q of highway.get(key([p[0] + i * cell, p[1] + j * cell])) || []) if (far(p, q) < beyond) return false; return true; };
	const open = new Set(ways.filter(w => counts(w) && counts(w).kind !== 'trunk' && w.points.every(away)));
	let count = 0;
	for (let more = true; more;) {
		more = false;
		const at = new Map(), spot = p => Math.round(p[0] / 3) + ',' + Math.round(p[1] / 3);
		for (const w of ways) if (counts(w)) for (const k of new Set(w.points.map(spot))) at.set(k, (at.get(k) || 0) + 1);
		for (const w of [...open]) if ([w.points[0], w.points[w.points.length - 1]].some(p => at.get(spot(p)) < 2)) {
			ways.splice(ways.indexOf(w), 1); open.delete(w); count++; more = true;
		}
	}
	return count;
}

// A road that goes one way needs another that leads to where it begins and one that leads on from where it ends, or the
// edge of the place. Where the map has none it goes both ways, and so do those that then lead nowhere because of it.
function oneWays(roads, hx, hz) {
	const cars = roads.filter(r => DRIVEN.includes(r.kind)), far = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
	const box = cars.map(r => [0, 1].map(k => [Math.min(...r.points.map(p => p[k])) - REACH, Math.max(...r.points.map(p => p[k])) + REACH]));
	const served = (r, start) => {
		const p = r.points[start ? 0 : r.points.length - 1];
		if (Math.abs(p[0]) > hx - 12 || Math.abs(p[1]) > hz - 12 || far(r.points[0], r.points[r.points.length - 1]) < REACH) return true;
		return cars.some((o, n) => {
			if (o === r || [0, 1].some(k => p[k] < box[n][k][0] || p[k] > box[n][k][1])) return false;
			// One that only begins there does not lead there, nor does one lead on that only ends there.
			const ring = far(o.points[0], o.points[o.points.length - 1]) < REACH, line = !o.one || ring ? o.points : start ? o.points.slice(1) : o.points.slice(0, -1);
			return line.some(q => far(q, p) < REACH) && (!o.one || ring || far(start ? o.points[0] : o.points[o.points.length - 1], p) > REACH);
		});
	};
	let count = 0;
	for (let more = true; more;) {
		more = false;
		for (const r of cars) if (r.one && !(served(r, true) && served(r, false))) { delete r.one; count++; more = true; }
	}
	return count;
}

module.exports = { settle, clearEnds, gather, alleys, oneWays, between };
