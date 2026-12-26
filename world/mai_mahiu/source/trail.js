'use strict';
// The shape of the trail along its length: height, width, banking, jumps and dips.
const { clamp, smooth, noise, resample, blur } = require('./util.js');

const MAX_DOWN = 0.22, MAX_UP = 0.13; // rise over run

// Sideways meander so long straights still ask something of the rider.
function meander(points, seed, amplitude, quiet) {
	const n = points.length;
	return points.map((p, i) => {
		const a = points[Math.max(0, i - 4)], b = points[Math.min(n - 1, i + 4)];
		let tx = b[0] - a[0], tz = b[1] - a[1];
		const len = Math.hypot(tx, tz) || 1;
		tx /= len;
		tz /= len;
		const s = i * 2;
		let k = smooth(0, 50, Math.min(s, (n - 1) * 2 - s));
		for (const [from, to] of quiet) k *= 1 - smooth(from - 40, from, s) * (1 - smooth(to, to + 40, s));
		const off = amplitude * k * (noise(s / 38, 0.5, seed) * 1.3 + 0.35 * noise(s / 17, 0.5, seed + 1));
		return [p[0] - tz * off, p[1] + tx * off];
	});
}

// Signed curvature in 1/m, positive turning right seen from above (+X right, -Z ahead).
function curvature(points) {
	const n = points.length, k = new Array(n).fill(0);
	for (let i = 6; i < n - 6; i++) {
		const a = points[i - 6], b = points[i], c = points[i + 6];
		const h1 = Math.atan2(b[1] - a[1], b[0] - a[0]), h2 = Math.atan2(c[1] - b[1], c[0] - b[0]);
		k[i] = Math.atan2(Math.sin(h2 - h1), Math.cos(h2 - h1)) / 6;
	}
	return blur(k, 4);
}

// Keeps the grade within limits while staying as near the ground as possible. `pin` holds
// samples that must not move (road crossings and junctions).
function grade(y, pin, maxDown, maxUp) {
	const out = y.slice();
	for (let pass = 0; pass < 4000; pass++) {
		let moved = 0;
		for (let j = 1; j < out.length; j++) {
			const i = pass % 2 ? out.length - j : j;
			const d = out[i] - out[i - 1];
			const down = Array.isArray(maxDown) ? maxDown[i] : maxDown;
			const excess = d > maxUp ? d - maxUp : d < -down ? d + down : 0;
			if (excess === 0) continue;
			const a = pin[i - 1] !== null, b = pin[i] !== null;
			if (a && b) continue;
			const share = a ? 0 : b ? 1 : 0.5;
			out[i - 1] += excess * share;
			out[i] -= excess * (1 - share);
			moved = Math.max(moved, Math.abs(excess));
		}
		if (moved < 1e-3) break;
	}
	return out;
}

// Rounds off crests that would throw a bike at speed where no jump is meant, and sharp hollows.
// The limits are vertical curvature, 1/m, judged over 12 m.
function round(y, pin) {
	const SPAN = 6, CREST = -0.011, HOLLOW = 0.022;
	for (let pass = 0; pass < 3000; pass++) {
		let moved = 0;
		for (let i = SPAN; i < y.length - SPAN; i++) {
			if (pin[i] !== null) continue;
			const chord = (y[i - SPAN] + y[i + SPAN]) / 2;
			const k = 2 * (chord - y[i]) / (SPAN * SPAN);
			const want = k < CREST ? CREST : k > HOLLOW ? HOLLOW : null;
			if (want === null) continue;
			const change = (chord - want * SPAN * SPAN / 2 - y[i]) * 0.5;
			y[i] += change;
			moved = Math.max(moved, Math.abs(change));
		}
		if (moved < 1e-4) break;
	}
}

// A road's height is fixed. Where the trail runs down from its edge it goes over gently: it stays above a
// curve that begins level with the road and steepens to the limit, until that meets the trail's own line.
function leave(y, road) {
	const CREST = 0.021, STEEPEST = 0.27, REACH = 45;
	for (let edge = 0; edge < y.length; edge++) {
		if (road[edge] === null) continue;
		for (const way of [-1, 1]) {
			let least = y[edge], slope = 0;
			for (let e = 1; e <= REACH; e++) {
				const i = edge + way * e;
				if (i < 0 || i >= y.length || road[i] !== null) break;
				slope = Math.min(slope + CREST, STEEPEST);
				least -= slope;
				if (y[i] >= least && e > 2) break;
				y[i] = Math.max(y[i], least);
			}
		}
	}
}

