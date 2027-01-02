'use strict';
// Heights and map ways round one place. Local space: +x east, -z north, metres from its centre.
const fs = require('fs');
const path = require('path');
const { toCountry, toLatLon, LON0 } = require('./country.js');
const strip = require('./strip.js');

const N = 3601; // posts per degree tile, one arc second apart

// Without the ways when only heights are wanted. Opened once per thread.
const opened = {};
function open(folder, place, heightsOnly = false) {
	return opened[(place.osm || place.title) + heightsOnly] ??= read(folder, place, heightsOnly);
}

function read(folder, place, heightsOnly) {
	// A strip has its pieces' own middles.
	const [cx, cz] = place.strip ? [0, 0] : toCountry(place.centre[0], place.centre[1]).map(Math.round);
	const perMetre = toLatLon(1, 0)[1] - LON0;
	const tiles = {};
	const tile = (lat, lon) => {
		const name = (lat < 0 ? 'S' + String(-lat).padStart(2, '0') : 'N' + String(lat).padStart(2, '0'))
			+ (lon < 0 ? 'W' : 'E') + String(Math.abs(lon)).padStart(3, '0');
		if (!(name in tiles)) {
			const file = path.join(folder, name + '.hgt');
			tiles[name] = fs.existsSync(file) ? fs.readFileSync(file) : null;
		}
		return tiles[name];
	};
	const post = (latS, lonS) => {
		const lat = Math.floor(latS / 3600), lon = Math.floor(lonS / 3600);
		const heights = tile(lat, lon);
		if (heights) return heights.readInt16BE(((3600 - (latS - lat * 3600)) * N + lonS - lon * 3600) * 2);
		// Without a tile to the south, the last row of its neighbour goes on: that is only ever far away.
		const north = tile(lat + 1, lon);
		if (!north) throw new Error('no heights at ' + lat + ', ' + lon);
		return north.readInt16BE((3600 * N + lonS - lon * 3600) * 2);
	};
	const cubic = (a, b, c, d, t) => b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)));

	// Metres above the place's zero.
	let rowZ = NaN, lat = 0; // latitude depends on z alone, and callers go row by row
	function elevation(x, z) {
		if (z !== rowZ) { rowZ = z; lat = toLatLon(0, cz + z)[0]; }
		const lon = LON0 + (cx + x) * perMetre;
		const latS = lat * 3600, lonS = lon * 3600, r = Math.floor(latS), q = Math.floor(lonS), v = latS - r, u = lonS - q;
		const row = [];
		for (let i = -1; i <= 2; i++) row.push(cubic(post(r + i, q - 1), post(r + i, q), post(r + i, q + 1), post(r + i, q + 2), u));
		return cubic(row[0], row[1], row[2], row[3], v) - place.zero;
	}
	if (place.strip) {
		const frames = strip.framesOf(folder, place), centre = strip.toReal(frames[strip.between(frames, 0)[0]], 0, 0).map(Math.round);
		const made = { elevation: strip.elevationOf(frames, elevation), centre, lakes: [], frames };
		if (heightsOnly) return made;
		// The sea, or a lake, is what lies flat below a height.
		return { ...made, ways: strip.waysOf(folder, place), lakes: place.lake && place.lake.bed ? beds(made.elevation, place.lake) : [] };
	}
	if (heightsOnly) return { elevation, centre: [cx, cz] };
	const elements = JSON.parse(fs.readFileSync(path.join(folder, place.osm))).elements;
	const ways = elements
		.filter(e => e.type === 'way' && e.geometry && e.tags)
		// Only what the bake uses is kept: no name ever gets past this line.
		.map(e => ({
			// "town_roads": [numbers] of main roads that are no highway but a town's own, as the road along a beach.
			// "highway" of a place: the number of the road that is its highway, where that is not a trunk road.
			// "rivers" of a place: numbers of ways drawn as streams that are rivers with water all year.
			road: e.tags.ref && [].concat(place.highway || []).includes(e.tags.ref) ? 'trunk' : (place.town_roads || []).includes(e.tags.ref) ? 'secondary' : e.tags.highway, rail: e.tags.railway, water: (place.rivers || []).includes(e.id) || ((place.ground.sand_rivers || {}).ways || []).includes(e.id) ? 'river' : e.tags.waterway, dry: e.tags.intermittent === 'yes' || ((place.ground.sand_rivers || {}).all === true) || ((place.ground.sand_rivers || {}).ways || []).includes(e.id), wide: parseFloat(e.tags.width) || 0, pond: e.tags.natural === 'water', wood: e.tags.natural === 'wood' || e.tags.landuse === 'forest', building: !!e.tags.building, surface: e.tags.surface, one: e.tags.oneway === 'yes' || ['roundabout', 'circular'].includes(e.tags.junction),
			points: e.geometry.map(p => { const c = toCountry(p.lat, p.lon); return [c[0] - cx, c[1] - cz]; }),
		}));
	// "lanes" of a place: [[[x, z], ...], ...], tracks that the map lacks, as the way people drive along a dry river.
	for (const points of place.lanes || []) ways.push({ road: 'track', points });
	const local = p => { const c = toCountry(p.lat, p.lon); return [c[0] - cx, c[1] - cz]; };
	const lakes = place.lake ? elements.filter(e => e.type === 'relation' && e.members && e.tags && e.tags.natural === 'water')
		.flatMap(e => {
			const of = role => e.members.filter(m => m.role === role && m.geometry).map(m => m.geometry.map(local));
			// Waters of their own may lie beside the great one.
			const shores = of('outer'), found = [];
			while (shores.length) found.push(ring(shores));
			found.sort((a, b) => b.length - a.length);
			const far = place.regions ? Math.max(...place.regions) * 512 : 8192; // m: twice as far as the place reaches
			return found.filter((line, n) => !n || line.some(p => Math.abs(p[0]) < far && Math.abs(p[1]) < far)).map((line, n) => Object.assign(line, { islands: n ? [] : rings(of('inner')) }));
		}) : [];
	if (place.lake && place.lake.coast === 'islands') lakes.push(archipelago(elements.filter(e => e.type === 'way' && e.geometry && e.tags && e.tags.natural === 'coastline').map(e => e.geometry.map(local))));
	else if (place.lake && place.lake.coast) lakes.push(sea(elements.filter(e => e.type === 'way' && e.geometry && e.tags && e.tags.natural === 'coastline').map(e => e.geometry.map(local)),
		elements.filter(e => e.type === 'way' && e.geometry && e.tags && e.tags.natural === 'water').map(e => e.geometry.map(local))));
	else if (place.lake && place.lake.bed) lakes.push(...beds(elevation, place.lake));
	// A forest drawn in pieces, with its glades. A piece that the data cuts off is left out.
	const inPieces = is => elements.filter(e => e.type === 'relation' && e.members && e.tags && is(e.tags)).map(e => {
		const of = role => { try { return rings(e.members.filter(m => m.role === role && m.geometry).map(m => m.geometry.filter(Boolean).map(local)).filter(l => l.length > 1)); } catch { return []; } };
		return { outer: of('outer'), glades: of('inner') };
	});
	const woods = inPieces(t => t.natural === 'wood' || t.landuse === 'forest'), tidal = t => t.natural === 'wetland' && t.wetland === 'mangrove';
	const mangroves = [...inPieces(tidal), ...elements.filter(e => e.type === 'way' && e.geometry && e.geometry.length > 3 && e.tags && tidal(e.tags)).map(e => ({ outer: [e.geometry.map(local)], glades: [] }))];
	const fields = [...inPieces(t => t.landuse === 'farmland'), ...elements.filter(e => e.type === 'way' && e.geometry && e.geometry.length > 3 && e.tags && e.tags.landuse === 'farmland').map(e => ({ outer: [e.geometry.map(local)], glades: [] }))];
	// Tea is an orchard of tea plants to the map, or plain farmland.
	const teas = elements.filter(e => e.type === 'way' && e.geometry && e.geometry.length > 3 && e.tags && e.tags.landuse === 'orchard' && e.tags.trees === 'tea_plants').map(e => ({ outer: [e.geometry.map(local)], glades: [] }));
	// Swamps of reed, whole ones before the parts that are drawn again inside them.
	const wet = t => t.natural === 'wetland' && !tidal(t);
	const marshes = [...inPieces(wet), ...elements.filter(e => e.type === 'way' && e.geometry && e.geometry.length > 3 && e.tags && wet(e.tags)).map(e => ({ outer: [e.geometry.map(local)], glades: [] }))];
	// "river_banks" of the ground: numbers of the relations whose outer lines are the real banks of its rivers.
	const drawn = (place.ground && place.ground.river_banks) || [], far = place.regions ? Math.max(...place.regions) * 512 + 400 : 8192;
	const banks = elements.filter(e => e.type === 'relation' && e.members && drawn.includes(e.id)).flatMap(e => e.members.filter(m => m.role !== 'inner' && m.geometry).flatMap(m => {
		const line = m.geometry.map(p => p && local(p));
		return line.slice(1).map((p, n) => [line[n], p]).filter(([a, b]) => a && b && Math.max(Math.abs(a[0]), Math.abs(a[1])) < far);
	}));
	if (drawn.length && !banks.length) throw new Error('none of the "river_banks" are in the map data');
	return { elevation, ways, banks, lakes, woods, mangroves, marshes, fields, teas, centre: [cx, cz] };
}

