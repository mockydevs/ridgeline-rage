'use strict';
// The rivers of a place that have water all year. Their lines are the real ones, in the direction of the water; the heights
// are coarser than a river, so a bed is cut for it that never rises, as deep below the lowest ground close by as a river is.
const { resample, blur, smooth } = require('./util.js');

const STEP = 4; // m between two points
const LEAST = 60, WIDE = 8; // m: of a river worth having, across one whose width nobody gives
const BESIDE = 12; // m to each side in which the lowest ground is looked for
const WATER = 0.3, DEPTH = 1.2; // m from there down to the water and to the bed
const ACROSS = 260; // m to each side in which a mapped bank is looked for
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

// A line of [x, z] moved to the middle between the mapped banks ([[x, z], [x, z]] each), with how wide the river is at every
// point. Where a bank is missing on one side it goes on as before and after; a side river that only meets them is left as it is.
function between(line, banks, widest) {
	const near = new Map(), cell = (x, z) => Math.floor(x / 50) + ',' + Math.floor(z / 50);
	for (const leg of banks) {
		const [a, b] = leg, parts = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 25) || 1, met = new Set();
		for (let n = 0; n <= parts; n++) met.add(cell(a[0] + (b[0] - a[0]) * n / parts, a[1] + (b[1] - a[1]) * n / parts));
		for (const k of met) { if (!near.has(k)) near.set(k, []); near.get(k).push(leg); }
	}
	const bank = (p, dx, dz) => {
		let least = Infinity;
		const met = new Set();
		for (let d = 0; d <= ACROSS && d < least + 50; d += 20) for (const sx of [-25, 0, 25]) for (const sz of [-25, 0, 25]) for (const leg of near.get(cell(p[0] + dx * d + sx, p[1] + dz * d + sz)) || []) {
			if (met.has(leg)) continue;
			met.add(leg);
			const [a, b] = leg, ex = b[0] - a[0], ez = b[1] - a[1], turn = dx * ez - dz * ex;
			if (Math.abs(turn) < 1e-9) continue;
			const t = ((a[0] - p[0]) * ez - (a[1] - p[1]) * ex) / turn, u = ((a[0] - p[0]) * dz - (a[1] - p[1]) * dx) / turn;
			if (t > 0 && t <= ACROSS && u >= 0 && u <= 1) least = Math.min(least, t);
		}
		return least;
	};
	const found = line.map((p, n) => {
		const a = line[Math.max(n - 4, 0)], b = line[Math.min(n + 4, line.length - 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, side = [-(b[1] - a[1]) / l, (b[0] - a[0]) / l];
		const right = bank(p, side[0], side[1]), left = bank(p, -side[0], -side[1]);
		return right < Infinity && left < Infinity ? { side, off: (right - left) / 2, wide: Math.min(right + left, widest) } : { side };
	});
	const known = found.flatMap((f, n) => f.wide ? [n] : []);
	if (known.length < line.length * 0.7) return line.map(at => ({ at, wide: 0 }));
	const closest = n => found[known.reduce((a, b) => Math.abs(b - n) < Math.abs(a - n) ? b : a)];
	const whole = found.map((f, n) => f.wide ? f : closest(n)), off = blur(whole.map(f => f.off), 6), wide = blur(whole.map(f => f.wide), 5);
	return line.map((p, n) => ({ at: [p[0] + found[n].side[0] * off[n], p[1] + found[n].side[1] * off[n]], wide: Math.max(wide[n], 5) }));
}

// [{ wide, points: [{ x, z, y }] }]: y is how high the water stands. ground(x, z), inside(x, z). With mapped banks every point
// has its own "wide", and that of the river is the greatest of them.
function flowing(ways, ground, inside, widest = 12, banks = []) {
	const rivers = [];
	for (const { wide, points } of joined(ways.filter(w => w.water === 'river' && !w.dry && w.points.length > 1).map(w => ({ wide: w.wide, points: [...w.points] })))) {
		let part = [];
		for (const p of [...resample(points, STEP), null]) {
			if (p && inside(p[0], p[1])) { part.push(p); continue; }
			if (part.length * STEP > LEAST) rivers.push({ wide: wide ? Math.min(Math.max(wide, 5), widest) : WIDE, points: part });
			part = [];
		}
	}
	if (banks.length) for (const river of rivers) {
		const middle = between(river.points, banks, widest);
		if (!middle[0].wide) continue;
		// Evenly spaced again: in a bend the middle is shorter or longer than the line that was drawn.
		const even = resample(middle.map(m => m.at), STEP).filter(p => inside(p[0], p[1]));
		let n = 0;
		river.wides = even.map(p => {
			const far = k => Math.hypot(middle[k].at[0] - p[0], middle[k].at[1] - p[1]);
			for (let k = n; k < Math.min(n + 12, middle.length); k++) if (far(k) < far(n)) n = k;
			return middle[n].wide;
		});
		river.points = even;
		river.wide = Math.max(...river.wides);
	}
	for (const river of rivers) {
		const line = river.points;
		const low = line.map((p, n) => {
			const a = line[Math.max(n - 2, 0)], b = line[Math.min(n + 2, line.length - 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1;
			let least = Infinity;
			for (let off = -Math.max(BESIDE, river.wide * 0.8); off <= Math.max(BESIDE, river.wide * 0.8); off += 2) {
				const x = p[0] - (b[1] - a[1]) / l * off, z = p[1] + (b[0] - a[0]) / l * off;
				if (inside(x, z)) least = Math.min(least, ground(x, z));
			}
			return least === Infinity ? ground(p[0], p[1]) : least;
		});
		if (low[low.length - 1] > low[0] + 2) { low.reverse(); line.reverse(); if (river.wides) river.wides.reverse(); } // drawn from its mouth up
		const sinking = values => { let least = Infinity; return values.map(v => least = v - least > MOST ? v : Math.min(least, v)); };
		const soft = blur(sinking(low), 3);
		river.points = sinking(low.map((v, n) => Math.min(v, soft[n]))).map((y, n) => ({ x: line[n][0], z: line[n][1], y: y - WATER, ...(river.wides && { wide: river.wides[n] }) }));
	}
	// Where it starts afresh there are two rivers.
	return rivers.flatMap(({ wide, points }) => {
		const parts = [[]];
		points.forEach((p, n) => { if (n && p.y > points[n - 1].y + 0.05) parts.push([]); parts[parts.length - 1].push(p); });
		return parts.filter(p => p.length * STEP > LEAST).map(p => ({ wide, points: p }));
	});
}

// Where the water drops steeply it falls instead: over an edge where the steep stretch begins, into a gorge that it has cut back to there.
// Changes the heights of the water. [{ at: [x, z] of the edge, way: [x, z] downstream, top, foot, wide, pool: [[x, z], …] below it }]
const STEEP = 0.34, APART = 150; // m between two falls of one stretch
// "highest": m that one fall may drop; a longer steep stretch becomes a staircase of them.
// "slope": how steep the bed is where it begins to fall. "apart": m of a steep stretch for each fall.
// "over": m of flat bed that do not end a steep stretch, where the heights are too coarse for one high fall.
function falling(rivers, least, highest = Infinity, slope = STEEP, apart = APART, over = 3 * STEP) {
	const found = [];
	for (const river of rivers) {
		const line = river.points, steep = line.map((p, n) => { const a = line[Math.max(n - 3, 0)], b = line[Math.min(n + 3, line.length - 1)]; return (a.y - b.y) / (6 * STEP) > slope; });
		for (let n = 4; n < line.length - 12; n++) {
			if (!steep[n]) continue;
			let end = n;
			while (end + 1 < line.length - 8 && steep.slice(end + 1, end + 1 + Math.round(over / STEP)).includes(true)) end++;
			const drop = line[n].y - line[end].y, parts = Math.max(1, Math.round((end - n) * STEP / apart), Math.ceil(drop / highest));
			if (drop >= least) for (let k = 0; k < parts; k++) {
				const from = n + Math.round((end - n) * k / parts), to = n + Math.round((end - n) * (k + 1) / parts), top = line[from].y, foot = line[to].y;
				if (top - foot < least * 0.6) continue;
				for (let m = from + 1; m <= to; m++) line[m].y = foot;
				const a = line[Math.max(from - 3, 0)], b = line[Math.min(from + 5, line.length - 1)], l = Math.hypot(b.x - a.x, b.z - a.z) || 1;
				found.push({ at: [line[from].x, line[from].z], way: [(b.x - a.x) / l, (b.z - a.z) / l], top, foot, wide: river.wide, pool: line.slice(from + 1, to + 1).map(p => [p.x, p.z]) });
			}
			n = end + 6;
		}
	}
	return found;
}

// How low the ground is at (x, z) in the gorge below a waterfall, Infinity outside it. rough(x, z): -1 to 1.
const GORGE = 75; // m to each side
function gorge(fall, x, z, rough) {
	const dx = x - fall.at[0], dz = z - fall.at[1], on = dx * fall.way[0] + dz * fall.way[1], off = dx * fall.way[1] - dz * fall.way[0];
	if (on < 1.5 + 0.004 * off * off + 1.5 * rough) return Infinity; // the wall the water falls over, curving round it
	let near = Infinity;
	for (const p of fall.pool) near = Math.min(near, Math.hypot(p[0] - x, p[1] - z));
	if (near > GORGE) return Infinity;
	const basin = fall.wide * 0.5 + 3 + (fall.top - fall.foot) * 0.07 * Math.max(0, 1 - on / 60);
	return fall.foot - WATER - 0.9 + Math.max(0, near - basin * (1 + 0.25 * rough)) * (1.9 + 0.5 * rough);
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
			const long = Math.round((p.wide || river.wide) / sine + 6), l = Math.hypot(dx, dz);
			for (let m = 0; m < points.length; m++) if (Math.hypot(points[m].x - a.x, points[m].z - a.z) < long / 2 + 2 && Math.abs(m - n) * 3 < long) points[m].drop = true;
			found.push({ at: [a.x + dx * t, a.y + (b.y - a.y) * t, a.z + dz * t], way: [dx / l, dz / l], half: road.spec.half, long, wide: (p.wide || river.wide) / sine, water: p.y });
			last = n;
		}
	}
	return found;
}

module.exports = { flowing, falling, gorge, GORGE, bedded, bridged, REACH: 24 };
