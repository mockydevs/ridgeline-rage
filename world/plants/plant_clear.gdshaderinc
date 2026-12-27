// Leaves in the way of a camera that follows somebody grow thin, so that a rider in a thicket is seen.
// PlantField says whom: xyz is where, w how wide the gap is in metres, 0 when nobody is followed.
global uniform vec4 plants_show;

// How much of a leaf stays, from 0 to 1. at: in the world. ours: whether it is
// the main camera that looks, for shadows keep every leaf.
float plant_kept(vec3 at, vec3 eye, float ours) {
	if (plants_show.w <= 0.0 || ours < 0.5) {
		return 1.0;
	}
	vec3 way = plants_show.xyz - eye;
	float far = length(way);
	way /= far;
	vec3 to = at - eye;
	float along = dot(to, way);
	// up to just before the one followed, and all round the lens itself
	float before = 1.0 - smoothstep(far - 0.5, far + 0.1, along);
	float wide = plants_show.w * mix(0.55, 1.0, clamp(along / far, 0.0, 1.0));
	float gap = (1.0 - smoothstep(wide * 0.55, wide, length(to - way * along))) * before;
	float close = 1.0 - smoothstep(0.7, 1.6, length(to));
	return 1.0 - max(gap, close);
}

// An even grain over the screen: which pixels go when only a share of them stays.
bool plant_gone(float kept, vec2 pixel) {
	return kept < 0.999 && fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715)))) > mix(0.06, 1.0, kept);
}