// "coast": "islands" of the lake: the sea is everywhere and every land in it an island. Where the map data cuts a land off,
// far outside the place, its ends are joined: straight, or round by the north for the mainland.
function archipelago(lines) {
	const FAR = 16000, same = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]) < 1, left = lines.filter(l => l.length > 1).map(l => [...l]), lands = [];
	while (left.length) {
		let land = left.shift();
		for (let more = true; more && !same(land[0], land[land.length - 1]);) {
			const end = land[land.length - 1], after = left.findIndex(l => same(l[0], end)), before = left.findIndex(l => same(l[l.length - 1], land[0]));
			more = after >= 0 || before >= 0;
			if (after >= 0) land = land.concat(left.splice(after, 1)[0].slice(1));
			else if (before >= 0) land = left.splice(before, 1)[0].slice(0, -1).concat(land);
		}
		const first = land[0], last = land[land.length - 1];
		if (same(first, last)) land.pop();
		// Land lies to the left of its shore: a shore that runs from the west to the east has all of it to the north.
		else if (last[0] - first[0] > 6000) land.push([last[0], -FAR], [first[0], -FAR]);
		if (land.length > 2) lands.push(land);
	}
	return Object.assign([[-FAR, -FAR], [FAR, -FAR], [FAR, FAR], [-FAR, FAR]], { islands: lands });
}

