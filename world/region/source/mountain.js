'use strict';
// The true shape of a great mountain on the horizon, from the heights of the Shuttle Radar Topography Mission.
//   node world/region/source/mountain.js <folder with the heights>
// Writes world/region/kilimanjaro.bin: rows from north to south of metres above the sea, two bytes each, gzipped.
const fs = require('fs'), path = require('path'), zlib = require('zlib');
const SUMMIT = [-3.0674, 37.3556], REACH = 34000, CELL = 100; // m: as in far_mountain.gd
const N = 2 * REACH / CELL + 1, LAT = 110574, LON = 111320 * Math.cos(SUMMIT[0] * Math.PI / 180);
const tiles = {};
function spot(row, col) { // in seconds of arc south of the equator and east of 37 degrees
	const south = Math.min(Math.floor(row / 3600), 3), name = `S0${south + 1}E037`;
	tiles[name] ??= fs.readFileSync(path.join(process.argv[2], name + '.hgt'));
	return tiles[name].readInt16BE(((row - south * 3600) * 3601 + col) * 2);
}
function height(x, z) {
	const row = (-SUMMIT[0] + z / LAT) * 3600, col = (SUMMIT[1] - 37 + x / LON) * 3600, r = Math.floor(row), c = Math.floor(col), v = row - r, u = col - c;
	return (spot(r, c) * (1 - u) + spot(r, c + 1) * u) * (1 - v) + (spot(r + 1, c) * (1 - u) + spot(r + 1, c + 1) * u) * v;
}
const out = Buffer.alloc(N * N * 2);
let top = [0];
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
	const x = i * CELL - REACH, z = j * CELL - REACH;
	// The highest of a few points in the cell for half of it, so that edges stay sharp from far away.
	let sum = 0, most = 0;
	for (const a of [-30, 0, 30]) for (const b of [-30, 0, 30]) { const h = height(Math.max(-REACH, Math.min(REACH, x + a)), z + b); sum += h; most = Math.max(most, h); }
	const h = Math.round((sum / 9 + most) / 2);
	if (h > top[0]) top = [h, x, z];
	out.writeInt16LE(h, (j * N + i) * 2);
}
const file = path.join(__dirname, '..', 'kilimanjaro.bin'), packed = zlib.gzipSync(out, { level: 9 });
fs.writeFileSync(file, packed);
console.log(`${N} x ${N}, highest ${top}, ${(packed.length / 1024).toFixed(0)} KB`);
