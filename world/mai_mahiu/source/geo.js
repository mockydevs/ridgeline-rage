'use strict';
// Coordinates and elevation sampling shared by the bake scripts.
// Game space: +X east, -Z north, 1 unit = 1 m, origin at LAT0/LON0, y = 0 at E0 metres above sea level.
const fs = require('fs');
const path = require('path');

const LAT0 = -0.98394, LON0 = 36.61145;
const E0 = 1750;
const MX = 111320 * Math.cos(0.98 * Math.PI / 180), MY = 110574;
const N = 3601;

// The private source folder is never committed; pass it as the first argument.
const geoDir = () => {
	if (!process.argv[2]) throw new Error('usage: node bake.js <folder with S01E036.hgt and mai_mahiu.json>');
	return process.argv[2];
};
const tiles = {};

function tile(lat, lon) {
	const name = (lat < 0 ? 'S' + String(-lat).padStart(2, '0') : 'N' + String(lat).padStart(2, '0'))
		+ 'E' + String(lon).padStart(3, '0');
	return tiles[name] ??= fs.readFileSync(path.join(geoDir(), name + '.hgt'));
}

// Elevation of one SRTM post, addressed in whole arc seconds (north and east positive).
function post(latS, lonS) {
	const lat = Math.floor(latS / 3600), lon = Math.floor(lonS / 3600);
	const row = 3600 - (latS - lat * 3600), col = lonS - lon * 3600;
	return tile(lat, lon).readInt16BE((row * N + col) * 2);
}

function cubic(a, b, c, d, t) {
	return b + 0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a)));
}

// Metres above sea level at a game position, Catmull-Rom between posts.
function elevation(x, z) {
	const latS = (LAT0 - z / MY) * 3600, lonS = (LON0 + x / MX) * 3600;
	const r = Math.floor(latS), q = Math.floor(lonS), v = latS - r, u = lonS - q;
	const row = [];
	for (let i = -1; i <= 2; i++) {
		row.push(cubic(post(r + i, q - 1), post(r + i, q), post(r + i, q + 1), post(r + i, q + 2), u));
	}
	return cubic(row[0], row[1], row[2], row[3], v);
}

const toGame = (lat, lon) => [(lon - LON0) * MX, -(lat - LAT0) * MY];

function osm() {
	return JSON.parse(fs.readFileSync(path.join(geoDir(), 'mai_mahiu.json'))).elements
		.filter(e => e.type === 'way' && e.geometry && e.tags);
}

module.exports = { LAT0, LON0, E0, elevation, toGame, osm, geoDir };
