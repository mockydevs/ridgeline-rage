// One plant, one level: a map's plants are drawn with the near mesh, the middle mesh or the far
// level according to each one's own distance from the camera, so the levels meet with neither a
// hole nor a double. Off (all zero) for plants that a PlantField draws by the chunk.

// x: metres at which this level begins, y: at which it ends, z: the far end is ragged by this much.
uniform vec3 level_range = vec3(0.0);
// The same for its beginning: a level that follows on a ragged one begins just where that one ends.
uniform float level_ragged_begin = 0.0;

bool plant_out_of_level(vec3 origin, vec3 eye) {
	if (level_range.y <= 0.0) {
		return false;
	}
	float away = distance(origin, eye);
	float own = fract(origin.x * 0.618 + origin.z * 0.377);
	return away < level_range.x - level_ragged_begin * own || away >= level_range.y - level_range.z * own;
}
