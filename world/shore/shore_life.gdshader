shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Birds and hippos of a shore, many to a MultiMesh. UV.x says which part a vertex belongs to (0 body,
// 1 neck and head, 2 legs, 3 wings), UV.y how far along that part it is; UV2 the middle of the part there (y, z).
// INSTANCE_CUSTOM: own moment 0..1, how much it flies, how much it feeds, how fast it beats its wings.

uniform vec3 neck_at = vec3(0.0, 0.6, -0.15);
uniform vec3 leg_at = vec3(0.0, 0.5, 0.0);
uniform float neck_down = 2.5; // rad, how far the neck bends down to feed
uniform float neck_out = 1.2; // rad, how far it is stretched in flight
uniform float straight = 0.0; // m, how long the neck is when it is stretched out in flight; 0: it keeps its curve
uniform float drying = 0.0; // wings held out while it stands, as cormorants do
uniform float gloss = 0.75;
uniform float dive = 0.0; // m, how far it goes under now and then

vec3 turned(vec3 p, vec3 about, float by) {
	float c = cos(by), s = sin(by);
	p -= about;
	return about + vec3(p.x, p.y * c - p.z * s, p.y * s + p.z * c);
}

void vertex() {
	float own = INSTANCE_CUSTOM.x, fly = INSTANCE_CUSTOM.y, feed = INSTANCE_CUSTOM.z, beat = INSTANCE_CUSTOM.w;
	float along = UV.y, t = TIME + own * 60.0;
	if (UV.x > 0.5 && UV.x < 1.5) {
		// Down for some seconds, up to look round for a few.
		float down = feed * smoothstep(-0.35, 0.05, sin(t * 0.33) + 0.35 * sin(t * 0.71 + own * 9.0));
		float sweep = down * 0.12 * sin(t * 2.1);
		vec3 stretched = VERTEX - vec3(0.0, UV2.x, UV2.y) + neck_at + vec3(0.0, 0.0, -straight * along);
		float bend = -mix(down * neck_down + sweep, straight > 0.0 ? 0.0 : neck_out, fly) * smoothstep(0.0, 0.75, along);
		VERTEX = turned(VERTEX, neck_at, bend);
		NORMAL = turned(NORMAL, vec3(0.0), bend);
		VERTEX = straight > 0.0 ? mix(VERTEX, stretched, fly) : VERTEX;
		VERTEX.x += (1.0 - fly) * (1.0 - down) * along * 0.03 * sin(t * 0.9);
	} else if (UV.x > 1.5 && UV.x < 2.5) {
		float step_ = (1.0 - fly) * feed * 0.16 * sin(t * 1.7 + (VERTEX.x > 0.0 ? 3.14 : 0.0));
		VERTEX = turned(VERTEX, leg_at, mix(step_ * along, -1.45, fly));
	} else if (UV.x > 2.5) {
		float open = max(fly, drying * smoothstep(-0.2, 0.2, sin(t * 0.12)));
		float stroke = fly * sin(t * beat - along * 0.9);
		VERTEX.y += stroke * along * along * abs(VERTEX.x) * 0.75 + open * along * 0.04;
		VERTEX.x *= mix(1.0, 0.86 + 0.14 * cos(t * beat), fly);
		VERTEX = mix(vec3(0.0, neck_at.y, 0.05), VERTEX, open);
	}
	VERTEX.y -= dive * smoothstep(0.55, 0.9, sin(t * 0.19));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = gloss;
	SPECULAR = 0.35;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
