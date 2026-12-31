'use strict';
// The standard gauge railway beside the Mombasa road: one line from the real tracks of every piece of a strip,
// and how high it runs: on banks and through cuttings, and on a bridge over every road, trail and hollow.
const { clamp, lerp, blur } = require('./util.js');

const GAUGE = '1435', STEP = 8; // m between its points
const GRADE = 0.035, CUT = 7, BANK = 6; // steepest; deepest into a hill, highest bank
const UNDER = 8.4; // m from a road up to the rails of a bridge: a lorry and the girder
const HALF = 3.4; // m of level bed to each side
const BEYOND = 1600; // m it goes on outside the map, for a train to come from
const EVEN = 16; // points either way over which its bends are eased

const far = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);

// tracks: one list of [[x, z], ...] for each piece; pieces: { from, to } in z. ends: [x, z] points to pass
// before the first track and after the last, or nothing. The line goes from north to south.
function alignment(tracks, pieces, ends = {}) {
	const line = [];
	pieces.forEach(({ from, to }, n) => {
		let last = null;
		for (let z = from; z <= to; z += 20) {
			let best = null;
			// Beside a station lie several tracks: the one that goes on where the last was.
			for (const track of tracks[n]) for (let i = 0; i + 1 < track.length; i++) {
				const a = track[i], b = track[i + 1];
				if (a[1] === b[1] || (a[1] - z) * (b[1] - z) > 0) continue;
				const x = lerp(a[0], b[0], (z - a[1]) / (b[1] - a[1]));
				if (Math.abs(x) < 2000 && (best === null || Math.abs(x - (last ?? 0)) < Math.abs(best - (last ?? 0)))) best = x;
			}
			if (best !== null && (last === null || Math.abs(best - last) < 120)) { line.push([best, z]); last = best; }
		}
	});
	if (line.length < 2) return [];
	const all = [...(ends.before || []), ...line, ...(ends.after || [])];
	const out = (p, q) => { const l = far(p, q); return [p[0] + (p[0] - q[0]) / l * BEYOND, p[1] + (p[1] - q[1]) / l * BEYOND]; };
	all.unshift(out(all[0], all[Math.min(20, all.length - 1)]));
	all.push(out(all[all.length - 1], all[Math.max(0, all.length - 21)]));
	return ease(even(all));
}

function even(points) {
	const result = [points[0]];
	let rest = STEP;
	for (let i = 0; i + 1 < points.length; i++) {
		const l = far(points[i], points[i + 1]);
		while (rest <= l) { result.push([0, 1].map(k => lerp(points[i][k], points[i + 1][k], rest / l))); rest += STEP; }
		rest -= l;
	}
	return result;
}
function ease(points) {
	for (let round = 0; round < 3; round++) { const x = blur(points.map(p => p[0]), EVEN), z = blur(points.map(p => p[1]), EVEN); points = points.map((p, i) => [x[i], z[i]]); }
	return even(points);
}

// ground: (x, z) -> m. over: (x, z, reach) -> the height of the highest road or trail within reach, or null.
// room: (x, z) -> m to the edge of the nearest road or trail. Returns { points: [[x, y, z]], bridges: [[from, to]] }.
function profile(line, ground, over, room, inside) {
	const lie = line.map(p => ground(p[0], p[1])), crossed = line.map(p => over(p[0], p[1], 9)), n = line.length;
	const y = blur(lie, 40).map((v, i) => Math.max(v, lie[i] - CUT, crossed[i] === null ? -Infinity : crossed[i] + UNDER));
	for (let i = 1; i < n; i++) y[i] = Math.max(y[i], y[i - 1] - GRADE * STEP);
	for (let i = n - 2; i >= 0; i--) y[i] = Math.max(y[i], y[i + 1] - GRADE * STEP);
	const even = blur(y, 6);
	// Rounding the top off took some of the room over the roads: given back over a long way, without a step.
	const lack = even.map((v, i) => crossed[i] === null ? 0 : Math.max(0, crossed[i] + UNDER - 0.6 - v));
	for (let i = 1; i < n; i++) lack[i] = Math.max(lack[i], lack[i - 1] - 0.01 * STEP);
	for (let i = n - 2; i >= 0; i--) lack[i] = Math.max(lack[i], lack[i + 1] - 0.01 * STEP);
	const level = even.map((v, i) => v + lack[i]);
	const high = line.map((p, i) => {
		const up = level[i] - lie[i];
		return !inside(p[0], p[1]) || crossed[i] !== null || up > BANK || room(p[0], p[1]) < HALF + 1.5 + Math.abs(up) * 1.6;
	});
	const bridges = [];
	for (let i = 0; i < n; i++) if (high[i]) {
		const last = bridges[bridges.length - 1];
		if (last && i - last[1] < 8) last[1] = i; else bridges.push([i, i]);
	}
	return {
		points: line.map((p, i) => [p[0], level[i], p[1]]),
		bridges: bridges.map(([a, b]) => [clamp(a - 2, 0, n - 1), clamp(b + 2, 0, n - 1)]),
	};
}

// The old metre gauge line, one real track after another: it lies on the ground as it finds it, and runs level
// through every road it meets, the rails sunk into it. low: how far the bed is under the rails there, in m.
function old(points, ground, over, inside) {
	const line = even(points);
	if (far(line[line.length - 1], points[points.length - 1]) > 1) line.push(points[points.length - 1]);
	const crossed = line.map(p => over(p[0], p[1], 2)), y = blur(line.map(p => ground(p[0], p[1])), 4).map(v => v + 0.3);
	const EASE = 5, runs = [];
	const level = y.map((v, i) => {
		let near = EASE, at = null;
		for (let k = -EASE + 1; k < EASE; k++) if (crossed[i + k] != null && Math.abs(k) < near) { near = Math.abs(k); at = crossed[i + k] + 0.02; }
		return { y: at === null ? v : lerp(at, v, near / EASE), low: 0.05 + 0.5 * near / EASE };
	});
	// Only what lies inside the place, in as many pieces as that makes.
	line.forEach((p, i) => {
		if (!inside(p[0], p[1])) return;
		if (!i || !inside(line[i - 1][0], line[i - 1][1])) runs.push([]);
		runs[runs.length - 1].push({ point: [p[0], level[i].y, p[1]], low: level[i].low });
	});
	return runs.filter(run => run.length > 2).map(run => ({ old: true, points: run.map(r => r.point), low: run.map(r => r.low), bridges: [] }));
}

module.exports = { alignment, profile, old, GAUGE, HALF, STEP };
