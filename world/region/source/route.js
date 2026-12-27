'use strict';
// Finds rideable lines down the real ground: a search over position and heading on a 4 m grid
// that prefers gentle descents, turns only gradually and keeps clear of buildings.
const { clamp, resample, blur } = require('./util.js');

const CELL = 4, EDGE = 48; // the line keeps this far from the edge of the place
let SIZE = 0, DEPTH = 0, HALF = 0, DEEP = 0; // columns and rows, and half of each in metres
const DIRS = [[1, 0], [2, 1], [1, 1], [1, 2], [0, 1], [-1, 2], [-1, 1], [-2, 1],
	[-1, 0], [-2, -1], [-1, -1], [-1, -2], [0, -1], [1, -2], [1, -1], [2, -1]];
const BUILDING_CLEARANCE = 68; // the rule is 60 m; the line is smoothed after the search

// size: metres east-west and north-south.
// clear: metres kept from every building. In a town it is less, and no more than a wish: what still stands in the way is left out.
function buildGrid(geo, size, clear = BUILDING_CLEARANCE) {
	SIZE = (size[0] - 2 * EDGE) / CELL;
	DEPTH = (size[1] - 2 * EDGE) / CELL;
	HALF = size[0] / 2 - EDGE;
	DEEP = size[1] / 2 - EDGE;
	const raw = new Float32Array(SIZE * DEPTH);
	for (let z = 0; z < DEPTH; z++) {
		for (let x = 0; x < SIZE; x++) raw[z * SIZE + x] = geo.elevation(x * CELL - HALF, z * CELL - DEEP);
	}
	const height = new Float32Array(SIZE * DEPTH);
	for (let z = 0; z < DEPTH; z++) {
		for (let x = 0; x < SIZE; x++) {
			let sum = 0, n = 0;
			for (let a = -2; a <= 2; a++) {
				for (let b = -2; b <= 2; b++) {
					sum += raw[clamp(z + a, 0, DEPTH - 1) * SIZE + clamp(x + b, 0, SIZE - 1)];
					n++;
				}
			}
			height[z * SIZE + x] = sum / n;
		}
	}
	const blocked = new Uint8Array(SIZE * DEPTH);
	const busy = new Float32Array(SIZE * DEPTH); // extra cost near roads and the railway
	const disk = (px, pz, radius, fn) => {
		const cx = (px + HALF) / CELL, cz = (pz + DEEP) / CELL, r = radius / CELL;
		for (let z = Math.max(0, Math.floor(cz - r)); z <= Math.min(DEPTH - 1, Math.ceil(cz + r)); z++) {
			for (let x = Math.max(0, Math.floor(cx - r)); x <= Math.min(SIZE - 1, Math.ceil(cx + r)); x++) {
				if (Math.hypot(x - cx, z - cz) <= r) fn(z * SIZE + x);
			}
		}
	};
	for (const way of geo.ways) {
		if (way.building) {
			for (const p of resample(way.points, 4)) disk(p[0], p[1], clear, i => { if (clear < BUILDING_CLEARANCE) busy[i] = 8; else blocked[i] = 1; });
		} else if (way.road || way.rail) {
			if (/path|footway/.test(way.road || '')) continue;
			const big = /trunk|primary|secondary/.test(way.road || '') || way.rail;
			for (const p of resample(way.points, 4)) disk(p[0], p[1], big ? 14 : 9, i => busy[i] = Math.max(busy[i], big ? 3 : 1.2));
		}
	}
	return { height, blocked, busy };
}

class Heap {
	constructor() { this.keys = []; this.items = []; }
	push(key, item) {
		let i = this.keys.length;
		this.keys.push(key);
		this.items.push(item);
		while (i > 0) {
			const p = (i - 1) >> 1;
			if (this.keys[p] <= key) break;
			this.keys[i] = this.keys[p];
			this.items[i] = this.items[p];
			i = p;
		}
		this.keys[i] = key;
		this.items[i] = item;
	}
	pop() {
		const top = this.items[0];
		const key = this.keys.pop(), item = this.items.pop();
		const n = this.keys.length;
		if (n > 0) {
			let i = 0;
			for (;;) {
				let c = 2 * i + 1;
				if (c >= n) break;
				if (c + 1 < n && this.keys[c + 1] < this.keys[c]) c++;
				if (this.keys[c] >= key) break;
				this.keys[i] = this.keys[c];
				this.items[i] = this.items[c];
				i = c;
			}
			this.keys[i] = key;
			this.items[i] = item;
		}
		return top;
	}
	get size() { return this.keys.length; }
}

