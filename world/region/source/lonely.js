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

module.exports = { settle };
