'use strict';
// Builds the map_data folder of one place from its place.json.
// Usage: node world/region/source/bake.js <place id> <folder with the .hgt files and the place's OpenStreetMap file> [top_view.png]
// Heights: U.S. Geological Survey SRTM. Roads, streams, buildings: © OpenStreetMap contributors.
const fs = require('fs');
const path = require('path');
const { clamp, lerp, smooth, noise, fbm, resample, blur, hash } = require('./util.js');
const { natural, doubled, hollowed } = require('./ground.js');
const { buildGrid, route } = require('./route.js');
const { meander, design, features } = require('./trail.js');
const railway = require('./rail.js');
const png = require('./png.js');
const { run, shared } = require('./parallel.js');

const started = Date.now();
const log = text => console.log(`${((Date.now() - started) / 1000).toFixed(1)}s ${text}`);
const [, , id, folder, picture] = process.argv;
const HOME = path.join(__dirname, '..', '..', 'places', id), OUT = path.join(HOME, 'map_data');
const place = JSON.parse(fs.readFileSync(path.join(HOME, 'place.json'), 'utf8'));
const geo = require('./geo.js').open(folder, place);
const seed = place.seed;

// --- the ground as it lies ---
const size = place.regions.map(v => v * 1024), [W, D] = size, HX = W / 2, HZ = D / 2;
const nat = natural(geo, size, { seed, ...place.ground }, { folder, place });
let lowest = Infinity, highest = -Infinity;
for (const v of nat.height) { lowest = Math.min(lowest, v); highest = Math.max(highest, v); }
// Heights are rounded to these, in metres: as fine as wheels can feel on the lines, coarser elsewhere.
const STEP = 1 / 64, COARSE_STEP = 1 / 16;
const base = nat.height.map(v => Math.round(v / COARSE_STEP) * COARSE_STEP);
log(`ground ${lowest.toFixed(0)} to ${highest.toFixed(0)} m`);

const col = x => clamp(Math.round(x + HX), 0, W - 1), row = z => clamp(Math.round(z + HZ), 0, D - 1);
const postAt = (x, z) => row(z) * W + col(x);
function sample(grid, x, z) {
	const gx = clamp(x + HX, 0, W - 1.001), gz = clamp(z + HZ, 0, D - 1.001), c = gx | 0, r = gz | 0, u = gx - c, v = gz - r, i = r * W + c;
	return lerp(lerp(grid[i], grid[i + 1], u), lerp(grid[i + W], grid[i + W + 1], u), v);
}
const r2 = v => Math.round(v * 100) / 100;
const inside = (x, z) => Math.abs(x) < HX && Math.abs(z) < HZ;

// Nearest line to every post within reach: distance, side, and where along it.
function corridor(lines, reach) {
	const dist = new Float32Array(W * D).fill(1e9), side = new Float32Array(W * D), which = new Int32Array(W * D).fill(-1), touched = [], legs = [];
	for (const line of lines) for (let k = 0; k + 1 < line.points.length; k++) {
		const a = line.points[k], b = line.points[k + 1], dx = b.x - a.x, dz = b.z - a.z, len2 = dx * dx + dz * dz || 1e-9, n = legs.push([line, a, b]) - 1;
		if (Math.max(a.x, b.x) < -HX - reach || Math.min(a.x, b.x) > HX + reach || Math.max(a.z, b.z) < -HZ - reach || Math.min(a.z, b.z) > HZ + reach) continue;
		for (let z = row(Math.min(a.z, b.z) - reach); z <= row(Math.max(a.z, b.z) + reach); z++) for (let x = col(Math.min(a.x, b.x) - reach); x <= col(Math.max(a.x, b.x) + reach); x++) {
			const wx = x - HX - a.x, wz = z - HZ - a.z, t = clamp((wx * dx + wz * dz) / len2, 0, 1), d = Math.hypot(wx - dx * t, wz - dz * t), i = z * W + x;
			if (d > reach || d >= dist[i]) continue;
			if (which[i] < 0) touched.push(i);
			dist[i] = d; which[i] = n; side[i] = (dx * wz - dz * wx >= 0 ? 1 : -1) * d;
		}
	}
	const at = i => {
		const [line, a, b] = legs[which[i]], dx = b.x - a.x, dz = b.z - a.z;
		return { line, a, b, t: clamp(((i % W - HX - a.x) * dx + (((i / W) | 0) - HZ - a.z) * dz) / (dx * dx + dz * dz || 1e-9), 0, 1) };
	};
	return { dist, side, touched, at, which: i => which[i] };
}
// Something that changes slowly, worked out every 4 m and read between.
function field(fn) {
	const n = 4, w = W / n + 2, d = D / n + 2, g = new Float32Array(w * d);
	for (let z = 0; z < d; z++) for (let x = 0; x < w; x++) g[z * w + x] = fn(x * n - HX, z * n - HZ);
	return (x, z) => {
		const gx = (x + HX) / n, gz = (z + HZ) / n, c = gx | 0, r = gz | 0, i = r * w + c;
		return lerp(lerp(g[i], g[i + 1], gx - c), lerp(g[i + w], g[i + w + 1], gx - c), gz - r);
	};
}
const bench = (h, y, d, half, cut, fill) => d <= half ? y : h > y ? Math.min(h, y + (d - half) * cut) : Math.max(h, y - (d - half) * fill);

