shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
// One segment of a tyre track. The mesh corners are (side, end, side * end), so the instance
// transform alone can shape any trapezium: see TyreMarks. The ribbon is wider than the tyre to
// leave room for the soil pushed up beside it.

const float SHOULDER = 1.6; // ribbon width over tyre width, as in TyreMarks

uniform float now = 0.0;
uniform float lifetime = 60.0;
uniform float head = 0.0; // metres of track laid so far
uniform float kept = 100.0; // metres the ring holds
uniform int tread = 1; // standard, knobby, rally, road, trials
uniform sampler2D lumps : filter_linear_mipmap, repeat_enable;

varying flat vec4 data; // birth, strength at start and end, softness and wetness
varying flat vec3 across_axis;
varying flat vec3 along_axis;
varying flat float half_tyre;
varying vec3 world;
varying float metres;
varying float progress;

void vertex() {
	data = INSTANCE_CUSTOM;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	across_axis = normalize(MODEL_MATRIX[0].xyz);
	along_axis = normalize(MODEL_MATRIX[1].xyz);
	half_tyre = length(MODEL_MATRIX[0].xyz) / SHOULDER;
	metres = COLOR.a + VERTEX.y * length(MODEL_MATRIX[1].xyz);
	progress = VERTEX.y;
}

// Share of each period that is lug, without shimmering in the distance.
float bars(float s, float pitch, float duty, float blur) {
	float f = fract(s / pitch);
	float edge = clamp(blur / pitch, 0.02, 0.5);
	float v = smoothstep(1.0 - duty - edge, 1.0 - duty + edge, f) * (1.0 - smoothstep(1.0 - edge, 1.0, f));
	return mix(v, duty, smoothstep(0.3, 0.6, blur / pitch));
}

// 0..1: how deep the tread pressed at this spot. t is -1..1 across the tyre, s metres along.
float lug(float t, float s, float blur) {
	float a = abs(t);
	if (tread == 1) {
		float centre = bars(s, 0.085, 0.45, blur) * (1.0 - smoothstep(0.3, 0.4, a));
		float side = bars(s + 0.042, 0.085, 0.5, blur) * smoothstep(0.5, 0.6, a);
		return max(centre, side);
	} else if (tread == 2) {
		return bars(s + a * 0.035, 0.065, 0.55, blur) * smoothstep(0.08, 0.18, a);
	} else if (tread == 3) {
		float groove = smoothstep(0.05, 0.12, abs(a - 0.4));
		return groove * (0.75 + 0.25 * bars(s + a * 0.06, 0.07, 0.8, blur));
	} else if (tread == 4) {
		return bars(s, 0.036, 0.55, blur) * step(0.35, fract(t * 2.4 + 0.2));
	}
	return bars(s + a * 0.03, 0.045, 0.65, blur) * smoothstep(0.06, 0.14, a);
}

// Height of the churned ground, -1 deepest to about 1 at the top of the thrown-up shoulder.
float height(float t, float s, float ragged, float blur, float soft) {
	float e = abs(t) + ragged;
	float pressed = 1.0 - smoothstep(0.8, 1.1, e);
	float ridge = smoothstep(0.85, 1.15, e) * (1.0 - smoothstep(1.15, 1.55, e));
	return -pressed * (0.35 + 0.65 * lug(t, s, blur)) + ridge * soft;
}

void fragment() {
	float soft = floor(data.w) / 10.0;
	float wet = fract(data.w) / 0.9;
	float fade = 1.0 - smoothstep(lifetime * 0.6, lifetime, now - data.x);
	fade *= 1.0 - smoothstep(0.8, 1.0, (head - metres) / kept);
	float t = (UV.x * 2.0 - 1.0) * SHOULDER;
	float grain = texture(lumps, world.xz * 1.3).r;
	float fine = texture(lumps, world.xz * 5.0).r;
	float ragged = (grain - 0.5) * 0.5 + (fine - 0.5) * 0.35;
	float blur = fwidth(metres);

	float e = abs(t) + ragged;
	float pressed = 1.0 - smoothstep(0.85, 1.1, e);
	float ridge = smoothstep(0.85, 1.15, e) * (1.0 - smoothstep(1.15, 1.5, e)) * soft * smoothstep(0.3, 0.65, grain);
	float print = lug(t, metres, blur);
	float strength = mix(data.y, data.z, progress);

	float h = height(t, metres, ragged, blur, soft);
	float depth = 0.004 + soft * 0.016;
	float dx = (height(t + 0.09, metres, ragged, blur, soft) - h) * depth / (0.09 * half_tyre);
	float ds = (height(t, metres + 0.008, ragged, blur, soft) - h) * depth / 0.008;
	vec3 n = normalize(vec3(0.0, 1.0, 0.0) - across_axis * clamp(dx, -1.2, 1.2) - along_axis * clamp(ds, -1.2, 1.2));

	float shown = pressed * (0.4 + 0.6 * print) + ridge * 0.65;
	ALPHA = clamp(strength * fade * shown * (0.8 + fine * 0.45), 0.0, 0.94);
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	// Pressed soil is darker, soil turned up beside the track lighter.
	ALBEDO = base * (0.85 + fine * 0.3) * mix(1.0 - print * 0.3, 1.8, clamp(ridge * 1.5, 0.0, 1.0));
	ROUGHNESS = mix(0.95, 0.35, wet * pressed);
	SPECULAR = 0.35 * wet * pressed;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
