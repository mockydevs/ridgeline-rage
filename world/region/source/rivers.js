'use strict';
// The rivers of a place that have water all year. Their lines are the real ones, in the direction of the water; the heights
// are coarser than a river, so a bed is cut for it that never rises, as deep below the lowest ground close by as a river is.
const { resample, blur, smooth } = require('./util.js');

const STEP = 4; // m between two points
const LEAST = 60, WIDE = 8; // m: of a river worth having, across one whose width nobody gives
const BESIDE = 12; // m to each side in which the lowest ground is looked for
const WATER = 0.3, DEPTH = 1.2; // m from there down to the water and to the bed
const MOST = 7; // m that it is cut into a rise; over more the heights are wrong and it starts afresh

// Drawn in pieces: one that begins where another ends goes on from it.
function joined(lines) {
	for (let again = true; again;) {
		again = false;
		for (const a of lines) {
			const end = a.points[a.points.length - 1], b = lines.find(o => o !== a && Math.hypot(o.points[0][0] - end[0], o.points[0][1] - end[1]) < 1);
			if (!b) continue;
			a.points.push(...b.points.slice(1));
			a.wide = Math.max(a.wide, b.wide);
			lines.splice(lines.indexOf(b), 1);
			again = true;
			break;
		}
	}
	return lines;
}

// [{ wide, points: [{ x, z, y }] }]: y is how high the water stands. ground(x, z), inside(x, z).
function flowing(ways, ground, inside) {
	const rivers = [];
	for (const { wide, points } of joined(ways.filter(w => w.water === 'river' && !w.dry && w.points.length > 1).map(w => ({ wide: w.wide, points: [...w.points] })))) {
		let part = [];
		for (const p of [...resample(points, STEP), null]) {
			if (p && inside(p[0], p[1])) { part.push(p); continue; }
			if (part.length * STEP > LEAST) rivers.push({ wide: wide ? Math.min(Math.max(wide, 5), 12) : WIDE, points: part });
			part = [];
		}
	}
	for (const river of rivers) {
		const line = river.points;
		const low = line.map((p, n) => {
			const a = line[Math.max(n - 2, 0)], b = line[Math.min(n + 2, line.length - 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
			let least = Infinity;
			for (let off = -BESIDE; off <= BESIDE; off += 2) {
				const x = p[0] - (b[1] - a[1]) / l * off, z = p[1] + (b[0] - a[0]) / l * off;
				if (inside(x, z)) least = Math.min(least, ground(x, z));
			}
			return least === Infinity ? ground(p[0], p[1]) : least;
		});
		let least = Infinity;
		const falls = blur(low.map(v => least = v - least > MOST ? v : Math.min(least, v)), 3);
		river.points = line.map((p, n) => ({ x: p[0], z: p[1], y: Math.min(falls[n], low[n]) - WATER }));
	}
	return rivers;
}

// The ground d metres from the middle of a river that is so wide.
const bedded = (h, water, d, wide) => Math.min(h, water - (DEPTH - WATER) * (1 - smooth(wide * 0.2, wide * 0.5, d)) + Math.max(0, d - wide * 0.5) * 0.45);

module.exports = { flowing, bedded, REACH: 24 };