// --- streams, dry for most of the year: a soft bed, which the 2 m grid can hold ---
const streams = geo.ways.filter(w => w.water).map(w => ({ points: resample(w.points, 4).map(p => ({ x: p[0], z: p[1] })) }));
const beds = corridor(streams, 9), dug = geo.ways.some(w => w.water === 'river' && !w.dry) ? corridor(geo.ways.filter(w => w.water && (w.water !== 'river' || w.dry)).map(w => ({ points: resample(w.points, 4).map(p => ({ x: p[0], z: p[1] })) })), 9) : beds;
for (const i of dug.touched) {
	const x = i % W, z = (i / W) | 0, j = (z >> 1) * (W / 2) + (x >> 1);
	if (!(x & 1) && !(z & 1)) base[j] = Math.round((base[j] - place.ground.stream * (1 - smooth(1, 8, dug.dist[i]))) / COARSE_STEP) * COARSE_STEP;
}
// "sand_rivers" of the ground: {half, deep} in m, all: true where no river has water, ways: numbers of streams that are as broad. The rivers that are dry but for a few days a year: broad flat beds of pale sand between low banks, which the roads cross as drifts.
const SAND = place.ground.sand_rivers, sands = SAND ? corridor(geo.ways.filter(w => w.water === 'river' && w.dry).map(w => {
	const points = resample(w.points, 4).map(p => ({ x: p[0], z: p[1], y: base[(clamp(row(p[1]), 0, D - 1) >> 1) * (W / 2) + (clamp(col(p[0]), 0, W - 1) >> 1)] })), lie = points.map(p => p.y);
	points.forEach((p, n) => { let sum = 0, all = 0; for (let k = Math.max(0, n - 12); k <= Math.min(points.length - 1, n + 12); k++) { sum += lie[k]; all++; } p.y = sum / all - SAND.deep; });
	return { points };
}), SAND.half * 1.3 + 10) : null;
const sandHalf = i => SAND.half * (1 + 0.5 * fbm(((i % W) - HX) / 90, (((i / W) | 0) - HZ) / 90, seed + 51));
if (sands) for (const i of sands.touched) {
	const x = i % W, z = (i / W) | 0, j = (z >> 1) * (W / 2) + (x >> 1);
	if (x & 1 || z & 1) continue;
	const { a, b, t } = sands.at(i), half = sandHalf(i);
	base[j] = Math.round(lerp(lerp(a.y, b.y, t), base[j], smooth(half - 1, half + 7, sands.dist[i])) / COARSE_STEP) * COARSE_STEP;
}
// --- rivers: cut so that the water in them always falls; what crosses them does so as if they were not there ---
const { flowing, falling, gorge, GORGE, bedded, bridged, REACH } = require('./rivers.js');
const rivers = flowing(geo.ways, (x, z) => base[(row(z) >> 1) * (W / 2) + (col(x) >> 1)], (x, z) => Math.abs(x) < HX - 6 && Math.abs(z) < HZ - 6, place.ground.widest_river, geo.banks || []);
const falls = place.ground.falls ? falling(rivers, place.ground.falls, place.ground.highest_fall, place.ground.fall_slope, place.ground.falls_apart, place.ground.falls_over) : []; // "falls": m that water drops at least where it falls
for (const fall of falls) {
	const xs = [fall.at, ...fall.pool].map(p => p[0]), zs = [fall.at, ...fall.pool].map(p => p[1]);
	for (let z = Math.max(row(Math.min(...zs) - GORGE) >> 1, 0); z <= Math.min(row(Math.max(...zs) + GORGE) >> 1, D / 2 - 1); z++) for (let x = Math.max(col(Math.min(...xs) - GORGE) >> 1, 0); x <= Math.min(col(Math.max(...xs) + GORGE) >> 1, W / 2 - 1); x++) {
		const wx = x * 2 - HX, wz = z * 2 - HZ, j = z * (W / 2) + x, low = gorge(fall, wx, wz, clamp(fbm(wx / 14, wz / 14, seed + 31) * 1.6, -1, 1));
		if (low < base[j]) base[j] = Math.round(low / COARSE_STEP) * COARSE_STEP;
	}
	log(`waterfall of ${Math.round(fall.top - fall.foot)} m at ${fall.at.map(Math.round)}`);
}
// How wide the river next to a post is there.
const riverWide = i => { const { line, a, b, t } = riverside.at(i); return a.wide ? lerp(a.wide, b.wide, t) : line.wide; };
const uncut = rivers.length ? base.slice() : null, riverside = rivers.length ? corridor(rivers, Math.max(REACH, (place.ground.widest_river || 0) * 0.5 + 16)) : null;
if (rivers.length) {
	const near = riverside;
	for (const i of near.touched) {
		const x = i % W, z = (i / W) | 0, j = (z >> 1) * (W / 2) + (x >> 1);
		if (x & 1 || z & 1) continue;
		const { a, b, t } = near.at(i);
		base[j] = Math.round(bedded(base[j], lerp(a.y, b.y, t), near.dist[i], riverWide(i)) / COARSE_STEP) * COARSE_STEP;
	}
	log(`${rivers.length} rivers, ${(rivers.reduce((s, r) => s + r.points.length, 0) * 4 / 1000).toFixed(1)} km, rising at ${rivers.reduce((s, r) => s + r.points.filter((p, n) => n && p.y > r.points[n - 1].y + 0.05).length, 0)} points`);
}
// --- dams: a hollow with a bank all round it, so that the water stands level ---
const ponds = geo.ways.filter(w => w.pond && (place.ground.ponds || 0) > 0 && w.points.every(p => inside(p[0], p[1]))).map(w => ({ points: resample([...w.points], 3).map(p => ({ x: p[0], z: p[1] })) }));
// --- a lake that goes on beyond the place: its shore is followed closely here and roughly further out ---
const FAR = place.far ?? { step: 60, reach: 11400 }; // m; a place that looks out over a wide valley gives its own
// The part of a ring of [x, z] between these limits.
function clipped(ring, x0, x1, z0, z1) {
	for (const [k, limit, sign] of [[0, x0, 1], [0, x1, -1], [1, z0, 1], [1, z1, -1]]) {
		const kept = [];
		ring.forEach((b, n) => {
			const a = ring[(n + ring.length - 1) % ring.length], p = (a[k] - limit) * sign, q = (b[k] - limit) * sign;
			if ((p < 0) !== (q < 0)) kept.push([0, 1].map(j => a[j] + (b[j] - a[j]) * p / (p - q)));
			if (q >= 0) kept.push(b);
		});
		ring = kept;
	}
	return ring;
}
const near = (p, by) => Math.abs(p[0]) < HX + by && Math.abs(p[1]) < HZ + by;
if (geo.lakes.length && !(place.ground.ponds > 0)) throw new Error('"ponds" of the ground is missing: m that the bed of the lake falls from its shore');
for (const lake of geo.lakes) {
	const shoreOf = whole => {
		const ring = clipped(whole, -HX - FAR.reach + 120, HX + FAR.reach - 120, -HZ - FAR.reach + 120, HZ + FAR.reach - 120), points = [];
		ring.forEach((a, n) => {
			const b = ring[(n + 1) % ring.length], steps = near(a, 300) || near(b, 300) ? Math.max(1, Math.round(Math.hypot(b[0] - a[0], b[1] - a[1]) / 4)) : 1;
			for (let k = 0; k < steps; k++) points.push({ x: lerp(a[0], b[0], k / steps), z: lerp(a[1], b[1], k / steps) });
		});
		return points;
	};
	const points = shoreOf(lake);
	if (points.length) ponds.push({ points, lake: true, level: place.lake.level, islands: (lake.islands || []).map(shoreOf).filter(p => p.length) });
}
// Whether a point lies inside a ring. The crossings of a row are kept: callers go row by row.
const within = (ring, x, z) => {
	if (ring.z !== z) {
		Object.assign(ring, { z, cuts: [] });
		for (let i = 0, k = ring.length - 1; i < ring.length; k = i++) if (ring[i].z > z !== ring[k].z > z) ring.cuts.push((ring[k].x - ring[i].x) * (z - ring[i].z) / (ring[k].z - ring[i].z) + ring[i].x);
	}
	let odd = false;
	for (const cut of ring.cuts) if (x < cut) odd = !odd;
	return odd;
};
const onIsland = (pond, x, z) => !!pond.islands && pond.islands.some(i => within(i, x, z));
const wetAt = (pond, x, z) => within(pond.points, x, z) && !onIsland(pond, x, z);
// A lake and the dams beside it are measured apart: the shore of the one must not dig away the bank of the other.
const shoresOf = some => some.length ? corridor(some.flatMap(p => [p.points, ...(p.islands || [])]).map(p => ({ points: [...p, p[0]] })), BANK) : null;
// "beach" of the lake: { wide: m of sand that rises from the water, reef: m off the shore where the swell breaks }.
const BEACH = place.lake && place.lake.beach;
// "narrow": [[x0, z0, x1, z1, m]]: inside there, as up a creek, the sand is only so wide and the land rises at once behind it.
const sandAt = (x, z) => ((BEACH && BEACH.narrow || []).find(([x0, z0, x1, z1]) => x > x0 && x < x1 && z > z0 && z < z1) || [0, 0, 0, 0, BANK])[4];
const BANK = BEACH ? BEACH.wide : 26, damShores = shoresOf(ponds.filter(p => !p.lake)), lakeShores = shoresOf(ponds.filter(p => p.lake)), shore = new Float32Array(W * D).fill(99); // m from the water's edge, below 0 in it
for (const pond of ponds) {
	const shores = pond.lake ? lakeShores : damShores;
	const rim = pond.points.filter(p => inside(p.x, p.z)).map(p => base[(row(p.z) >> 1) * (W / 2) + (col(p.x) >> 1)]).sort((a, b) => a - b);
	pond.level ??= Math.round(rim[(rim.length * 0.35) | 0] * 4) / 4;
	const xs = pond.points.map(p => p.x), zs = pond.points.map(p => p.z);
	const x0 = col(Math.min(...xs) - BANK) & ~1, x1 = col(Math.max(...xs) + BANK), z0 = row(Math.min(...zs) - BANK) & ~1, z1 = row(Math.max(...zs) + BANK);
	for (let z = z0; z <= z1; z += 2) for (let x = x0; x <= x1; x += 2) {
		const i = z * W + x, j = (z >> 1) * (W / 2) + (x >> 1), wet = wetAt(pond, x - HX, z - HZ), d = Math.min(shores.dist[i], BANK);
		// The heights are older than the lake is high now: an island they do not know stands low out of the water.
		const from = !wet && onIsland(pond, x - HX, z - HZ) ? Math.max(base[j], pond.level + 0.05 + d * 0.06) : base[j];
		const sand = pond.lake ? sandAt(x - HX, z - HZ) : BANK;
		if (!wet && d >= sand) { base[j] = Math.round(from / COARSE_STEP) * COARSE_STEP; continue; }
		const to = BEACH && pond.lake ? wet ? pond.level - 0.05 - place.ground.ponds * smooth(0, BANK, d) : pond.level + 0.05 + 0.07 * d : wet ? pond.level - 0.12 - place.ground.ponds * smooth(0, 16, d) : Math.max(pond.level + 0.05 + 0.5 * smooth(0, 9, d), Math.min(from, pond.level + 0.05 + d * 0.16));
		base[j] = Math.round(lerp(to, from, wet ? 0 : smooth(BEACH && pond.lake ? sand * 0.55 : 9, sand, d)) / COARSE_STEP) * COARSE_STEP;
		for (const k of [i, i + 1, i + W, i + W + 1]) shore[k] = Math.min(shore[k], wet ? -d : d);
	}
}
// Paints rings of [x, z] into a grid of one point per 4 m, the later ones over the earlier.
const ACROSS4 = W / 4 + 2;
function painted(rings, grid = new Float32Array(ACROSS4 * (D / 4 + 2))) {
	for (const { points, is } of rings) {
		const zs = points.map(p => p[1]);
		for (let r = Math.max(0, Math.floor((Math.min(...zs) + HZ) / 4)); r <= Math.min(D / 4 + 1, Math.ceil((Math.max(...zs) + HZ) / 4)); r++) {
			const cuts = [], at = r * 4 - HZ;
			points.forEach((a, n) => { const b = points[(n + 1) % points.length]; if (a[1] > at !== b[1] > at) cuts.push(a[0] + (at - a[1]) / (b[1] - a[1]) * (b[0] - a[0])); });
			cuts.sort((a, b) => a - b);
			for (let n = 0; n + 1 < cuts.length; n += 2) for (let c = Math.max(0, Math.ceil((cuts[n] + HX) / 4)); c <= Math.min(ACROSS4 - 1, (cuts[n + 1] + HX) / 4); c++) grid[r * ACROSS4 + c] = is;
		}
	}
	return grid;
}
const ringsOf = some => some.flatMap(w => [...w.outer.map(points => ({ points, is: 1 })), ...w.glades.map(points => ({ points, is: 0 }))]);
// "mangroves" of the lake: the map's own stands of them. Their ground is mud that the tide covers and bares; their edges
// are softened over some 10 m. The planting is told in which squares of 32 m they stand.
const tidal = [];
if (place.lake && place.lake.mangroves) {
	let stand = painted(ringsOf(geo.mangroves));
	const marked = new Set();
	stand.forEach((v, n) => { if (v) marked.add(`${((n % ACROSS4) / 8) | 0},${((n / ACROSS4 | 0) / 8) | 0}`); });
	for (let r = 0; r < D / 32; r++) for (let c = 0, from = -1; c <= W / 32; c++) {
		const is = c < W / 32 && marked.has(`${c},${r}`);
		if (is && from < 0) from = c;
		if (!is && from >= 0) { tidal.push([from * 32 - HX, r * 32 - HZ, c * 32 - HX, r * 32 + 32 - HZ]); from = -1; }
	}
	for (let k = 0; k < 2; k++) stand = stand.map((v, n) => (v * 2 + (stand[n - 1] || 0) + (stand[n + 1] || 0) + (stand[n - ACROSS4] || 0) + (stand[n + ACROSS4] || 0)) / 6);
	for (let z = 0; z < D; z += 2) for (let x = 0; x < W; x += 2) {
		const c = (x / 4) | 0, r = (z / 4) | 0, fx = x / 4 - c, fz = z / 4 - r, n = r * ACROSS4 + c;
		const on = smooth(0.15, 0.85, lerp(lerp(stand[n], stand[n + 1], fx), lerp(stand[n + ACROSS4], stand[n + ACROSS4 + 1], fx), fz));
		if (on <= 0) continue;
		const j = (z >> 1) * (W / 2) + (x >> 1), mud = place.lake.level + 0.05 + 0.5 * fbm((x - HX) / 42, (z - HZ) / 42, seed + 45);
		base[j] = Math.round(lerp(base[j], mud, on) / COARSE_STEP) * COARSE_STEP;
		if (on > 0.5) for (const k of [z * W + x, z * W + x + 1, (z + 1) * W + x, (z + 1) * W + x + 1]) shore[k] = Math.min(shore[k], 1);
	}
	log(`${geo.mangroves.length} stands of mangroves in ${tidal.length} strips`);
}
// "mapped" of the farms: they lie only on the farmland of the map, told as strips of 8 m: [west, north, east].
const farmland = [], strips = (land, into) => {
	for (let r = 0; r < D / 4; r += 2) for (let c = 0, from = -1; c <= W / 4; c++) {
		const is = c < W / 4 && land[(r + 1) * ACROSS4 + c] > 0;
		if (is && from < 0) from = c;
		if (!is && from >= 0) { into.push([from * 4 - HX, r * 4 - HZ, c * 4 - HX]); from = -1; }
	}
};
// "marsh" of the plants: what grows in the swamps of the map, told in the same strips. Nothing of the land grows there.
// "hollows" of it: the share of the floor of the ground's hollows that is swamp, in beds, most of them by the water.
const marsh = [], marshy = place.plants.marsh ? painted(ringsOf(geo.marshes)) : null;
if (marshy) {
	if (place.plants.marsh.hollows) for (let n = 0; n < marshy.length; n++) {
		const wx = (n % ACROSS4) * 4 + 2 - HX, wz = ((n / ACROSS4) | 0) * 4 + 2 - HZ;
		if (!place.ground.hollows.some(low => hollowed(low, wx, wz, seed) < 0.66)) continue;
		const near = 1 - Math.min(1, shore[row(wz) * W + col(wx)] / BANK);
		if (0.5 + 0.9 * fbm(wx / 60, wz / 60, seed + 61) + 0.3 * near > 1 - place.plants.marsh.hollows && !ponds.some(p => wetAt(p, wx, wz))) marshy[n] = 1;
	}
	strips(marshy, marsh);
	log(`${geo.marshes.length} swamps in ${marsh.length} strips`);
}
if (place.plants.farms && place.plants.farms.mapped) {
	strips(painted(ringsOf(geo.fields)), farmland);
	log(`${geo.fields.length} farms in ${farmland.length} strips`);
}
// "mapped" of the tea: true, or outlines [[[x, z], ...], ...] of estates the map lacks. It grows on the fields of the map and on those, but not in its woods.
const tealand = [], leaves = (place.plants.tea || {}).mapped;
if (leaves) {
	const land = painted([...ringsOf(geo.fields), ...ringsOf(geo.teas), ...(leaves === true ? [] : leaves).map(points => ({ points, is: 1 }))]);
	const trees = painted([...ringsOf(geo.woods), ...geo.ways.filter(w => w.wood && w.points.length > 3).map(w => ({ points: w.points, is: 1 }))]);
	strips(land.map((is, i) => is && !trees[i] ? 1 : 0), tealand);
	log(`tea on ${geo.fields.length + geo.teas.length} fields in ${tealand.length} strips`);
}
const plain = doubled(base, W / 2, D / 2), height = plain.slice();
const crossed = uncut ? doubled(uncut, W / 2, D / 2) : plain; // what the roads lie on: over a river they go on a bank

