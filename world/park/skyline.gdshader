shader_type spatial;
// Far towers: pale concrete with rows of windows, or blue-grey glass. The pattern fades to its own
// mean as floors grow smaller than pixels, so nothing shimmers kilometres away.
// COLOR: the paint. INSTANCE_CUSTOM: width, height, depth, and 0..1 of glass plus a number of its own.

uniform float evening = 0.0; // share of the windows with a light on, 0 by day

varying vec2 at; // metres along the face and above the foot
varying flat float glass;
varying flat float own;
varying flat float roof;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

// The share of a pixel `wide` periods across that lies in the first `duty` of each period.
float stripes(float x, float duty, float wide) {
	float sharp = smoothstep(-0.5, 0.5, (duty * 0.5 - abs(fract(x) - duty * 0.5)) / max(wide, 0.0001));
	return mix(sharp, duty, clamp(wide * 2.0 - 0.3, 0.0, 1.0));
}

void vertex() {
	vec3 size = INSTANCE_CUSTOM.xyz;
	roof = step(0.5, abs(NORMAL.y));
	at = vec2(abs(NORMAL.x) > abs(NORMAL.z) ? VERTEX.z * size.z : VERTEX.x * size.x, VERTEX.y * size.y);
	glass = step(1.0, INSTANCE_CUSTOM.w);
	own = fract(INSTANCE_CUSTOM.w);
}

void fragment() {
	vec2 cell = vec2(at.x / mix(3.1, 1.6, glass), at.y / 3.4);
	vec2 wide = fwidth(cell);
	float rows = stripes(cell.y, mix(0.48, 0.86, glass), wide.y);
	float columns = stripes(cell.x, mix(0.66, 0.90, glass), wide.x);
	// Some have only bands of window from corner to corner.
	float pane = rows * mix(columns, 1.0, step(0.62, own) * (1.0 - glass));
	vec3 window = mix(vec3(0.16, 0.19, 0.23), vec3(0.22, 0.34, 0.45), glass);
	vec3 frame = mix(COLOR.rgb, mix(COLOR.rgb, vec3(0.75, 0.78, 0.80), 0.5), glass);
	vec3 colour = mix(frame, window, pane);
	// Glass takes more of the sky the higher it is.
	colour += glass * vec3(0.02, 0.05, 0.08) * clamp(at.y / 90.0, 0.0, 1.0);
	colour = mix(colour, COLOR.rgb * 0.62, roof);
	ALBEDO = colour * colour * (colour * 0.305306 + 0.682171) + colour * 0.012522;
	ROUGHNESS = mix(0.85, 0.22, glass * pane * (1.0 - roof));
	SPECULAR = 0.4;
	if (evening > 0.0) {
		// Room by room near by; from far the mean of them all.
		float lit = step(hash(floor(cell) + own * 91.0), evening);
		float near = clamp(1.5 - max(wide.x, wide.y) * 3.0, 0.0, 1.0);
		EMISSION = vec3(1.0, 0.72, 0.40) * mix(evening * 0.5, lit, near) * pane * (1.0 - roof) * 1.6;
	}
}
