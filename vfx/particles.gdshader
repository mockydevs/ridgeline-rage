shader_type particles;
render_mode disable_force, disable_velocity, keep_data;
// Debris and dust emitted one at a time by BikeEffects. Each particle flies under gravity and air
// drag and stops on the plane of the ground it came off.
// Emitted transform: column 0 = ground normal, column 1 = a point on the ground, column 3 = start.
// Emitted custom: lifetime, size, gravity share, air drag.

uniform bool tumble = false; // clods: spin and shrink at the end. Otherwise dust: grow.
uniform float growth = 3.6;
uniform vec3 wind = vec3(0.7, 0.1, 0.35);
uniform vec3 frame_velocity = vec3(0.0); // of the bike, which the camera follows
uniform float shutter = 0.007; // seconds of movement a fast lump is smeared over

void start() {
	if (RESTART_POSITION) {
		// Only particles emitted from code are wanted.
		ACTIVE = false;
		TRANSFORM[0] = vec4(0.0);
		TRANSFORM[1] = vec4(0.0);
		TRANSFORM[2] = vec4(0.0);
	} else {
		vec3 n = normalize(TRANSFORM[0].xyz);
		USERDATA1 = vec4(0.0, CUSTOM.x, CUSTOM.y, 0.0);      // age, lifetime, size
		USERDATA2 = vec4(n, dot(n, TRANSFORM[1].xyz));       // ground plane
		USERDATA3 = vec4(CUSTOM.z, CUSTOM.w, fract(float(NUMBER) * 0.618034 + CUSTOM.x), 0.0);
		TRANSFORM[0] = vec4(0.0);
		TRANSFORM[1] = vec4(0.0);
		TRANSFORM[2] = vec4(0.0);
		CUSTOM = vec4(0.0, USERDATA3.z, 0.0, 0.0);
	}
}

void process() {
	USERDATA1.x += DELTA;
	float f = USERDATA1.x / max(USERDATA1.y, 0.001);
	if (f >= 1.0) {
		ACTIVE = false;
	}
	float size = USERDATA1.z;
	float seed = USERDATA3.z;
	VELOCITY.y -= 9.81 * USERDATA3.x * DELTA;
	// Air drag pulls the particle towards the speed of the air.
	vec3 air = tumble ? vec3(0.0) : wind;
	VELOCITY = mix(VELOCITY, air, 1.0 - exp(-USERDATA3.y * DELTA));
	TRANSFORM[3].xyz += VELOCITY * DELTA;

	vec3 n = USERDATA2.xyz;
	float above = dot(TRANSFORM[3].xyz, n) - USERDATA2.w;
	float rest = tumble ? size * 0.3 : size * 0.15;
	bool landed = above < rest;
	if (landed) {
		TRANSFORM[3].xyz += n * (rest - above);
		float into = dot(VELOCITY, n);
		if (into < 0.0) {
			VELOCITY -= n * into * (tumble ? 1.2 : 1.0);
		}
		if (tumble) {
			VELOCITY *= exp(-9.0 * DELTA);
		}
	}
	float s = size;
	if (tumble) {
		s *= 1.0 - smoothstep(0.75, 1.0, f);
		float spin = landed ? 0.0 : USERDATA1.x * (6.0 + seed * 14.0);
		vec3 axis = normalize(vec3(sin(seed * 40.0), cos(seed * 23.0), sin(seed * 71.0 + 1.0)));
		float a = spin + seed * 6.28;
		float c = cos(a);
		float si = sin(a);
		float t = 1.0 - c;
		mat3 turn = mat3(
			vec3(t * axis.x * axis.x + c, t * axis.x * axis.y + si * axis.z, t * axis.x * axis.z - si * axis.y),
			vec3(t * axis.x * axis.y - si * axis.z, t * axis.y * axis.y + c, t * axis.y * axis.z + si * axis.x),
			vec3(t * axis.x * axis.z + si * axis.y, t * axis.y * axis.z - si * axis.x, t * axis.z * axis.z + c));
		TRANSFORM[0] = vec4(turn[0] * s, 0.0);
		TRANSFORM[1] = vec4(turn[1] * s, 0.0);
		TRANSFORM[2] = vec4(turn[2] * s, 0.0);
		// Motion blur: a lump moving fast past the camera is drawn as a short streak.
		vec3 past = VELOCITY - frame_velocity;
		float smear = min(length(past) * shutter, s * 3.5);
		if (smear > s) {
			vec3 along = normalize(past);
			vec3 side = normalize(cross(abs(along.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), along));
			TRANSFORM[0] = vec4(side * s * 0.85, 0.0);
			TRANSFORM[1] = vec4(cross(along, side) * s * 0.85, 0.0);
			TRANSFORM[2] = vec4(along * smear, 0.0);
		}
	} else {
		s *= 1.0 + growth * sqrt(clamp(f, 0.0, 1.0));
		TRANSFORM[0] = vec4(s, 0.0, 0.0, 0.0);
		TRANSFORM[1] = vec4(0.0, s, 0.0, 0.0);
		TRANSFORM[2] = vec4(0.0, 0.0, s, 0.0);
	}
	CUSTOM = vec4(f, seed, 0.0, 0.0);
}
