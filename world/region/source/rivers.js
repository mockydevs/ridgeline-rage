'use strict';
// The rivers of a place that have water all year. Their lines are the real ones, in the direction of the water; the heights
// are coarser than a river, so a bed is cut for it that never rises, as deep below the lowest ground close by as a river is.
const { resample, blur, smooth } = require('./util.js');

const STEP = 4; // m between two points
const LEAST = 60, WIDE = 8; // m: of a river worth having, across one whose width nobody gives
const BESIDE = 12; // m to each side in which the lowest ground is looked for
const WATER = 0.3, DEPTH = 1.2; // m from there down to the water and to the bed
const MOST = 9; // m that it is cut into a rise; over more the heights are wrong and it starts afresh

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
		if (low[low.length - 1] > low[0] + 2) { low.reverse(); line.reverse(); } // drawn from its mouth up
		const falling = values => { let least = Infinity; return values.map(v => least = v - least > MOST ? v : Math.min(least, v)); };
		const soft = blur(falling(low), 3);
		river.points = falling(low.map((v, n) => Math.min(v, soft[n]))).map((y, n) => ({ x: line[n][0], z: line[n][1], y: y - WATER }));
	}
	// Where it starts afresh there are two rivers.
	return rivers.flatMap(({ wide, points }) => {
		const parts = [[]];
		points.forEach((p, n) => { if (n && p.y > points[n - 1].y + 0.05) parts.push([]); parts[parts.length - 1].push(p); });
		return parts.filter(p => p.length * STEP > LEAST).map(p => ({ wide, points: p }));
	});
}

// The ground d metres from the middle of a river that is so wide.
const bedded = (h, water, d, wide) => Math.min(h, water - (DEPTH - WATER) * (1 - smooth(wide * 0.2, wide * 0.5, d)) + Math.max(0, d - wide * 0.5) * 0.45);

// The bridges of a road: [{ at: [x, y, z] of its middle, way: [x, z] along it, half, long, wide: of the river, water }]. Its points there
// are marked "drop". away(x, z): m from the nearest river.
function bridged(road, rivers, away) {
	const points = road.points, found = [];
	let last = -Infinity;
	for (let n = 0; n + 1 < points.length; n++) {
		const a = points[n], b = points[n + 1];
		if (n - last < 5 || away(a.x, a.z) > 8 || a.deck) continue;
		for (const river of rivers) for (let k = 0; k + 1 < river.points.length; k++) {
			const p = river.points[k], q = river.points[k + 1];
			if (Math.abs(p.x - a.x) > 12 || Math.abs(p.z - a.z) > 12) continue;
			const dx = b.x - a.x, dz = b.z - a.z, ex = q.x - p.x, ez = q.z - p.z, turn = dx * ez - dz * ex, sine = Math.abs(turn) / (Math.hypot(dx, dz) * Math.hypot(ex, ez) || 1);
			if (sine < 0.35) continue; // it runs along the river
			const t = ((p.x - a.x) * ez - (p.z - a.z) * ex) / turn, u = ((p.x - a.x) * dz - (p.z - a.z) * dx) / turn;
			if (t < 0 || t > 1 || u < 0 || u > 1 || n - last < 5) continue;
			const long = Math.round(river.wide / sine + 6), l = Math.hypot(dx, dz);
			for (let m = 0; m < points.length; m++) if (Math.hypot(points[m].x - a.x, points[m].z - a.z) < long / 2 + 2 && Math.abs(m - n) * 3 < long) points[m].drop = true;
			found.push({ at: [a.x + dx * t, a.y + (b.y - a.y) * t, a.z + dz * t], way: [dx / l, dz / l], half: road.spec.half, long, wide: river.wide / sine, water: p.y });
			last = n;
		}
	}
	return found;
}

module.exports = { flowing, bedded, bridged, REACH: 24 };