// --- what the ground is made of ---
const HARD = 0, MURRAM = 1, GRAVEL = 2, GRASS = 3, ROCK = 4, TARMAC = 5, DUST = 6, LEDGE = 7, BED = 8;
const SURFACES = ['hardpack', 'dry_murram', 'gravel', 'grass', 'dry_rock', 'tarmac', 'loose_dirt', 'dry_rock'];
const SLOT = { hardpack: HARD, murram: MURRAM, gravel: GRAVEL, grass: GRASS, dust: DUST };
const word = new Uint8Array(W * D * 4); // a Terrain3D control word: under 5 bits, over 5, blend 8, then nothing
const setGround = (i, under, over, blend) => {
	const b = Math.round(clamp(blend, 0, 1) * 7) * 36;
	word[i * 4 + 3] = under << 3 | over >> 2;
	word[i * 4 + 2] = (over & 3) << 6 | b >> 2;
	word[i * 4 + 1] = (b & 3) << 6;
};
const steepness = i => {
	const x = i % W, z = (i / W) | 0;
	return Math.hypot(plain[z * W + Math.min(x + 1, W - 1)] - plain[z * W + Math.max(x - 1, 0)], plain[Math.min(z + 1, D - 1) * W + x] - plain[Math.max(z - 1, 0) * W + x]) / 2;
};
const slope = new Float32Array(W * D);
const cover = Buffer.alloc(W * D * 4), clearOf = new Float32Array(W * D).fill(99), dirtEdge = new Float32Array(W * D).fill(99), tarEdge = new Float32Array(W * D).fill(99), yard = new Float32Array(W * D).fill(99);
const look = place.ground, soilA = SLOT[look.soil[0]], soilB = SLOT[look.soil[1]];
const streamside = look.riverine ? corridor(streams, Math.max(50, (look.riverine_wide || 0) + 30)) : null;
const patches = field((x, z) => fbm(x / 60, z / 60, seed + 20)), thickets = field((x, z) => fbm(x / 70, z / 70, seed + 22)), mottle = field((x, z) => noise(x / 13, z / 13, seed + 21));
// "lava" of the ground: [[x, z, r]], where a volcano has poured out tongues of dark rock: how much of it lies at a place.
const lava = look.lava ? field((x, z) => {
	let near = 0;
	for (const [lx, lz, r] of look.lava) near = Math.max(near, 1 - smooth(0.55, 1, Math.hypot(x - lx, z - lz) / r));
	if (near <= 0) return 0;
	const bend = 90 * fbm(x / 210, z / 210, seed + 95);
	return near * smooth(-0.08, 0.1, fbm((x + bend) / 330, (z - bend) / 190, seed + 96));
}) : null;
// "woods" of the ground: true or [[[x, z], ...], ...], outlines the map lacks: the forests of the map, 1 inside. Their edge wanders by a few metres.
let woods = null;
if (look.woods) {
	const across = ACROSS4;
	const inside = painted([...ringsOf(geo.woods),
		...[...geo.ways.filter(w => w.wood && w.points.length > 3).map(w => w.points), ...look.woods === true ? [] : look.woods].map(points => ({ points, is: 1 }))]);
	// "wooded" of the ground: [from, to], the height up to which a mountain is forest: closed below the first, in tongues up to the second.
	if (look.wooded) for (let r = 0; r <= D / 4 + 1; r++) for (let c = 0; c < across; c++) {
		const wx = c * 4 - HX, wz = r * 4 - HZ, h = base[Math.min(r * 2, D / 2 - 1) * (W / 2) + Math.min(c * 2, W / 2 - 1)];
		const line = lerp(look.wooded[0], look.wooded[1], clamp(0.5 + 1.4 * fbm(wx / 170, wz / 170, seed + 41), 0, 1));
		if (h < line && fbm(wx / 75, wz / 75, seed + 42) < 0.3) inside[r * across + c] = 1;
	}
	// "forests" of the ground: {across: m, more: -0.3 to 0.3}, closed forest in great patches with open grass between them, thicker by the streams.
	if (look.forests) for (let r = 0; r <= D / 4 + 1; r++) for (let c = 0; c < across; c++) {
		const wx = c * 4 - HX, wz = r * 4 - HZ, wet = nat.wet[Math.min(r * 2, D / 2 - 1) * (W / 2) + Math.min(c * 2, W / 2 - 1)];
		if (fbm(wx / look.forests.across, wz / look.forests.across, seed + 43) + 0.3 * fbm(wx / 60, wz / 60, seed + 44) + 0.2 * smooth(0.5, 2, wet) + (look.forests.more || 0) > 0) inside[r * across + c] = 1;
	}
	woods = field((x, z) => inside[Math.round((z + HZ) / 4) * across + Math.round((x + HX) / 4)]);
}
for (let i = 0; i < W * D; i++) {
	const x = i % W, z = (i / W) | 0, wx = x - HX, wz = z - HZ, s = slope[i] = steepness(i);
	const wet = nat.wet[(z >> 1) * (W / 2) + (x >> 1)], patch = patches(wx, wz);
	if (s > 1.0) setGround(i, LEDGE, ROCK, smooth(1.0, 1.5, s));
	else if (s > 0.62) setGround(i, GRAVEL, LEDGE, smooth(0.6, 0.85, s + 0.2 * patch));
	else if (wet > 1.4) setGround(i, GRAVEL, soilA, 0.45 + 0.4 * patch);
	else if (s > 0.42) setGround(i, soilB, GRAVEL, smooth(0.36, 0.62, s + 0.25 * patch));
	else setGround(i, soilA, soilB, smooth(-0.25, 0.3, patch + 0.35 * mottle(wx, wz)));
	// Bush: in the gullies and on broken slopes, thin on the open ground, none on the faces.
	const bush = look.bush[0] + look.bush[1] * smooth(0.12, 0.5, s) + (look.thickets ?? 1) * (0.3 * smooth(0.5, 2, wet) + 0.9 * thickets(wx, wz)); // no thickets high on a mountain
	// Along the streams, dry or not, the roots find water: a ribbon of thicket and trees through open grass.
	const banks = look.riverine ? look.riverine * (1 - smooth(look.riverine_wide ? look.riverine_wide * (0.75 + 0.6 * patch) : 6, (look.riverine_wide || 34) + 14 * patch, streamside.dist[i])) : 0;
	const beside = smooth(2, 20, shore[i]); // game keeps the ground bare round its water
	cover[i * 4] = Math.round(clamp(Math.max(bush, banks), 0, 1) * beside * (1 - smooth(0.75, 1.1, s)) * 15) * 17;
	const flow = lava ? lava(wx, wz) + 0.45 * mottle(wx, wz) : 0;
	if (flow > 0.5 && s < 0.62) {
		// No grass on it, and bush only where dust has gathered in the hollows.
		setGround(i, ROCK, GRAVEL, 0.55 - 0.5 * smooth(0.5, 0.8, flow));
		yard[i] = 0.6; // LAVA of map_planting.gd: the ground's shader draws no grass here, but blocks and bushes may stand
		cover[i * 4] = Math.round(cover[i * 4] / 17 * (thickets(wx, wz) > 0.12 ? 0.7 : 0.14)) * 17;
	}
	if (woods) {
		// The planting takes closed cover for forest, so nothing else may be as thick.
		// "gallery": m from a river to which tall trees follow it, in an uneven line with gaps.
		const lined = look.gallery && riverside && riverside.dist[i] - ((geo.banks || []).length && riverside.dist[i] < 1e9 ? riverWide(i) / 2 : 0) < look.gallery * (0.35 + 1.5 * patch + 0.6 * mottle(wx, wz));
		if ((lined || woods(wx + 5 * mottle(wx, wz), wz - 5 * mottle(wx, wz)) > 0.5) && s < 0.9) {
			cover[i * 4] = Math.round(beside * 15) * 17;
			setGround(i, GRASS, DUST, 0.15 + 0.3 * Math.abs(mottle(wx, wz))); // fallen leaves
		} else cover[i * 4] = Math.min(cover[i * 4], 13 * 17);
	}
	if (marshy && marshy[(z >> 2) * ACROSS4 + (x >> 2)]) {
		setGround(i, GRASS, DUST, 0.2 + 0.3 * Math.abs(mottle(wx, wz)));
		cover[i * 4] = 0;
	}
	if (shore[i] < 14) setGround(i, shore[i] < 1.5 ? DUST : soilB, shore[i] < 1.5 ? DUST : soilA, smooth(3, 14, shore[i] + 5 * patch));
}
for (const i of beds.touched) if (beds.dist[i] < 3.5 && slope[i] < 0.8) setGround(i, GRAVEL, DUST, 0.3 + 0.5 * noise((i % W) / 6, ((i / W) | 0) / 6, seed + 24));
log('surfaces');

