'use strict';
// The natural ground of a place on a 2 m grid: measured heights, sharpened where the 30 m survey has
// blurred cliffs, with rock layers, gullies and small unevenness added.
const { clamp, lerp, smooth, noise, fbm } = require('./util.js');
const { open: openGeo } = require('./geo.js');
const { run, shared } = require('./parallel.js');

const COARSE = 8; // m, grid for what changes slowly

// Bilinear reading of a grid whose cell i has its middle at (i + 0.5) * step from the west or north edge.
function reader(grid, w, d, step, size) {
	return (x, z) => {
		const gx = clamp((x + size[0] / 2) / step - 0.5, 0, w - 1.001), gz = clamp((z + size[1] / 2) / step - 0.5, 0, d - 1.001);
		const c = gx | 0, r = gz | 0, u = gx - c, v = gz - r, i = r * w + c;
		return lerp(lerp(grid[i], grid[i + 1], u), lerp(grid[i + w], grid[i + w + 1], u), v);
	};
}

function box(grid, w, d, r) {
	const out = new Float32Array(w * d), line = new Float32Array(w * d);
	for (let z = 0; z < d; z++) for (let x = 0; x < w; x++) {
		let s = 0;
		for (let k = -r; k <= r; k++) s += grid[z * w + clamp(x + k, 0, w - 1)];
		line[z * w + x] = s / (2 * r + 1);
	}
	for (let z = 0; z < d; z++) for (let x = 0; x < w; x++) {
		let s = 0;
		for (let k = -r; k <= r; k++) s += line[clamp(z + k, 0, d - 1) * w + x];
		out[z * w + x] = s / (2 * r + 1);
	}
	return out;
}

// The lowest (sign 1) or highest (sign -1) ground within r cells, softened.
function extreme(grid, w, d, r, sign) {
	const out = new Float32Array(w * d);
	for (let z = 0; z < d; z++) for (let x = 0; x < w; x++) {
		let best = Infinity;
		for (let a = -r; a <= r; a++) for (let b = -r; b <= r; b++) {
			if (a * a + b * b <= r * r + 1) best = Math.min(best, sign * grid[clamp(z + a, 0, d - 1) * w + clamp(x + b, 0, w - 1)]);
		}
		out[z * w + x] = best * sign;
	}
	return box(out, w, d, 2);
}

// Depth of the channels rain has cut, from how much ground drains through each cell.
function gullies(coarse, w, d, seed) {
	const h = coarse.map((v, i) => v + 0.8 * noise((i % w) / 3, ((i / w) | 0) / 3, seed));
	const order = Uint32Array.from(h.keys()).sort((a, b) => h[b] - h[a] || a - b);
	const flow = new Float32Array(w * d).fill(1), depth = new Float32Array(w * d);
	for (const i of order) {
		const x = i % w, z = (i / w) | 0, to = [];
		let sum = 0;
		for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) {
			if ((!a && !b) || x + b < 0 || x + b >= w || z + a < 0 || z + a >= d) continue;
			const j = (z + a) * w + x + b, drop = (h[i] - h[j]) / Math.hypot(a, b);
			if (drop > 0) { to.push([j, drop ** 4]); sum += drop ** 4; }
		}
		for (const [j, share] of to) flow[j] += flow[i] * share / sum;
	}
	for (let z = 1; z < d - 1; z++) for (let x = 1; x < w - 1; x++) {
		const i = z * w + x, slope = Math.hypot(h[i + 1] - h[i - 1], h[i + w] - h[i - w]) / (2 * COARSE);
		depth[i] = clamp(Math.log(flow[i] / 5), 0, 3) * smooth(0.1, 0.35, slope);
	}
	return depth;
}

// How far out in a hollow a spot lies: 0 in its middle; its floor ends near 0.62, the hollow at 1.1.
function hollowed(low, wx, wz, seed) {
	const a = wx - low.at[0], b = wz - low.at[1], c = Math.cos(low.turn), s = Math.sin(low.turn);
	return Math.hypot((a * c + b * s) / low.long, (b * c - a * s) / low.wide) * 2 * (1 + 0.5 * fbm(wx / 170, wz / 170, seed + 11));
}

function natural(geo, size, rules, source) {
	const w = size[0] / COARSE, d = size[1] / COARSE, coarse = new Float32Array(w * d);
	for (let z = 0; z < d; z++) for (let x = 0; x < w; x++) coarse[z * w + x] = geo.elevation((x + 0.5) * COARSE - size[0] / 2, (z + 0.5) * COARSE - size[1] / 2);
	const cliffs = rules.cliffs, reach = cliffs && Math.round(cliffs.reach / COARSE);
	// The survey is a metre or two out from post to post, which shows as humps on a plain: calm (m) evens it out.
	const calm = rules.calm && Math.round(rules.calm / COARSE);
	const grids = {
		even: calm && shared(box(box(coarse, w, d, calm), w, d, calm)),
		gully: shared(gullies(coarse, w, d, rules.seed + 1)),
		low: cliffs && shared(extreme(coarse, w, d, reach, 1)), high: cliffs && shared(extreme(coarse, w, d, reach, -1)),
	};
	const cells = size[0] * size[1] / 4, height = shared(new Float32Array(cells)), wet = shared(new Float32Array(cells)), jobs = [];
	for (let from = 0; from < size[1] / 2; from += 128) jobs.push([__filename, { source, size, rules, grids, height, wet, from, to: from + 128 }]);
	run(jobs);
	return { height, wet };
}

