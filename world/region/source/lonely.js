'use strict';
// Roads that neither lead to a highway nor off the place: on the map they hang in the air, because
// somebody has not drawn their join. They stay as tracks, which traffic leaves alone.
const REACH = 5; // m between the end of one road and the line of another that count as a join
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
		for (const [take, at] of [['shift', () => line[0]], ['pop', () => line[line.length - 1]]]) if (line.length && off(at()) < REACH + 3) while (line.length && off(at()) < SHORT) line[take]();
		count += line.length < before ? 1 : 0;
		if (line.length < 4 && line.length < before) roads.splice(n, 1);
	}
	return count;
}

module.exports = { settle, clearEnds };
