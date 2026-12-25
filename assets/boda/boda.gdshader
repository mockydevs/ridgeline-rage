// Every solid part of a boda boda. The atlas gives grain, weave, tread and lettering; the palette
// colours each part per variant. Vertex colour: rgb ambient shade, a dust.
// UV2: palette slot, lamp (0 none, 1 head, 2 tail or brake, 3 left, 4 right).
shader_type spatial;
render_mode cull_back;

uniform sampler2D colour_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 palette[23] : source_color;
uniform vec3 dust_colour : source_color = vec3(0.55, 0.36, 0.22);
uniform vec2 plate_shift = vec2(0.0);
uniform float saying_shift = 0.0;
instance uniform vec4 lamps = vec4(0.0);

varying flat int slot;
varying flat int lamp;

void vertex() {
	slot = int(UV2.x + 0.5);
	lamp = int(UV2.y + 0.5);
	if (slot == 21) {
		UV += plate_shift;
	} else if (slot == 22) {
		UV.y += saying_shift;
	}
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	vec3 base = texture(colour_map, UV).rgb * palette[slot] * COLOR.rgb;
	float mud = COLOR.a;
	ALBEDO = mix(base, dust_colour * COLOR.rgb, mud);
	ROUGHNESS = mix(orm.g, 0.95, mud);
	METALLIC = orm.b * (1.0 - mud);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	// painted parts have a clear coat
	CLEARCOAT = slot == 1 || slot == 2 ? 0.6 * (1.0 - mud) : 0.0;
	CLEARCOAT_ROUGHNESS = 0.05;
	if (lamp == 1) {
		EMISSION = vec3(1.0, 0.91, 0.74) * texture(colour_map, UV).rgb * lamps.x;
	} else if (lamp == 2) {
		EMISSION = vec3(1.0, 0.04, 0.015) * lamps.y * 0.8;
	} else if (lamp == 3) {
		EMISSION = vec3(1.0, 0.42, 0.015) * lamps.z;
	} else if (lamp == 4) {
		EMISSION = vec3(1.0, 0.42, 0.015) * lamps.w;
	}
}
