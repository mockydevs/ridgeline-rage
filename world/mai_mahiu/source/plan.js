'use strict';
// Where the trail goes. Waypoints are game metres, chosen by eye on the real ground.
module.exports = {
	trail: [
		[1452, -1215], // the rim, on the lip of the main wall
		[1100, -1060], // foot of the main wall
		[800, -720],
		[420, -430], // middle shelf
		[60, -150],
		[-430, 60], // below the middle scarp
		[-760, 300],
		[-1120, 250],
		[-1450, 230], // last scarp
		[-1800, -220], // the flat
	],
	// Each leaves the trail and rejoins it, by distance along it in metres.
	shortcuts: [
		{ from: 330, to: 900 }, // straight down the main wall, past the hairpin
		{ from: 2640, to: 3290 }, // over the middle scarp
	],
};
