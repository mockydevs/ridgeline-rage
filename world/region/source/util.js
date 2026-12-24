'use strict';
// Seeded value noise and small polyline helpers.

const clamp = (v, a, b) => v < a ? a : v > b ? b : v;
const lerp = (a, b, t) => a + (b - a) * t;
const smooth = (a, b, v) => { const t = clamp((v - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };

function hash(x, y, seed) {
	let h = Math.imul(x | 0, 374761393) ^ Math.imul(y | 0, 668265263) ^ Math.imul(seed | 0, 1274126177);
	h = Math.imul(h ^ (h >>> 13), 1103515245);
	return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

// Value noise in -1..1.
function noise(x, y, seed) {
	const i = Math.floor(x), j = Math.floor(y);
	let u = x - i, v = y - j;
	u = u * u * (3 - 2 * u);
	v = v * v * (3 - 2 * v);
	return lerp(lerp(hash(i, j, seed), hash(i + 1, j, seed), u),
		lerp(hash(i, j + 1, seed), hash(i + 1, j + 1, seed), u), v) * 2 - 1;
}

function fbm(x, y, seed, octaves = 3) {
	let sum = 0, amp = 0.5;
	for (let k = 0; k < octaves; k++) {
		sum += amp * noise(x, y, seed + k * 17);
		x = x * 2.03 + 11.7;
		y = y * 2.03 + 5.3;
		amp *= 0.5;
	}
	return sum;
}

// Points every `step` metres along a polyline, keeping both ends.
function resample(points, step) {
	const length = [0];
	for (let i = 1; i < points.length; i++) {
		length.push(length[i - 1] + Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]));
	}
	const total = length[length.length - 1];
	const count = Math.max(1, Math.round(total / step));
	const out = [];
	let j = 0;
	for (let k = 0; k <= count; k++) {
		const s = total * k / count;
		while (j < points.length - 2 && length[j + 1] < s) j++;
		const t = (s - length[j]) / Math.max(length[j + 1] - length[j], 1e-9);
		out.push([lerp(points[j][0], points[j + 1][0], t), lerp(points[j][1], points[j + 1][1], t)]);
	}
	return out;
}

// Gaussian blur of a list of numbers or points, ends held.
function blur(values, sigma) {
	const r = Math.ceil(sigma * 3);
	const weights = [];
	for (let k = -r; k <= r; k++) weights.push(Math.exp(-k * k / (2 * sigma * sigma)));
	const norm = weights.reduce((a, b) => a + b);
	const n = values.length;
	const at = i => values[clamp(i, 0, n - 1)];
	return values.map((v, i) => {
		// Mirrored about the ends, so they stay where they are.
		const get = j => {
			if (j < 0) return Array.isArray(v) ? at(-j).map((c, d) => 2 * values[0][d] - c) : 2 * values[0] - at(-j);
			if (j > n - 1) {
				const m = at(2 * (n - 1) - j);
				return Array.isArray(v) ? m.map((c, d) => 2 * values[n - 1][d] - c) : 2 * values[n - 1] - m;
			}
			return values[j];
		};
		if (Array.isArray(v)) {
			const sum = v.map(() => 0);
			for (let k = -r; k <= r; k++) get(i + k).forEach((c, d) => sum[d] += c * weights[k + r] / norm);
			return sum;
		}
		let sum = 0;
		for (let k = -r; k <= r; k++) sum += get(i + k) * weights[k + r] / norm;
		return sum;
	});
}

module.exports = { clamp, lerp, smooth, hash, noise, fbm, resample, blur };
