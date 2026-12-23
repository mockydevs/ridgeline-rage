'use strict';
// Where the trail goes. Waypoints are game metres, chosen by eye on the real ground.

// A pair of switchbacks between two points of the line: out to one side, back across to the other.
// `amplitude` is how far out, negative to start on the other side.
function zig(from, to, amplitude) {
	const dx = to[0] - from[0], dz = to[1] - from[1];
	const length = Math.hypot(dx, dz);
	const at = (along, out) => [Math.round(from[0] + dx * along - dz / length * out), Math.round(from[1] + dz * along + dx / length * out)];
	return [from, at(0.3, amplitude), at(0.65, -amplitude), to];
}

module.exports = {
	// Named places for tests and tools, by distance along the baked trail in metres. Check them after
	// the trail changes.
	zones: {
		start: 10, wall: 270, hairpin: 500, main_wall_foot: 1200, shelf: 1750,
		ravines: 2700, fast: 3700, scarp: 4450, finish: 4670,
	},
	trail: [
		[1452, -1215], // the rim, on the lip of the main wall
		...zig([1361, -884], [1132, -1041], 28), // switchbacks on the main wall
		[800, -720],
		...zig([557, -549], [246, -243], 22), // bends on the middle shelf
		[60, -150],
		...zig([-225, 8], [-430, 70], 30), // the middle scarp
		[-760, 300],
		[-1120, 250],
		// The last scarp, with the finish on the second switchback: a waypoint after it would make the
		// line circle round to reach it.
		...zig([-1350, 245], [-1505, 125], 34).slice(0, 3),
	],
	// Each leaves the trail and rejoins it, at the points of the trail nearest these.
	shortcuts: [
		{ from: [1390, -990], to: [1132, -1041] }, // straight down the main wall, past the hairpins
		{ from: [-40, -130], to: [-540, 90] }, // over the middle scarp
	],
};
