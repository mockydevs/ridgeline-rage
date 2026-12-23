'use strict';
// Turns the private source data into the files the game loads.
// Usage: node bake.js <folder with mai_mahiu.json and the .hgt tiles>
// Deterministic: the same input gives byte-identical output.
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const geo = require('./geo.js');
const { clamp, lerp, smooth, noise, fbm, resample, blur } = require('./util.js');
const { HALF, BASE, natural, upsample, sample } = require('./terrain.js');
const { buildGrid, route } = require('./route.js');
const { meander, design, features } = require('./trail.js');
const plan = require('./plan.js');

const OUT = path.join(__dirname, '..', 'map_data');
const N = 4096; // 1 m grid; sample i sits at -HALF + i
const BLOCK = 64;
const QUANTUM = 32; // height steps per metre, so the files compress

// Texture and surface numbers are the same thing.
const HARD = 0, MURRAM = 1, GRAVEL = 2, GRASS = 3, ROCK = 4, TARMAC = 5, DUST = 6;
const SURFACES = ['hardpack', 'dry_murram', 'gravel', 'grass', 'dry_rock', 'tarmac', 'loose_dirt'];

const ROADS = {
	trunk: { half: 4.6, surface: TARMAC }, trunk_link: { half: 3, surface: TARMAC }, tertiary: { half: 3.4, surface: TARMAC },
	unclassified: { half: 2.6, surface: GRAVEL }, residential: { half: 2.3, surface: MURRAM }, service: { half: 1.8, surface: MURRAM },
	track: { half: 1.6, surface: HARD }, path: { half: 0.6, surface: HARD, paint: true }, footway: { half: 0.5, surface: HARD, paint: true },
	rail: { half: 3.2, surface: GRAVEL },
};

const started = Date.now();
const log = text => console.log(`${((Date.now() - started) / 1000).toFixed(1)}s ${text}`);

const ways = geo.osm().filter(w => w.tags.highway || w.tags.railway === 'rail');
const nat = natural();
log('natural ground');
const base = nat.height.map(v => Math.round(v * QUANTUM) / QUANTUM);
const height = upsample(base);
const before = height.slice();
const control = new Uint32Array(N * N);

const cellX = x => clamp(Math.round(x + HALF), 0, N - 1);
const groundAt = (x, z) => sample(height, N, 1, 0, x, z);

// --- natural surfaces ---
const pack = (under, over, blend) => (((under & 31) << 27) | ((over & 31) << 22) | ((blend & 0xf0) << 14)) >>> 0;
for (let z = 0; z < N; z++) {
	for (let x = 0; x < N; x++) {
		const i = z * N + x, wx = x - HALF, wz = z - HALF;
		const j = (z >> 1) * BASE + (x >> 1);
		const east = height[z * N + Math.min(x + 1, N - 1)] - height[z * N + Math.max(x - 1, 0)];
		const south = height[Math.min(z + 1, N - 1) * N + x] - height[Math.max(z - 1, 0) * N + x];
		const slope = Math.hypot(east, south) / 2 + 0.12 * fbm(wx / 9, wz / 9, 61);
		const patch = fbm(wx / 70, wz / 70, 63, 4) + 0.35 * fbm(wx / 13, wz / 13, 64);
		let under = GRASS, over = MURRAM;
		let blend = smooth(0.02, 0.3, patch + 0.5 * nat.slope[j] - 0.05);
		if (nat.gully[j] > 1.1 && slope < 0.55) {
			over = DUST;
			blend = smooth(1.1, 2.4, nat.gully[j]);
		}
		if (slope > 0.5) {
			under = MURRAM;
			over = GRAVEL;
			blend = smooth(-0.1, 0.3, fbm(wx / 21, wz / 21, 65));
		}
		if (slope > 0.66) {
			under = blend > 0.5 ? GRAVEL : MURRAM;
			over = ROCK;
			blend = smooth(0.66, 0.92, slope);
		}
		control[i] = pack(under, over, Math.round(blend * 255));
	}
}
log('natural surfaces');