// "coast": true of the lake: the sea, whose shore the map data has as lines with the water to the right of them. They
// are closed far out, round by the right. A creek is drawn as a water of its own (waters): where one meets the shore in a
// line across its mouth, the shore goes round it instead.
function sea(lines, waters) {
	const closed = l => l.length > 3 && Math.hypot(l[0][0] - l[l.length - 1][0], l[0][1] - l[l.length - 1][1]) < 1;
	const round = lines.filter(l => closed(l)); // islets: the shore is the line that does not close
	// The first piece is the one that no other runs into: the map data has them in any order.
	const open = lines.filter(l => !closed(l)).map(l => [...l]), meets = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]) < 1;
	const start = open.findIndex(l => !open.some(o => o !== l && meets(o[o.length - 1], l[0])));
	if (start > 0) open.unshift(...open.splice(start, 1));
	let line = ring(open);
	if (open.length) throw new Error('the coast closes before its last ' + open.length + ' pieces');
	for (const water of waters) {
		const on = water.slice(1), same = (p, q) => Math.hypot(p[0] - q[0], p[1] - q[1]) < 1, met = line.map(p => on.findIndex(q => same(p, q)));
		const first = met.findIndex(k => k >= 0), last = met.length - 1 - [...met].reverse().findIndex(k => k >= 0);
		if (first < 0 || first === last) continue;
		const round = step => { const way = []; for (let k = met[first]; k !== met[last]; k = (k + step + on.length) % on.length) way.push(on[k]); return way; };
		const ways = [round(1), round(-1)].sort((a, b) => b.length - a.length);
		line = [...line.slice(0, first), ...ways[0], ...line.slice(last)];
	}
	const FAR = 16000, kept = line.filter(p => Math.abs(p[1]) < FAR);
	const first = kept[0], last = kept[kept.length - 1], east = Math.max(...kept.map(p => p[0])) + FAR;
	return Object.assign([...kept, [last[0], Math.sign(last[1]) * FAR], [east, Math.sign(last[1]) * FAR], [east, Math.sign(first[1]) * FAR], [first[0], Math.sign(first[1]) * FAR]], { islands: round.map(l => l.slice(0, -1)) });
}