// One leg from `from` to `to` (game metres). `steep` is the comfortable descent as rise over run.
function leg(grid, from, to, heading, steep, extra) {
	const cell = p => [Math.round((p[0] + HALF) / CELL), Math.round((p[1] + DEEP) / CELL)];
	const [sx, sz] = cell(from), [tx, tz] = cell(to);
	const cost = new Float32Array(SIZE * DEPTH * 16).fill(Infinity);
	const parent = new Int32Array(SIZE * DEPTH * 16).fill(-1);
	const heap = new Heap();
	for (let d = 0; d < 16; d++) {
		if (heading !== null && d !== heading) continue;
		const s = (sz * SIZE + sx) * 16 + d;
		cost[s] = 0;
		heap.push(0, s);
	}
	while (heap.size) {
		const s = heap.pop();
		const d = s & 15, i = s >> 4, x = i % SIZE, z = (i / SIZE) | 0;
		if (Math.abs(x - tx) <= 2 && Math.abs(z - tz) <= 2) {
			const path = [];
			for (let k = s; k >= 0; k = parent[k]) {
				const c = k >> 4;
				path.push([(c % SIZE) * CELL - HALF, ((c / SIZE) | 0) * CELL - DEEP]);
			}
			return { path: path.reverse(), heading: d };
		}
		for (let turn = -1; turn <= 1; turn++) {
			const e = (d + turn + 16) % 16;
			const nx = x + DIRS[e][0], nz = z + DIRS[e][1];
			if (nx < 3 || nz < 3 || nx >= SIZE - 3 || nz >= DEPTH - 3) continue;
			const j = nz * SIZE + nx;
			if (grid.blocked[j]) continue;
			const run = Math.hypot(DIRS[e][0], DIRS[e][1]) * CELL;
			const slope = (grid.height[j] - grid.height[i]) / run;
			let price = 1 + grid.busy[j] + (turn !== 0 ? 0.12 : 0);
			if (slope > 0) price += 4 * slope + 90 * Math.max(0, slope - 0.09) + 500 * Math.max(0, slope - 0.2);
			else price += 45 * Math.max(0, -slope - steep) + 400 * Math.max(0, -slope - steep - 0.1);
			// Ground falling away to the side means a deeper bench.
			const side = DIRS[(e + 4) % 16];
			const n = Math.hypot(side[0], side[1]);
			const a = grid.height[clamp(nz + Math.round(side[1] / n * 2), 0, DEPTH - 1) * SIZE + clamp(nx + Math.round(side[0] / n * 2), 0, SIZE - 1)];
			const b = grid.height[clamp(nz - Math.round(side[1] / n * 2), 0, DEPTH - 1) * SIZE + clamp(nx - Math.round(side[0] / n * 2), 0, SIZE - 1)];
			price += 0.5 * Math.abs(a - b) / 16;
			if (extra) price += extra(nx * CELL - HALF, nz * CELL - DEEP);
			const next = j * 16 + e;
			const total = cost[s] + run * price;
			if (total < cost[next]) {
				cost[next] = total;
				parent[next] = s;
				heap.push(total + Math.hypot(tx - nx, tz - nz) * CELL, next);
			}
		}
	}
	throw new Error(`no route from ${from} to ${to}`);
}

// A smooth line with points every 2 m through all the waypoints.
function route(grid, waypoints, steep, extra, heading = null) {
	const points = [];
	for (let k = 1; k < waypoints.length; k++) {
		const part = leg(grid, waypoints[k - 1], waypoints[k], heading, steep, extra);
		heading = part.heading;
		points.push(...(k > 1 ? part.path.slice(1) : part.path));
	}
	return resample(blur(resample(points, 2), 3.5), 2);
}

module.exports = { buildGrid, route };