// --- corridors ---
// For every cell near a line: distance to it, the segment there and which side.
function corridor(lines, reach) {
	const dist = new Float32Array(N * N).fill(1e9);
	const which = new Int32Array(N * N).fill(-1);
	const side = new Float32Array(N * N);
	const touched = [];
	lines.forEach((line, index) => {
		const points = line.points;
		for (let k = 0; k + 1 < points.length; k++) {
			const a = points[k], b = points[k + 1];
			const dx = b.x - a.x, dz = b.z - a.z, len2 = dx * dx + dz * dz || 1e-9;
			const x0 = cellX(Math.min(a.x, b.x) - reach), x1 = cellX(Math.max(a.x, b.x) + reach);
			const z0 = cellX(Math.min(a.z, b.z) - reach), z1 = cellX(Math.max(a.z, b.z) + reach);
			for (let z = z0; z <= z1; z++) {
				for (let x = x0; x <= x1; x++) {
					const wx = x - HALF - a.x, wz = z - HALF - a.z;
					const t = clamp((wx * dx + wz * dz) / len2, 0, 1);
					const d = Math.hypot(wx - dx * t, wz - dz * t);
					const i = z * N + x;
					if (d >= dist[i] || d > reach) continue;
					if (which[i] === -1) touched.push(i);
					dist[i] = d;
					which[i] = index * 100000 + k;
					side[i] = (dx * wz - dz * wx >= 0 ? 1 : -1) * d; // positive right of travel
				}
			}
		}
	});
	const at = i => {
		const line = lines[(which[i] / 100000) | 0], k = which[i] % 100000;
		const a = line.points[k], b = line.points[k + 1];
		const dx = b.x - a.x, dz = b.z - a.z;
		const t = clamp((((i % N) - HALF - a.x) * dx + (((i / N) | 0) - HALF - a.z) * dz) / (dx * dx + dz * dz || 1e-9), 0, 1);
		return { line, a, b, t };
	};
	return { dist, side, touched, at };
}

// Levels the ground to a designed surface, with a cut bank above and spill below.
function bench(h, y, d, half, cut, fill) {
	if (d <= half) return y;
	const out = d - half;
	return h > y ? Math.min(h, y + out * cut) : Math.max(h, y - out * fill);
}

// --- roads and railway ---
const roadLines = ways.map(way => {
	const kind = way.tags.railway ? 'rail' : way.tags.highway;
	const spec = ROADS[kind];
	if (!spec) return null;
	const raw = resample(way.geometry.map(p => geo.toGame(p.lat, p.lon)), 3);
	const inside = raw.some(p => Math.abs(p[0]) < HALF && Math.abs(p[1]) < HALF);
	if (!inside || raw.length < 2) return null;
	const y = blur(raw.map(p => sample(before, N, 1, 0, p[0], p[1])), kind === 'rail' || kind === 'trunk' ? 12 : 5);
	return { kind, spec, points: raw.map((p, i) => ({ x: p[0], z: p[1], y: y[i] })) };
}).filter(Boolean);
const onRoad = new Float32Array(N * N).fill(NaN);
// Narrow ones first, so that the wider road wins where they meet.
for (const rank of [...new Set(roadLines.map(r => r.spec.half))].sort((a, b) => a - b)) {
	const group = roadLines.filter(r => r.spec.half === rank);
	const spec = group[0].spec;
	const near = corridor(group, spec.paint ? rank + 1 : rank + 14);
	for (const i of near.touched) {
		const { a, b, t, line } = near.at(i);
		const d = near.dist[i], half = line.spec.half;
		if (!line.spec.paint) {
			const y = lerp(a.y, b.y, t);
			if (Number.isNaN(onRoad[i]) || d <= half + 0.6) height[i] = bench(height[i], y, d, half + 0.6, 1.1, 0.8);
			if (d <= half + 0.6) onRoad[i] = y;
		}
		if (d <= half) control[i] = pack(line.spec.surface, line.spec.surface, 0);
		else if (d < half + 1) control[i] = pack((control[i] >>> 27), line.spec.surface, Math.round(120 * (half + 1 - d)));
	}
}
log(`${roadLines.length} roads`);

// --- trail and shortcuts ---
const grid = buildGrid();
const roadAt = (x, z) => {
	const v = onRoad[cellX(z) * N + cellX(x)];
	return Number.isNaN(v) ? null : v;
};
let line = route(grid, plan.trail, 0.17);
const about = (line.length - 1) * 2;
// The meander leaves the fast run across the flat straight.
line = meander(line, 301, 6, [[about * 0.73, about * 0.855]]);
const main = design(line, groundAt, roadAt, { half: 2.05, seed: 7 });
const extras = features(main, plan.shortcuts.map(s => [s.from, s.to]), 7);
log(`trail ${main.length} m, jumps at ${extras.jumps.map(j => j.s)}, dips at ${extras.dips}`);

