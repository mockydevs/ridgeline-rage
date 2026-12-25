'use strict';
// Heights and map ways round one place. Local space: +x east, -z north, metres from its centre.
const fs = require('fs');
const path = require('path');
const { toCountry, toLatLon, LON0 } = require('./country.js');

const N = 3601; // posts per degree tile, one arc second apart

// Without the ways when only heights are wanted. Opened once per thread.
const opened = {};
function open(folder, place, heightsOnly = false) {
	return opened[place.osm + heightsOnly] ??= read(folder, place, heightsOnly);
}

function read(folder, place, heightsOnly) {
	const [cx, cz] = toCountry(place.centre[0], place.centre[1]).map(Math.round);
	const perMetre = toLatLon(1, 0)[1] - LON0;
	const tiles = {};
	const tile = (lat, lon) => {
		const name = (lat < 0 ? 'S' + String(-lat).padStart(2, '0') : 'N' + String(lat).padStart(2, '0'))
			+ (lon < 0 ? 'W' : 'E') + String(Math.abs(lon)).padStart(3, '0');
		return tiles[name] ??= fs.readFileSync(path.join(folder, name + '.hgt'));
	};
	const post = (latS, lonS) => {
		const lat = Math.floor(latS / 3600), lon = Math.floor(lonS / 3600);
		return tile(lat, lon).readInt16BE(((3600 - (latS - lat * 3600)) * N + lonS - lon * 3600) * 2);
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
	if (heightsOnly) return { elevation, centre: [cx, cz] };
	const ways = JSON.parse(fs.readFileSync(path.join(folder, place.osm))).elements
		.filter(e => e.type === 'way' && e.geometry && e.tags)
		// Only what the bake uses is kept: no name ever gets past this line.
		.map(e => ({
			road: e.tags.highway, rail: e.tags.railway, water: e.tags.waterway, pond: e.tags.natural === 'water', building: !!e.tags.building,
			points: e.geometry.map(p => { const c = toCountry(p.lat, p.lon); return [c[0] - cx, c[1] - cz]; }),
		}));
	return { elevation, ways, centre: [cx, cz] };
}

module.exports = { open };
