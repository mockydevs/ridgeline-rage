'use strict';
// One frame for all of Kenya, so that places can be joined later: ellipsoidal Mercator (WGS 84), true
// to scale on the equator, which crosses the country. +x is east of 37 E, +z is south of the equator, metres.
// It keeps every angle, so roads and valleys have their real shape, and north is -z everywhere.
// Lengths come out too long by 1 / cos(latitude): 0.01% at Hell's Gate, 0.03% at Magadi, 0.25% at
// Mombasa, 0.38% at worst (5 degrees). Nairobi to Mombasa, 439.8 km, is 0.5 km too long.
const A = 6378137, E = 0.0818191908426215, LON0 = 37;
const RAD = Math.PI / 180;

function toCountry(lat, lon) {
	const s = Math.sin(lat * RAD);
	const y = A * (Math.atanh(s) - E * Math.atanh(E * s));
	return [A * (lon - LON0) * RAD, y === 0 ? 0 : -y];
}

function toLatLon(x, z) {
	const q = -z / A;
	let s = Math.tanh(q);
	for (let k = 0; k < 6; k++) s = Math.tanh(q + E * Math.atanh(E * s));
	return [Math.asin(s) / RAD, LON0 + x / A / RAD];
}

// How many times too long a metre is at this latitude.
function stretch(lat) {
	const s = Math.sin(lat * RAD);
	return Math.sqrt(1 - E * E * s * s) / Math.cos(lat * RAD);
}

module.exports = { toCountry, toLatLon, stretch, LON0 };