const shortcuts = plan.shortcuts.map((cut, n) => {
	const a = main[cut.from], b = main[cut.to];
	const nearMain = (x, z) => {
		let best = 1e9;
		for (let i = 0; i < main.length; i += 3) best = Math.min(best, (main[i].x - x) ** 2 + (main[i].z - z) ** 2);
		const ends = Math.min(Math.hypot(x - a.x, z - a.z), Math.hypot(x - b.x, z - b.z));
		return ends > 30 && best < 22 * 22 ? 4 : 0;
	};
	const raw = route(grid, [[a.x, a.z], [b.x, b.z]], 0.34, nearMain);
	raw[0] = [a.x, a.z];
	raw[raw.length - 1] = [b.x, b.z];
	const t = design(raw, groundAt, roadAt, { half: 1.25, seed: 90 + n, maxDown: 0.32, maxUp: 0.15, ends: [[0, a.y], [-1, b.y]] });
	log(`shortcut ${n}: ${t.length} m against ${cut.to - cut.from} m`);
	return t;
});

// Carve. The shortcuts go first so that the main line wins at the junctions.
function carve(lines, rough) {
	const near = corridor(lines.map(t => ({ points: t })), 26);
	for (const i of near.touched) {
		const { a, b, t } = near.at(i);
		const x = (i % N) - HALF, z = ((i / N) | 0) - HALF;
		const d = near.dist[i], offset = near.side[i];
		const half = lerp(a.w, b.w, t), s = a.s + t;
		let y = lerp(a.y, b.y, t);
		const k = lerp(a.k, b.k, t), bank = lerp(a.bank, b.bank, t);
		// Outside of the bend is higher. A right bend (k > 0) has its outside on the left.
		const outward = -Math.sign(k) * offset;
		const road = !Number.isNaN(onRoad[i]);
		if (road && d <= half + 4) continue;
		y += bank * clamp(outward, -half, half + 0.4);
		if (d <= half + 0.3) {
			// Two ruts worn either side of the crown, wandering a little.
			const wander = 0.3 * noise(s / 9, 3.5, 71);
			const rut = Math.max(0, 1 - Math.abs(Math.abs(offset - wander) - 0.75) / 0.55);
			y -= rut * rut * 0.055 * smooth(-0.3, 0.4, noise(s / 31, 1.5, 72));
			y += rough * 0.045 * noise(x / 2.3, z / 2.3, 73) * smooth(0.0, 0.5, noise(s / 40, 2.5, 74));
		}
		let h = bench(height[i], y, d, half + 0.35, 1.25, 0.85);
		// A bank of thrown-up dirt round the outside of tight bends.
		const berm = smooth(0.08, 0.18, bank);
		if (berm > 0 && outward > half && outward < half + 2.4) {
			const u = (outward - half) / 2.4;
			h = Math.max(h, y + berm * 0.55 * Math.sin(Math.PI * u));
		}
		height[i] = h;
		const loose = noise(x / 6, z / 6, 75) + 0.6 * noise(s / 45, 7.5, 76);
		if (d <= half) {
			let over = loose > 0 ? DUST : GRAVEL;
			let blend = clamp(Math.abs(loose) * 170, 0, 115);
			let under = HARD;
			// Stony stretches, mostly where the trail is steep or on a shortcut.
			const stony = noise(s / 55, 9.5, 77) + Math.max(0, -(b.y - a.y) - 0.12) * 4 + (rough - 1) * 0.4;
			if (stony > 0.55) {
				under = GRAVEL;
				over = stony > 0.9 ? ROCK : HARD;
				blend = 100;
			} else if (noise(s / 70, 11.5, 78) > 0.55) {
				under = DUST;
				over = HARD;
				blend = 90;
			}
			control[i] = pack(under, over, blend);
		} else if (d < half + 1.3 && !road) {
			control[i] = pack(control[i] >>> 27, HARD, Math.round(127 * (half + 1.3 - d) / 1.3));
		} else if (Math.abs(h - before[i]) > 0.6) {
			// Fresh cut and spill are bare.
			control[i] = pack(MURRAM, h < before[i] - 2.5 ? ROCK : GRAVEL, Math.round(255 * smooth(0, 0.7, fbm(x / 8, z / 8, 79) + 0.3)));
		}
	}
}
carve(shortcuts, 1.8);
carve([main], 1.0);
log('carved');
for (let i = 0; i < N * N; i++) height[i] = Math.round(height[i] * QUANTUM * 4) / (QUANTUM * 4);

