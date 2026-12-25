shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// The wet eye, drawn over the near level's painted eyeball where the lids leave it open. Vertex colour
// g marks the eyeball; UV2 is each corner against its eye: toward the outer corner and up, in eyeball
// radii (lion_coat.py eye_frame).

uniform vec3 iris_colour : source_color = vec3(0.86, 0.58, 0.14);
uniform vec3 iris_inner : source_color = vec3(0.95, 0.74, 0.28);
uniform vec3 ring_colour : source_color = vec3(0.22, 0.12, 0.03);
uniform vec3 white_colour : source_color = vec3(0.20, 0.12, 0.07);
uniform float iris_size = 0.76;  // in eyeball radii
uniform float pupil_size = 0.25;

varying vec3 outward;  // toward the eye's outer corner
varying float side;  // which eye: the two are mirror images

void vertex() {
	outward = TANGENT * (COLOR.b * 2.0 - 1.0) + BINORMAL * (COLOR.a * 2.0 - 1.0) + NORMAL * UV2.x;
	side = -sign(CUSTOM0.x);
	if (COLOR.g < 0.5) {
		VERTEX = vec3(0.0);  // the rest of the animal: nothing to draw
	} else {
		VERTEX += NORMAL * 0.00025;
	}
}

float noise1(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1, 0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0, 1), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1, 1), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 at = UV2;
	// the lids' line, as the coat paints it: beyond it the painted lid shows
	float t = clamp(abs(at.x) / 0.98, 0.0, 1.0);
	float level = at.y - 0.28 * at.x;
	float upper = level - 0.28 * (1.0 - pow(t, 6.0));
	float lower = -0.70 * (1.0 - t * t) - level;
	float outside = max(max(upper, lower), abs(at.x) - 0.98);
	float w = sqrt(max(1.0 - dot(at, at), 0.04));
	if (outside > -0.02) {
		discard;
	}
	// the eye's own axes in view space, smooth over the ball: its normal is at.x right + at.y up + w ahead
	vec3 right = normalize(outward);
	vec3 rest_of = normalize(NORMAL - right * dot(NORMAL, right));
	vec3 turned = cross(right, rest_of) * side;
	float h = max(length(vec2(at.y, w)), 0.001);
	vec3 up = (rest_of * at.y + turned * w) / h;
	vec3 ahead = (rest_of * w - turned * at.y) / h;
	// the iris lies under the clear front: follow the bent ray down to its flat
	vec3 ray = refract(-VIEW, NORMAL, 0.75);
	vec3 local = vec3(dot(ray, right), dot(ray, up), dot(ray, ahead));
	float deep = max(w - 0.70, 0.0) / max(-local.z, 0.25);
	vec2 q = at + local.xy * deep;
	float far = length(q);
	float angle = atan(q.y, q.x);
	float soft = max(fwidth(far), 0.012);
	// fine fibres running out from the pupil
	float fibre = noise1(vec2(angle * 17.0, far * 5.0)) * 0.65 + noise1(vec2(angle * 43.0, far * 9.0 + 7.0)) * 0.35;
	float round_angle = smoothstep(2.6, 3.14, abs(angle));  // hide the seam of the angle
	fibre = mix(fibre, noise1(vec2(far * 5.0, 3.0)), round_angle);
	float out_to = far / iris_size;
	vec3 iris = mix(iris_inner, iris_colour, smoothstep(0.35, 0.65, out_to));
	iris *= 0.62 + 0.76 * fibre;
	iris = mix(iris, ring_colour, smoothstep(0.74, 1.0, out_to));
	iris = mix(vec3(0.004), iris, smoothstep(pupil_size - soft, pupil_size + soft, far));
	vec3 colour = mix(iris, white_colour, smoothstep(iris_size - soft, iris_size + soft, far));
	colour = mix(colour, vec3(0.012, 0.007, 0.004), smoothstep(iris_size - 0.10, iris_size, far) * (1.0 - smoothstep(iris_size, iris_size + 0.07, far)));
	// the upper lid's shade, and the corners in shadow
	colour *= 1.0 - 0.45 * smoothstep(-0.18, -0.02, upper);
	colour *= 1.0 - 0.35 * smoothstep(0.65, 0.98, abs(at.x));
	// the wet line along the lower lid
	float moist = smoothstep(-0.11, -0.065, lower) * (1.0 - smoothstep(-0.045, -0.02, lower));
	ALBEDO = mix(colour, vec3(0.42, 0.34, 0.27), moist * 0.28);
	// light gathers in the iris on the side away from where it falls
	EMISSION = iris * 0.05 * (1.0 - smoothstep(iris_size - 0.1, iris_size, far)) * smoothstep(0.1, -0.6, q.y);
	ROUGHNESS = 0.04;
	SPECULAR = 0.7;
}