// The job of one thread: some rows of the 2 m grid.
function rows({ source, size, rules, grids, height, wet, from, to }) {
	const geo = openGeo(source.folder, source.place, true), cliffs = rules.cliffs, w = size[0] / COARSE, d = size[1] / COARSE;
	const read = grid => reader(grid, w, d, COARSE, size);
	const gully = read(grids.gully), low = cliffs && read(grids.low), high = cliffs && read(grids.high), even = grids.even && read(grids.even);
	const W = size[0] / 2;
	for (let z = from; z < to; z++) for (let x = 0; x < W; x++) {
		// Half a metre in, so that doubling the grid lands on whole metres.
		const wx = x * 2 + 0.5 - size[0] / 2, wz = z * 2 + 0.5 - size[1] / 2, i = z * W + x;
		let h = even ? even(wx, wz) : geo.elevation(wx, wz), rocky = 0;
		if (cliffs) {
			const a = low(wx, wz), b = high(wx, wz), rise = b - a;
			rocky = smooth(cliffs.from, cliffs.from + 25, rise);
			if (rocky > 0) {
				// The same foot and rim, but the climb between them gathered into a face, ragged in plan.
				const t = clamp((h - a) / rise + (cliffs.ragged ?? 1) * (0.10 * fbm(wx / 38, wz / 38, rules.seed + 3) + 0.05 * noise(wx / 9, wz / 9, rules.seed + 4)), 0, 1);
				h = lerp(h, a + rise * smooth(0.5 - cliffs.width / 2, 0.5 + cliffs.width / 2, t), rocky * cliffs.strength);
			}
		}
		const g = gully(wx, wz);
		wet[i] = g;
		h -= g * rules.gully;
		if (rocky > 0) {
			// Beds of rock: a steep riser and a ledge, wandering up and down along the wall.
			const p = cliffs.bed, warp = 7 * fbm(wx / 90, wz / 90, rules.seed + 5) + 1.6 * noise(wx / 15, wz / 15, rules.seed + 6);
			const t = (h + warp) / p, f = t - Math.floor(t);
			h = lerp(h, (Math.floor(t) + smooth(0.3, 0.7, f)) * p - warp, rocky * (cliffs.beds ?? 0.8));
		}
		// "hollows": [{at, long, wide, turn, floor}]: level marshes, sunk into the plain round them.
		for (const low of rules.hollows || []) {
			const away = hollowed(low, wx, wz, rules.seed);
			if (away < 1.1) h = lerp(low.floor, h, smooth(0.62, 1.1, away));
		}
		h += rules.rough * (fbm(wx / 18, wz / 18, rules.seed + 7) + 0.3 * noise(wx / 5, wz / 5, rules.seed + 8)) * (1 + 1.5 * rocky);
		// The survey cuts sharp summits short. "peaks": [{at, foot (m round it), up (m)}] gives them back, with ribs and gullies down their sides.
		for (const peak of rules.peaks || []) {
			const px = wx - peak.at[0], pz = wz - peak.at[1], away = Math.hypot(px, pz) / peak.foot;
			if (away > 1.4) continue;
			const u = clamp(1 - away * (1 + 0.35 * fbm(wx / 60, wz / 60, rules.seed + 9)), 0, 1), rib = 1 - 2 * Math.abs(noise(wx / 27, wz / 27, rules.seed + 10));
			h += peak.up * (u ** 1.35 + 0.16 * rib * Math.sqrt(u) * (1 - u) * 2);
		}
		height[i] = h;
	}
}

// The 2 m grid as Godot will double it: bilinear, cell middles.
function doubled(base, W, D) {
	const n = W * 2, m = D * 2, out = new Float32Array(n * m);
	for (let z = 0; z < m; z++) {
		const gz = clamp((z + 0.5) / 2 - 0.5, 0, D - 1), a = gz | 0, b = Math.min(a + 1, D - 1), v = gz - a;
		for (let x = 0; x < n; x++) {
			const gx = clamp((x + 0.5) / 2 - 0.5, 0, W - 1), c = gx | 0, e = Math.min(c + 1, W - 1), u = gx - c;
			out[z * n + x] = lerp(lerp(base[a * W + c], base[a * W + e], u), lerp(base[b * W + c], base[b * W + e], u), v);
		}
	}
	return out;
}

module.exports = Object.assign(rows, { natural, doubled, hollowed });
