// Tracks for a place without map data, from its heights alone: the easiest way between the points that place.json names
// under "drawn": {tracks}, each a list of [x, z], or {road: its kind, line: the list} for more than a track. Writes the file that the place reads as its "osm".
// "woods" under it: {above, hollow, most}: clumps of forest in the hollows of the high ground, craters for the most part.
// "streams" under it: {least: km2 that a river drains, short: m, wide: m more for every km2, widest, feeds}: where the water runs together.
// "tarns" under it: {most}: small lakes in the hollows that have no way out.
//   node world/region/source/own_track.js <place> <folder with the source data>
'use strict';
const fs = require('fs'), path = require('path');
const { toCountry, toLatLon } = require('./country.js');
const [, , id, DIR] = process.argv;
const place = JSON.parse(fs.readFileSync(path.join(__dirname, '..', '..', 'places', id, 'place.json')));
const geo = require('./geo.js').open(DIR, place, true);
const CELL = 25, OVER = 600; // m; the tracks go on a little beyond the place
const HX = place.regions[0] * 512 + OVER, HZ = place.regions[1] * 512 + OVER, W = Math.ceil(2 * HX / CELL), D = Math.ceil(2 * HZ / CELL);
const high = new Float32Array(W * D);
for (let z = 0; z < D; z++) for (let x = 0; x < W; x++) high[z * W + x] = geo.elevation(x * CELL - HX, z * CELL - HZ);
const used = new Uint8Array(W * D); // where a track runs already, the next one gladly follows it

function easiest(from, to) {
	const at = p => Math.round((p[1] + HZ) / CELL) * W + Math.round((p[0] + HX) / CELL);
	const cost = new Float64Array(W * D).fill(Infinity), came = new Int32Array(W * D).fill(-1), shelves = [[[0, at(from)]]];
	cost[at(from)] = 0;
	for (let n = 0; n < shelves.length; n++) while (shelves[n] && shelves[n].length) {
		const [c, i] = shelves[n].pop(), x = i % W, z = (i / W) | 0;
		if (c > cost[i]) continue;
		for (const [dx, dz] of [[1, 0], [0, 1], [-1, 0], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1], [2, 1], [1, 2], [-2, 1], [-1, 2], [2, -1], [1, -2], [-2, -1], [-1, -2]]) {
			const nx = x + dx, nz = z + dz; if (nx < 0 || nz < 0 || nx >= W || nz >= D) continue;
			const j = nz * W + nx, run = Math.hypot(dx, dz), steep = Math.abs(high[j] - high[i]) / (run * CELL);
			// Lying across a steep slope is dear as well: it has to be dug in.
			const lean = Math.hypot(high[j + 1] - high[j - 1] || 0, high[j + W] - high[j - W] || 0) / (2 * CELL);
			if (place.lake && high[j] < place.lake.bed) continue; // not through the sea
			const c2 = c + run * (1 + 12 * steep + 400 * Math.max(steep - 0.1, 0) ** 2 * 10 + 3 * lean) * (used[j] ? 0.4 : 1);
			if (c2 < cost[j]) { cost[j] = c2; came[j] = i; (shelves[c2 * 4 | 0] ??= []).push([c2, j]); }
		}
	}
	const line = [];
	for (let i = at(to); i >= 0; i = came[i]) line.unshift([(i % W) * CELL - HX, ((i / W) | 0) * CELL - HZ]);
	return line;
}