// --- roads ---
// m above the water, and m of level bank to each side: "causeway" of the lake. A narrow one goes to pieces
// from far away, where the ground is drawn coarsely.
const { up: CAUSEWAY, bank: BESIDE } = { up: 1.1, bank: 0, ...(place.lake || {}).causeway };
// kind: what the traffic calls it (see RoadNet); without one nobody drives there.
const ROADS = {
	trunk: { kind: 'trunk', half: 4.5, tar: true }, primary: { kind: 'trunk', half: 4.0, tar: true },
	trunk_link: { kind: 'tertiary', half: 3.2, tar: true }, primary_link: { kind: 'tertiary', half: 3.2, tar: true },
	secondary: { kind: 'tertiary', half: 3.4, tar: true }, tertiary: { kind: 'tertiary', half: 3.2, tar: true },
	unclassified: { kind: 'unclassified', half: 2.8 }, residential: { kind: 'unclassified', half: 2.6 },
	service: { kind: 'service', half: 2.0 }, track: { kind: 'track', half: 1.8 },
	path: { half: 0.6, paint: true }, footway: { half: 0.6, paint: true },
	paved_street: { kind: 'tertiary', half: 3.0, tar: true }, lane: { kind: 'track', half: 1.0 },
};
// "gravel": true: the highway itself is of earth, as out on the plains. It keeps its bridges.
if (place.gravel) ROADS.trunk = { kind: 'trunk', half: 3.6, tar: false };
// "paved_streets": true gives tarmac to the streets that have it in the map data; without it they are all of earth.
if (place.paved_streets) for (const w of geo.ways) if (['unclassified', 'residential'].includes(w.road) && /^(asphalt|paved|concrete|paving_stones)$/.test(w.surface)) w.road = 'paved_street';
// "true_surfaces": true lets a main side road that is unpaved in the map data be of earth; without it they all have tarmac.
if (place.true_surfaces) for (const w of geo.ways) if (/^(secondary|tertiary)/.test(w.road) && !/^(asphalt|paved|concrete|paving_stones)$/.test(w.surface)) w.road = 'unclassified';
// "wood_paths": the paths through the woods drawn in "woods" are tracks that one can ride.
if (place.wood_paths) for (const w of geo.ways) if (['path', 'footway', 'bridleway', 'cycleway'].includes(w.road)) {
	const [x, z] = w.points[w.points.length >> 1];
	if (place.ground.woods.some(ring => ring.reduce((odd, a, n) => { const b = ring[(n + 1) % ring.length]; return a[1] > z !== b[1] > z && x < a[0] + (z - a[1]) / (b[1] - a[1]) * (b[0] - a[0]) ? !odd : odd; }, false))) w.road = 'track';
}
// "lanes": true: a town without cars, whose footpaths are its streets: one can ride them all.
if (place.lanes) for (const w of geo.ways) if (['path', 'footway', 'pedestrian'].includes(w.road)) w.road = 'lane';
// Two carriageways: as wide as all their lanes, and what the game needs to know of them.
const DUAL = place.strip && place.strip.dual;
if (DUAL) ROADS.trunk.half = require('./strip.js').halfOf(DUAL);
// "alleys": m from the highway beyond which the dead ends of a town and its narrowest lanes are left out: nobody
// sees them from the road, and every one costs ground and traffic.
if (place.alleys) {
	const { alleys } = require('./lonely.js');
	log(`${alleys(geo.ways, place.alleys, w => ROADS[w.road])} alleys far from the highway left out`);
}
// A highway of two carriageways goes up to its bridges on banks: heights in y are raised, and it is said which points
// are "deck", with nothing under them, and which "steep":
// between walls, so the ground drops at once beside them.
const CLEAR = 6.7, CLIMB = 0.035; // m from the road below up to the tarmac of the bridge
// "spans": [{ from: [x, z], to: [x, z] }] of a place: there its highway runs on one long bridge, straight from bank to
// bank, over water; the ground under it is left as it lies.
const SPANS = place.spans || [];
function spanned(w, line, y) {
	if (!SPANS.length || w.road !== 'trunk') return null;
	const marks = new Array(line.length).fill(null), nearest = to => line.reduce((b, p, i) => Math.hypot(p[0] - to[0], p[1] - to[1]) < Math.hypot(line[b][0] - to[0], line[b][1] - to[1]) ? i : b, 0);
	for (const span of SPANS) {
		const ends = [span.from, span.to].map(nearest).sort((a, b) => a - b), [a, b] = ends;
		if (b - a < 5) continue;
		const high = [a - 6, b + 6].map(i => y[clamp(i, 0, line.length - 1)]);
		for (let i = Math.max(a - 6, 0); i <= Math.min(b + 6, line.length - 1); i++) {
			y[i] = lerp(high[0], high[1], clamp((i - a + 6) / (b - a + 12), 0, 1));
			if (i >= a && i <= b) marks[i] = 'deck';
		}
	}
	return marks.some(Boolean) ? marks : null;
}
function raised(w, line, y) {
	const over = DUAL && place.strip.over;
	if (!over || w.road !== 'trunk') return null;
	const marks = new Array(line.length).fill(null), low = y.slice(), s = [0];
	for (let i = 1; i < line.length; i++) s.push(s[i - 1] + Math.hypot(line[i][0] - line[i - 1][0], line[i][1] - line[i - 1][1]));
	for (const o of over) {
		const mid = line.reduce((b, p, i) => Math.abs(p[1] - o.z) < Math.abs(line[b][1] - o.z) ? i : b, 0);
		let top = -Infinity;
		for (let i = 0; i < line.length; i++) if (Math.abs(s[i] - s[mid]) < o.half) top = Math.max(top, low[i]);
		top += CLEAR;
		for (let i = 0; i < line.length; i++) {
			const d = Math.abs(s[i] - s[mid]) - o.half, h = d <= 0 ? top : top - CLIMB * Math.max(0, d - 6);
			if (h > y[i]) { y[i] = h; marks[i] = d <= 0 ? 'deck' : h - low[i] > 0.8 ? 'steep' : null; }
		}
	}
	const soft = blur(y, 5);
	marks.forEach((m, i) => { if (marks.slice(Math.max(0, i - 6), i + 7).some(Boolean)) y[i] = soft[i]; });
	return marks;
}
// A carriageway that begins or ends in the open beside the other one, where somebody has not drawn the rest: it is led
// over to that one, which goes both ways from there on.
const APART = 35, LEAD = 14; // m between the two at most; points of 3 m before or after for the way over
for (const w of geo.ways.filter(w => w.road === 'trunk' && w.one)) for (const first of [true, false]) {
	const p = first ? w.points[0] : w.points[w.points.length - 1], away = q => Math.hypot(q[0] - p[0], q[1] - p[1]);
	const others = geo.ways.filter(o => o !== w && o.road === 'trunk').map(o => ({ o, line: resample(o.points, 3) }));
	if (away(first ? w.points[w.points.length - 1] : w.points[0]) < 4) break; // a roundabout
	if (!inside(p[0], p[1]) || others.some(({ line }) => line.some(q => away(q) < 4))) continue;
	const near = others.filter(({ o }) => o.one).map(({ o, line }) => ({ o, line, at: line.reduce((b, q, i) => away(q) < away(line[b]) ? i : b, 0) })).sort((a, b) => away(a.line[a.at]) - away(b.line[b.at]))[0];
	if (!near || away(near.line[near.at]) > APART) continue;
	const { o, line } = near, cut = Math.min(line.length - 1, Math.max(0, near.at + (first ? LEAD : -LEAD)));
	if (cut < 1 || cut > line.length - 2) continue;
	const rest = first ? line.slice(cut) : line.slice(0, cut + 1);
	o.points = first ? line.slice(0, cut + 1) : line.slice(cut);
	geo.ways.push({ ...o, one: false, points: rest });
	w.points = first ? [line[cut], ...w.points] : [...w.points, line[cut]];
	log(`a loose carriageway at ${p.map(Math.round)} led over to the other`);
}
// "road_grade": the steepest that a road of the place may climb, metres to the metre. Where the land is steeper the road
// is cut into it above and lies on a bank below, half and half.
function eased(line, y) {
	if (!place.road_grade) return y;
	const low = [...y], high = [...y], step = i => place.road_grade * Math.hypot(line[i][0] - line[i - 1][0], line[i][1] - line[i - 1][1]);
	for (let i = 1; i < y.length; i++) { low[i] = Math.min(low[i], low[i - 1] + step(i)); high[i] = Math.max(high[i], high[i - 1] - step(i)); }
	for (let i = y.length - 1; i > 0; i--) { low[i - 1] = Math.min(low[i - 1], low[i] + step(i)); high[i - 1] = Math.max(high[i - 1], high[i] - step(i)); }
	return y.map((_, i) => (low[i] + high[i]) / 2);
}
const roads = geo.ways.filter(w => ROADS[w.road]).map(w => {
	const spec = ROADS[w.road], raw = resample(w.points, 3);
	// Through a lake it runs on a causeway.
	const dry = p => ponds.reduce((h, l) => l.lake && wetAt(l, p[0], p[1]) ? Math.max(h, l.level + CAUSEWAY) : h, sample(crossed, p[0], p[1]));
	const y = eased(raw, blur(raw.map(dry), 6)), up = raised(w, raw, y) || spanned(w, raw, y);
	return { spec, one: w.one, points: raw.map((p, i) => ({ x: p[0], z: p[1], y: y[i], ...(up && up[i] ? { [up[i]]: true } : {}), bank: BESIDE && !spec.paint && ponds.some(l => l.lake && wetAt(l, p[0], p[1])) ? BESIDE : 0 })) };
}).filter(r => r.points.some(p => inside(p.x, p.z)));
// Ends that meet must meet at one height.
for (const r of roads) for (const [k, inward] of [[0, 1], [r.points.length - 1, -1]]) {
	const end = r.points[k];
	let near = null, least = 5;
	for (const o of roads) if (o !== r && !o.spec.paint) for (const q of o.points) { const d = Math.hypot(q.x - end.x, q.z - end.z); if (d < least) { least = d; near = q; } }
	if (near) { const by = near.y - end.y; for (let n = 0; n < 14 && r.points[k + n * inward]; n++) r.points[k + n * inward].y += by * (1 - n / 14); }
}
// Where a road with tarmac crosses a river it has a bridge: the ground beside it drops at once to the water.
const spans = riverside ? roads.filter(r => (r.spec.tar || r.spec === ROADS.trunk) && r.spec.kind).flatMap(r => bridged(r, rivers, (x, z) => riverside.dist[postAt(x, z)])) : [];
const onRoad = new Float32Array(W * D).fill(NaN);
for (const half of [...new Set(roads.map(r => r.spec.half))].sort((a, b) => a - b)) {
	const group = roads.filter(r => r.spec.half === half), { spec } = group[0], near = corridor(group, half + 12 + BESIDE);
	for (const i of near.touched) {
		const d = near.dist[i], { a, b, t } = near.at(i);
		if (SPANS.length && a.deck && b.deck) continue; // high over the water: nothing of it is on the ground
		clearOf[i] = Math.min(clearOf[i], d - half);
		if (spec.tar) tarEdge[i] = Math.min(tarEdge[i], d - half); else dirtEdge[i] = Math.min(dirtEdge[i], d - half);
		if (spec.paint) continue;
		if (a.deck && b.deck) { if (d <= half + 0.5 && Number.isNaN(onRoad[i])) setGround(i, TARMAC, TARMAC, 0); continue; }
		const y = lerp(a.y, b.y, t);
		if (d <= half + 0.6) { height[i] = y; onRoad[i] = y; } else if (Number.isNaN(onRoad[i])) height[i] = bench(height[i], y, d, half + 0.6 + Math.max(a.bank, b.bank), 1.0, a.steep || b.steep || a.drop && b.drop ? 99 : 0.8);
		if (d <= half + 0.5) setGround(i, spec.tar ? TARMAC : MURRAM, spec.tar ? TARMAC : HARD, spec.tar ? 0 : 0.4);
	}
}
// Lanes that are mapped side by side leave strips a metre or two wide between them, each with its shoulder of earth:
// what has tarmac close by on both sides is tarmac too.
const seams = [];
for (let z = 5; z < D - 5; z++) for (let x = 5; x < W - 5; x++) {
	const i = z * W + x;
	if (tarEdge[i] < -1 || tarEdge[i] > 1.6) continue;
	const tar = (dx, dz) => { for (let n = 1; n <= 4; n++) if (tarEdge[i + dz * n * W + dx * n] < -1) return true; return false; };
	if (tar(1, 0) && tar(-1, 0) || tar(0, 1) && tar(0, -1) || tar(1, 1) && tar(-1, -1) || tar(1, -1) && tar(-1, 1)) seams.push(i);
}
for (const i of seams) { tarEdge[i] = -1.2; setGround(i, TARMAC, TARMAC, 0); }
log(`${seams.length} m2 of tarmac between lanes`);
log(`${roads.length} roads, ${streams.length} streams`);