// Samples every metre: { x, z, y, w (half width), bank, k (curvature), s }.
function design(line, ground, road, options) {
	const points = resample(line, 1);
	const n = points.length;
	const pin = points.map(p => road(p[0], p[1]));
	const crossed = pin.slice();
	let y = blur(points.map(p => ground(p[0], p[1])), 7).map((v, i) => pin[i] === null ? v : pin[i]);
	for (const [index, value] of options.ends || []) {
		for (let j = 0; j < 8; j++) {
			const i = index < 0 ? n - 1 - j : j;
			y[i] = value;
			pin[i] = value;
		}
	}
	// Tight bends are flatter than the straights, so that there is room to brake and turn.
	const steepest = options.maxDown || MAX_DOWN;
	const bends = blur(curvature(points).map(v => smooth(0.018, 0.05, Math.abs(v))), 6);
	y = grade(y, pin, bends.map(v => steepest * (1 - 0.4 * v)), options.maxUp || MAX_UP);
	const soft = blur(y, 4);
	y = y.map((v, i) => pin[i] === null ? soft[i] : v);
	round(y, pin);
	if (!options.ends) leave(y, crossed); // a shortcut may drop away suddenly
	const k = curvature(points);
	// Banking builds and fades over several metres, so that a bike is not tipped out of it.
	const banks = blur(k.map((v, i) => clamp(Math.abs(v) * 4.5, 0, 0.19) * smooth(14, 40, Math.min(i, n - 1 - i))), 5);
	return points.map((p, i) => {
		const turn = Math.abs(k[i]);
		return {
			x: p[0], z: p[1], y: y[i], k: k[i], s: i,
			// Bends are wider, with room to run out.
			w: options.half + (options.half > 1.5 ? Math.min(0.5, 0.5 * smooth(0.008, 0.04, turn) + 0.08 * noise(i / 60, 0.5, options.seed)) : 0),
			// Cross slope, rise per metre towards the outside of the bend.
			bank: banks[i],
			road: pin[i] !== null,
		};
	});
}

// A table-top: curved take-off to a lip, a short flat, and a long landing down the far side.
const JUMP = { up: 8, table: 3.5, down: 10 };
function jumpShape(d, height) {
	const { up, table, down } = JUMP;
	if (d < -up || d > table + down) return 0;
	if (d < 0) return height * Math.pow((d + up) / up, 1.8);
	if (d < table) return height;
	return height * (1 - smooth(0, down, d - table));
}

// Where the line is straight enough and not too steep for a jump, spread along the whole trail.
function jumpSites(t, avoid, count) {
	const free = i => {
		if (i < 120 || i > t.length - 100) return false;
		let turn = 0;
		for (let j = i - 24; j < i + 40; j++) {
			turn += t[j].k;
			if (Math.abs(t[j].k) > 0.017 || t[j].road) return false;
		}
		if (Math.abs(turn) > 0.4) return false;
		const g = (t[i + 30].y - t[i - 20].y) / 50;
		if (g > 0.02 || g < -0.2) return false;
		// Not in a hollow or over a crest, which would swallow the jump or double it.
		if (Math.abs(t[i].y - (t[i - 10].y * 15 + t[i + 15].y * 10) / 25) > 0.12) return false;
		return !avoid.some(([a, b]) => Math.abs(i - a) < 60 || Math.abs(i - b) < 60);
	};
	const candidates = [];
	for (let i = 0; i < t.length; i++) if (free(i)) candidates.push(i);
	const chosen = [];
	// Evenly spaced targets, each taking the nearest usable place.
	for (let j = 0; j < count; j++) {
		const target = t.length * (j + 0.6) / count;
		const best = candidates.filter(i => chosen.every(c => Math.abs(c - i) > 220))
			.sort((a, b) => Math.abs(a - target) - Math.abs(b - target))[0];
		if (best !== undefined) chosen.push(best);
	}
	return chosen.sort((a, b) => a - b);
}

// Jumps and drainage dips. Returns what was added.
function features(t, avoid, count) {
	const sites = jumpSites(t, avoid, count);
	const jumps = sites.map((s, n) => ({ s, height: [0.55, 0.7, 0.8, 0.65, 0.9, 0.75, 0.7][n % 7] }));
	for (const jump of jumps) {
		for (const p of t) p.y += jumpShape(p.s - jump.s, jump.height);
	}
	const dips = [];
	for (let s = 150; s < t.length - 80; s += 125) {
		for (let at = s; at < s + 60; at += 5) {
			const clear = jumps.every(j => Math.abs(j.s - at) > 45) && !t[at].road && Math.abs(t[at].k) < 0.03
				&& avoid.every(([a, b]) => Math.abs(at - a) > 20 && Math.abs(at - b) > 20);
			if (!clear) continue;
			dips.push(at);
			for (const p of t) {
				const d = Math.abs(p.s - at);
				if (d < 4.5) p.y -= 0.14 * (1 + Math.cos(Math.PI * d / 4.5));
			}
			break;
		}
	}
	return { jumps, dips };
}

module.exports = { meander, design, features, MAX_DOWN };
