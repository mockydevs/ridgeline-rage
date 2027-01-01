shader_type spatial;
render_mode cull_disabled;
// Houses seen from afar. COLOR: the wall. INSTANCE_CUSTOM: the roof, and how high that is for a wall of one.

varying vec3 cover;
varying vec3 size;
varying vec3 place;
varying vec3 facing;
varying float roof;

void vertex() {
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	cover = INSTANCE_CUSTOM.rgb;
	roof = UV2.x;
	if (VERTEX.y > 0.9) {
		VERTEX.y = 1.0 + (VERTEX.y - 1.0) * INSTANCE_CUSTOM.a;
	}
	facing = NORMAL;
	place = VERTEX * size;
	if (roof > 0.5) {
		NORMAL = normalize(vec3(0.0, size.z * 0.5, sign(NORMAL.z) * INSTANCE_CUSTOM.a * size.y));
	}
	NORMAL = NORMAL * size; // the scale of the instance is divided out again
}

void fragment() {
	vec3 colour = COLOR.rgb;
	float shine = 0.9;
	if (roof > 0.5) {
		colour = cover * (0.93 + 0.07 * sin(place.x * 9.0) * (1.0 - smoothstep(20.0, 90.0, length(VERTEX))));
		shine = 0.6;
	} else {
		// Windows: one every 3 m, one row to a floor; from afar only a tone.
		float along = abs(facing.x) > 0.5 ? place.z : place.x;
		float wide = abs(facing.x) > 0.5 ? size.z : size.x;
		vec2 cell = vec2(along / 3.0 + 0.5, (place.y - 1.5) / 3.0);
		vec2 in_it = abs(fract(cell) - vec2(0.5, 0.55));
		vec2 soft = fwidth(cell) + 0.01;
		float pane = (1.0 - smoothstep(0.2 - soft.x, 0.2 + soft.x, in_it.x)) * (1.0 - smoothstep(0.2 - soft.y, 0.2 + soft.y, in_it.y));
		pane *= step(0.0, cell.y) * step(abs(along), wide * 0.5 - 0.6) * step(place.y, size.y - 0.3);
		pane = mix(pane, 0.16, smoothstep(0.35, 0.9, max(soft.x, soft.y)));
		colour = mix(colour, vec3(0.13, 0.14, 0.16), pane * 0.85);
		colour *= mix(0.72, 1.0, smoothstep(1.2, 2.6, place.y));
	}
	ALBEDO = pow(colour, vec3(2.2));
	ROUGHNESS = shine;
	SPECULAR = 0.3;
}