// --- the trail ---
const T = place.trail;
// Only a line that is searched for needs the grid: it takes minutes where there are many houses.
const grid = place.trail.on_roads && !(place.shortcuts || []).length ? null : buildGrid(geo, size, place.trail.clear);
// The shortest way by road through some points, as [x, z] every 4 m. A road that it has come by already counts AGAIN times
// as long, so that it goes round and not back on itself wherever there is another way.
const AGAIN = 8;
function along(through) {
	const nodes = new Map(), key = p => Math.round(p[0] * 2) + ',' + Math.round(p[1] * 2);
	// Only what lies about the points: a city has tens of thousands of corners.
	const ABOUT = 900, x0 = Math.min(...through.map(p => p[0])) - ABOUT, x1 = Math.max(...through.map(p => p[0])) + ABOUT, z0 = Math.min(...through.map(p => p[1])) - ABOUT, z1 = Math.max(...through.map(p => p[1])) + ABOUT;
	const about = p => p[0] > x0 && p[0] < x1 && p[1] > z0 && p[1] < z1;
	const node = p => { const k = key(p); if (!nodes.has(k)) nodes.set(k, { at: p, to: [] }); return nodes.get(k); };
	for (const w of geo.ways) if (ROADS[w.road] && !ROADS[w.road].paint) for (let i = 0; i + 1 < w.points.length; i++) {
		const [a, b] = [w.points[i], w.points[i + 1]];
		if (!inside(a[0], a[1]) || !inside(b[0], b[1]) || !about(a) || !about(b)) continue;
		const n = node(a), m = node(b), d = Math.hypot(a[0] - b[0], a[1] - b[1]) * (T.on_roads === 'earth' && ROADS[w.road].tar ? 12 : 1); // "earth": tarmac only where nothing else leads there
		n.to.push([m, d]); m.to.push([n, d]);
	}
	// Only of the network that hangs together: a lone path near a point leads nowhere.
	let all = [];
	const met = new Set();
	for (const first of nodes.values()) {
		if (met.has(first)) continue;
		const group = [first];
		met.add(first);
		for (let i = 0; i < group.length; i++) for (const [m] of group[i].to) if (!met.has(m)) { met.add(m); group.push(m); }
		if (group.length > all.length) all = group;
	}
	const near = p => all.reduce((a, b) => Math.hypot(a.at[0] - p[0], a.at[1] - p[1]) < Math.hypot(b.at[0] - p[0], b.at[1] - p[1]) ? a : b);
	const points = [], used = new Set(), pair = (n, m) => key(n.at) < key(m.at) ? key(n.at) + ' ' + key(m.at) : key(m.at) + ' ' + key(n.at);
	let whole = 0, twice = 0;
	for (let i = 0; i + 1 < through.length; i++) {
		const from = near(through[i]), goal = near(through[i + 1]), cost = new Map([[from, 0]]), came = new Map(), open = new Set([from]);
		while (open.size) {
			let n = null;
			for (const o of open) if (!n || cost.get(o) < cost.get(n)) n = o;
			if (n === goal) break;
			open.delete(n);
			for (const [m, far] of n.to) {
				const d = used.size && used.has(pair(n, m)) ? far * AGAIN : far;
				if (cost.get(n) + d < (cost.get(m) ?? Infinity)) { cost.set(m, cost.get(n) + d); came.set(m, n); open.add(m); }
			}
		}
		if (!cost.has(goal)) throw new Error('no road to ' + through[i + 1]);
		const leg = [];
		for (let n = goal; n; n = n === from ? null : came.get(n)) {
			leg.unshift(n.at);
			if (n === from) break;
			const m = came.get(n), d = Math.hypot(n.at[0] - m.at[0], n.at[1] - m.at[1]);
			whole += d;
			if (used.has(pair(n, m))) twice += d;
			used.add(pair(n, m));
		}
		points.push(...(points.length ? leg.slice(1) : leg));
	}
	log(`the trail goes ${Math.round(twice / whole * 100)}% of its way twice`);
	return resample(points, 4);
}
const roadAt = (x, z) => { const v = onRoad[postAt(x, z)]; return Number.isNaN(v) ? null : v; };
const before = height.slice(), groundAt = (x, z) => sample(before, x, z);
// Where nobody may leave the tracks the line follows them.
const line = T.on_roads ? along(T.through) : meander(route(grid, T.through, T.steep), seed + 30, T.meander ?? 6, []);
const main = design(line, groundAt, roadAt, { half: T.half, seed: seed + 31, maxDown: T.down, maxUp: T.up });
const nearest = at => main.reduce((best, p, i) => Math.hypot(p.x - at[0], p.z - at[1]) < Math.hypot(main[best].x - at[0], main[best].z - at[1]) ? i : best, 0);
const cuts = (place.shortcuts || []).map(s => [nearest(s.from), nearest(s.to)]);
const extras = features(main, cuts, T.jumps);
const shortcuts = cuts.map(([from, to], n) => {
	const a = main[from], b = main[to], raw = route(grid, [[a.x, a.z], ...(place.shortcuts[n].through || []), [b.x, b.z]], 0.28);
	raw[0] = [a.x, a.z]; raw[raw.length - 1] = [b.x, b.z];
	return design(raw, groundAt, roadAt, { half: 1.4, seed: seed + 40 + n, maxDown: 0.27, maxUp: 0.2, ends: [[0, a.y], [-1, b.y]] });
});
let deepest = 0;
function carve(lines) {
	const near = corridor(lines.map(points => ({ points })), 22);
	for (const i of near.touched) {
		const { a, b, t } = near.at(i), d = near.dist[i], half = lerp(a.w, b.w, t), out = -Math.sign(lerp(a.k, b.k, t)) * near.side[i], bank = lerp(a.bank, b.bank, t);
		clearOf[i] = Math.min(clearOf[i], d - half);
		dirtEdge[i] = Math.min(dirtEdge[i], d - half);
		if (!Number.isNaN(onRoad[i]) && d <= half + 4) continue;
		const y = lerp(a.y, b.y, t) + bank * clamp(out, -half, half + 0.4);
		if (d < 1) deepest = Math.max(deepest, Math.abs(before[i] - y));
		let h = bench(before[i] === height[i] ? before[i] : height[i], y, d, half + 0.35, 1.3, 0.85);
		const berm = smooth(0.08, 0.18, bank);
		if (berm > 0 && out > half && out < half + 2.2) h = Math.max(h, y + berm * 0.5 * Math.sin(Math.PI * (out - half) / 2.2));
		height[i] = h;
		if (d <= half + 0.4) setGround(i, SLOT[T.surface[0]], SLOT[T.surface[1]], 0.35 + 0.3 * noise((i % W) / 9, ((i / W) | 0) / 9, seed + 33));
	}
}
if (shortcuts.length) carve(shortcuts);
carve([main]);

// A trail along the bed of a river has the water sink into the gravel.
for (const river of rivers) for (const p of river.points) for (const t of [main, ...shortcuts]) for (const q of t) if (Math.abs(q.x - p.x) < 9 && Math.abs(q.z - p.z) < 9 && Math.hypot(q.x - p.x, q.z - p.z) < river.wide / 2 + 4) p.y = Math.min(p.y, sample(height, q.x, q.z) - 0.15);

