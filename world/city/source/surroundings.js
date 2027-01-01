'use strict';
// Writes what lies round a city, to be seen and not entered: the real hills as far as one sees, and the real houses and
// streets up to a few kilometres out. map_data/around.json of the city.
// node world/city/source/surroundings.js <folder with the .hgt and .json files> <city> ...
// Heights: U.S. Geological Survey SRTM. Streets, buildings: © OpenStreetMap contributors.
// No name of anything leaves this file: only shapes, kinds and numbers do.
const fs = require('fs');
const path = require('path');
const { toCountry } = require('../../region/source/country.js');
const { open } = require('../../region/source/geo.js');
const { hash } = require('../../region/source/util.js');

const OUT = 2600; // m beyond the land of the city up to which houses and streets are kept
const NEAR = { step: 60, reach: OUT + 400 }, FAR = { step: 400, reach: 26000 }; // m: two grids of heights, and how far past the land
const WATER = 1.5; // m over the lake or the sea: what lies lower is under it, for the heights are no finer
const WIDTHS = { trunk: 11, primary: 10, secondary: 9, tertiary: 7.5, residential: 6, unclassified: 6, living_street: 5, service: 4 };
const TAR = new Set(['trunk', 'primary', 'secondary', 'tertiary']);

const [, , GEO, ...cities] = process.argv;
for (const city of cities) {
	const HOME = path.join(__dirname, '../../cities', city), place = JSON.parse(fs.readFileSync(path.join(HOME, 'city.json'), 'utf8'));
	const [cx, cz] = toCountry(place.centre[0], place.centre[1]).map(Math.round), LAND = place.land / 2, wet = !!place.lake;
	const geo = open(GEO, place, true);
	// Out at sea there are no heights.
	const elevation = (x, z) => { try { return geo.elevation(x, z); } catch { return wet ? -6 : 0; } };
	const grid = ({ step, reach }) => {
		const half = Math.ceil((LAND + reach) / step), n = 2 * half + 1, heights = [];
		for (let z = 0; z < n; z++) for (let x = 0; x < n; x++) {
			const h = elevation((x - half) * step, (z - half) * step);
			heights.push(wet && h < WATER ? -6 : Math.round(h * 2) / 2);
		}
		return { step, columns: n, heights };
	};
	const houses = [], streets = [], seen = new Set();
	// Between the houses of the city itself and the edge of its land stand some too, clear of its streets, rails and water.
	const HALF = place.size / 2, known = JSON.parse(fs.readFileSync(path.join(HOME, 'map_data', 'city_map.json'), 'utf8'));
	const clear = [...known.streets.map(s => [s.width / 2 + s.walk + 0.5, s.line]), ...known.walks.map(s => [1.5, s.line]), ...known.rails.map(l => [4, l]), ...(known.viaducts || []).map(v => [14, v.line || v])].filter(([, l]) => Array.isArray(l));
	const blocked = (x, z, long, deep, turn) => {
		if (Math.max(Math.abs(x), Math.abs(z)) + Math.max(long, deep) / 2 > LAND - 3) return true;
		const c = Math.cos(turn), s = -Math.sin(turn);
		for (const [by, line] of clear) for (let n = 1; n < line.length; n++) {
			const a = line[n - 1], b = line[n], steps = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 2) || 1;
			if (Math.min(a[0], b[0]) - 90 > x || Math.max(a[0], b[0]) + 90 < x || Math.min(a[1], b[1]) - 90 > z || Math.max(a[1], b[1]) + 90 < z) continue;
			for (let k = 0; k <= steps; k++) {
				const dx = a[0] + (b[0] - a[0]) * k / steps - x, dz = a[1] + (b[1] - a[1]) * k / steps - z;
				if (Math.hypot(Math.max(0, Math.abs(dx * c + dz * s) - long / 2), Math.max(0, Math.abs(dz * c - dx * s) - deep / 2)) < by) return true;
			}
		}
		return false;
	};
	const beyond = (x, z) => { const d = Math.max(Math.abs(x), Math.abs(z)); return d > LAND + 4 && d < LAND + OUT; };
	for (const file of [place.osm, ...(place.around || [])]) for (const e of JSON.parse(fs.readFileSync(path.join(GEO, file), 'utf8')).elements) {
		if (e.type !== 'way' || !e.tags || !e.geometry || seen.has(e.id)) continue;
		const building = e.tags.building && e.tags.building !== 'no', kind = (e.tags.highway || '').replace('_link', '');
		if (!building && !WIDTHS[kind]) continue;
		seen.add(e.id);
		const line = e.geometry.filter(Boolean).map(p => { const c = toCountry(p.lat, p.lon); return [c[0] - cx, c[1] - cz]; });
		if (!building) {
			// Only the stretches outside, a point every 3 m or more.
			let part = [];
			for (const p of [...line, null]) {
				if (p && beyond(p[0], p[1])) { part.push(...p.map(Math.round)); continue; }
				if (part.length > 2) streets.push([WIDTHS[kind], TAR.has(kind) || /asphalt|paved|concrete/.test(e.tags.surface) ? 1 : 0, ...part]);
				part = [];
			}
			continue;
		}
		let best = null;
		for (let n = 0; n + 1 < line.length; n++) {
			const long = Math.hypot(line[n + 1][0] - line[n][0], line[n + 1][1] - line[n][1]);
			if (long < 0.5) continue;
			const ux = (line[n + 1][0] - line[n][0]) / long, uz = (line[n + 1][1] - line[n][1]) / long, a = line.map(([x, z]) => x * ux + z * uz), b = line.map(([x, z]) => z * ux - x * uz);
			const [a0, a1, b0, b1] = [Math.min(...a), Math.max(...a), Math.min(...b), Math.max(...b)], size = (a1 - a0) * (b1 - b0);
			if (!best || size < best.size) best = { size, x: (a0 + a1) / 2 * ux - (b0 + b1) / 2 * uz, z: (a0 + a1) / 2 * uz + (b0 + b1) / 2 * ux, turn: Math.atan2(-uz, ux), long: a1 - a0, deep: b1 - b0 };
		}
		if (!best || best.size < 16 || !(beyond(best.x, best.z) || line.every(p => Math.max(Math.abs(p[0]), Math.abs(p[1])) > HALF) && !blocked(best.x, best.z, best.long, best.deep, best.turn)) || (wet && elevation(best.x, best.z) < WATER)) continue;
		const roll = hash(Math.round(best.x), Math.round(best.z), place.seed), levels = parseInt(e.tags['building:levels'], 10);
		// Nobody has counted the floors of most: in a big city what is large is often a block of flats.
		const floors = levels > 0 ? Math.min(levels, 24) : place.core && best.size > 140 && best.size < 900 ? 1 + Math.floor(roll * 5) : best.size > 160 && roll > 0.7 ? 2 : 1;
		if (best.long < best.deep) { [best.long, best.deep] = [best.deep, best.long]; best.turn += Math.PI / 2; }
		houses.push([Math.round(best.x), Math.round(best.z), Math.round(best.turn * 57.2958), Math.round(best.long), Math.round(best.deep), floors]);
	}
	const file = path.join(HOME, 'map_data', 'around.json');
	fs.writeFileSync(file, JSON.stringify({ near: grid(NEAR), far: grid(FAR), houses, streets }) + '\n');
	console.log(`${city}: ${houses.length} houses, ${streets.length} stretches of street, ${(fs.statSync(file).size / 1e6).toFixed(2)} MB`);
}