// A lake that nobody has drawn: the ground that lies flat below a height. Its bed is read from the
// heights themselves, which over salt and water are full of noise and so are evened out first.
function beds(elevation, { bed, even: rounds = 2 }) {
	const step = 60, reach = 13380, n = 2 * reach / step + 1, at = k => k * step - reach;
	let h = new Float64Array(n * n);
	for (let z = 0; z < n; z++) for (let x = 0; x < n; x++) h[z * n + x] = elevation(at(x), at(z));
	for (let round = 0; round < rounds; round++) for (const by of [1, n]) {
		const even = new Float64Array(n * n);
		for (let z = 0; z < n; z++) for (let x = 0; x < n; x++) {
			let sum = 0, count = 0;
			for (let k = -2; k <= 2; k++) { const a = by === 1 ? x + k : x, b = by === 1 ? z : z + k; if (a >= 0 && b >= 0 && a < n && b < n) { sum += h[b * n + a]; count++; } }
			even[z * n + x] = sum / count;
		}
		h = even;
	}
	for (let k = 0; k < n; k++) for (const i of [k, (n - 1) * n + k, k * n, k * n + n - 1]) h[i] = bed + 50; // closed at the rim
	// The line at that height, a piece to each square, joined where the pieces meet.
	const next = new Map(); // by the side of a square that a piece starts on: a point may lie on several at once
	for (let z = 0; z + 1 < n; z++) for (let x = 0; x + 1 < n; x++) {
		const corners = [[x, z], [x + 1, z], [x + 1, z + 1], [x, z + 1]], v = corners.map(([a, b]) => h[b * n + a] - bed), cuts = [];
		for (let k = 0; k < 4; k++) {
			const m = (k + 1) % 4;
			if (v[k] < 0 === v[m] < 0) continue;
			const t = v[k] / (v[k] - v[m]);
			cuts.push({ side: k === 0 ? 2 * (z * n + x) : k === 1 ? 2 * (z * n + x + 1) + 1 : k === 2 ? 2 * ((z + 1) * n + x) : 2 * (z * n + x) + 1, into: v[m] < 0, p: [0, 1].map(j => at(corners[k][j] + (corners[m][j] - corners[k][j]) * t)) });
		}
		for (let k = 0; k < cuts.length; k++) if (cuts[k].into) { const out = cuts[(k + 1) % cuts.length]; next.set(out.side, { from: out.p, to: cuts[k].side }); }
	}
	const rings = [];
	while (next.size) {
		let [k, piece] = next.entries().next().value;
		const line = [];
		while (piece) { line.push(piece.from); next.delete(k); k = piece.to; piece = next.get(k); }
		let area = 0;
		line.forEach((p, i) => { const q = line[(i + 1) % line.length]; area += (p[0] * q[1] - q[0] * p[1]) / 2; });
		rings.push({ line, area });
	}
	const most = rings.reduce((a, b) => Math.abs(b.area) > Math.abs(a.area) ? b : a);
	// Islands run the other way round and are left out; so are puddles.
	return rings.filter(r => r.area * most.area > 0 && Math.abs(r.area) > 300000).map(({ line }) => {
		for (let round = 0; round < 2; round++) line = line.flatMap((p, i) => { const q = line[(i + 1) % line.length]; return [0.25, 0.75].map(t => [p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t]); });
		return line;
	});
}

// The shore of a lake comes in pieces, in any order and direction: laid end to end until it closes. What is left stays in `pieces`.
function ring(pieces) {
	const line = pieces.shift(), gap = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]);
	while (pieces.length && (line.length < 4 || gap(line[0], line[line.length - 1]) >= 1)) {
		const end = line[line.length - 1];
		let best = 0, back = false, least = Infinity;
		pieces.forEach((p, n) => { for (const flip of [false, true]) { const d = gap(end, p[flip ? p.length - 1 : 0]); if (d < least) { least = d; best = n; back = flip; } } });
		const [next] = pieces.splice(best, 1);
		if (least > 5) throw new Error('the shore of the lake has a gap of ' + least.toFixed(0) + ' m');
		line.push(...(back ? next.reverse() : next).slice(1));
	}
	if (gap(line[0], line[line.length - 1]) < 1) line.pop();
	return line;
}

// The shores of islands: each comes whole or in pieces of its own.
function rings(pieces) {
	const done = [], same = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]) < 1;
	while (pieces.length) {
		let line = pieces.shift();
		while (!same(line[0], line[line.length - 1])) {
			const end = line[line.length - 1], n = pieces.findIndex(p => same(p[0], end) || same(p[p.length - 1], end));
			if (n < 0) throw new Error('a ring is not closed');
			const [next] = pieces.splice(n, 1);
			line = line.concat((same(next[0], end) ? next : next.reverse()).slice(1));
		}
		done.push(line.slice(0, -1));
	}
	return done;
}

module.exports = { open };