// --- the railway: banks and cuttings are part of the ground, its bridges are put up in the game ---
// "old_railway": true lays the metre gauge line of the place, with the tracks of its yards.
const rail = geo.ways.filter(w => w.railway || place.old_railway && w.rail === 'rail').flatMap(w => {
	const squares = new Map(), SQUARE = 32, key = (x, z) => Math.floor(x / SQUARE) + ',' + Math.floor(z / SQUARE);
	const add = (p, half) => { const k = key(p.x, p.z); if (!squares.has(k)) squares.set(k, []); squares.get(k).push([p.x, p.z, p.y, half]); };
	for (const r of roads) if (r.spec.kind) for (const p of r.points) add(p, r.spec.half);
	for (const t of [main, ...shortcuts]) for (const p of t) add(p, p.w);
	const around = (x, z) => [-1, 0, 1].flatMap(a => [-1, 0, 1].flatMap(b => squares.get(key(x + a * SQUARE, z + b * SQUARE)) || []));
	const over = (x, z, reach) => around(x, z).reduce((h, p) => Math.hypot(p[0] - x, p[1] - z) - p[3] < reach ? Math.max(h ?? -Infinity, p[2]) : h, null);
	const room = (x, z) => around(x, z).reduce((d, p) => Math.min(d, Math.hypot(p[0] - x, p[1] - z) - p[3]), 99);
	const ground = (x, z) => inside(x, z) ? sample(height, x, z) : geo.elevation(x, z);
	return w.railway ? railway.profile(w.points, ground, over, room, inside) : railway.old(w.points, ground, over, inside);
});
const paved = new Uint8Array(W * D); // where an old line runs through a road, that keeps its surface
if (rail.some(r => r.old)) for (let i = 0; i < W * D; i++) paved[i] = Math.min(tarEdge[i], dirtEdge[i]) < 0.6 ? 1 : 0;
for (const { points, bridges, old, low } of rail) {
	const raised = i => bridges.some(([a, b]) => i >= a && i < b), RAILS = 0.55; // m from the bed up to the top of the rails
	const legs = points.slice(1).map((p, i) => ({ points: [points[i], p].map((q, k) => ({ x: q[0], y: q[1] - (old ? low[i + k] : RAILS), z: q[2] })), raised: raised(i) }));
	const near = corridor(legs, 30);
	for (const i of near.touched) {
		const d = near.dist[i], { line: leg, a, b, t } = near.at(i);
		clearOf[i] = Math.min(clearOf[i], d - (old ? 3 : leg.raised ? 6 : 10));
		if (leg.raised || paved[i]) continue;
		height[i] = bench(height[i], lerp(a.y, b.y, t), d, railway.HALF, 1.0, 0.65);
		dirtEdge[i] = Math.min(dirtEdge[i], d - railway.HALF);
		if (d <= railway.HALF + 0.3) setGround(i, GRAVEL, GRAVEL, 0);
	}
	if (!old) log(`railway ${((points.length - 1) * railway.STEP / 1000).toFixed(1)} km, ${bridges.length} bridges, ${Math.round(bridges.reduce((s, [a, b]) => s + b - a, 0) * railway.STEP)} m of them`);
}

// --- houses: the real footprints as rectangles, their fronts to the road ---
// Each is [x, z, turn, length, depth, floors, shop]: turn is the angle of its front side, which looks towards +z when that is 0.
const houses = [];
let sheds = 0;
if (place.houses) {
	const STEEP = 6; // m of ground from the lowest to the highest under a house: nobody builds one over more
	const H = place.houses, streets = corridor(roads.filter(r => r.spec.kind), 45), taken = new Uint8Array(W * D);
	// "fill": { from, to: z between which it holds, west, east: the same for x where it is not the whole width, share of the plots built on, tall: most floors on tarmac, close: m from the road where they stand wall to wall }, or several of them.
	// Where nobody has drawn the houses of a town, some stand along its streets.
	const more = [], F = H.fill && [H.fill].flat(), filled = (x, z) => F && F.find(f => z > f.from && z < f.to && x > (f.west ?? -Infinity) && x < (f.east ?? Infinity)), left = { road: 0, tarmac: 0, water: 0, house: 0, steep: 0 };
	// "near": metres from the highway beyond which no house stands, where a city has far too many to draw.
	const highway = H.near ? corridor(roads.filter(r => r.spec === ROADS.trunk).map(r => ({ points: r.points.filter((p, i) => i % 10 === 0 || i === r.points.length - 1) })), H.near) : null; // every 30 m will do for so far
	if (F) roads.forEach((r, n) => {
		if (!r.spec.kind || r.spec.kind === 'track') return;
		for (const side of [-1, 1]) for (let s = 4, k = 0; ; k++) {
			const pick = m => hash(n * 2 + (side + 1) / 2, k, seed + 70 + m), long = 7 + 11 * pick(0) ** 1.5 + (r.spec.tar ? 5 : 0), deep = 7 + 6 * pick(1);
			const i = Math.round((s + long / 2) / 3), a = r.points[i - 1], b = r.points[i + 1];
			if (!a || !b) break;
			const l = Math.hypot(b.x - a.x, b.z - a.z);
			const town = filled(a.x, a.z);
			s += long + 1.5 + (town && town.close ? 2.5 : 9) * pick(2) ** 2;
			if (l < 1 || !town || pick(3) > (town.share ?? 0.8)) continue;
			const ux = (b.x - a.x) / l, uz = (b.z - a.z) / l, off = side * (r.spec.half + (town.close ?? (r.spec.tar ? 6 : 3.5)) + (town.close ? 0.5 : 2) * pick(4) + deep / 2), x = r.points[i].x - uz * off, z = r.points[i].z + ux * off;
			more.push({ building: true, points: [[-1, -1], [1, -1], [1, 1], [-1, 1], [-1, -1]].map(([p, q]) => [x + ux * p * long / 2 - uz * q * deep / 2, z + uz * p * long / 2 + ux * q * deep / 2]) });
		}
	});
	for (const way of [...geo.ways, ...more]) {
		if (!way.building || way.points.length < 4) continue;
		const ring = way.points;
		let best = null;
		for (let n = 0; n + 1 < ring.length; n++) {
			const long = Math.hypot(ring[n + 1][0] - ring[n][0], ring[n + 1][1] - ring[n][1]);
			if (long < 0.5) continue;
			const ux = (ring[n + 1][0] - ring[n][0]) / long, uz = (ring[n + 1][1] - ring[n][1]) / long;
			let a0 = Infinity, a1 = -Infinity, b0 = Infinity, b1 = -Infinity;
			for (const [x, z] of ring) { const a = x * ux + z * uz, b = -x * uz + z * ux; a0 = Math.min(a0, a); a1 = Math.max(a1, a); b0 = Math.min(b0, b); b1 = Math.max(b1, b); }
			const area = (a1 - a0) * (b1 - b0), a = (a0 + a1) / 2, b = (b0 + b1) / 2;
			if (!best || area < best.area) best = { area, x: a * ux - b * uz, z: a * uz + b * ux, ux, uz, long: a1 - a0, deep: b1 - b0 };
		}
		if (!best || !near([best.x, best.z], -30) || Math.min(best.long, best.deep) < 2.6 || Math.max(best.long, best.deep) > 70) continue;
		if (highway && highway.which(postAt(best.x, best.z)) < 0) continue;
		// "sheds": { under: m2, at: [x, z], beyond: m }: outhouses smaller than that are left out further from there, where every hut has been drawn.
		if (H.sheds && best.long * best.deep < H.sheds.under && Math.hypot(best.x - H.sheds.at[0], best.z - H.sheds.at[1]) > H.sheds.beyond) { sheds++; continue; }
		// Every post under it and a step round it must be free.
		const CLOSE = 0.5, TRIMS = [0, 1, 2, 3.2]; // m that a house may reach into the next one: in a town they stand wall to wall
		const { x, z, ux, uz } = best;
		let under, free, foot, head, why, long, deep;
		// Our lanes are wider than the narrowest real ones: a house that stands in one is built a little smaller.
		for (const trim of TRIMS) {
			[long, deep] = [best.long - trim, best.deep - trim];
			if (trim && Math.min(long, deep) < 3.4) break;
			under = []; free = true; foot = Infinity; head = -Infinity;
			for (let a = -long / 2 - 1; a <= long / 2 + 1 && free; a += 1) for (let b = -deep / 2 - 1; b <= deep / 2 + 1; b += 1) {
				const i = postAt(x + a * ux - b * uz, z + a * uz + b * ux), wall = Math.abs(a) < long / 2 - CLOSE && Math.abs(b) < deep / 2 - CLOSE;
				why = clearOf[i] < 0.8 ? 'road' : tarEdge[i] < (H.kerb ?? 3) ? 'tarmac' : shore[i] < 8 || sands && sands.dist[i] < sandHalf(i) + 5 || riverside && riverside.dist[i] < 1e9 && riverside.dist[i] < riverWide(i) / 2 + 2.5 ? 'water' : taken[i] && wall ? 'house' : null;
				if (why) { free = false; break; }
				if (wall) under.push(i);
				foot = Math.min(foot, height[i]); head = Math.max(head, height[i]);
			}
			if (free || why === 'water') break;
		}
		if (!free) left[why]++;
		if (free && head - foot > STEEP) left.steep++;
		if (!free || head - foot > STEEP) continue;
		for (const i of under) taken[i] = 1;
		// The front is the side nearest a road.
		let front = 0, least = Infinity;
		for (let s = 0; s < 4; s++) {
			const out = (s % 2 ? long : deep) / 2 + 3, nx = [-uz, ux, uz, -ux][s], nz = [ux, uz, -ux, -uz][s];
			const d = Math.min(streets.dist[postAt(x + nx * out, z + nz * out)], 60) - (s % 2 ? 0 : 2);
			if (d < least) { least = d; front = s; }
		}
		const nx = [-uz, ux, uz, -ux][front], nz = [ux, uz, -ux, -uz][front], face = front % 2 ? deep : long, back = front % 2 ? long : deep;
		const roll = noise(x * 1.7, z * 1.3, seed + 60) * 0.5 + 0.5, shop = least < (H.shops ?? 14) + 4.5 && face > 3.5 && back < 26;
		let tar = 99;
		for (let out = 1; out < 22; out += 2) tar = Math.min(tar, tarEdge[postAt(x + nx * (back / 2 + out), z + nz * (back / 2 + out))]);
		// "flats": { share of the bigger houses that are blocks of flats, tall: their most floors }.
		const flat = H.flats && face > 9 && back > 8 && face < 45 && hash(Math.round(x), Math.round(z), seed + 81) < H.flats.share;
		const floors = flat ? 3 + Math.floor(hash(Math.round(x), Math.round(z), seed + 82) * (H.flats.tall - 2)) : face > 9 && back > 7 && roll > (tar < 9 ? 0.45 : 0.86) ? (tar < 9 && filled(x, z) ? 2 + Math.floor(hash(Math.round(x), Math.round(z), seed + 80) ** 2 * ((filled(x, z).tall ?? 2) - 1)) : 2) : 1;
		// "stone": { at: [x, z], within: m, share: of the houses there with two floors or three }: an old town of tall houses in narrow lanes.
		const old = H.stone && Math.min(face, back) > 5 && Math.hypot(x - H.stone.at[0], z - H.stone.at[1]) < H.stone.within ? hash(Math.round(x), Math.round(z), seed + 83) / H.stone.share : 2;
		houses.push([r2(x), r2(z), Math.round(Math.atan2(nx, nz) * 1000) / 1000, r2(face), r2(back), old < 0.35 ? 3 : old < 1 ? 2 : floors, shop && (tar < 9 || roll > 0.6) ? 1 : 0]);
	}
	// The yard round a house is swept: bare earth, nothing grows against the wall.
	for (const [x, z, turn, long, deep] of houses) {
		const c = Math.cos(turn), s = Math.sin(turn), reach = Math.hypot(long, deep) / 2 + 5;
		for (let b = row(z - reach); b <= row(z + reach); b++) for (let a = col(x - reach); a <= col(x + reach); a++) {
			const wx = a - HX - x, wz = b - HZ - z, i = b * W + a;
			const d = Math.hypot(Math.max(Math.abs(wx * c - wz * s) - long / 2, 0), Math.max(Math.abs(wx * s + wz * c) - deep / 2, 0));
			if (d > 5) continue;
			yard[i] = Math.min(yard[i], d - 1.2);
			if (d < 3) cover[i * 4] = 0;
			if (clearOf[i] > 1 && d < 2 + 2.5 * noise(a / 5, b / 5, seed + 61)) setGround(i, DUST, soilB === HARD ? GRAVEL : soilB, 0.25 + 0.3 * noise(a / 7, b / 7, seed + 62));
		}
	}
	// "town" of the ground: [[x, z, r]], where so many people walk that only corners stay green.
	for (const [tx, tz, r] of place.ground.town || []) for (let b = row(tz - r); b <= row(tz + r); b++) for (let a = col(tx - r); a <= col(tx + r); a++) {
		const wx = a - HX, wz = b - HZ, i = b * W + a, trodden = 1 - smooth(0.7, 1, Math.hypot(wx - tx, wz - tz) / r);
		if (trodden <= 0 || shore[i] < 6 || slope[i] > 0.5 || beds.dist[i] < 14) continue;
		if (0.5 + 1.1 * fbm(wx / 22, wz / 22, seed + 90) > 0.86 * trodden) continue;
		yard[i] = Math.min(yard[i], -0.3);
		cover[i * 4] = 0;
		if (clearOf[i] > 1) setGround(i, HARD, noise(wx / 9, wz / 9, seed + 91) > 0.1 ? DUST : GRAVEL, 0.2 + 0.45 * Math.abs(noise(wx / 6, wz / 6, seed + 92)));
	}
	log(`${houses.length} houses, ${sheds} sheds left out, ${more.length} plots along the streets; left out for ${JSON.stringify(left)}`);
}
log(`trail ${main.length} m, ${shortcuts.length} shortcuts, deepest cut or fill ${deepest.toFixed(1)} m`);