// --- blocks that the 2 m grid cannot reproduce ---
const plain = upsample(base);
const blocks = [];
for (let bz = 0; bz < N / BLOCK; bz++) {
	for (let bx = 0; bx < N / BLOCK; bx++) {
		let differs = false;
		for (let z = bz * BLOCK; z < (bz + 1) * BLOCK && !differs; z++) {
			for (let x = bx * BLOCK; x < (bx + 1) * BLOCK; x++) {
				if (Math.abs(height[z * N + x] - plain[z * N + x]) > 0.004) {
					differs = true;
					break;
				}
			}
		}
		if (differs) blocks.push(bz * (N / BLOCK) + bx);
	}
}
const patches = Buffer.alloc(4 + blocks.length * 4 + blocks.length * BLOCK * BLOCK * 4);
patches.writeUInt32LE(blocks.length, 0);
blocks.forEach((id, n) => {
	patches.writeUInt32LE(id, 4 + n * 4);
	const bx = id % (N / BLOCK), bz = (id / (N / BLOCK)) | 0;
	let o = 4 + blocks.length * 4 + n * BLOCK * BLOCK * 4;
	for (let z = 0; z < BLOCK; z++) {
		for (let x = 0; x < BLOCK; x++, o += 4) patches.writeFloatLE(height[(bz * BLOCK + z) * N + bx * BLOCK + x], o);
	}
});
log(`${blocks.length} patch blocks`);

// --- large-scale tint, multiplied over the textures (alpha shifts roughness, 0.5 is none) ---
const TINT = 512;
const tint = Buffer.alloc(TINT * TINT * 4);
for (let z = 0; z < TINT; z++) {
	for (let x = 0; x < TINT; x++) {
		const wx = -HALF + x * 8 + 4, wz = -HALF + z * 8 + 4;
		const j = (z * 4) * BASE + x * 4;
		const warm = fbm(wx / 300, wz / 300, 81, 4), pale = fbm(wx / 110, wz / 110, 83, 3);
		const shade = 1 - 0.09 * clamp(nat.gully[j] / 2, 0, 1) + 0.16 * fbm(wx / 45, wz / 45, 85);
		const colour = [0.9 + 0.16 * warm + 0.08 * pale, 0.89 + 0.02 * warm + 0.1 * pale, 0.86 - 0.1 * warm + 0.07 * pale];
		colour.forEach((c, k) => tint[(z * TINT + x) * 4 + k] = Math.round(clamp(c * shade, 0, 1) * 255));
		tint[(z * TINT + x) * 4 + 3] = 128;
	}
}

// --- distant country, 60 m posts ---
const FAR = { x: -22020, z: -14040, step: 60, width: 502, depth: 469 };
const far = Buffer.alloc(FAR.width * FAR.depth * 2);
for (let z = 0; z < FAR.depth; z++) {
	for (let x = 0; x < FAR.width; x++) {
		const v = geo.elevation(FAR.x + x * FAR.step, FAR.z + z * FAR.step) - geo.E0;
		far.writeInt16LE(Math.round(v * 4), (z * FAR.width + x) * 2);
	}
}
log('far country');

// --- write ---
fs.mkdirSync(OUT, { recursive: true });
const write = (name, data) => {
	const packed = zlib.deflateSync(data, { level: 9 });
	fs.writeFileSync(path.join(OUT, name), packed);
	log(`${name}: ${(packed.length / 1e6).toFixed(2)} MB (${data.length} bytes unpacked)`);
};
const bytes = a => Buffer.from(a.buffer, a.byteOffset, a.byteLength);
write('base.bin', bytes(base));
write('patches.bin', patches);
write('control.bin', bytes(control));
write('tint.bin', tint);
write('far.bin', far);

const r2 = v => Math.round(v * 100) / 100;
const path3 = t => t.filter((_, i) => i % 2 === 0 || i === t.length - 1)
	.map(p => [r2(p.x), r2(sample(height, N, 1, 0, p.x, p.z)), r2(p.z), r2(p.w)]);
const buildings = geo.osm().filter(w => w.tags.building).map(w => {
	const p = w.geometry.map(q => geo.toGame(q.lat, q.lon));
	return [Math.round(p.reduce((s, q) => s + q[0], 0) / p.length), Math.round(p.reduce((s, q) => s + q[1], 0) / p.length)];
}).filter(p => Math.abs(p[0]) < HALF + 200 && Math.abs(p[1]) < HALF + 200);
const info = {
	sea_level_of_y0: geo.E0, origin_lat_lon: [geo.LAT0, geo.LON0],
	surfaces: SURFACES, base_size: BASE, size: N, block: BLOCK, tint_size: TINT, far: FAR,
	trail: path3(main),
	shortcuts: shortcuts.map((t, n) => ({ from: plan.shortcuts[n].from, to: plan.shortcuts[n].to, points: path3(t) })),
	jumps: extras.jumps, dips: extras.dips,
	roads: roadLines.filter(r => !r.spec.paint).map(r => ({
		kind: r.kind,
		points: r.points.filter(p => Math.abs(p.x) < HALF && Math.abs(p.z) < HALF).map(p => [r2(p.x), r2(p.z)]),
	})).filter(r => r.points.length > 1),
	buildings,
};
fs.writeFileSync(path.join(OUT, 'map.json'), JSON.stringify(info) + '\n');
log('done');
