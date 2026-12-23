'use strict';
// The natural ground before anything is built on it: SRTM with the detail 30 m posts cannot hold.
const geo = require('./geo.js');
const { clamp, lerp, smooth, noise, fbm } = require('./util.js');

const HALF = 2048;
const BASE = 2048; // 2 m grid; sample k sits at -HALF + 2 k + 0.5
const FLOW = 1024; // 4 m grid for drainage

// Erosion gullies: where rain would gather on the slopes, found by routing it downhill.
function gullies() {
	const n = FLOW, h = new Float32Array(n * n);
	for (let z = 0; z < n; z++) {
		for (let x = 0; x < n; x++) {
			const wx = -HALF + x * 4 + 2, wz = -HALF + z * 4 + 2;
			h[z * n + x] = geo.elevation(wx, wz) + 0.9 * fbm(wx / 23, wz / 23, 41) + 0.35 * noise(wx / 9, wz / 9, 43);
		}
	}
	const order = new Int32Array(n * n).map((_, i) => i).sort((a, b) => h[b] - h[a] || a - b);
	const flow = new Float32Array(n * n).fill(1);
	const lower = new Float64Array(8), index = new Int32Array(8);
	for (const i of order) {
		const x = i % n, z = (i / n) | 0;
		let count = 0, sum = 0;
		for (let a = -1; a <= 1; a++) {
			for (let b = -1; b <= 1; b++) {
				if ((!a && !b) || x + b < 0 || x + b >= n || z + a < 0 || z + a >= n) continue;
				const j = (z + a) * n + x + b;
				const drop = (h[i] - h[j]) / Math.hypot(a, b);
				if (drop > 0) {
					index[count] = j;
					lower[count] = Math.pow(drop, 4);
					sum += lower[count++];
				}
			}
		}
		for (let k = 0; k < count; k++) flow[index[k]] += flow[i] * lower[k] / sum;
	}
	const depth = new Float32Array(n * n);
	for (let z = 1; z < n - 1; z++) {
		for (let x = 1; x < n - 1; x++) {
			const i = z * n + x;
			const slope = Math.hypot(h[i + 1] - h[i - 1], h[i + n] - h[i - n]) / 8;
			depth[i] = clamp(Math.log(flow[i] / 14) * 0.85, 0, 3.4) * smooth(0.1, 0.38, slope);
		}
	}
	return depth;
}

function sample(grid, n, step, offset, wx, wz) {
	const gx = clamp((wx + HALF - offset) / step, 0, n - 1.001), gz = clamp((wz + HALF - offset) / step, 0, n - 1.001);
	const x = gx | 0, z = gz | 0, u = gx - x, v = gz - z, i = z * n + x;
	return lerp(lerp(grid[i], grid[i + 1], u), lerp(grid[i + n], grid[i + n + 1], u), v);
}

// Metres relative to E0 on the 2 m grid, plus gully depth and slope for painting.
function natural() {
	const depth = gullies();
	const srtm = new Float32Array(BASE * BASE);
	for (let z = 0; z < BASE; z++) {
		for (let x = 0; x < BASE; x++) srtm[z * BASE + x] = geo.elevation(-HALF + x * 2 + 0.5, -HALF + z * 2 + 0.5) - geo.E0;
	}
	const height = new Float32Array(BASE * BASE), gully = new Float32Array(BASE * BASE);
	const slope = new Float32Array(BASE * BASE);
	for (let z = 0; z < BASE; z++) {
		for (let x = 0; x < BASE; x++) {
			const i = z * BASE + x, wx = -HALF + x * 2 + 0.5, wz = -HALF + z * 2 + 0.5;
			const at = (a, b) => srtm[clamp(z + a, 0, BASE - 1) * BASE + clamp(x + b, 0, BASE - 1)];
			const s = Math.hypot(at(0, 6) - at(0, -6), at(6, 0) - at(-6, 0)) / 24;
			slope[i] = s;
			const d = sample(depth, FLOW, 4, 2, wx, wz);
			gully[i] = d;
			let h = srtm[i] - d;
			// Lava flows weather into ledges: flat shelves and short walls on the steep faces.
			const rocky = smooth(0.4, 0.64, s + 0.14 * fbm(wx / 60, wz / 60, 5)) * smooth(-0.1, 0.25, fbm(wx / 48, wz / 48, 9) + 0.3 * noise(wx / 17, wz / 17, 10));
			if (rocky > 0) {
				const period = 8, warp = 9 * fbm(wx / 70, wz / 70, 13) + 3 * noise(wx / 19, wz / 19, 14) + 1.2 * noise(wx / 7, wz / 7, 16);
				const t = (h + warp) / period, f = t - Math.floor(t);
				const step = (Math.floor(t) + smooth(0.4, 0.68, f)) * period - warp;
				h = lerp(h, step, rocky * 0.85);
				h += rocky * 0.5 * noise(wx / 4.5, wz / 4.5, 15);
			}
			// Lumps and hollows of ordinary ground, rougher where it is steep.
			h += (0.55 + s) * fbm(wx / 17, wz / 17, 21) + 0.14 * fbm(wx / 5, wz / 5, 23, 2);
			height[i] = h;
		}
	}
	return { height, gully, slope };
}

// The 1 m grid the game gets from the 2 m one: Godot's bilinear Image.resize to twice the size.
function upsample(base) {
	const n = BASE * 2, out = new Float32Array(n * n);
	for (let z = 0; z < n; z++) {
		const gz = clamp((z + 0.5) / 2 - 0.5, 0, BASE - 1), a = gz | 0, b = Math.min(a + 1, BASE - 1), v = gz - a;
		for (let x = 0; x < n; x++) {
			const gx = clamp((x + 0.5) / 2 - 0.5, 0, BASE - 1), c = gx | 0, d = Math.min(c + 1, BASE - 1), u = gx - c;
			out[z * n + x] = lerp(lerp(base[a * BASE + c], base[a * BASE + d], u),
				lerp(base[b * BASE + c], base[b * BASE + d], u), v);
		}
	}
	return out;
}

module.exports = { HALF, BASE, natural, upsample, sample };