// The sand lies over the lanes that follow the river, and nothing grows in it.
if (sands) for (const i of sands.touched) {
	const out = sands.dist[i] - sandHalf(i) + 1.5 * noise((i % W) / 5, ((i / W) | 0) / 5, seed + 52);
	yard[i] = Math.min(yard[i], out);
	if (out < 0) cover[i * 4] = 0;
	if (out < 1 && tarEdge[i] > 0.5) setGround(i, BED, DUST, smooth(-2, 1, out));
}

// --- files ---
for (let i = 0; i < W * D; i++) {
	height[i] = Math.round(height[i] / STEP) * STEP;
	const edge = d => Math.round(clamp((d + 4) * 32, 0, 255));
	if (clearOf[i] < 2.4) cover[i * 4] = 0;
	cover[i * 4 + 2] = edge(Math.min(dirtEdge[i], yard[i]));
	cover[i * 4 + 3] = edge(tarEdge[i]);
}
fs.mkdirSync(OUT, { recursive: true });
const pictures = [];
const write = (name, width, height, pixels, channels = 4) => pictures.push([require.resolve('./png.js'), { file: path.join(OUT, name), width, height, pixels: shared(new Uint8Array(pixels.buffer, pixels.byteOffset, pixels.length)), channels }]);
// The four bytes of a 32 bit float as four colours: Godot then has the grid without a loop, and
// between 512 and 1024 (or 1024 and 2048) m a float packs as small as a whole number would.
const floats = values => Buffer.from(values.buffer, values.byteOffset, values.length * 4);
// Every so many posts: the ground away from the lines needs no more.
const thinned = (grid4, n) => {
	const w = W / n, h = D / n, out = Buffer.alloc(w * h * 4);
	for (let z = 0; z < h; z++) for (let x = 0; x < w; x++) for (let k = 0; k < 4; k++) out[(z * w + x) * 4 + k] = grid4[(z * n * W + x * n) * 4 + k];
	return out;
};
const COVER = 4;
write('base.bin', W / 2, D / 2, floats(base));
write('ground.bin', W / 2, D / 2, thinned(word, 2));

// Whole blocks at 1 m wherever something was cut or built.
const BLOCK = 32, ACROSS = 32, blocks = [];
for (let z = 0; z < D / BLOCK; z++) for (let x = 0; x < W / BLOCK; x++) {
	let changed = false;
	for (let i = 0; i < BLOCK * BLOCK && !changed; i++) { const p = (z * BLOCK + ((i / BLOCK) | 0)) * W + x * BLOCK + i % BLOCK; changed = Math.abs(height[p] - plain[p]) > 0.03 || Math.min(dirtEdge[p], tarEdge[p]) < 0.5; }
	if (changed) blocks.push(z * (W / BLOCK) + x);
}
const sheetRows = Math.max(1, Math.ceil(blocks.length / ACROSS)), sw = ACROSS * BLOCK, sh = sheetRows * BLOCK;
const fine = new Float32Array(sw * sh).fill(Math.floor(lowest)), fineWord = Buffer.alloc(sw * sh * 4), fineCover = Buffer.alloc(sw * sh * 4);
blocks.forEach((b, n) => {
	const bx = b % (W / BLOCK), bz = (b / (W / BLOCK)) | 0, ox = n % ACROSS * BLOCK, oz = ((n / ACROSS) | 0) * BLOCK;
	for (let z = 0; z < BLOCK; z++) for (let x = 0; x < BLOCK; x++) {
		const from = (bz * BLOCK + z) * W + bx * BLOCK + x, to = (oz + z) * sw + ox + x;
		fine[to] = height[from];
		for (let k = 0; k < 4; k++) { fineWord[to * 4 + k] = word[from * 4 + k]; fineCover[to * 4 + k] = cover[from * 4 + k]; }
	}
});
write('fine_height.bin', sw, sh, floats(fine));
write('fine_ground.bin', sw, sh, fineWord);
write('fine_cover.bin', sw, sh, fineCover);
write('cover.bin', W / COVER, D / COVER, thinned(cover, COVER));

// Broad changes of tone, multiplied over the textures. They have their colour already, so this stays
// close to white; a place with other ground needs another texture, not a stronger tint.
const TINT = 16, tw = W / TINT, th = D / TINT, tint = Buffer.alloc(tw * th * 4, 128), TINT_LOW = 0.8;
for (let z = 0; z < th; z++) for (let x = 0; x < tw; x++) {
	const wx = (x + 0.5) * TINT - HX, wz = (z + 0.5) * TINT - HZ, warm = fbm(wx / 300, wz / 300, seed + 50, 4), pale = fbm(wx / 110, wz / 110, seed + 51);
	const shade = 1 - 0.1 * smooth(0.1, 0.45, fbm(wx / 95, wz / 95, seed + 52)) + 0.1 * fbm(wx / 45, wz / 45, seed + 53);
	const dark = lava ? smooth(0.3, 0.75, lava(wx, wz)) : 0; // fresh lava is nearly black, the texture of the rock is not
	look.tint.forEach((c, k) => tint[(z * tw + x) * 4 + k] = Math.round(clamp((c + [0.08, 0.01, -0.08][k] * warm + 0.07 * pale) * shade, TINT_LOW, 1) * (1 - dark * [0.7, 0.62, 0.52][k]) * 255));
}
// Watered land is greener than what lies round it, also where its crops are too far away to be drawn.
const fieldsIn = new Map();
for (const [x0, z0, x1] of [...farmland, ...tealand]) for (let x = x0; x < x1; x += 4) { const n = Math.floor((z0 + HZ) / TINT) * tw + Math.floor((x + HX) / TINT); fieldsIn.set(n, (fieldsIn.get(n) || 0) + 32 / (TINT * TINT)); }
for (const [n, share] of fieldsIn) [0.7, 0.93, 0.78].forEach((c, k) => tint[n * 4 + k] = Math.round(Math.max(Math.min(tint[n * 4 + k], TINT_LOW * 255), tint[n * 4 + k] * lerp(1, c, Math.min(1, share)))));
// A swamp is the greenest there is: where the fourth channel is full, the ground's shader shows its reeds from far off.
for (const [x0, z0, x1] of marsh) for (let x = x0; x < x1; x += 4) { const n = Math.floor((z0 + HZ) / TINT) * tw + Math.floor((x + HX) / TINT); [TINT_LOW, 1, TINT_LOW, 1].forEach((c, k) => tint[n * 4 + k] = Math.ceil(c * 255)); }
write('tint.bin', tw, th, tint);

const fw = Math.floor(2 * (HX + FAR.reach) / FAR.step) + 1, fd = Math.floor(2 * (HZ + FAR.reach) / FAR.step) + 1;
const far = new Float32Array(fw * fd);
for (let z = 0; z < fd; z++) for (let x = 0; x < fw; x++) far[z * fw + x] = Math.round(geo.elevation(x * FAR.step - HX - FAR.reach, z * FAR.step - HZ - FAR.reach) * 4) / 4;
// The far country is drawn coarsely: under a lake it is kept well below the water, on its shore a little above.
for (const pond of ponds.filter(p => p.lake)) for (let z = 0; z < fd; z++) for (let x = 0; x < fw; x++) {
	const i = z * fw + x;
	if (Math.abs(far[i] - pond.level) < 12) far[i] = wetAt(pond, x * FAR.step - HX - FAR.reach, z * FAR.step - HZ - FAR.reach) ? pond.level - 6 : Math.max(far[i], pond.level + 0.75);
}
write('far.bin', fw, fd, floats(far));
// The sea knows how far each spot is from its shore.
const SEA = { half: Math.max(HX, HZ) + 4000, n: 512 };
if (BEACH) {
	const sea = ponds.filter(p => p.lake), lines = sea.flatMap(p => [p.points, ...(p.islands || [])]), grid = new Float32Array(SEA.n * SEA.n);
	const NO_FURTHER = 1500, least = new Float64Array(SEA.n * SEA.n).fill(NO_FURTHER * NO_FURTHER), at = n => (n + 0.5) / SEA.n * 2 * SEA.half - SEA.half;
	const first = v => Math.max(0, Math.floor((v - NO_FURTHER + SEA.half) / (2 * SEA.half) * SEA.n) - 1), last = v => Math.min(SEA.n - 1, Math.ceil((v + NO_FURTHER + SEA.half) / (2 * SEA.half) * SEA.n) + 1);
	// Each piece of the shore only tells the spots that it can matter to.
	for (const line of lines) for (let i = 0, k = line.length - 1; i < line.length; k = i++) {
		const a = line[k], b = line[i], vx = b.x - a.x, vz = b.z - a.z, l = vx * vx + vz * vz, x0 = first(Math.min(a.x, b.x)), x1 = last(Math.max(a.x, b.x)), z1 = last(Math.max(a.z, b.z));
		for (let z = first(Math.min(a.z, b.z)); z <= z1; z++) for (let x = x0; x <= x1; x++) {
			const px = at(x), pz = at(z), t = l ? clamp(((px - a.x) * vx + (pz - a.z) * vz) / l, 0, 1) : 0, n = z * SEA.n + x;
			least[n] = Math.min(least[n], (a.x + t * vx - px) ** 2 + (a.z + t * vz - pz) ** 2);
		}
	}
	for (let z = 0; z < SEA.n; z++) for (let x = 0; x < SEA.n; x++) {
		const n = z * SEA.n + x;
		grid[n] = Math.round(Math.sqrt(least[n]) * 4) / 4 * (sea.some(p => wetAt(p, at(x), at(z))) ? 1 : -1);
	}
	write('sea.bin', SEA.n, SEA.n, floats(grid));
	log('the sea');
}

