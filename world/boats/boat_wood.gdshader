shader_type spatial;
render_mode cull_disabled;
// A wooden boat. COLOR: r the paint (index / 10), g how much light gets there, b wear, a what it is
// (index / 4: 0 bare wood, 1 painted wood, 2 metal or plastic, 3 sailcloth, 4 rope).
// UV: metres along and across a board; UV2.x which of the photographed planks, UV2.y 0 to 1 across it.

uniform sampler2D paint_photo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plank_photo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plank_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 paints[10] : source_color;
uniform float waterline = 0.26;
varying float high;

void vertex() {
	high = VERTEX.y;
}

void fragment() {
	int paint = int(round(COLOR.r * 10.0));
	int kind = int(round(COLOR.a * 4.0));
	vec2 on_plank = vec2(UV.x / 1.7 + UV2.x * 0.37, (UV2.x + 0.54 + clamp(UV2.y, 0.06, 0.94) * 0.92) / 13.0);
	vec3 wood = texture(plank_photo, on_plank).rgb * vec3(1.55, 1.45, 1.3);
	vec3 bump = texture(plank_normal, on_plank).rgb;
	vec3 look = paints[paint];
	float rough = 0.85;
	if (kind == 0) {
		look = wood;
	} else if (kind == 1) {
		vec2 at = vec2(UV.x / 1.1 + UV2.x * 0.29, UV.y / 1.1 + UV2.x * 0.41);
		vec3 photo = texture(paint_photo, at).rgb;
		float broad = texture(paint_photo, at * 0.23 + 0.4).r;
		float bare = smoothstep(0.02, 0.12, photo.r - photo.b) * smoothstep(0.62 - COLOR.b, 0.92 - COLOR.b, broad * 2.2 + COLOR.b * 0.35);
		float tone = 0.82 + 1.1 * dot(photo, vec3(0.33));
		look = mix(look * mix(tone, 1.0, 0.45), photo * 1.5, bare);
		bump = mix(vec3(0.5, 0.5, 1.0), texture(paint_normal, at).rgb, 0.35 + 0.65 * bare);
		rough = mix(0.42, 0.9, bare);
	} else if (kind == 2) {
		bump = vec3(0.5, 0.5, 1.0);
		rough = 0.32 + 0.25 * COLOR.b;
	} else {
		bump = vec3(0.5, 0.5, 1.0);
		float strand = kind == 4 ? sin((UV.x * 1.0 + UV.y * 1.2) * 420.0) : sin(UV.y * 9.0) * 0.4;
		look *= 0.88 + 0.12 * strand;
		rough = 0.95;
	}
	// Weed and wet planks where the lake reaches.
	if (kind <= 1) {
		float blot = texture(paint_photo, UV * 0.6).r * 0.12;
		float wet = 1.0 - smoothstep(waterline - 0.05 + blot, waterline + 0.10 + blot, high);
		look = mix(look, look * vec3(0.42, 0.50, 0.36) + vec3(0.008, 0.014, 0.004), wet * 0.8);
		rough = mix(rough, 0.3, wet * 0.6);
	}
	ALBEDO = look * mix(0.35, 1.0, COLOR.g);
	AO = COLOR.g;
	ROUGHNESS = rough;
	SPECULAR = kind == 3 ? 0.2 : 0.45;
	METALLIC = 0.0;
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = 0.9;
}