const [cx, cz] = toCountry(...place.centre).map(Math.round), elements = [], drawn = [], far = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
for (const one of place.drawn.tracks || []) {
	const route = one.line || one, road = one.road || 'unclassified';
	let line = [];
	for (let i = 1; i < route.length; i++) line.push(...easiest(route[i - 1], route[i]).slice(line.length ? 1 : 0));
	if (line.length < 4) { console.log('no way for a track'); continue; }
	for (const p of line) used[Math.round((p[1] + HZ) / CELL) * W + Math.round((p[0] + HX) / CELL)] = 1;
	for (let n = 0; n < 5; n++) line = line.map((p, i) => i && i < line.length - 1 ? [(line[i - 1][0] + 2 * p[0] + line[i + 1][0]) / 4, (line[i - 1][1] + 2 * p[1] + line[i + 1][1]) / 4] : p);
	for (const end of [0, line.length - 1]) { // smoothed, the road it meets has moved off the squares: meet it where it is now
		const nearest = drawn.flat().reduce((a, b) => far(b, line[end]) < far(a, line[end]) ? b : a, [Infinity, 0]);
		if (far(nearest, line[end]) < CELL) line[end] = [...nearest];
	}
	drawn.push(line);
	elements.push({ type: 'way', id: elements.length + 1, tags: { highway: road, surface: one.road && road !== 'unclassified' ? 'asphalt' : 'unpaved' }, geometry: line.map(p => { const [lat, lon] = toLatLon(cx + p[0], cz + p[1]); return { lat: +lat.toFixed(6), lon: +lon.toFixed(6) }; }) });
	const ups = line.map(p => geo.elevation(p[0], p[1]) + place.zero);
	console.log(`track of ${line.length} points, ${Math.min(...ups) | 0} to ${Math.max(...ups) | 0} m`);
}
const woods = place.drawn.woods;
if (woods) {
	// How far each spot lies below the land 150 m round it.
	const spots = [], R = 150 / CELL;
	for (let z = R + 1; z < D - R - 1; z += 2) for (let x = R + 1; x < W - R - 1; x += 2) {
		const here = high[z * W + x]; if (here + place.zero < woods.above) continue;
		let round = 0; for (let n = 0; n < 12; n++) round += high[Math.round(z + R * Math.sin(n * Math.PI / 6)) * W + Math.round(x + R * Math.cos(n * Math.PI / 6))] / 12;
		if (round - here > woods.hollow) spots.push([round - here, x * CELL - HX, z * CELL - HZ]);
	}
	const taken = [];
	for (const [deep, x, z] of spots.sort((a, b) => b[0] - a[0])) {
		if (taken.length >= woods.most) break;
		if (taken.some(t => Math.hypot(t[0] - x, t[1] - z) < 190)) continue;
		taken.push([x, z]);
		const wide = 70 + Math.min(deep, 40) * 2.4, ring = [];
		for (let n = 0; n < 28; n++) { const a = n * Math.PI / 14, r = wide * (1 + 0.22 * Math.sin(a * 2 + x) + 0.16 * Math.sin(a * 5 + z) + 0.1 * Math.sin(a * 9 + x + z)); ring.push([x + Math.cos(a) * r, z + Math.sin(a) * r]); }
		elements.push({ type: 'way', id: elements.length + 1, tags: { natural: 'wood' }, geometry: [...ring, ring[0]].map(p => { const [lat, lon] = toLatLon(cx + p[0], cz + p[1]); return { lat: +lat.toFixed(6), lon: +lon.toFixed(6) }; }) });
	}
	console.log(`${taken.length} woods in ${spots.length} hollow spots`);
}
// "pools" under it: [[x, z, long, wide, turn]], water on a plain too flat to hold any by its heights; "groves": [[x, z, wide]], trees.
const blob = (x, z, long, wide, turn) => {
	const ring = [], c = Math.cos(turn), s = Math.sin(turn), n = Math.max(36, Math.round(long / 25));
	for (let k = 0; k < n; k++) {
		const a = k / n * 2 * Math.PI, r = 1 + 0.16 * Math.sin(a * 3 + x) + 0.11 * Math.sin(a * 7 + z) + 0.06 * Math.sin(a * 13 + x + z), p = Math.cos(a) * r * long / 2, q = Math.sin(a) * r * wide / 2;
		ring.push([x + p * c - q * s, z + p * s + q * c]);
	}
	return [...ring, ring[0]].map(p => { const [lat, lon] = toLatLon(cx + p[0], cz + p[1]); return { lat: +lat.toFixed(6), lon: +lon.toFixed(6) }; });
};
for (const [x, z, long, wide, turn] of place.drawn.pools || []) elements.push({ type: 'way', id: elements.length + 1, tags: { natural: 'water' }, geometry: blob(x, z, long, wide, turn) });
for (const [x, z, wide] of place.drawn.groves || []) elements.push({ type: 'way', id: elements.length + 1, tags: { natural: 'wood' }, geometry: blob(x, z, wide, wide * 0.8, x) });
const tarns = place.drawn.tarns, streams = place.drawn.streams;
if (tarns || streams) {
	// Where a river comes in, none goes out. The land filled until all water could run off: what is then deeper than before is a hollow without a way out.
	const down = new Int32Array(W * D).fill(-1), order = [], full = new Float32Array(W * D).fill(Infinity), shelves = [], low = high.reduce((a, b) => Math.min(a, b)), put = (i, h) => { full[i] = h; (shelves[((h - low) * 2) | 0] ??= []).push(i); };
	for (let i = 0; i < W * D; i++) { const x = i % W, z = (i / W) | 0; if ((!x || !z || x === W - 1 || z === D - 1) && !((streams || {}).feeds || []).some(f => Math.hypot(x * CELL - HX - f[0], z * CELL - HZ - f[1]) < 2500)) put(i, high[i]); }
	for (let n = 0; n < shelves.length; n++) while (shelves[n] && shelves[n].length) {
		const i = shelves[n].pop(), x = i % W, z = (i / W) | 0;
		order.push(i);
		for (const [dx, dz] of [[1, 0], [0, 1], [-1, 0], [0, -1], [1, 1], [1, -1], [-1, 1], [-1, -1]]) { const nx = x + dx, nz = z + dz, j = nz * W + nx; if (nx >= 0 && nz >= 0 && nx < W && nz < D && full[j] === Infinity) { put(j, Math.max(high[j], full[i])); down[j] = i; } }
	}
	if (streams) {
		// What runs off every spot goes to the spot it was filled from. Where enough has come together there is a river.
		const flow = new Float32Array(W * D).fill(CELL * CELL / 1e6), fed = new Uint8Array(W * D), gone = new Uint8Array(W * D);
		// "feeds": [[x, z, km2]]: rivers that come in from beyond, at the lowest spot round about.
		for (const [x, z, km2] of streams.feeds || []) {
			let best = -1;
			for (let a = -40; a <= 40; a++) for (let b = 0; b <= 1; b++) { const j = (Math.round((z + HZ) / CELL) + a) * W + Math.round((x + HX) / CELL) + b; if (down[j] >= 0 && (best < 0 || high[j] < high[best])) best = j; }
			flow[best] += km2;
		}
		for (let n = order.length - 1; n >= 0; n--) if (down[order[n]] >= 0) flow[down[order[n]]] += flow[order[n]];
		for (let i = 0; i < W * D; i++) if (flow[i] >= streams.least && down[i] >= 0) fed[down[i]] = 1;
		const heads = order.filter(i => flow[i] >= streams.least && !fed[i]), long = i => { let n = 0; for (; i >= 0; i = down[i]) n++; return n; };
		for (const head of heads.map(i => [long(i), i]).sort((a, b) => b[0] - a[0])) {
			let line = [], i = head[1], wide = 0;
			for (; i >= 0; i = down[i]) { line.push([(i % W) * CELL - HX, ((i / W) | 0) * CELL - HZ]); wide = Math.max(wide, flow[i]); if (gone[i]) break; gone[i] = 1; }
			if (line.length * CELL < (streams.short ?? 500)) continue;
			for (let n = 0; n < 4; n++) line = line.map((p, k) => k && k < line.length - 1 ? [(line[k - 1][0] + 2 * p[0] + line[k + 1][0]) / 4, (line[k - 1][1] + 2 * p[1] + line[k + 1][1]) / 4] : p);
			elements.push({ type: 'way', id: elements.length + 1, tags: { waterway: 'river', width: String(Math.min(5 + wide * (streams.wide ?? 0.25), streams.widest ?? 12).toFixed(1)) }, geometry: line.map(p => { const [lat, lon] = toLatLon(cx + p[0], cz + p[1]); return { lat: +lat.toFixed(6), lon: +lon.toFixed(6) }; }) });
			console.log(`river of ${line.length * CELL} m, ${wide.toFixed(1)} km2, from ${line[0].map(Math.round)} to ${line[line.length - 1].map(Math.round)}`);
		}
	}
	const seen = new Uint8Array(W * D), found = [];
	for (let i = 0; i < W * D; i++) if (!seen[i] && full[i] - high[i] > 0.6) {
		const cells = [], open = [i]; seen[i] = 1;
		while (open.length) { const c = open.pop(); cells.push(c); for (const j of [c + 1, c - 1, c + W, c - W]) if (!seen[j] && full[j] - high[j] > 0.6) { seen[j] = 1; open.push(j); } }
		found.push(cells);
	}
	let made = 0;
	for (const cells of found.sort((a, b) => b.length - a.length).slice(0, tarns ? tarns.most : 0)) {
		const xs = cells.map(c => (c % W) * CELL - HX), zs = cells.map(c => ((c / W) | 0) * CELL - HZ), n = cells.length, mx = xs.reduce((a, b) => a + b) / n, mz = zs.reduce((a, b) => a + b) / n;
		const xx = xs.reduce((s, x) => s + (x - mx) ** 2, 0) / n + 60, zz = zs.reduce((s, z) => s + (z - mz) ** 2, 0) / n + 60, xz = xs.reduce((s, x, k) => s + (x - mx) * (zs[k] - mz), 0) / n;
		const turn = 0.5 * Math.atan2(2 * xz, xx - zz), mid = (xx + zz) / 2, off = Math.hypot((xx - zz) / 2, xz), long = Math.max(1.7 * Math.sqrt(mid + off), 18), short = Math.max(1.7 * Math.sqrt(Math.max(mid - off, 1)), 14), ring = [];
		for (let k = 0; k < 24; k++) { const a = k * Math.PI / 12, r = 1 + 0.13 * Math.sin(a * 2 + mx) + 0.1 * Math.sin(a * 3 + mz), u = Math.cos(a) * long * r, w = Math.sin(a) * short * r; ring.push([mx + u * Math.cos(turn) - w * Math.sin(turn), mz + u * Math.sin(turn) + w * Math.cos(turn)]); }
		elements.push({ type: 'way', id: elements.length + 1, tags: { natural: 'water' }, geometry: [...ring, ring[0]].map(p => { const [lat, lon] = toLatLon(cx + p[0], cz + p[1]); return { lat: +lat.toFixed(6), lon: +lon.toFixed(6) }; }) });
		console.log(`tarn ${long | 0} by ${short | 0} m at ${mx | 0}, ${mz | 0}, ${(full[cells[0]] + place.zero) | 0} m high`); made++;
	}
}
// "onto" under it: a file of real map data, whose roads, houses and woods are taken as they are; only the water is ours.
if (place.drawn.onto) for (const e of JSON.parse(fs.readFileSync(path.join(DIR, place.drawn.onto))).elements) if (e.tags && (e.type === 'way' ? !e.tags.waterway : e.tags.natural === 'wood')) elements.push(e);
fs.writeFileSync(path.join(DIR, place.osm), JSON.stringify({ elements }));