const path3 = t => t.map(p => [r2(p.x), r2(sample(height, p.x, p.z)), r2(p.z), r2(p.w)]);
const lengthTo = (points, n) => { let s = 0; for (let i = 1; i <= n; i++) s += Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1], points[i][2] - points[i - 1][2]); return Math.round(s * 10) / 10; };
const trail = path3(main), length = lengthTo(trail, trail.length - 1), zones = { start: 10 };
for (const [name, share] of Object.entries(T.zones)) zones[name] = Math.round(length * share);
zones.finish = Math.round(length - 30);
const whole = [];
for (const r of roads) if (r.spec.kind) {
	// A road that leaves the place and comes back is two roads here.
	let part = [];
	const runs = mark => {
		const found = [];
		r.points.forEach((p, i) => { if (!p[mark] || !inside(p.x, p.z)) return; if (!i || !r.points[i - 1][mark]) found.push([]); found[found.length - 1].push([r2(p.x), r2(p.y), r2(p.z)]); });
		return found.filter(run => run.length > 1);
	};
	const decks = runs('deck'), walls = runs('steep');
	for (const p of [...r.points, null]) {
		if (p && inside(p.x, p.z)) part.push([r2(p.x), r2(p.z)]);
		else { if (part.length > 1) whole.push({ kind: r.spec.kind, ...(r.one && r.spec === ROADS.trunk ? { one: true } : {}), ...(SPANS.length && decks.length ? { decks } : {}), ...(DUAL && r.spec === ROADS.trunk ? { lanes: DUAL.lanes, gap: DUAL.gap, ...(decks.length ? { decks, walls } : {}), ...(place.strip.footbridges ? { footbridges: place.strip.footbridges.map(z => r.points.reduce((a, b) => Math.abs(a.z - z) < Math.abs(b.z - z) ? a : b)).map(p => [r2(p.x), r2(p.z)]) } : {}) } : {}), points: part }); part = []; }
	}
}
// Small roads that traffic leaves alone: loops that nobody gets out of. Told by a place on each.
for (const [x, z] of place.tracks || []) {
	const away = r => Math.min(...r.points.map(p => Math.hypot(p[0] - x, p[1] - z)));
	const near = whole.filter(r => r.kind === 'tertiary' || r.kind === 'unclassified').reduce((a, b) => away(a) < away(b) ? a : b);
	if (away(near) < 6) near.kind = 'track';
}
// "traffic": 0 says that nobody else drives here, so that every lane is a track.
if (place.traffic === 0) for (const r of whole) if (r.kind === 'unclassified' || r.kind === 'service') r.kind = 'track';
if (place.traffic) {
	const { settle, clearEnds, gather, between } = require('./lonely.js');
	log(`${gather(whole)} ends of roads drawn together, ${between(whole)} put between two carriageways, ${clearEnds(whole, Math.min(HX, HZ))} side roads end short of a highway at the edge, ${settle(whole)} without a join are tracks`);
	// "tracks": first points of roads that traffic finds no way through, in a knot of junctions.
	for (const [x, z] of place.tracks || []) for (const r of whole) if ((r.kind !== 'trunk' || r.one && r.points.length < 12) && Math.hypot(r.points[0][0] - x, r.points[0][1] - z) < 3) r.kind = 'track';
}
log(`${require('./lonely.js').oneWays(whole, HX, HZ)} carriageways that lead nowhere go both ways`);
if (place.gravel) for (const r of whole) if (r.kind === 'trunk') r.kind = 'unclassified'; // what the traffic calls it
const middle = w => [0, 1].map(k => Math.round(w.points.reduce((s, p) => s + p[k], 0) / w.points.length));
fs.writeFileSync(path.join(OUT, 'map.json'), JSON.stringify({
	size, offset: geo.centre, surfaces: SAND ? [...SURFACES, 'loose_dirt'] : SURFACES,
	block: BLOCK, across: ACROSS, blocks, far: { ...FAR, columns: fw, rows: fd },
	zones, trail, shortcuts: shortcuts.map((t, n) => ({ from: cuts[n][0], to: cuts[n][1], points: path3(t) })),
	jumps: extras.jumps.map(j => ({ s: lengthTo(trail, j.s), height: j.height })), dips: extras.dips.map(s => lengthTo(trail, s)),
	...(ponds.length ? { ponds: ponds.map(p => ({ level: p.level, ...(p.lake ? { lake: true } : {}), points: p.points.map(q => [r2(q.x), r2(q.z)]) })) } : {}),
	...(rail.length ? { rail: rail.map(({ points, bridges, old }) => ({ ...(old ? { old } : {}), points: points.map(p => p.map(r2)), bridges })) } : {}),
	roads: whole, buildings: houses.length ? [] : geo.ways.filter(w => w.building).map(middle).filter(p => inside(p[0], p[1])),
	...(BEACH ? { sea: 2 * SEA.half } : {}),
	...(tidal.length ? { mangroves: tidal } : {}),
	...(farmland.length ? { farmland } : {}),
	...(tealand.length ? { tealand } : {}),
	...(marsh.length ? { marsh } : {}),
	...(houses.length ? { houses } : {}),
}) + '\n');
if (!rivers.length) fs.rmSync(path.join(OUT, 'rivers.json'), { force: true }); // one from when it still had water
else fs.writeFileSync(path.join(OUT, 'rivers.json'), JSON.stringify({
	falls: falls.length ? falls.map(f => ({ at: f.at.map(r2), way: f.way.map(v => Math.round(v * 1000) / 1000), top: r2(f.top), foot: r2(f.foot), wide: f.wide })) : undefined,
	rivers: rivers.map(r => ({ wide: r.wide, points: r.points.map(p => [r2(p.x), r2(p.y), r2(p.z), ...(p.wide ? [Math.round(p.wide * 10) / 10] : [])]) })),
	// sides: where no other road lies beside it.
	bridges: spans.map(({ at, way, half, long, wide, water }) => ({ at: at.map(r2), way: way.map(r2), half, long, wide, water: r2(water),
		sides: [-1, 1].filter(s => [-0.4, 0, 0.4].every(k => tarEdge[postAt(at[0] - way[1] * s * (half + 2.2) + way[0] * long * k, at[2] + way[0] * s * (half + 2.2) + way[1] * long * k)] > 0.8)) })),
}) + '\n');
run(pictures);
let total = 0;
for (const name of fs.readdirSync(OUT).filter(n => /^(map\.json|rivers\.json|.*\.bin)$/.test(n))) {
	const { size: bytes } = fs.statSync(path.join(OUT, name));
	total += bytes;
	log(`${name} ${(bytes / 1e6).toFixed(2)} MB`);
}
let steepest = 0;
for (let i = 5; i < trail.length; i++) steepest = Math.max(steepest, Math.abs(trail[i][1] - trail[i - 5][1]) / Math.max(1, Math.hypot(trail[i][0] - trail[i - 5][0], trail[i][2] - trail[i - 5][2])));
log(`total ${(total / 1e6).toFixed(2)} MB; trail ${length.toFixed(0)} m from ${trail[0][1]} to ${trail[trail.length - 1][1]} m, steepest 5 m ${(steepest * 100).toFixed(0)}%, ${extras.jumps.length} jumps`);

if (picture) {
	const S = 4, w = W / S, d = D / S, img = Buffer.alloc(w * d * 3), tone = { [TARMAC]: [95, 98, 104], [ROCK]: [150, 104, 78], [LEDGE]: [168, 126, 94], [GRAVEL]: [160, 142, 116], [GRASS]: [176, 160, 96] };
	for (let z = 0; z < d; z++) for (let x = 0; x < w; x++) {
		const i = z * S * W + x * S, e = height[i + (x < w - 1 ? S : 0)] - height[i], s = height[i + (z < d - 1 ? S * W : 0)] - height[i];
		const light = clamp(0.95 - e * 0.09 - s * 0.09, 0.3, 1.35), c = tone[word[i * 4 + 3] >> 3] || [186, 154, 112];
		for (let k = 0; k < 3; k++) img[(z * w + x) * 3 + k] = clamp(c[k] * light, 0, 255);
	}
	const dots = (points, c) => { for (const p of points) for (let a = 0; a < 2; a++) for (let b = 0; b < 2; b++) { const x = Math.round((p.x + HX) / S) + a, z = Math.round((p.z + HZ) / S) + b; if (x >= 0 && z >= 0 && x < w && z < d) c.forEach((v, k) => img[(z * w + x) * 3 + k] = v); } };
	for (const r of roads) dots(r.points, r.spec.tar ? [70, 74, 82] : [235, 225, 205]);
	for (const s of shortcuts) dots(s, [255, 150, 40]);
	for (const [x, z] of houses) dots([{ x, z }], [120, 50, 60]);
	for (const p of ponds) dots(p.points, [60, 120, 230]);
	for (const { points, bridges } of rail) points.forEach((p, i) => dots([{ x: p[0], z: p[2] }], bridges.some(([a, b]) => i >= a && i <= b) ? [230, 60, 200] : [90, 20, 110]));
	dots(main, [255, 240, 90]);
	fs.mkdirSync(path.dirname(picture), { recursive: true });
	fs.writeFileSync(picture, png.encode(w, d, img, 3));
}
