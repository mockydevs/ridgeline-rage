// Lake Bogoria from heights alone: the shore is the edge of the flat water in the survey, and the track along its west
// side is the easiest way a few metres above it. No map data is used. Writes bogoria.json in the form that bake.js reads.
//   node world/region/source/soda_lake.js <folder with the source data>
'use strict';
const fs = require('fs'), path = require('path');
const DIR = process.argv[2], tile = fs.readFileSync(path.join(DIR, 'N00E036.hgt'));
const N = 3601, LEVEL = 990, NORTH = 0.375, WEST = 36.03, ROWS = 720, COLUMNS = 440; // a square of the survey is 1/3600 of a degree, 31 m
const top = Math.round((1 - NORTH) * 3600), left = Math.round((WEST - 36) * 3600);
const high = (x, z) => tile.readInt16BE(((top + z) * N + left + x) * 2);
const lat = z => +(NORTH - z / 3600).toFixed(6), lon = x => +(WEST + x / 3600).toFixed(6);
const at = (x, z) => z * COLUMNS + x;

// --- the water: all that is joined to the middle of the lake ---
const wet = new Uint8Array(COLUMNS * ROWS), open = [[Math.round((36.11 - WEST) * 3600), Math.round((NORTH - 0.25) * 3600)]];
while (open.length) {
	const [x, z] = open.pop();
	if (x < 1 || z < 1 || x >= COLUMNS - 1 || z >= ROWS - 1 || wet[at(x, z)] || high(x, z) > LEVEL + 1) continue;
	wet[at(x, z)] = 1;
	open.push([x + 1, z], [x - 1, z], [x, z + 1], [x, z - 1]);
}
// --- its rim: the sides of wet squares that have land beyond them, strung together, then rounded ---
const isWet = (x, z) => wet[at(x, z)], next = new Map(), key = (x, z) => z * (COLUMNS + 1) + x;
const side = (ax, az, bx, bz) => next.set(key(ax, az), [...(next.get(key(ax, az)) || []), [bx, bz]]);
for (let z = 1; z < ROWS - 1; z++) for (let x = 1; x < COLUMNS - 1; x++) if (isWet(x, z)) {
	if (!isWet(x, z - 1)) side(x, z, x + 1, z);
	if (!isWet(x + 1, z)) side(x + 1, z, x + 1, z + 1);
	if (!isWet(x, z + 1)) side(x + 1, z + 1, x, z + 1);
	if (!isWet(x - 1, z)) side(x, z + 1, x, z);
}
let rim = [];
for (const start of [...next.keys()]) { // the longest ring is the shore, the others go round islands
	const ring = [];
	for (let k = start; next.get(k) && next.get(k).length;) { const p = next.get(k).pop(); ring.push([p[0] - 0.5, p[1] - 0.5]); k = key(...p); }
	if (ring.length > rim.length) rim = ring;
}
for (let n = 0; n < 3; n++) rim = rim.map((p, i) => { const a = rim[(i + rim.length - 1) % rim.length], b = rim[(i + 1) % rim.length]; return [(a[0] + 2 * p[0] + b[0]) / 4, (a[1] + 2 * p[1] + b[1]) / 4]; });
rim = rim.filter((_, i) => i % 2 === 0);

// --- how far each square is from the water, then the easiest way along the west shore ---
const far = new Float32Array(wet.length).fill(99);
for (let z = 0; z < ROWS; z++) for (let x = 0; x < COLUMNS; x++) if (wet[at(x, z)]) for (let j = -8; j <= 8; j++) for (let i = -8; i <= 8; i++) {
	const k = at(x + i, z + j); if (x + i >= 0 && x + i < COLUMNS && z + j >= 0 && z + j < ROWS) far[k] = Math.min(far[k], Math.hypot(i, j));
}
function easiest(from, to) {
	const cost = new Float64Array(wet.length).fill(Infinity), came = new Int32Array(wet.length).fill(-1), shelves = [[[0, at(...from)]]]; // those of equal cost, to a quarter of a square, together
	cost[at(...from)] = 0;
	for (let n = 0; n < shelves.length; n++) while (shelves[n] && shelves[n].length) {
		const [c, i] = shelves[n].pop(), x = i % COLUMNS, z = (i / COLUMNS) | 0;
		if (c > cost[i]) continue;
		for (let dz = -1; dz <= 1; dz++) for (let dx = -1; dx <= 1; dx++) {
			const nx = x + dx, nz = z + dz; if (!dx && !dz || nx < 1 || nz < 1 || nx >= COLUMNS - 1 || nz >= ROWS - 1) continue;
			const j = at(nx, nz); if (far[j] < 2) continue;
			const run = Math.hypot(dx, dz), steep = Math.abs(high(nx, nz) - high(x, z)) / (run * 31), c2 = c + run * (1 + steep * 14 + Math.abs(far[j] - 3) * 0.12);
			if (c2 < cost[j]) { cost[j] = c2; came[j] = i; (shelves[c2 * 4 | 0] ??= []).push([c2, j]); }
		}
	}
	const line = []; for (let i = at(...to); i >= 0; i = came[i]) line.unshift([i % COLUMNS, (i / COLUMNS) | 0]);
	return line;
}
const spot = (la, lo) => [Math.round((lo - WEST) * 3600), Math.round((NORTH - la) * 3600)];
let track = easiest(spot(0.362, 36.07), spot(0.182, 36.108));
for (let n = 0; n < 4; n++) track = track.map((p, i) => i && i < track.length - 1 ? [(track[i - 1][0] + 2 * p[0] + track[i + 1][0]) / 4, (track[i - 1][1] + 2 * p[1] + track[i + 1][1]) / 4] : p);

const line = points => points.map(p => ({ lat: lat(p[1]), lon: lon(p[0]) }));
const elements = [
	{ type: 'relation', id: 1, tags: { natural: 'water', water: 'lake' }, members: [{ role: 'outer', geometry: line([...rim, rim[0]]) }] },
	{ type: 'way', id: 2, tags: { highway: 'unclassified', surface: 'unpaved' }, geometry: line(track) },
];
fs.writeFileSync(path.join(DIR, 'bogoria.json'), JSON.stringify({ elements }));
console.log(`shore of ${rim.length} points, ${wet.reduce((s, v) => s + v, 0) * 0.00096 | 0} km2 of water; track of ${track.length} points, ${Math.min(...track.map(p => high(Math.round(p[0]), Math.round(p[1]))))} to ${Math.max(...track.map(p => high(Math.round(p[0]), Math.round(p[1]))))} m`);
